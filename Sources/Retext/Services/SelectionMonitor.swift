import AppKit
import ApplicationServices
import Foundation

@MainActor
final class SelectionMonitor {
  private let systemWideElement = AXUIElementCreateSystemWide()
  private let readableChildAttributes = [
    kAXFocusedWindowAttribute,
    kAXMainWindowAttribute,
    kAXWindowsAttribute,
    kAXChildrenAttribute,
    kAXContentsAttribute,
    kAXRowsAttribute,
    kAXVisibleRowsAttribute
  ]

  func captureSelection() throws -> TextSelection {
    guard AccessibilityAuthorizer.isTrusted else {
      throw SelectionError.accessibilityDenied
    }

    let element = try focusedElement()
    let sourceBundleIdentifier = bundleIdentifier(for: element)
    var selection: (text: String, range: CFRange?)?

    if TextSelection.prefersClipboardSelection(sourceBundleIdentifier) {
      selection = try captureSelectionViaClipboard(focusedElement: element)
    }

    if selection == nil {
      selection = try selectedTextAndRange(for: element)
    }

    if selection == nil {
      selection = try captureSelectionViaClipboard(focusedElement: element)
    }

    guard let selection else {
      throw SelectionError.unsupportedElement
    }

    if selection.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      throw SelectionError.emptySelection
    }

