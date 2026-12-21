#if SMOKE
import AppKit

func eight(_ app:App) throws {
    let dir = app.recovery.folder
    let file = dir.appendingPathComponent("large.log")
    let fm = FileManager.default
    fm.createFile(atPath:file.path,contents:Data("abc".utf8))
    let handle = try FileHandle(forWritingTo:file)
    try handle.seek(toOffset:1073741824)
    try handle.write(contentsOf:Data("tail".utf8))
    try handle.close()
    let tail = try FilePage(file,at:nil)
    precondition(tail.length == 1073741828 && tail.bytes.count == 32768 && tail.bytes.suffix(4) == Data("tail".utf8))
    let head = try FilePage(file,at:0,width:4096)
    precondition(head.hex.contains("61 62 63"))
    let link = dir.appendingPathComponent("link")
    try fm.createSymbolicLink(at:link,withDestinationURL:file)
    precondition((try? FilePage(link,at:0)) == nil)
    let viewer = PageWindow(file,hex:false,tail:true)
    precondition(viewer.page?.offset == tail.offset)
    try Data("rotated".utf8).write(to:file,options:.atomic)
    viewer.load(nil)
    precondition(viewer.page?.bytes == Data("rotated".utf8))
    viewer.panel.close()
    precondition(viewer.timer?.isValid == false)
    print("Paged 1 GiB sparse file, hex, link rejection and log rotation passed")
    let csv = "A,B\n\"a,b\",\"a\"\"b\""
    let json = try Inspector.convert("CSV to JSON",csv)
    let back = try Inspector.convert("JSON to CSV",json)
    let rows = try Utility.csv(back)
    precondition(rows == [["A","B"],["a,b","a\"b"]])
    let checks = [("Markdown Table","Name,Age\nJane,21","| Jane | 21 |"),("RGB to HEX","rgb(15, 0, 255)","#0F00FF"),
        ("HEX to RGB","#0F00FF","rgb(15, 0, 255)"),("HTML Encode","<&>","&lt;&amp;&gt;"),("HTML Decode","&amp;lt;","&lt;"),
        ("JSON Tree","{\"a\":[1,2]}","[1]  2"),("Decode JWT","e30.eyJhIjoxfQ.","Unverified claims")]
    for (tool,input,want) in checks {
        let result = try Inspector.convert(tool,input)
        precondition(result.contains(want),tool)
    }
    for (tool,input) in [("CSV to JSON","a,a\n1,2"),("JSON to CSV","[1]"),("Decode JWT","a.b.c"),("JSON Tree","{"),("RGB to HEX","0,256,-1"),("HEX to RGB","#GGGGGG"),("Markdown Table","a,b\n1"),("HTML Encode",String(repeating:"x",count:524289))] {
        precondition((try? Inspector.convert(tool,input)) == nil,tool)
    }
    precondition((try? matches("foo","foo foo"){false})?.count == 2)
    precondition((try? matches("x",String(repeating:"x",count:5000)){false})?.count == 2000)
    precondition((try? matches("x","x"){true}) == nil)
    precondition(App.symbolsIn("class A\nprivate func foo()\n def abc():").count == 3)
    print("Conversions, invalid inputs, regex limits and symbols passed")
    let store = Settings.store
    store.set(true,forKey:"copies")
    store.set(true,forKey:"versions")
    defer {for key in ["copies","versions","lineLight","snippets"] {store.removeObject(forKey:key)}}
    let e = app.current!,v = e.view as! CodeView
    let item = NSMenuItem()
    app.record(item)
    v.insertText("a",replacementRange:v.selectedRange())
    v.insertText("b",replacementRange:v.selectedRange())
    app.record(item)
    RunLoop.main.run(until:Date().addingTimeInterval(0.1))
    try app.extras.replay(e)
    precondition(v.string == "abab")
    RunLoop.main.run(until:Date().addingTimeInterval(0.1))
    e.history.undo()
    precondition(v.string == "ab","macro undo")
    v.setSelectedRange(NSRange(location:0,length:2))
    v.rememberCopy()
    precondition(app.extras.copies == ["ab"])
    e.locked = true
    v.insertText("bad",replacementRange:v.selectedRange())
    precondition(v.string == "ab" && (try? app.extras.replay(e)) == nil)
    app.undoEdit(nil)
    app.redoEdit(nil)
    precondition(v.string == "ab" && v.undoManager == nil)
    e.alias = "Work";e.tint = "Green"
    app.privateFile(nil)
    let secret = app.current!
    let secretView = secret.view as! CodeView
    secretView.insertText("secret",replacementRange:secretView.selectedRange())
    secretView.setSelectedRange(NSRange(location:0,length:6))
    secretView.rememberCopy()
    precondition(app.extras.copies == ["ab"] && app.checkpoint())
    let manifest = try PropertyListDecoder().decode(Session.self,from:Data(contentsOf:app.recovery.manifest))
    precondition(manifest.tabs.count == 1 && manifest.tabs[0].alias == "Work" && manifest.tabs[0].locked == true)
    precondition(secret.draft == nil && manifest.tabs[0].draft != nil)
    for i in 0..<7 {
        try Data("version \(i)".utf8).write(to:file)
        try app.snapshot(file)
    }
    let versions = try app.versionFiles(file)
    let attrs = try fm.attributesOfItem(atPath:versions[0].path)
    precondition(attrs[.posixPermissions] as? Int == 0o600)
    precondition(versions.count == 5)
    let newest = try SafeFile.read(versions[0])
    precondition(newest == Data("version 6".utf8))
    print("History retention, private tab isolation, read only, macro playback and undo passed")
    app.snippets = ["Hello":"hello"]
    app.insertSnippet(app.extras.snippets.items[0])
    precondition(secretView.string == "hello")
    let p = Picker(["green","blue"])
    p.filter.stringValue = "blu";p.refresh()
    precondition(p.indices == [1])
    app.mini(item);app.vertical(item);app.lineLight(item);app.floating(item)
    app.window.setContentSize(NSSize(width:650,height:300))
    app.window.contentView?.layoutSubtreeIfNeeded()
    app.window.display()
    precondition(app.host.rail?.rows.count == 2 && app.host.map != nil && app.window.level == .floating)
    app.floating(item);app.vertical(item);app.mini(item)
    secretView.insertText("\nhello\n",replacementRange:secretView.selectedRange())
    app.duplicates(nil)
    precondition(secret.showingMatches)
    let live = Playground()
    live.view.string = "abc abc"
    live.field.stringValue = "abc"
    live.controlTextDidChange(Notification(name:NSControl.textDidChangeNotification))
    RunLoop.main.run(until:Date().addingTimeInterval(0.35))
    precondition(live.label.stringValue.hasPrefix("2 matches"))
    let pb = NSPasteboard.withUniqueName()
    pb.writeObjects([file as NSURL])
    precondition(acceptFiles(pb) && app.current?.view.string == "version 6")
    pb.clearContents();pb.writeObjects([dir as NSURL])
    precondition(acceptFiles(pb) && app.host.sidebar != nil)
    pb.releaseGlobally()
    print("Snippets, palette filter, minimap, vertical tabs and duplicate lines passed")
}
#endif
