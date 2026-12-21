import AppKit

final class App: NSObject, NSApplicationDelegate, NSWindowDelegate {
    var pageWindow:PageWindow?
    let extras = Extras()
    var editors = [Editor]()
    let recovery = Recovery()
    let regexQueue: OperationQueue = { let q = OperationQueue(); q.maxConcurrentOperationCount = 1; return q }()
    var lastPattern = ""
    var counter = 0
    let window = NSWindow(contentRect: NSRect(x: 0,y: 0,width: 960,height: 660), styleMask: [.titled,.closable,.miniaturizable,.resizable], backing: .buffered, defer: false)
    var current: Editor?
    let strip = ClassicStrip()
    let host = Workspace()
    var comparison:NSPanel?
    var recent = NSMenu(title:"Open Recent")
    var closed = [(URL?,Data?)]()
    var monitor:Timer?
    var chrome:[NSView] = []
    var top:NSLayoutConstraint!
    var defaults:[String:(String,NSEvent.ModifierFlags)] = [:]

    lazy var panel = SearchPanel(self)
    func show(_ url: URL? = nil) {
        if let url, let existing = editors.first(where: { $0.url == url }) {
            select(existing)
            return
        }
        if let url,route(url) {return}
        do {
            counter += 1
            if window.delegate == nil { setupWindow() }
            let editor = try Editor(number: counter,url: url)
            editors.append(editor)
            select(editor)
            if let url { NSDocumentController.shared.noteNewRecentDocumentURL(url) }
        } catch { NSApp.presentError(error) }
    }
    func applicationWillFinishLaunching(_ notification: Notification) { UserDefaults.standard.removeObject(forKey:"lastPattern"); restore() }
    func applicationDidFinishLaunching(_ notification: Notification) {
        restore()
        if editors.isEmpty { show() }
        #if !SMOKE
        monitor = Timer.scheduledTimer(withTimeInterval:3,repeats:true) { [weak self] _ in self?.checkDisk() }
        #endif
        NSApp.activate(ignoringOtherApps: true)
    }
    func application(_ sender: NSApplication, open urls: [URL]) { restore(); urls.forEach { show($0) } }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if editors.isEmpty { show() } else if !flag { window.makeKeyAndOrderFront(nil) }
        return true
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        for e in editors where e.privateTab && !e.canClose() {return .terminateCancel}
        return checkpoint() ? .terminateNow : .terminateCancel
    }
    @objc func newFile(_ sender: Any?) { show() }
    @objc func openFile(_ sender: Any?) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        if panel.runModal() == .OK { panel.urls.forEach { show($0) } }
    }
    @objc func saveFile(_ sender: Any?) { current?.save() }
    @objc func saveCopy(_ sender: Any?) { current?.save(as: true) }
    @objc func saveAll(_ sender: Any?) {
        for e in editors where e.dirty { if !e.save() { break } }
    }
    @objc func undoEdit(_ sender: Any?) { guard current?.locked == false else {return};current?.view.undoManager?.undo() }
    @objc func redoEdit(_ sender: Any?) { guard current?.locked == false else {return};current?.view.undoManager?.redo() }
    func search(_ action: NSTextFinder.Action) {
        let item = NSMenuItem()
        item.tag = Int(action.rawValue)
        current?.view.performTextFinderAction(item)
    }
    @objc func findText(_ sender: Any?) { search(.showFindInterface) }
    @objc func replaceText(_ sender: Any?) { search(.showReplaceInterface) }
    @objc func nextMatch(_ sender: Any?) { search(.nextMatch) }
    @objc func prevMatch(_ sender: Any?) { search(.previousMatch) }
    @objc func goLine(_ sender: Any?) {
        guard let e = current else { return }
        let a = NSAlert()
        a.messageText = "Go to line (1–\(e.gutter.starts.count))"
        let field = NSTextField(frame: NSRect(x:0,y:0,width:220,height:24))
        a.accessoryView = field
        a.addButton(withTitle: "Go")
        a.addButton(withTitle: "Cancel")
        a.window.initialFirstResponder = field
        guard a.runModal() == .alertFirstButtonReturn, let n = Int(field.stringValue), n > 0, n <= e.gutter.starts.count else { return }
        let r = NSRange(location:e.gutter.starts[n-1],length:0)
        e.view.setSelectedRange(r)
        e.view.scrollRangeToVisible(r)
        window.makeFirstResponder(e.view)
    }
    @objc func wrapText(_ sender: Any?) {
        guard let e = current else { return }
        toggleWrap(e)
        scheduleSession()
    }
    func toggleWrap(_ e:Editor) {
        e.wrapped.toggle()
        e.scroll.hasHorizontalScroller = !e.wrapped
        e.view.isHorizontallyResizable = !e.wrapped
        let width = e.wrapped ? e.scroll.contentSize.width : CGFloat.greatestFiniteMagnitude
        e.view.textContainer?.containerSize = NSSize(width: width,height: .greatestFiniteMagnitude)
        e.view.textContainer?.widthTracksTextView = e.wrapped
        if e.wrapped { e.view.setFrameSize(NSSize(width:width,height:e.view.frame.height)) }
        e.refresh()
    }
    @objc func language(_ item: NSMenuItem) {
        scheduleSession()
        current?.language = item.title
        current?.highlight()
        current?.refresh()
    }
    @objc func zoomText(_ item: NSMenuItem) { resizeFont(item.keyEquivalent) }
    func resizeFont(_ key:String) {
        guard let e = current else { return }
        let size = (e.view.font?.pointSize ?? 14) + (key == "-" ? -1 : 1)
        e.view.font = Settings.font(key == "0" ? Settings.size : min(48,max(9,size)))
        scheduleSession()
        e.gutter.needsDisplay = true
    }
    @objc func lineEdit(_ item: NSMenuItem) {
        guard let v = current?.view else { return }
        let s = v.textStorage!.mutableString
        let selection = v.selectedRange()
        let r = s.lineRange(for: selection)
        let text = s.substring(with:r)
        var output = ""
        if item.title == "Duplicate Line" {
            output = text + (text.hasSuffix("\n") || text.hasSuffix("\r\n") ? "" : "\n") + text
        } else if item.title == "Sort Lines" {
            var lines = text.components(separatedBy:"\n")
            let trailing = lines.last == ""
            if trailing { lines.removeLast() }
            output = lines.sorted().joined(separator:"\n") + (trailing ? "\n" : "")
        }
        v.insertText(output,replacementRange:r)
    }
    func menus() {
        let main = NSMenu()
        func menu(_ title: String, _ entries: [(String,String,String)]) -> NSMenu {
            let m = NSMenu(title:title)
            let root = NSMenuItem()
            root.title = title
            main.addItem(root)
            root.submenu = m
            for (label,action,key) in entries {
                if label.isEmpty { m.addItem(.separator()); continue }
                let selector = NSSelectorFromString(action + ":")
                let item = m.addItem(withTitle:label,action:selector,keyEquivalent:key.lowercased())
                if key != key.lowercased() { item.keyEquivalentModifierMask = [.command,.shift] }
                if action == "replaceText" { item.keyEquivalentModifierMask = [.command,.option] }
                if action == "hiddenChars" { item.state = Settings.store.bool(forKey:"invisible") ? .on:.off }
                if action == "darkMode" {item.state = UserDefaults.standard.bool(forKey:"darkMode") ? .on:.off}
                if ["toggleFold","unfold"].contains(action) {item.keyEquivalentModifierMask = [.command,.option]}
                if responds(to:selector) { item.target = self }
            }
            return m
        }
        let sep = ("","","")
        _ = menu("HexLeaf",[("About HexLeaf","orderFrontStandardAboutPanel",""),sep,("Hide","hide","h"),("Quit HexLeaf","terminate","q")])
        _ = menu("File",[("New Tab","newFile","n"),("Open…","openFile","o"),sep,("Save","saveFile","s"),("Save As…","saveCopy","S"),("Save All","saveAll",""),sep,("Close Tab","closeTab","w")])
        _ = menu("Edit",[("Undo","undo","z"),("Redo","redo","Z"),sep,("Cut","cut","x"),("Copy","copy","c"),("Paste","paste","v"),("Select All","selectAll","a"),sep,("Duplicate Line","lineEdit","d"),("Delete Line","lineEdit","D"),("Sort Lines","lineEdit",""),("Remove Duplicate Lines","removeDuplicates",""),sep,("Format JSON","json","J"),("Validate JSON","json",""),("Uppercase","uppercaseWord",""),("Lowercase","lowercaseWord","")])
        _ = menu("Search",[("Find…","findText","f"),("Find in Files…","findFiles","F"),("Replace…","replaceText","f"),("Find Next","nextMatch","g"),("Find Previous","prevMatch","G"),("Regular Expression…","regexSearch","r"),("Go to Line…","goLine","l"),sep,("Toggle Bookmark","bookmarkLine","b"),("Next Bookmark","nextBookmark","j"),("Previous Bookmark","previousBookmark","B")])
        _ = menu("View",[("Dark Mode","darkMode",""),("Toggle Fold","toggleFold","["),("Unfold All","unfold","]"),sep,("Word Wrap","wrapText",""),("Zoom In","zoomText","="),("Zoom Out","zoomText","-"),("Actual Size","zoomText","0")])
        _ = menu("Language",(["Plain Text"] + Set(Editor.languages.values).sorted()).map { ($0,"language","") })
        NSApp.windowsMenu = menu("Window",[("Minimize","performMiniaturize","m"),("Next Tab","next","}"),("Previous Tab","previous","{")])
        func add(_ title:String,_ commands:[(String,String,String)]) {
            let m = main.items.first{$0.submenu?.title == title}!.submenu!
            m.addItem(.separator())
            for (name,action,key) in commands {
                let item = m.addItem(withTitle:name,action:NSSelectorFromString(action+":"),keyEquivalent:key.lowercased())
                if key != key.lowercased() { item.keyEquivalentModifierMask = [.command,.shift] }
                item.target = self
                if action == "lineLight" {item.state = Settings.store.bool(forKey:"lineLight") ? .on:.off}
                if action == "hiddenChars" { item.state = Settings.store.bool(forKey:"invisible") ? .on:.off }
            }
        }
        add("HexLeaf",[("Preferences…","preferences",","),("Keyboard Shortcuts…","shortcuts","")])
        add("File",[("Reopen Closed Tab","reopen","T"),("Open Folder…","browseFolder","O"),("Hide Folder","hideFolder",""),("Reload from Disk","reloadFile",""),("Open Recent","unused","")])
        let recentItem = main.items.compactMap{$0.submenu?.item(withTitle:"Open Recent")}.first!
        recentItem.action = nil;recentItem.submenu = recent;recent.delegate = self
        add("Edit",[("Add Next Occurrence","addCursor","E"),("Complete Word","completeWord","/")])
        add("View",[("Split Editor…","splitPane",""),("Compare Tabs…","compare",""),("Markdown Preview","previewDocument",""),("CSV Table","previewDocument",""),("Single Pane","singlePane",""),("Show Hidden Characters","hiddenChars",""),("Distraction Free","focusMode","I")])
        _ = menu("Tools",Utility.names.map{($0,"utility","")})
        add("HexLeaf",[("Check for Updates…","updates",""),("History Settings…","historySettings","")])
        add("File",[("New Private Tab","privateFile","N"),("Read Only","toggleLock",""),("File History…","versions",""),("Open Large File…","openPage",""),("Follow Log…","openPage",""),("Hex Viewer…","openPage","")])
        add("Edit",[("Record Macro","record",""),("Play Macro","play",""),("Clipboard History…","clips",""),("Save Selection as Snippet…","saveSnippet",""),("Manage Snippets…","manageSnippets","")])
        add("Search",[("Command Palette…","palette","P"),("Quick Switch…","switcher","p"),("Function List…","symbols",""),("Regex Playground…","playground",""),("Highlight Duplicate Lines","duplicates","")])
        add("View",[("Minimap","mini",""),("Vertical Tabs","vertical",""),("Tab Name and Color…","tabStyle",""),("Highlight Current Line","lineLight",""),("Always on Top","floating",""),("Focus Width…","focusWidth",""),("Customize Toolbar…","customBar","")])
        add("Tools",Inspector.names.map{($0,"inspectTool","")}+[("Color Picker…","pickColor","")])
        extras.snippets = menu("Snippets",[])
        rebuildSnippets()
        NSApp.mainMenu = main
        configureKeys()

    }
}
let application = NSApplication.shared
let delegate = App()
application.setActivationPolicy(.regular)
application.delegate = delegate
delegate.menus()
#if SMOKE
application.finishLaunching()
delegate.restore()
if delegate.editors.isEmpty { delegate.show() }
if CommandLine.arguments.last == "eight" {try eight(delegate);exit(0)}
if CommandLine.arguments.last == "seven" { try seven(delegate); exit(0) }
if CommandLine.arguments.last == "features" { try featureTest(delegate); exit(0) }
if CommandLine.arguments.last == "protection" { try protectionTest(delegate); exit(0) }
if CommandLine.arguments.last == "search" { try searchTest(delegate); exit(0) }
if CommandLine.arguments.count > 1 { try recoveryTest(delegate,stage:CommandLine.arguments[1]); exit(0) }
if delegate.editors.isEmpty { delegate.show() }
let first = delegate.editors[0]
first.language = "Swift"
first.view.insertText("let x = 42\nsecond\n",replacementRange:NSRange(location:0,length:0))
first.highlight()
precondition(first.gutter.starts == [0,11,18])
precondition(first.dirty)
delegate.wrapText(nil)
delegate.wrapText(nil)
delegate.show()
precondition(delegate.editors.count == 2)
let second = delegate.editors[1]
precondition(first.view.undoManager !== second.view.undoManager)
delegate.step(-1)
precondition(delegate.current === first)
precondition(first.view.string.hasPrefix("let x"))
delegate.show()
delegate.select(first)
delegate.close(second)
precondition(delegate.editors.count == 2)
delegate.window.display()
let content = delegate.window.contentView!
RunLoop.main.run(until:Date().addingTimeInterval(0.35))
if let bitmap = content.bitmapImageRepForCachingDisplay(in:content.bounds) {
    content.layer?.render(in:NSGraphicsContext(bitmapImageRep:bitmap)!.cgContext)
    try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"build/preview.png"))
}

print("Editor smoke test passed")
#else
application.run()
#endif

