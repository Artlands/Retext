import Carbon
import Foundation

@MainActor func CGSynthesizeCommandV() { synthesizeCommand("v", fallback: CGKeyCode(kVK_ANSI_V)) }

@MainActor func CGSynthesizeCommandC() { synthesizeCommand("c", fallback: CGKeyCode(kVK_ANSI_C)) }

@MainActor private func synthesizeCommand(_ character: String, fallback: CGKeyCode) {
  guard let source = CGEventSource(stateID: .combinedSessionState) else { return }
  let layout = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue()
  let key = layout.flatMap { KeyboardLayout.keyCode(for: character, in: $0) } ?? fallback

  for keyDown in [true, false] {
    let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: keyDown)
    event?.flags = .maskCommand
    event?.post(tap: .cghidEventTap)
  }
}

enum KeyboardLayout {
  /// Key codes are physical positions, so Command-C is a different key on layouts such as Dvorak.
  /// Looks keys up with Command held because some layouts switch to QWERTY for shortcuts.
  static func keyCode(for character: String, in source: TISInputSource) -> CGKeyCode? {
    guard let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else {
      return nil
    }
    let data = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue()
    guard let bytes = CFDataGetBytePtr(data) else { return nil }
    return bytes.withMemoryRebound(to: UCKeyboardLayout.self, capacity: 1) { layout in
      (0..<CGKeyCode(50)).first { key in
        var deadKeys: UInt32 = 0
        var length = 0
        var output = [UniChar](repeating: 0, count: 4)
        let status = UCKeyTranslate(
          layout, key, UInt16(kUCKeyActionDown), UInt32(cmdKey >> 8), UInt32(LMGetKbdType()),
          OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeys, output.count, &length, &output
        )
        return status == noErr && String(utf16CodeUnits: output, count: length) == character
      }
    }
  }
}
