import Foundation

enum Utility {
    static let names = ["Format XML","Validate XML","Format SQL","Base64 Encode","Base64 Decode","URL Encode","URL Decode","Insert UUID","Convert Timestamp","Remove Empty Lines","Trim Trailing Spaces","UPPERCASE","lowercase","camelCase","snake_case"]
    static func convert(_ name:String,_ text:String) throws -> String {
        guard text.utf8.count <= 2_097_152 else {throw ProtectionError("Select up to 2 MiB.")}
        switch name {
        case "Insert UUID": return UUID().uuidString
        case "Base64 Encode": return Data(text.utf8).base64EncodedString()
        case "Base64 Decode":
            guard let data = Data(base64Encoded:text.filter{!$0.isWhitespace}),let result = String(data:data,encoding:.utf8) else {throw ProtectionError("Expected Base64 containing UTF-8 text.")}
            return result
        case "URL Encode": return text.addingPercentEncoding(withAllowedCharacters:CharacterSet.alphanumerics.union(CharacterSet(charactersIn:"-._~")))!
        case "URL Decode":
            guard let result = text.removingPercentEncoding else {throw ProtectionError("Invalid percent encoding.")}
            return result
        case "Convert Timestamp":
            let value = text.trimmingCharacters(in:.whitespacesAndNewlines)
            let iso = ISO8601DateFormatter()
            if let number = Double(value), number.isFinite, abs(number)<253402300800000 {
                return iso.string(from:Date(timeIntervalSince1970:abs(number)>=1e11 ? number/1000 : number))
            }
            if let date = iso.date(from:value) {return String(Int64(date.timeIntervalSince1970))}
            throw ProtectionError("Select Unix seconds, milliseconds or an ISO 8601 date with time zone.")
        case "Format XML","Validate XML":
            guard !text.uppercased().contains("<!DOCTYPE"), !text.contains("\0") else {throw ProtectionError("DTDs and external entities are disabled.")}
            let parser = XMLParser(data:Data(text.utf8))
            parser.shouldResolveExternalEntities = false
            parser.externalEntityResolvingPolicy = .never
            guard parser.parse(),parser.parserError == nil else { throw ProtectionError("Invalid XML near line \(parser.lineNumber), column \(parser.columnNumber).") }
            if name == "Validate XML" {return text}
            let doc = try XMLDocument(xmlString:text,options:[.nodeLoadExternalEntitiesNever,.nodePreserveCDATA])
            return doc.xmlString(options:[.nodePrettyPrint,.nodePreserveCDATA])
        case "Format SQL":
            // Preserve literals, identifiers and comments. Only break before common clauses.
            let expression = try NSRegularExpression(pattern:#"(?is)'(?:''|[^'])*'|"(?:""|[^"])*"|`[^`]*`|\[[^\]]*\]|--[^\r\n]*|/\*.*?\*/|\b(?:SELECT|FROM|WHERE|GROUP\s+BY|ORDER\s+BY|HAVING|LIMIT|OFFSET|UNION(?:\s+ALL)?|(?:LEFT|RIGHT|FULL|INNER|CROSS)\s+(?:OUTER\s+)?JOIN|JOIN|VALUES|SET|RETURNING|AND|OR)\b"#)
            let s = text as NSString
            var output = "", last = 0
            expression.enumerateMatches(in:text,range:NSRange(location:0,length:s.length)) { hit,_,_ in
                guard let r = hit?.range else {return}
                let token = s.substring(with:r)
                guard token.first?.isLetter == true else {return}
                output += s.substring(with:NSRange(location:last,length:r.location-last))
                while output.last == " " || output.last == "\t" {output.removeLast()}
                if !output.isEmpty && output.last?.isNewline != true {output += "\n"}
                output += token.uppercased()
                last = r.upperBound
            }
            return output+s.substring(from:last)
        case "Trim Trailing Spaces": return text.replacingOccurrences(of:#"(?m)[ \t]+$"#,with:"",options:.regularExpression)
        case "Remove Empty Lines": return text.replacingOccurrences(of:#"(?m)^[ \t]*(?:\r\n|\n|\r|$)"#,with:"",options:.regularExpression)
        case "UPPERCASE": return text.uppercased()
        case "lowercase": return text.lowercased()
        default:
            let words = text.replacingOccurrences(of:#"([a-z0-9])([A-Z])"#,with:"$1 $2",options:.regularExpression).split{!$0.isLetter && !$0.isNumber}.map{$0.lowercased()}
            if name == "snake_case" {return words.joined(separator:"_")}
            return (words.first ?? "") + words.dropFirst().map{$0.capitalized}.joined()
        }
    }
    static func csv(_ text:String) throws -> [[String]] {
        guard text.utf8.count <= 2_097_152 else {throw ProtectionError("CSV preview limit is 2 MiB.")}
        var rows = [[String]](), row = [String](), field = "", quoted = false, closed = false
        let delimiter:Character = text.prefix(while:{!$0.isNewline}).contains("\t") ? "\t":","
        for c in text {
            if quoted {
                if c == "\"" {quoted = false; closed = true} else {field.append(c)}
            } else if c == delimiter || c.isNewline {
                row.append(field); field = ""; closed = false
                if c.isNewline { rows.append(row);row = [] }
            } else if c == "\"" && (field.isEmpty || closed) {
                if closed {field.append(c)}
                quoted = true; closed = false
            } else {
                if closed {throw ProtectionError("Unexpected character after quoted field.")}
                field.append(c)
            }
            if row.count > 200 || rows.count > 20000 {throw ProtectionError("Preview supports 20,000 rows and 200 columns.")}
        }
        guard !quoted else {throw ProtectionError("Unclosed CSV quote.")}
        if !row.isEmpty || !field.isEmpty || closed {rows.append(row+[field])}
        return rows
    }
}
