import Foundation

// A token-preserving formatter keeps number spelling, key order and repeated keys.
struct JSONTool {
    private let bytes:[UInt8]
    private var pos = 0
    private var output = [UInt8]()
    private let pretty:Bool
    init(_ text:String,pretty:Bool) {
        bytes = Array(text.utf8)
        self.pretty = pretty
    }
    private var current:UInt8 { pos < bytes.count ? bytes[pos] : 0 }
    private func problem(_ reason:String) -> NSError {
        let prefix = String(decoding:bytes.prefix(pos),as:UTF8.self)
        let lines = prefix.split(omittingEmptySubsequences:false,whereSeparator:{$0.isNewline})
        return NSError(domain:"HexLeaf.JSON",code:1,userInfo:[NSLocalizedDescriptionKey:"Line \(lines.count), column \((lines.last?.count ?? 0)+1) — \(reason)"])
    }
    private mutating func space() {
        while current == 32 || current == 9 || current == 10 || current == 13 { pos += 1 }
    }
    private mutating func indent(_ depth:Int) throws {
        guard pretty else {return}
        guard output.count < 16*1024*1024 else { throw problem("Formatted JSON exceeds 16 MiB.") }
        output.append(10)
        output.append(contentsOf:repeatElement(32,count:depth*2))
    }
    private mutating func string() throws {
        guard current == 34 else { throw problem("Expected a quoted key.") }
        pos += 1
        while current != 34 {
            guard current >= 32 else { throw problem("Unterminated string or unescaped control character.") }
            if current == 92 {
                pos += 1
                if current == 117 {
                    for _ in 0..<4 {
                        pos += 1
                        guard (48...57).contains(current) || (65...70).contains(current) || (97...102).contains(current) else {throw problem("Invalid Unicode escape.")}
                    }
                } else if ![34,47,92,98,102,110,114,116].contains(current) { throw problem("Invalid escape.") }
            }
            pos += 1
        }
        pos += 1
    }
    private mutating func digits() throws {
        guard (48...57).contains(current) else { throw problem("Expected a digit.") }
        while (48...57).contains(current) { pos += 1 }
    }
    private mutating func value(_ depth:Int) throws {
        guard depth <= 128 else { throw problem("Nesting exceeds 128 levels.") }
        space()
        let start = pos
        switch current {
        case 123,91:
            let object = current == 123
            let close:UInt8 = object ? 125:93
            if pretty {output.append(current)}
            pos += 1
            space()
            if current != close {
                while true {
                    try indent(depth+1)
                    if object {
                        let key = pos
                        try string()
                        if pretty { output.append(contentsOf:bytes[key..<pos]); output += [58,32] }
                        space()
                        guard current == 58 else {throw problem("Expected a colon after the key.")}
                        pos += 1
                    }
                    try value(depth+1)
                    space()
                    if current == close {break}
                    guard current == 44 else { throw problem("Expected a comma or closing delimiter.") }
                    if pretty {output.append(44)}
                    pos += 1
                    space()
                }
                try indent(depth)
            }
            if pretty {output.append(close)}
            pos += 1
            return
        case 34: try string()
        case 116,102,110:
            let word = current == 116 ? "true" : current == 102 ? "false":"null"
            guard bytes[pos...].starts(with:word.utf8) else {throw problem("Invalid literal.")}
            pos += word.utf8.count
        case 45,48...57:
            if current == 45 {pos += 1}
            if current == 48 {pos += 1} else {try digits()}
            if current == 46 {pos += 1; try digits()}
            if current == 69 || current == 101 {
                pos += 1
                if current == 43 || current == 45 {pos += 1}
                try digits()
            }
        default: throw problem("Expected a JSON value.")
        }
        if pretty {output.append(contentsOf:bytes[start..<pos])}
    }
    mutating func run() throws -> String {
        guard bytes.count <= 4*1024*1024 else {throw problem("Select up to 4 MiB of JSON.")}
        try value(0)
        space()
        guard pos == bytes.count else {throw problem("Unexpected text after the value.")}
        if pretty && bytes.last == 10 {output.append(10)}
        return String(decoding:output,as:UTF8.self)
    }
}

func uniqueLines(_ text:String) -> String {
    let source = text as NSString
    var seen = Set<Data>()
    var result = "", pos = 0, end = 0, content = 0
    while pos < source.length {
        source.getLineStart(nil,end:&end,contentsEnd:&content,for:NSRange(location:pos,length:0))
        let line = source.substring(with:NSRange(location:pos,length:content-pos))
        if seen.insert(Data(line.utf8)).inserted {
            result += source.substring(with:NSRange(location:pos,length:end-pos))
        }
        pos = end
    }
    if content == end && result.last?.isNewline == true { result.removeLast() }
    return result
}
