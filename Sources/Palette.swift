import AppKit

final class Picker:NSObject,NSSearchFieldDelegate {
    let filter = NSSearchField()
    let grid = Grid(titles:["Results"],rows:[])
    let labels:[String]
    var indices = [Int]()
    init(_ labels:[String]) {
        self.labels = labels
        super.init()
        filter.delegate = self
        grid.table.tableColumns[0].width = 455
        grid.activate = { _ in NSApp.stopModal(withCode:.alertFirstButtonReturn) }
        refresh()
    }
    func refresh() {
        indices = labels.indices.filter{filter.stringValue.isEmpty || labels[$0].localizedCaseInsensitiveContains(filter.stringValue)}
        grid.rows = indices.map{[labels[$0]]}
        grid.table.reloadData()
        if !indices.isEmpty {grid.table.selectRowIndexes(IndexSet(integer:0),byExtendingSelection:false)}
    }
    func controlTextDidChange(_ obj:Notification) {refresh()}
    func control(_ control:NSControl,textView:NSTextView,doCommandBy selector:Selector)->Bool {
        if selector == #selector(NSResponder.insertNewline(_:)) {NSApp.stopModal(withCode:.alertFirstButtonReturn);return true}
        if selector == #selector(NSResponder.moveDown(_:)) || selector == #selector(NSResponder.moveUp(_:)) {
            let next = grid.table.selectedRow + (selector == #selector(NSResponder.moveDown(_:)) ? 1:-1)
            if indices.indices.contains(next) {
                grid.table.selectRowIndexes(IndexSet(integer:next),byExtendingSelection:false)
                grid.table.scrollRowToVisible(next)
            }
            return true
        }
        return false
    }
}

