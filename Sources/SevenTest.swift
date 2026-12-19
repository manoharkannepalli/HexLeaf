#if SMOKE
import AppKit
func seven(_ app:App) throws {
    let e = app.current!, v = e.view as! CodeView
    func tick() {RunLoop.main.run(until:Date().addingTimeInterval(0.2))}
    func reset(_ s:String) {
        v.insertText(s,replacementRange:NSRange(location:0,length:v.textStorage!.length))
        v.setSelectedRange(NSRange(location:0,length:0))
        v.breakUndoCoalescing()
    }
    for item in app.commands where item.target === app {precondition(app.responds(to:item.action!))}
    let tools:[(String,String,String)] = [
        ("Format SQL","select 'where' from items where x=2","SELECT 'where'\nFROM items\nWHERE x=2"),
        ("camelCase","Hello_world 42","helloWorld42"),("snake_case","helloWorld","hello_world"),
        ("UPPERCASE","abc","ABC"),("lowercase","ABC","abc"),
        ("Convert Timestamp","0","1970-01-01T00:00:00Z"),("Convert Timestamp","1970-01-01T00:00:00Z","0"),
        ("Remove Empty Lines","a\n  \nb","a\nb"),("Trim Trailing Spaces","a  \nb\t","a\nb")]
    for (name,input,want) in tools {
        let result = try Utility.convert(name,input)
        precondition(result == want,"\(name) \(result.debugDescription)")
    }
    for name in ["Base64","URL"] {
        let s = "🌿 / ? % #"
        let encoded = try Utility.convert(name+" Encode",s)
        let decoded = try Utility.convert(name+" Decode",encoded)
        precondition(decoded == s)
    }
    let uuid = try Utility.convert("Insert UUID","")
    precondition(UUID(uuidString:uuid) != nil)
    let xml = try Utility.convert("Format XML","<root><x>value</x></root>")
    _ = try Utility.convert("Validate XML",xml)
    for bad in ["<bad>","<!DOCTYPE example><example/>"] {precondition((try? Utility.convert("Validate XML",bad)) == nil)}
    let rows = try Utility.csv("a,b\r\n\"one,two\",\"hello\nworld\"\r\n")
    precondition(rows == [["a","b"],["one,two","hello\nworld"]])
    precondition((try? Utility.csv("\"oops")) == nil)
    precondition(differences("a\nb","a\nc").first?.first == "Modified")
    precondition(differences("a","a\nb").first?.first == "Added")
    precondition(differences("a\nb","b").first?.first == "Removed")
    print("Tools passed")
    reset("abc\nabc\nabc")
    v.rectangle(1,10)
    print("Column",v.selectedRanges)
    precondition(v.selectedRanges.count == 3)
    v.multiEdit("x")
    tick()
    precondition(v.editRanges.count == 3)
    print("Multi",v.string,v.selectedRanges)
    precondition(v.string == "axc\naxc\naxc")
    v.multiEdit("y")
    precondition(v.string == "axyc\naxyc\naxyc")
    tick()
    e.history.undo()
    precondition(v.string == "axc\naxc\naxc")
    reset("hello hello")
    v.setSelectedRange(NSRange(location:0,length:5))
    app.addCursor(nil)
    v.multiEdit("world")
    precondition(v.string == "world world")
    reset("world wor")
    app.window.makeFirstResponder(v)
    v.setSelectedRange(NSRange(location:9,length:0))
    v.suggest()
    tick()
    tick()
    v.keyDown(with:NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,windowNumber:app.window.windowNumber,context:nil,characters:"\t",charactersIgnoringModifiers:"\t",isARepeat:false,keyCode:48)!)
    precondition(v.string == "world world")
    reset("world word wo")
    var index = 0
    precondition(v.completions(forPartialWordRange:NSRange(location:11,length:2),indexOfSelectedItem:&index) == ["word","world"])
    app.show()
    let other = app.current!
    app.select(e);app.split(other);tick()
    print("split",e.root.frame,other.root.frame)
    precondition(!e.root.frame.intersects(other.root.frame))
    app.window.makeFirstResponder(other.view)
    precondition(app.current === other)
    app.select(e)
    precondition(app.current === e)
    app.singlePane(nil)
    app.pin(nil)
    app.close(e)
    precondition(app.editors.contains(where:{$0 === e}))
    app.pin(nil)
    print("Split, pin, multiple edits and completion passed")
    let dir = app.recovery.folder
    let url = dir.appendingPathComponent("hello.txt")
    try "hello".write(to:url,atomically:true,encoding:.utf8)
    app.browse(dir,root:dir)
    app.show(url)
    let doc = app.current!
    app.close(doc)
    app.reopen(nil)
    precondition(app.current?.url == url)
    app.current!.modified = .distantPast
    app.checkDisk()
    precondition(app.current!.diskWarning)
    app.reloadFile(nil)
    precondition(!app.current!.diskWarning)
    app.select(e)
    reset("name,city\nA,Paris\nB,Rome")
    try app.host.render("CSV Table")
    tick()
    precondition((app.host.preview as? Grid)?.rows.count == 3)
    reset("# HexLeaf\n**Hello** from your editor")
    try app.host.render("Markdown Preview")
    v.insertText("!",replacementRange:NSRange(location:v.string.utf16.count,length:0))
    RunLoop.main.run(until:Date().addingTimeInterval(0.65))
    let md = (app.host.preview as! NSScrollView).documentView as! NSTextView
    precondition(md.string.contains("Hello from your editor!"))
    let root = app.window.contentView!
    let bitmap = root.bitmapImageRepForCachingDisplay(in:root.bounds)!
    root.layer!.render(in:NSGraphicsContext(bitmapImageRep:bitmap)!.cgContext)
    try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"build/seven.png"))
    let item = NSMenuItem()
    app.focusMode(item);tick()
    precondition(app.host.focus && app.chrome.allSatisfy{$0.isHidden})
    app.focusMode(item);app.hideFolder(nil)
    app.hiddenChars(item);app.hiddenChars(item)
    print("Workspace and preview tests passed")
}
#endif
