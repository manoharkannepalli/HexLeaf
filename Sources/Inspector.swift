import AppKit

enum Inspector {
    static let names = ["JSON Tree","Decode JWT","CSV to JSON","JSON to CSV","Markdown Table","HTML Encode","HTML Decode","HEX to RGB","RGB to HEX"]
    static func convert(_ name:String,_ input:String) throws -> String {
        guard input.utf8.count <= 524288 else { throw ProtectionError("Select up to 512 KiB.") }
        let value = input.trimmingCharacters(in:.whitespacesAndNewlines)
        let invalid = ProtectionError("Invalid input for \(name).")
        let limit = ProtectionError("Result exceeds the display limit.")
        func json(_ data:Data) throws -> Any {
            try JSONSerialization.jsonObject(with:data,options:.fragmentsAllowed)
        }
        func pretty(_ object:Any) throws -> String {
            let data = try JSONSerialization.data(withJSONObject:object,options:[.prettyPrinted,.sortedKeys,.fragmentsAllowed])
            guard data.count <= 4194304 else {throw limit}
            return String(decoding:data,as:UTF8.self)
        }
        switch name {
        case "JSON Tree":
            var rows = [String]()
            func visit(_ node:Any,_ key:String,_ depth:Int) throws {
                guard depth <= 64,rows.count < 10000 else {throw limit}
                let prefix = String(repeating:"  ",count:depth)+key+"  "
                if let map = node as? [String:Any] {
                    rows.append(prefix+"{ \(map.count) }")
                    for k in map.keys.sorted() {try visit(map[k]!,try pretty(k),depth+1)}
                } else if let list = node as? [Any] {
                    rows.append(prefix+"[ \(list.count) ]")
                    for (i,v) in list.enumerated() {try visit(v,"[\(i)]",depth+1)}
                } else { rows.append(prefix+(try pretty(node))) }
            }
            try visit(json(Data(input.utf8)),"$",0)
            return rows.joined(separator:"\n")
        case "Decode JWT":
            let parts = value.split(separator:".",omittingEmptySubsequences:false)
            guard parts.count == 3 else {throw invalid}
            let decoded = try parts.prefix(2).map { part -> String in
                var s = part.replacingOccurrences(of:"-",with:"+").replacingOccurrences(of:"_",with:"/")
                s += String(repeating:"=",count:(4-s.count%4)%4)
                guard let d = Data(base64Encoded:s),let map = try json(d) as? [String:Any] else {throw invalid}
                return try pretty(map)
            }
            return "Unverified header\n"+decoded[0]+"\n\nUnverified claims\n"+decoded[1]
        case "CSV to JSON","Markdown Table":
            let rows = try Utility.csv(input)
            guard let keys = rows.first,!keys.isEmpty,rows.allSatisfy({$0.count == keys.count}) else {throw invalid}
            if name == "CSV to JSON" {
                guard !keys.contains(""),Set(keys).count == keys.count else {throw invalid}
                // Bound repeated header expansion before materializing dictionaries.
                guard rows.count * (keys.joined().utf8.count + keys.count*12) <= 1500000 else {throw limit}
                return try pretty(rows.dropFirst().map{Dictionary(uniqueKeysWithValues:zip(keys,$0))})
            }
            var lines = rows.map { row in
                "| "+row.map{$0.replacingOccurrences(of:"|",with:"\\|").components(separatedBy:.newlines).joined(separator:"<br>")}.joined(separator:" | ")+" |"
            }
            lines.insert("|"+String(repeating:" --- |",count:keys.count),at:1)
            return lines.joined(separator:"\n")
        case "JSON to CSV":
            guard let rows = try json(Data(input.utf8)) as? [[String:Any]],!rows.isEmpty else {throw invalid}
            let keys = Set(rows.flatMap{$0.keys}).sorted()
            guard !keys.isEmpty,keys.count <= 200,rows.count*keys.count <= 100000 else {throw limit}
            func quote(_ text:String)->String {
                "\""+text.replacingOccurrences(of:"\"",with:"\"\"")+"\""
            }
            var lines = [keys.map(quote).joined(separator:",")]
            for row in rows {
                let fields = try keys.map { key -> String in
                    guard let v = row[key],!(v is NSNull) else {return "\"\""}
                    if let s = v as? String {return quote(s)}
                    guard v is NSNumber else {throw invalid}
                    return quote(try pretty(v))
                }
                lines.append(fields.joined(separator:","))
            }
            return lines.joined(separator:"\n")
        case "HTML Encode","HTML Decode":
            let pairs = [("&","&amp;"),("<","&lt;"),(">","&gt;"),("\"","&quot;"),("'","&#39;")]
            if name == "HTML Encode" {return pairs.reduce(input){$0.replacingOccurrences(of:$1.0,with:$1.1)}}
            return pairs.reversed().reduce(input){$0.replacingOccurrences(of:$1.1,with:$1.0)}
        case "HEX to RGB":
            let s = value.hasPrefix("#") ? String(value.dropFirst()):value
            guard s.count == 6,let c = UInt32(s,radix:16) else {throw invalid}
            return "rgb(\(c>>16), \((c>>8)&255), \(c&255))"
        case "RGB to HEX":
            let s = value.hasPrefix("rgb(") && value.hasSuffix(")") ? String(value.dropFirst(4).dropLast()):value
            let parts = s.components(separatedBy:",")
            guard parts.count == 3 else {throw invalid}
            return "#" + (try parts.map{ p in
                guard let n = UInt8(p.trimmingCharacters(in:.whitespaces)) else {throw invalid}
                return String(format:"%02X",Int(n))
            }).joined()
        default:throw invalid
        }
    }
}

extension App {
    func inspectText(_ title:String,_ text:String) {
        let a = NSAlert()
        a.messageText = title
        let scroll = NSTextView.scrollableTextView()
        scroll.frame = NSRect(x:0,y:0,width:540,height:350)
        let v = scroll.documentView as! NSTextView
        v.isEditable = false
        v.font = .monospacedSystemFont(ofSize:13,weight:.regular)
        v.string = text
        a.accessoryView = scroll
        a.runModal()
    }
    @objc func inspectTool(_ item:NSMenuItem) {
        guard let v = current?.view else {return}
        let selection = v.selectedRange()
        let target = selection.length == 0 ? NSRange(location:0,length:v.textStorage!.length):selection
        do {
            guard target.length <= 524288 else {throw ProtectionError("Select up to 512 KiB.")}
            let result = try Inspector.convert(item.title,v.textStorage!.mutableString.substring(with:target))
            if Inspector.names.prefix(2).contains(item.title) {inspectText(item.title,result)}
            else if v.isEditable {v.insertText(result,replacementRange:target)}
            else {NSSound.beep()}
        } catch {NSApp.presentError(error)}
    }
    @objc func pickColor(_ sender:Any?) {
        let panel = NSColorPanel.shared
        panel.setTarget(self)
        panel.setAction(#selector(displayColor(_:)))
        panel.isContinuous = true
        displayColor(panel)
        panel.orderFront(nil)
    }
    @objc func displayColor(_ panel:NSColorPanel) {
        guard let c = panel.color.usingColorSpace(.sRGB) else {return}
        let rgb = [c.redComponent,c.greenComponent,c.blueComponent].map{Int(($0*255).rounded())}
        panel.title = String(format:"#%02X%02X%02X    rgb(%d, %d, %d)",rgb[0],rgb[1],rgb[2],rgb[0],rgb[1],rgb[2])
    }
}
