#if SMOKE
import AppKit
func protectionTest(_ app:App) throws {
    let directory = app.recovery.folder
    let url = directory.appendingPathComponent("sample")
    let vault = app.recovery.vault!
    let plain = Data("test recovery text".utf8)
    try vault.store(plain,at:url,limit:100)
    let sealed = try Data(contentsOf:url)
    precondition(sealed.range(of:plain) == nil)
    let restored = try vault.load(url,limit:100)
    precondition(restored == plain)
    var damaged = sealed
    damaged[damaged.count-1] ^= 1
    try damaged.write(to:url)
    precondition((try? vault.load(url,limit:100)) == nil)
    precondition((try? SafeFile.read(url,limit:3)) == nil)
    let link = directory.appendingPathComponent("link")
    try FileManager.default.createSymbolicLink(at:link,withDestinationURL:url)
    precondition((try? SafeFile.read(link)) == nil)
    let result = try RegexResult.run("(red)",text:"red red",start:0,template:"[$1]",ignoreCase:false,cancelled:{false})
    guard case .replace(2,"[red] [red]") = result else { fatalError("Replacement failed") }
    let cancelled = try? RegexResult.run("red",text:"red",start:0,template:nil,ignoreCase:false,cancelled:{true})
    precondition(cancelled == nil)
    print("Protection tests passed")
}
#endif
