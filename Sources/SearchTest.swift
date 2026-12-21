#if SMOKE
import AppKit
func searchTest(_ app:App) throws {
    let folder = app.recovery.folder.appendingPathComponent("example")
    let child = folder.appendingPathComponent("src")
    try FileManager.default.createDirectory(at:child,withIntermediateDirectories:true)
    let file = folder.appendingPathComponent("notes.txt")
    try "Daily notes\r\n".write(to:file,atomically:true,encoding:.utf8)
    try "first\r\n🌱 Find me twice, find me".write(to:child.appendingPathComponent("demo.swift"),atomically:true,encoding:.utf16)
    try "find me".write(to:folder.appendingPathComponent("ignored.md"),atomically:true,encoding:.utf8)
    try Data([0,0,1]).write(to:folder.appendingPathComponent("binary.txt"))
    app.show(file)
    let e = app.current!
    e.view.insertText("find me here",replacementRange:NSRange(location:12,length:0))
    app.findFiles(nil)
    let panel = app.panel
    panel.folder.stringValue = folder.path
    panel.query.stringValue = "find me"
    panel.filters.stringValue = "*.txt;*.swift"
    func search() {
        panel.start()
        let deadline = Date().addingTimeInterval(5)
        while panel.job != nil && Date() < deadline { RunLoop.main.run(until:Date().addingTimeInterval(0.05)) }
        precondition(panel.job == nil)
    }
    search()
    print(panel.message.stringValue,panel.hits.map{$0.url.lastPathComponent})
    precondition(panel.hits.count == 3 && panel.hits.allSatisfy{$0.line == 2})
    panel.jump(panel.hits.firstIndex(where:{$0.url.lastPathComponent == "demo.swift"})!)
    precondition(app.current!.view.selectedRange().location == 9)
    print("after jump",panel.hits.count)
    panel.jump(panel.hits.firstIndex(where:{$0.url.lastPathComponent == "notes.txt"})!)
    precondition(app.current === e && e.dirty && e.view.selectedRange().length == 7)
    app.window.display()
    let content = app.window.contentView!
    RunLoop.main.run(until:Date().addingTimeInterval(0.2))
    if let bitmap = content.bitmapImageRepForCachingDisplay(in:content.bounds) {
        content.layer?.render(in:NSGraphicsContext(bitmapImageRep:bitmap)!.cgContext)
        try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"build/search.png"))
    }
    panel.recursive.state = .off
    search()
    precondition(panel.hits.count == 1)
    app.privateFile(nil)
    let secret = app.current!
    secret.url = folder.appendingPathComponent("private.txt")
    try "on disk".write(to:secret.url!,atomically:true,encoding:.utf8)
    secret.view.insertText("private text",replacementRange:NSRange(location:0,length:0))
    secret.view.setSelectedRange(NSRange(location:0,length:12))
    panel.query.stringValue = "private"
    panel.present()
    precondition(panel.query.stringValue == "private")
    search()
    precondition(panel.hits.isEmpty)
    app.select(e)
    panel.recursive.state = .on
    panel.sensitive.state = .on
    panel.regex.state = .on
    panel.query.stringValue = "F.nd me"
    search()
    precondition(panel.hits.count == 1)
    panel.jump(0)
    app.current!.view.insertText("changed",replacementRange:NSRange(location:0,length:0))
    panel.jump(0)
    precondition(panel.message.stringValue.contains("changed"))
    panel.query.stringValue = "["
    search()
    precondition(panel.message.stringValue.contains("Invalid"))
    panel.query.stringValue = "find"
    panel.start()
    panel.start()
    precondition(panel.job == nil)
    panel.dismiss()
    precondition(panel.stack.isHidden)
    print("Folder search tests passed")
}
#endif
