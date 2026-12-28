import Foundation

/// AX offsets use UTF-16. Recover a moved selection only when it is unambiguous.
enum ReplacementSafety {
    /// VS Code and other Monaco editors copy the whole line when nothing is selected, and say so
    /// in Chromium's custom clipboard data (a binary blob holding UTF-16 JSON).
    static func isEmptySelectionCopy(_ chromiumData: Data?) -> Bool {
        let marker = Data("\"isFromEmptySelection\":true".utf16.flatMap { [UInt8($0 & 0xFF), UInt8($0 >> 8)] })
        return chromiumData?.range(of: marker) != nil
    }

    static func range(_ proposed: CFRange?, in text: String, originalText: String) -> CFRange? {
        guard !originalText.isEmpty else { return nil }
        let value = text as NSString
        if let proposed, proposed.location >= 0, proposed.length > 0,
           proposed.location <= value.length, proposed.length <= value.length - proposed.location,
           value.substring(with: NSRange(location: proposed.location, length: proposed.length)) == originalText {
            return proposed
        }
        let first = value.range(of: originalText)
        guard first.location != NSNotFound else { return nil }
        let last = value.range(of: originalText, options: .backwards)
        guard first == last else { return nil }
        return CFRange(location: first.location, length: first.length)
    }
}
