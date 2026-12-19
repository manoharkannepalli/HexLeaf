import Foundation

struct FileText {
    var encoding = String.Encoding.utf8
    var prefix = Data()
    var newline = "\n"
    var label: String {
        let name = encoding == .utf8 ? "UTF-8" : (encoding == .utf16LittleEndian ? "UTF-16 LE" : "UTF-16 BE")
        return name + (prefix.isEmpty ? "" : " BOM") + "    " + (newline == "\n" ? "LF" : newline == "\r" ? "CR" : "CRLF")
    }
    mutating func read(_ data: Data) throws -> String {
        self = FileText()
        if data.starts(with: [255,254]) { encoding = .utf16LittleEndian }
        if data.starts(with: [254,255]) { encoding = .utf16BigEndian }
        prefix = data.prefix(encoding == .utf8 ? (data.starts(with: [239,187,191]) ? 3 : 0) : 2)
        guard let s = String(data: data.dropFirst(prefix.count), encoding: encoding),
              !s.utf8.contains(0) else { throw CocoaError(.fileReadInapplicableStringEncoding) }
        var hasLF = false, hasCR = false, hasPair = false
        for character in s {
            switch character {
            case "\r\n": hasPair = true
            case "\r": hasCR = true
            case "\n": hasLF = true
            default: break
            }
        }
        if hasPair && !hasCR && !hasLF { newline = "\r\n" }
        if hasCR && !hasLF && !hasPair { newline = "\r" }
        if newline != "\n" { return s.replacingOccurrences(of: newline, with: "\n") }
        return s
    }
    func encode(_ s: String) throws -> Data {
        let text = newline == "\n" ? s : s.replacingOccurrences(of: "\n", with: newline)
        guard let data = text.data(using: encoding) else { throw CocoaError(.fileWriteInapplicableStringEncoding) }
        return prefix + data
    }
}
