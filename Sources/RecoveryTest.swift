#if SMOKE
import AppKit

func recoveryTest(_ app:App, stage:String) throws {
    let path = app.recovery.folder.appendingPathComponent("test.txt")
    let initial = "original\r\n"
    switch stage {
    case "prepare":
        try initial.write(to:path,atomically:true,encoding:.utf8)
        let first = app.editors[0]
        first.view.insertText("hello 🌱",replacementRange:NSRange(location:0,length:0))
        first.mark(0)
        first.alias = "Persist"
        first.tint = "Purple"
        first.pinned = true
        first.view.setSelectedRange(NSRange(location:1,length:3))
        app.wrapText(nil)
        app.show(path)
        app.current!.view.insertText("local",replacementRange:NSRange(location:0,length:0))
        app.show()
        app.privateFile(nil)
        app.current!.view.insertText("private test",replacementRange:NSRange(location:0,length:0))
        app.select(first)
        RunLoop.main.run(until:Date().addingTimeInterval(1.5))
        precondition(FileManager.default.fileExists(atPath:app.recovery.manifest.path))
        _exit(0)
    case "recover":
        precondition(app.editors.count == 3)
        let first = app.editors[0], second = app.editors[1]
        precondition(first === app.current && first.dirty && !first.wrapped)
        precondition(first.gutter.marks == [0])
        precondition(first.pinned && first.alias == "Persist" && first.tint == "Purple")
        precondition(first.view.string == "hello 🌱" && first.view.selectedRange() == NSRange(location:1,length:3))
        precondition(second.dirty && second.view.string == "localoriginal\n" && second.format.newline == "\r\n")
        let disk = try String(contentsOf:path,encoding:.utf8)
        precondition(disk == "external")
        let date = try path.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate
        precondition(second.modified != date)
        app.close(app.editors[2])
        app.select(second)
        second.view.insertText("!",replacementRange:NSRange(location:0,length:0))
        precondition(app.applicationShouldTerminate(NSApp) == .terminateNow)
    case "reopen":
        precondition(app.editors.count == 2 && app.current === app.editors[1])
        precondition(app.current!.view.string == "!localoriginal\n")
        precondition(!app.windowShouldClose(app.window))
        precondition(!app.window.isVisible)
        _ = app.applicationShouldHandleReopen(NSApp,hasVisibleWindows:false)
        precondition(app.window.isVisible)
        let drafts = try FileManager.default.contentsOfDirectory(atPath:app.recovery.folder.path).filter{$0.hasSuffix(".draft")}
        precondition(drafts.count == 2)
    default: fatalError()
    }
    print("Passed " + stage)
}
#endif
