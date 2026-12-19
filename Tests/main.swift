import Foundation

for sample in ["", "one", "a\r\nb\r\n", "a\rb", "α\n🌻", "a\rb\nc\r\n"] {
    for (encoding, bom): (String.Encoding, [UInt8]) in [
        (.utf8, []), (.utf8, [239,187,191]), (.utf16LittleEndian, [255,254]), (.utf16BigEndian, [254,255])
    ] {
        let input = Data(bom) + sample.data(using: encoding)!
        var file = FileText()
        let text = try file.read(input)
        let output = try file.encode(text)
        precondition(input == output)
        if sample == "a\r\nb\r\n" { precondition(text == "a\nb\n") }
    }
}
for input in [Data([0,42]), Data([0x80])] {
    var file = FileText()
    do { _ = try file.read(input); fatalError("Accepted invalid input") }
    catch { }
}
print("26 file tests passed")

func formatted(_ text:String) throws -> String {
    var j = JSONTool(text,pretty:true)
    return try j.run()
}
let valid = ["true","false","null","0","-0","-1.5e+30","[]","{}","  \n[\"🌿\",true,{},null]","{\"x\":1,\"x\":2}",#""a\nb\"c\u00e9""#,"123456789012345678901234567890"]
for s in valid {
    let output = try formatted(s)
    let second = try formatted(output)
    precondition(second == output)
    var j = JSONTool(s,pretty:false)
    _ = try j.run()
}
let duplicates = try formatted("{\"z\":1.000e+2,\"z\":2}")
precondition(duplicates == "{\n  \"z\": 1.000e+2,\n  \"z\": 2\n}")
let invalid = [""," ","[","]","{","}", "[1,]","{\"x\":1,}", "{x:1}","{\"x\"1}", "[1 2]","true false","true\u{0}","01","-","NaN","1.","-.3","1e","1e+","tru","True","'hi'","\"","\"a\nb\"",#""\q""#,#""\u123""#,"/*bad*/0",String(repeating:"[",count:130)+String(repeating:"]",count:130)]
for s in invalid {
    precondition((try? formatted(s)) == nil, "Unexpected acceptance: \(s)")
}
let cases = [("",""),("a","a"),("a\na","a"),("a\na\n","a\n"),("A\na\nA","A\na"),("a\r\na\r\nb\r\n","a\r\nb\r\n"),("x\rx\ry","x\ry"),("\n\n","\n"),("🌿\n🌿\n🐝","🌿\n🐝"),("a\n a\na ","a\n a\na "),("a\nb\nb","a\nb")]
for (input,expected) in cases { precondition(uniqueLines(input) == expected,"Line mismatch: \(input.debugDescription)") }
for i in 0..<250 {
    let value:[String:Any] = ["count":i,"fruit":["lime","🍐","escaped \"quote\"","\t\n"],"nested":["ok":i%2==0]]
    let original = try JSONSerialization.data(withJSONObject:value,options:.sortedKeys)
    let output = try formatted(String(decoding:original,as:UTF8.self))
    let decoded = try JSONSerialization.jsonObject(with:Data(output.utf8))
    let actual = try JSONSerialization.data(withJSONObject:decoded,options:.sortedKeys)
    precondition(actual == original)
}
print("JSON tests passed (\(valid.count) valid, \(invalid.count) malformed or over limit, 250 round trips). \(cases.count) duplicate-line tests passed.")
