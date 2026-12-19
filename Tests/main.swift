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
