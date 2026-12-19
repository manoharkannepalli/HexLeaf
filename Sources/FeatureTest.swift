#if SMOKE
import AppKit
func featureTest(_ app:App) throws {
    let e = app.current!
    print("Text class",Swift.type(of:e.view))
    let v = e.view as! CodeView
    func tick() {RunLoop.main.run(until:Date().addingTimeInterval(0.18))}
    func reset(_ text:String) {
        e.unfoldAll()
        e.gutter.marks.removeAll()
        v.insertText(text,replacementRange:NSRange(location:0,length:v.textStorage!.length))
        v.setSelectedRange(NSRange(location:0,length:0))
        v.breakUndoCoalescing()
        e.history.removeAllActions()
    }
    func type(_ text:String) {
        for c in text {
            let event = NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,windowNumber:app.window.windowNumber,context:nil,characters:String(c),charactersIgnoringModifiers:String(c),isARepeat:false,keyCode:0)!
            v.keyDown(with:event)
        }
    }
    for (a,b) in CodeView.pairs {
        reset("")
        type(a)
        precondition(v.string == a+b && v.selectedRange().location == 1)
        type(b)
        precondition(v.string == a+b && v.selectedRange().location == 2)
        v.setSelectedRange(NSRange(location:1,length:0))
        type("\u{7f}")
        precondition(v.string.isEmpty)
        reset("🌿")
        v.selectAll(nil)
        type(a)
        precondition(v.string == a+"🌿"+b && v.selectedRange().length == 2)
    }
    reset("  {}")
    v.setSelectedRange(NSRange(location:3,length:0))
    type("\r")
    precondition(v.string == "  {\n      \n  }" && v.selectedRange().location == 10)
    e.language = "Python"
    reset("\tif True:")
    v.setSelectedRange(NSRange(location:9,length:0))
    type("\r")
    precondition(v.string == "\tif True:\n\t\t")
    print("Typing passed")
    reset("note\nnext\nnote")
    v.setSelectedRange(NSRange(location:0,length:4))
    tick()
    precondition(v.layoutManager!.temporaryAttribute(.backgroundColor,atCharacterIndex:10,effectiveRange:nil) != nil)
    v.setSelectedRange(NSRange(location:1,length:0))
    precondition(v.layoutManager!.temporaryAttribute(.backgroundColor,atCharacterIndex:10,effectiveRange:nil) == nil)
    e.mark(1)
    v.insertText("new\n",replacementRange:NSRange(location:0,length:0))
    precondition(e.gutter.marks == [9])
    e.jumpMark(backward:false)
    precondition(v.selectedRange().location == 9)
    e.mark(0)
    e.jumpMark(backward:false)
    precondition(v.selectedRange().location == 0)
    e.jumpMark(backward:true)
    precondition(v.selectedRange().location == 9)
    print("Bookmarks and highlights passed")
    for (name,input,expected) in [("unique","x\nx\ny\n","x\ny\n"),("format","[1,2]","[\n  1,\n  2\n]")] {
        reset(input)
        tick()
        try e.transform(name)
        tick()
        precondition(v.string == expected)
        e.history.undo()
        precondition(v.string == input)
        e.history.redo()
        precondition(v.string == expected)
    }
    reset("bad json")
    do {try e.transform("format");fatalError()} catch {precondition(v.string == "bad json")}
    print("Transforms and undo passed")
    e.language = "Swift"
    let code = "func demo() {\n    let title = \"}\"\n    // }\n    print(title)\n}\nlet item = 42\n"
    reset(code)
    tick()
    let layout = v.layoutManager!
    func y() -> CGFloat {
        layout.ensureLayout(for:v.textContainer!)
        let index = (code as NSString).range(of:"let item").location
        return layout.lineFragmentRect(forGlyphAt:layout.glyphIndexForCharacter(at:index),effectiveRange:nil).minY
    }
    let before = y()
    e.dirty = false
    e.toggleFold()
    tick()
    let foldedRoot = app.window.contentView!
    let foldedImage = foldedRoot.bitmapImageRepForCachingDisplay(in:foldedRoot.bounds)!
    foldedRoot.layer!.render(in:NSGraphicsContext(bitmapImageRep:foldedImage)!.cgContext)
    try foldedImage.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"build/fold.png"))
    print("fold",before,y(),e.folds)
    print("Visible rows",e.gutter.rows)
    precondition(e.folds.count == 1 && y() < before && v.string == code && !e.dirty)
    e.toggleFold()
    precondition(e.folds.isEmpty && y() == before)
    e.toggleFold()
    v.setSelectedRange(NSRange(location:18,length:0))
    precondition(e.folds.isEmpty)
    e.toggleFold()
    v.insertText("//",replacementRange:NSRange(location:0,length:0))
    precondition(e.folds.isEmpty && v.string == "//"+code)
    reset(code)
    e.mark(5)
    let item = NSApp.mainMenu!.items.compactMap { $0.submenu?.item(withTitle:"Dark Mode") }.first!
    let original = item.state
    for dark in [true,false] {
        item.state = dark ? .off:.on
        app.darkMode(item)
        tick()
        precondition(app.window.effectiveAppearance.bestMatch(from:[.darkAqua,.aqua]) == (dark ? .darkAqua:.aqua))
        let root = app.window.contentView!
        let bitmap = root.bitmapImageRepForCachingDisplay(in:root.bounds)!
        root.layer!.render(in:NSGraphicsContext(bitmapImageRep:bitmap)!.cgContext)
        try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"build/theme-\(dark).png"))
    }
    if item.state != original { app.darkMode(item) }
    let document = app.recovery.folder.appendingPathComponent("fold.swift")
    let nested = "func check() {\n    if true {\n        run()\n    }\n}\n"
    reset(nested)
    e.url = document
    v.setSelectedRange(NSRange(location:20,length:0))
    e.toggleFold()
    precondition(e.folds.count == 1 && e.folds[0].location == 28)
    precondition(e.save())
    let saved = try String(contentsOf:document,encoding:.utf8)
    precondition(saved == nested)
    e.url = nil
    v.setSelectedRange(NSRange(location:0,length:0))
    e.toggleFold()
    precondition(e.folds.count == 1 && e.folds[0].location == 14)
    e.unfoldAll()
    reset("left\na\na\nb\nright")
    v.setSelectedRange(NSRange(location:5,length:5))
    try e.transform("unique")
    precondition(v.string == "left\na\nb\nright")
    reset("before [1,2] after")
    v.setSelectedRange(NSRange(location:7,length:5))
    try e.transform("format")
    precondition(v.string == "before [\n  1,\n  2\n] after")
    reset("dont")
    v.setSelectedRange(NSRange(location:3,length:0))
    precondition(!v.handle("'"))
    reset("a\nb\nc")
    e.mark(2)
    v.insertText("",replacementRange:NSRange(location:0,length:2))
    precondition(e.gutter.marks == [2])
    tick()
    let point = e.gutter.convert(NSPoint(x:6,y:e.gutter.rows.first!.0),to:nil)
    let click = NSEvent.mouseEvent(with:.leftMouseDown,location:point,modifierFlags:[],timestamp:0,windowNumber:app.window.windowNumber,context:nil,eventNumber:1,clickCount:1,pressure:1)!
    e.gutter.mouseDown(with:click)
    precondition(e.gutter.marks == [0,2])
    app.show()
    precondition(app.current!.gutter.marks.isEmpty)
    app.select(e)
    precondition(e.gutter.marks == [0,2])
    print("Nested folds, save, selections, gutter and tab isolation passed")
    print("Feature tests passed")
}
#endif