    let frame = selection.range.flatMap { boundsForRange($0, in: element) } ?? frameForElement(element)
    return TextSelection(
      text: selection.text,
      frame: frame,
      element: element,
      selectedRange: selection.range,
      sourceBundleIdentifier: sourceBundleIdentifier
    )
  }

  func captureSelectionForReading() throws -> TextSelection {
    guard AccessibilityAuthorizer.isTrusted else {
      throw SelectionError.accessibilityDenied
    }

    let element = try? focusedElement()

    for _ in 0..<3 {
      // Returns nil unless non-blank text was copied.
      if let selection = try captureSelectionViaClipboard(focusedElement: element) {
        let frame = element.flatMap { element in
          selection.range.flatMap { boundsForRange($0, in: element) } ?? frameForElement(element)
        }
        return TextSelection(
          text: selection.text,
          frame: frame,
          element: element,
          selectedRange: selection.range,
          sourceBundleIdentifier: element.flatMap(bundleIdentifier(for:))
        )
      }

      RunLoop.main.run(until: Date().addingTimeInterval(0.12))
    }

    if let element,
      let selection = try selectedTextAndRange(for: element),
      selection.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
    {
      let sourceBundleIdentifier = bundleIdentifier(for: element)
      let frame = selection.range.flatMap { boundsForRange($0, in: element) } ?? frameForElement(element)
      return TextSelection(
        text: selection.text,
        frame: frame,
        element: element,
        selectedRange: selection.range,
        sourceBundleIdentifier: sourceBundleIdentifier
      )
    }

    if let selection = selectedTextInFrontmostApplication(),
      selection.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
    {
      return selection
    }

    throw SelectionError.unsupportedElement
  }

  func replaceSelection(
    with text: String,
    element providedElement: AXUIElement? = nil,
    selectedRange providedRange: CFRange? = nil,
    originalText: String? = nil
  ) throws {
    guard AccessibilityAuthorizer.isTrusted else {
      throw SelectionError.accessibilityDenied
    }

    let element: AXUIElement
    if let providedElement {
      element = providedElement
    } else {
      element = try focusedElement()
    }

    try restoreFocus(to: element)

    let currentValue = elementStringValue(element)
    let effectiveRange = sanitizedRange(
      providedRange ?? selectedTextRange(for: element),
      in: currentValue,
      originalText: originalText
    )
    if currentValue != nil, effectiveRange == nil {
      throw SelectionError.selectionChanged
    }
    if let effectiveRange { setSelectedRange(effectiveRange, on: element) }
    guard selectedTextMatches(originalText, on: element) else {
      throw SelectionError.selectionChanged
    }

    // A successful AX write must not be retried: some apps expose stale values
    // after editing, which previously caused a second replacement or paste.
    if setSelectedTextAttribute(on: element, text: text) { return }

    throw SelectionError.unsupportedElement
  }

  func replaceSelectionUsingVerifiedPaste(
    with text: String,
    selection: TextSelection
  ) throws {
    guard AccessibilityAuthorizer.isTrusted else {
      throw SelectionError.accessibilityDenied
    }

    guard let element = selection.element else {
      throw SelectionError.noFocusedElement
    }

    try restoreFocus(to: element)

    if !TextSelection.prefersClipboardSelection(selection.sourceBundleIdentifier),
       let value = elementStringValue(element) {
      guard let range = ReplacementSafety.range(
        selection.selectedRange, in: value, originalText: selection.text
      ) else { throw SelectionError.selectionChanged }
      setSelectedRange(range, on: element)
    }

    // Web editors retain their DOM selection across activation. Do not rewrite
    // their AX range: verify the actual selection through the editor's Copy command.
    guard let focused = try? focusedElement(), CFEqual(focused, element),
          let copied = (try? captureSelectionViaClipboard(focusedElement: element))?.text,
          selectionTextMatches(copied, selection.text),
          let stillFocused = try? focusedElement(), CFEqual(stillFocused, element) else {
      throw SelectionError.selectionChanged
    }

    let pasteboard = NSPasteboard.general
    let existingItems = copyPasteboardItems(from: pasteboard)

    pasteboard.clearContents()
    pasteboard.setString(text, forType: .string)
    if pasteboard.string(forType: .string) != text {
      pasteboard.clearContents()
      pasteboard.setString(text, forType: .string)
    }

    let replacementChangeCount = pasteboard.changeCount
    CGSynthesizeCommandV()

    // Wait for the synthetic paste to propagate.
    for _ in 0..<3 {
      RunLoop.main.run(until: Date().addingTimeInterval(0.066))
    }

    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
      // Never overwrite something the user copied while the paste was completing.
      guard pasteboard.changeCount == replacementChangeCount else { return }
      self.restorePasteboard(pasteboard, items: existingItems)
    }
  }

  private func focusedElement() throws -> AXUIElement {
    var focused: AnyObject?
    let result = AXUIElementCopyAttributeValue(
      systemWideElement,
      kAXFocusedUIElementAttribute as CFString,
      &focused
    )

    guard result == .success, let element = focused else {
      throw SelectionError.noFocusedElement
    }

    return element as! AXUIElement
  }

  private func selectedTextInFrontmostApplication() -> TextSelection? {
    guard let app = NSWorkspace.shared.frontmostApplication else { return nil }

    let appElement = AXUIElementCreateApplication(app.processIdentifier)
    let sourceBundleIdentifier = app.bundleIdentifier

    if let selection = selectedTextAndFrameInDescendants(
      of: appElement, maxDepth: 8, deadline: Date().addingTimeInterval(2)
    ) {
      return TextSelection(
        text: selection.text,
        frame: selection.frame,
        element: selection.element,
        selectedRange: selection.range,
        sourceBundleIdentifier: sourceBundleIdentifier
      )
    }

    return nil
  }

  private func selectedTextAndFrameInDescendants(
    of element: AXUIElement,
    maxDepth: Int,
    deadline: Date
  ) -> (text: String, frame: CGRect?, element: AXUIElement, range: CFRange?)? {
    // Large accessibility trees can hold thousands of nodes; don't hang the app walking them.
    guard Date() < deadline else { return nil }
    if let selection = try? selectedTextAndRange(for: element),
      selection.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
    {
      let frame = selection.range.flatMap { boundsForRange($0, in: element) } ?? frameForElement(element)
      return (selection.text, frame, element, selection.range)
    }

    guard maxDepth > 0 else { return nil }

    for attribute in readableChildAttributes {
      var value: AnyObject?
      let result = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
      guard result == .success, let value else { continue }

      if CFGetTypeID(value) == AXUIElementGetTypeID(),
        let selection = selectedTextAndFrameInDescendants(
          of: value as! AXUIElement,
          maxDepth: maxDepth - 1,
          deadline: deadline
        )
      {
        return selection
      }

      if let children = value as? [AXUIElement] {
        for child in children.prefix(80) {
          if let selection = selectedTextAndFrameInDescendants(
            of: child, maxDepth: maxDepth - 1, deadline: deadline
          ) {
            return selection
          }
        }
      }
    }

    return nil
  }

  private func selectedTextAndRange(for element: AXUIElement) throws -> (
    text: String, range: CFRange?
  )? {
    var value: AnyObject?
    let error = AXUIElementCopyAttributeValue(
      element,
      kAXSelectedTextAttribute as CFString,
      &value
    )

    if error == .success {
      if let text = value as? String {
        return (text, selectedTextRange(for: element))
      } else if let attributed = value as? NSAttributedString {
        return (attributed.string, selectedTextRange(for: element))
      }
    }

    if let range = selectedTextRange(for: element),
      let fullValue = elementStringValue(element),
      let swiftRange = Range(NSRange(location: range.location, length: range.length), in: fullValue)
    {
      if range.length == 0 {
        throw SelectionError.emptySelection
      }
      return (String(fullValue[swiftRange]), range)
    }

    return nil
  }

  private func frameForElement(_ element: AXUIElement) -> CGRect? {
    var positionValue: AnyObject?
    var sizeValue: AnyObject?

    var result = AXUIElementCopyAttributeValue(
      element,
      kAXPositionAttribute as CFString,
      &positionValue
    )

    guard result == .success,
      let positionCF = positionValue,
      CFGetTypeID(positionCF) == AXValueGetTypeID()
    else {
      return nil
    }

    result = AXUIElementCopyAttributeValue(
      element,
      kAXSizeAttribute as CFString,
      &sizeValue
    )

    guard result == .success,
      let sizeCF = sizeValue,
      CFGetTypeID(sizeCF) == AXValueGetTypeID()
    else {
      return nil
    }

    var origin = CGPoint.zero
    var size = CGSize.zero
    AXValueGetValue(positionCF as! AXValue, .cgPoint, &origin)
    AXValueGetValue(sizeCF as! AXValue, .cgSize, &size)
    return CGRect(origin: origin, size: size)
  }

  private func boundsForRange(_ range: CFRange, in element: AXUIElement) -> CGRect? {
    var mutableRange = range
    guard let rangeValue = AXValueCreate(.cfRange, &mutableRange) else { return nil }

    var value: AnyObject?
    let result = AXUIElementCopyParameterizedAttributeValue(
      element,
      kAXBoundsForRangeParameterizedAttribute as CFString,
      rangeValue,
      &value
    )

    guard result == .success,
      let rectValue = value,
      CFGetTypeID(rectValue) == AXValueGetTypeID(),
      AXValueGetType(rectValue as! AXValue) == .cgRect
    else {
      return nil
    }

    var rect = CGRect.zero
    AXValueGetValue(rectValue as! AXValue, .cgRect, &rect)
    return rect
  }

  private func setSelectedRange(_ range: CFRange, on element: AXUIElement) {
    var mutableRange = range
    guard let axRange = AXValueCreate(.cfRange, &mutableRange) else { return }
    AXUIElementSetAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, axRange)
  }

  private func captureSelectionViaClipboard(focusedElement: AXUIElement?) throws -> (
    text: String, range: CFRange?
  )? {
    let pasteboard = NSPasteboard.general
    let existingItems = copyPasteboardItems(from: pasteboard)
    let previousChangeCount = pasteboard.changeCount

    pasteboard.clearContents()
    CGSynthesizeCommandC()

    // PDF and browser apps can take a beat to publish copied selection text.
    let deadline = Date().addingTimeInterval(0.8)
    var copied: String?
    repeat {
      RunLoop.main.run(until: Date().addingTimeInterval(0.05))
      copied = pasteboard.string(forType: .string)
      if pasteboard.changeCount != previousChangeCount,
        copied?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
      {
        break
      }
    } while Date() < deadline

    guard let copied,
      copied.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
    else {
      restorePasteboard(pasteboard, items: existingItems)
      return nil
    }

    let copiedWithoutSelection = ReplacementSafety.isEmptySelectionCopy(
      pasteboard.data(forType: NSPasteboard.PasteboardType("org.chromium.web-custom-data"))
    )
    restorePasteboard(pasteboard, items: existingItems)
    if copiedWithoutSelection { throw SelectionError.emptySelection }

    return (copied, focusedElement.flatMap { selectedTextRange(for: $0) })
  }

  private func setSelectedTextAttribute(on element: AXUIElement, text: String) -> Bool {
    let error = AXUIElementSetAttributeValue(
      element,
      kAXSelectedTextAttribute as CFString,
      text as CFTypeRef
    )

    return error == .success
  }

  private func sanitizedRange(
    _ range: CFRange?,
    in currentValue: String?,
    originalText: String?
  ) -> CFRange? {
    guard let currentValue, let originalText else { return range }
    return ReplacementSafety.range(range, in: currentValue, originalText: originalText)
  }

  private func selectedTextRange(for element: AXUIElement) -> CFRange? {
    var value: AnyObject?
    let result = AXUIElementCopyAttributeValue(
      element,
      kAXSelectedTextRangeAttribute as CFString,
      &value
    )

    guard result == .success,
      let rangeValue = value,
      CFGetTypeID(rangeValue) == AXValueGetTypeID(),
      AXValueGetType(rangeValue as! AXValue) == .cfRange
    else {
      return nil
    }

    var range = CFRange()
    AXValueGetValue(rangeValue as! AXValue, .cfRange, &range)
    return range
  }

  private func elementStringValue(_ element: AXUIElement) -> String? {
    var value: AnyObject?
    let error = AXUIElementCopyAttributeValue(
      element,
      kAXValueAttribute as CFString,
      &value
    )

    guard error == .success else { return nil }
    if let text = value as? String {
      return text
    } else if let attributed = value as? NSAttributedString {
      return attributed.string
    }
    return nil
  }

  private func selectedTextMatches(_ originalText: String?, on element: AXUIElement) -> Bool {
    guard let originalText else { return false }
    guard let selection = try? selectedTextAndRange(for: element) else { return false }
    return selection.text == originalText
  }

  private func selectionTextMatches(_ copiedText: String?, _ originalText: String) -> Bool {
    guard let copiedText else { return false }
    func normalize(_ text: String) -> String {
      text.replacingOccurrences(of: "\r\n", with: "\n")
        .replacingOccurrences(of: "\r", with: "\n")
    }
    return normalize(copiedText) == normalize(originalText)
  }

  private func restoreFocus(to element: AXUIElement) throws {
    var pid: pid_t = 0
    guard AXUIElementGetPid(element, &pid) == .success,
          let app = NSRunningApplication(processIdentifier: pid) else {
      throw SelectionError.noFocusedElement
    }

    let restored = ReplacementFocus.restore(
      activate: { app.activate(options: [.activateIgnoringOtherApps]) },
      isApplicationActive: { NSWorkspace.shared.frontmostApplication?.processIdentifier == pid },
      isElementFocused: {
        guard let focused = try? self.focusedElement() else { return false }
        return CFEqual(focused, element)
      },
      focusElement: {
        // Return to the captured window/field if the tools panel displaced focus.
        var window: AnyObject?
        if AXUIElementCopyAttributeValue(element, kAXWindowAttribute as CFString, &window) == .success,
           let window, CFGetTypeID(window) == AXUIElementGetTypeID() {
          AXUIElementPerformAction(window as! AXUIElement, kAXRaiseAction as CFString)
        }
        AXUIElementSetAttributeValue(element, kAXFocusedAttribute as CFString, kCFBooleanTrue)
      },
      waitForNextAttempt: { RunLoop.main.run(until: Date().addingTimeInterval(0.03)) }
    )
    guard restored else { throw SelectionError.selectionChanged }
  }

  private func bundleIdentifier(for element: AXUIElement) -> String? {
    var pid: pid_t = 0
    let pidResult = AXUIElementGetPid(element, &pid)
    guard pidResult == .success else { return nil }
    return NSRunningApplication(processIdentifier: pid)?.bundleIdentifier
  }

  private func copyPasteboardItems(from pasteboard: NSPasteboard) -> [NSPasteboardItem] {
    pasteboard.pasteboardItems?.compactMap { item -> NSPasteboardItem? in
      let copy = NSPasteboardItem()
      for type in item.types {
        if let data = item.data(forType: type) {
          copy.setData(data, forType: type)
        }
      }
      return copy
    } ?? []
  }

  private func restorePasteboard(_ pasteboard: NSPasteboard, items: [NSPasteboardItem]) {
    pasteboard.clearContents()
    if !items.isEmpty { pasteboard.writeObjects(items) }
  }
}