extension App {
    func pick(_ title:String,_ labels:[String])->Int? {
        guard !labels.isEmpty else {NSSound.beep();return nil}
        let a = NSAlert(), p = Picker(labels)
        a.messageText = title
        let box = NSView(frame:NSRect(x:0,y:0,width:480,height:300))
        p.filter.frame = NSRect(x:0,y:272,width:480,height:26)
        p.grid.frame = NSRect(x:0,y:0,width:480,height:265)
        box.addSubview(p.filter);box.addSubview(p.grid)
        a.accessoryView = box
        a.window.initialFirstResponder = p.filter
        a.addButton(withTitle:"Select");a.addButton(withTitle:"Cancel")
        guard a.runModal() == .alertFirstButtonReturn,p.indices.indices.contains(p.grid.table.selectedRow) else {return nil}
        return p.indices[p.grid.table.selectedRow]
    }
    @objc func palette(_ sender:Any?) {
        let list = commands.filter{$0.action != #selector(palette(_:))}
        if let i = pick("Command Palette",list.map{($0.menu?.title ?? "")+"   ›   "+$0.title}),let action = list[i].action {
            NSApp.sendAction(action,to:list[i].target,from:list[i])
        }
    }
    @objc func switcher(_ sender:Any?) {
        if let i = pick("Switch Open File",editors.map{$0.name+"   "+($0.url?.path ?? "")}) {select(editors[i])}
    }
    static func symbolsIn(_ text:String)->[(String,NSRange)] {
        let pattern = #"(?m)^[\t ]*(?:(?:public|private|static|override|open|final|async|export|default|protected|internal)\s+)*(?:(?:class|func|function|struct|enum|protocol|def|fn|interface|extension|actor|type)\s+[\w.$]+|(?:void|int|double|String|bool|long)\s+\w+\s*\()"#
        guard text.utf8.count <= 2097152,let regex = try? NSRegularExpression(pattern:pattern) else {return []}
        var result = [(String,NSRange)]()
        regex.enumerateMatches(in:text,range:NSRange(location:0,length:text.utf16.count)) { match,_,stop in
            guard let r = match?.range else {return}
            result.append(((text as NSString).substring(with:r).trimmingCharacters(in:.whitespaces),r))
            if result.count == 5000 {stop.pointee = true}
        }
        return result
    }
    @objc func symbols(_ sender:Any?) {
        guard let e = current else {return}
        let list = Self.symbolsIn(e.view.string)
        if let i = pick("Functions and Types",list.map{"\(e.gutter.index($0.1.location)+1)    \($0.0)"}) {
            e.view.setSelectedRange(list[i].1);e.view.scrollRangeToVisible(list[i].1)
        }
    }
    func prompt(_ title:String,_ initial:String)->String? {
        let a = NSAlert(),field = NSTextField(string:initial)
        a.messageText = title
        field.frame = NSRect(x:0,y:0,width:320,height:24)
        a.accessoryView = field;a.window.initialFirstResponder = field
        a.addButton(withTitle:"OK");a.addButton(withTitle:"Cancel")
        return a.runModal() == .alertFirstButtonReturn ? String(field.stringValue.prefix(64)):nil
    }
    var snippets:[String:String] {
        get {Settings.store.dictionary(forKey:"snippets") as? [String:String] ?? [:]}
        set {Settings.store.set(newValue,forKey:"snippets");rebuildSnippets();configureKeys()}
    }
    func rebuildSnippets() {
        extras.snippets.removeAllItems()
        for name in snippets.keys.sorted() {
            let item = extras.snippets.addItem(withTitle:"Insert • "+name,action:#selector(insertSnippet(_:)),keyEquivalent:"")
            item.target = self;item.representedObject = name
        }
    }
    @objc func saveSnippet(_ sender:Any?) {
        guard let e = current,!e.privateTab,(1...8192).contains(e.view.selectedRange().length),snippets.count < 50,
              let key = prompt("Save selection locally • Unique name",""),!key.isEmpty,snippets[key] == nil else {NSSound.beep();return}
        snippets[key] = e.view.textStorage!.mutableString.substring(with:e.view.selectedRange())
    }
    @objc func insertSnippet(_ item:NSMenuItem) {
        if let key = item.representedObject as? String,let text = snippets[key],let v = current?.view {v.insertText(text,replacementRange:v.selectedRange())}
    }
    @objc func manageSnippets(_ sender:Any?) {
        let labels = snippets.keys.sorted()
        if let i = pick("Delete a saved snippet",labels) {snippets.removeValue(forKey:labels[i])}
    }
    @objc func tabStyle(_ sender:Any?) {
        guard let e = current,let alias = prompt("Tab label • Leave blank for file name",e.alias),
              let tint = choose("Tab color",[("Color",["Default"]+Extras.colors.keys.sorted(),e.tint)]) else {return}
        e.alias = alias;e.tint = tint[0];updateTitle();scheduleSession()
    }
    @objc func floating(_ item:NSMenuItem) {
        window.level = window.level == .floating ? .normal:.floating
        item.state = window.level == .floating ? .on:.off
    }
    @objc func focusWidth(_ sender:Any?) {
        if let choice = choose("Focus width",[("Points",["500","650","850","1000","1200","20000"],String(host.focusWidth))]) {
            Settings.store.set(Int(choice[0]) ?? 850,forKey:"focusWidth")
            host.needsLayout = true
        }
    }
    var buttons:[NSButton] {(chrome.first as? NSStackView)?.arrangedSubviews.compactMap{$0 as? NSButton} ?? []}
    func applyBar() {
        let hidden = Settings.store.stringArray(forKey:"hiddenTools") ?? []
        for button in buttons {button.isHidden = hidden.contains(button.toolTip ?? "")}
    }
    @objc func customBar(_ sender:Any?) {
        let labels = buttons.map{($0.isHidden ? "Show ":"Hide ")+($0.toolTip ?? "")}
        guard let i = pick("Customize Toolbar",labels+["Reset Toolbar"]) else {return}
        if i == labels.count {Settings.store.removeObject(forKey:"hiddenTools")}
        else {
            buttons[i].isHidden.toggle()
            Settings.store.set(buttons.filter{$0.isHidden}.compactMap{$0.toolTip},forKey:"hiddenTools")
        }
        applyBar()
    }
}
