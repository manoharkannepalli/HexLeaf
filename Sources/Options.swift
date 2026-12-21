import AppKit

enum Settings {
    static let store = UserDefaults.standard
    static var width:Int {max(1,min(8,store.integer(forKey:"indentWidth") == 0 ? 4:store.integer(forKey:"indentWidth")))}
    static var tabs:Bool {store.bool(forKey:"useTabs")}
    static var interval:Double {max(1,min(30,store.double(forKey:"interval")))}
    static var size:CGFloat {let x = store.integer(forKey:"fontSize");return CGFloat(x == 0 ? 14:x)}
    static var theme:String {store.string(forKey:"palette") ?? "Classic"}
    static func font(_ size:CGFloat)->NSFont {
        NSFont(name:store.string(forKey:"editorFont") ?? "",size:size) ?? .monospacedSystemFont(ofSize:size,weight:.regular)
    }
}

extension Editor {
    func style() {
        let theme = Settings.theme
        view.backgroundColor = theme == "Paper" ? NSColor(srgbRed:1,green:0.97,blue:0.88,alpha:1) : theme == "Ocean" ? NSColor(srgbRed:0.045,green:0.13,blue:0.2,alpha:1):.textBackgroundColor
        view.textColor = theme == "Ocean" ? .white:theme == "Paper" ? .black:.textColor
        view.insertionPointColor = view.textColor
        let paragraph = NSMutableParagraphStyle()
        paragraph.tabStops = []
        paragraph.defaultTabInterval = (" " as NSString).size(withAttributes:[.font:view.font ?? Settings.font(Settings.size)]).width * CGFloat(Settings.width)
        view.defaultParagraphStyle = paragraph
        view.typingAttributes[.paragraphStyle] = paragraph
    }
}

extension App:NSMenuDelegate {
    func activate(_ e:Editor) {
        if host.secondary === e {
            host.secondary = current
            current = e
            updateTitle();scheduleSession()
        }
    }
    @objc func utility(_ item:NSMenuItem) {
        guard let e = current else {return}
        let v = e.view, s = e.view.textStorage!.mutableString
        var range = v.selectedRange()
        if range.length == 0 && item.title != "Insert UUID" {range = NSRange(location:0,length:s.length)}
        do {
            let input = s.substring(with:range)
            let output = try Utility.convert(item.title,input)
            if item.title == "Validate XML" {let a = NSAlert();a.messageText = "Valid XML";a.runModal();return}
            guard !e.locked else {return}
            if input == output {return}
            v.breakUndoCoalescing()
            v.insertText(output,replacementRange:range)
            v.breakUndoCoalescing()
            v.setSelectedRange(NSRange(location:range.location,length:output.utf16.count))
            window.makeFirstResponder(v)
        } catch { NSApp.presentError(error) }
    }
    @objc func pin(_ sender:Any?) {
        guard let e = current,let i = editors.firstIndex(where:{$0 === e}) else {return}
        editors.remove(at:i);e.pinned.toggle()
        editors.insert(e,at:editors.prefix(while:{$0.pinned}).count)
        host.updateRail();strip.needsDisplay = true;scheduleSession()
    }
    @objc func reopen(_ sender:Any?) {
        guard let pair = closed.popLast() else {NSSound.beep();return}
        let access = DocumentAccess(pair.1)
        let url = access?.url ?? pair.0
        show(url)
        if current?.url == url,let access {current?.access = access}
    }
    func menuNeedsUpdate(_ menu:NSMenu) {
        menu.removeAllItems()
        for url in NSDocumentController.shared.recentDocumentURLs {
            let i = menu.addItem(withTitle:url.path,action:#selector(openRecent(_:)),keyEquivalent:"")
            i.target = self;i.representedObject = url
        }
        menu.addItem(.separator())
        menu.addItem(withTitle:"Clear Menu",action:#selector(clearRecent(_:)),keyEquivalent:"").target = self
    }
    @objc func openRecent(_ item:NSMenuItem) {if let u = item.representedObject as? URL {show(u)}}
    @objc func clearRecent(_ sender:Any?) {NSDocumentController.shared.clearRecentDocuments(nil)}
    func checkDisk() {
        for e in [current,host.secondary].compactMap({$0}) {
            guard let url = e.url else {continue}
            let m = try? URL(fileURLWithPath:url.path).resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate
            let changed = m != e.modified
            if changed != e.diskWarning {e.diskWarning = changed;e.refresh();updateTitle()}
        }
    }
    @objc func reloadFile(_ sender:Any?) {
        guard let e = current,let url = e.url,let i = editors.firstIndex(where:{$0 === e}) else {return}
        if e.dirty {
            let a = NSAlert();a.messageText = "Discard unsaved edits and reload from disk?"
            a.addButton(withTitle:"Cancel");a.addButton(withTitle:"Reload")
            guard a.runModal() == .alertSecondButtonReturn else {return}
        }
        do {
            let new = try Editor(number:e.number,url:url)
            new.privateTab = e.privateTab;new.locked = e.locked;new.alias = e.alias;new.tint = e.tint
            new.access = e.access;new.bookmark = e.bookmark;new.pinned = e.pinned
            editors[i] = new;select(new);checkpoint()
        } catch {NSApp.presentError(error)}
    }
    @objc func focusMode(_ item:NSMenuItem) {
        if !host.focus {host.clear();panel.dismiss()}
        host.focus.toggle()
        for v in chrome {v.isHidden = host.focus}
        strip.isHidden = host.focus || host.rail != nil
        top.constant = host.focus ? -59:(host.rail == nil ? 0:-28)
        item.state = host.focus ? .on:.off
        host.needsLayout = true
    }
    @objc func hiddenChars(_ item:NSMenuItem) {
        let on = !Settings.store.bool(forKey:"invisible")
        Settings.store.set(on,forKey:"invisible");item.state = on ? .on:.off
        for e in editors {e.view.needsDisplay = true}
    }
    func choose(_ title:String,_ rows:[(String,[String],String)]) -> [String]? {
        let a = NSAlert();a.messageText = title
        let stack = NSStackView();stack.orientation = .vertical
        var menus = [NSPopUpButton]()
        for (label,options,initial) in rows {
            let m = NSPopUpButton(frame:.zero,pullsDown:false)
            m.addItems(withTitles:options);m.selectItem(withTitle:initial)
            let name = NSTextField(labelWithString:label)
            name.widthAnchor.constraint(equalToConstant:115).isActive = true
            m.widthAnchor.constraint(equalToConstant:226).isActive = true
            stack.addArrangedSubview(NSStackView(views:[name,m]));menus.append(m)
        }
        stack.frame = NSRect(x:0,y:0,width:360,height:rows.count*34)
        a.accessoryView = stack;a.addButton(withTitle:"Apply");a.addButton(withTitle:"Cancel")
        guard a.runModal() == .alertFirstButtonReturn else {return nil}
        return menus.map{$0.titleOfSelectedItem ?? ""}
    }
    @objc func preferences(_ sender:Any?) {
        let store = Settings.store
        let theme = Settings.theme == "Classic" && store.bool(forKey:"darkMode") ? "Dark":Settings.theme
        guard let values = choose("HexLeaf Preferences",[
            ("Font",["System Mono","Menlo","Monaco","Courier"],store.string(forKey:"editorFont") ?? "System Mono"),
            ("Size",(9...32).map(String.init),String(Int(Settings.size))),
            ("Theme",["Classic","Dark","Paper","Ocean"],theme),
            ("Indentation",["Spaces","Tabs"],Settings.tabs ? "Tabs":"Spaces"),
            ("Tab width",(1...8).map(String.init),String(Settings.width)),
            ("Recovery",["1 second","2 seconds","5 seconds","10 seconds","30 seconds"],"\(Int(Settings.interval)) second"+(Settings.interval == 1 ? "":"s"))
        ]) else {return}
        store.set(values[0],forKey:"editorFont");store.set(Int(values[1]),forKey:"fontSize")
        store.set(values[2],forKey:"palette");store.set(values[3]=="Tabs",forKey:"useTabs")
        store.set(Int(values[4]),forKey:"indentWidth");store.set(Int(values[5].prefix(while:{$0.isNumber})),forKey:"interval")
        let dark = ["Dark","Ocean"].contains(values[2])
        store.set(dark,forKey:"darkMode")
        applyTheme(dark)
        for e in editors {e.view.font = Settings.font(Settings.size);e.style()}
        NSApp.mainMenu?.items.compactMap{$0.submenu?.item(withTitle:"Dark Mode")}.first?.state = dark ? .on:.off
        scheduleSession()
    }
    var commands:[NSMenuItem] {
        NSApp.mainMenu?.items.flatMap{$0.submenu?.items ?? []}.filter{$0.submenu == nil && !$0.isSeparatorItem && $0.action != nil && !$0.title.isEmpty} ?? []
    }
    func configureKeys() {
        let custom = Settings.store.dictionary(forKey:"bindings") as? [String:String] ?? [:]
        for item in commands {
            if defaults[item.title] == nil {defaults[item.title] = (item.keyEquivalent,item.keyEquivalentModifierMask)}
            if let value = custom[item.title] {
                item.keyEquivalent = String(value.suffix(1))
                item.keyEquivalentModifierMask = value.hasPrefix("⇧") ? [.command,.shift]:value.hasPrefix("⌥") ? [.command,.option]:[.command]
            } else if let original = defaults[item.title] {
                item.keyEquivalent = original.0;item.keyEquivalentModifierMask = original.1
            }
        }
    }
    @objc func shortcuts(_ sender:Any?) {
        let list = commands.map{$0.title}.sorted()
        let keys = ["Reset to default"] + ["⌘","⇧⌘","⌥⌘"].flatMap{prefix in "abcdefghijklmnopqrstuvwxyz0123456789".map{prefix+String($0)}}
        guard let v = choose("Keyboard Shortcuts",[("Command",list,list.first ?? ""),("Shortcut",keys,keys[0])]) else {return}
        var custom = Settings.store.dictionary(forKey:"bindings") as? [String:String] ?? [:]
        if v[1] == keys[0] {custom.removeValue(forKey:v[0])}
        else {custom[v[0]] = v[1]}
        let previous = Settings.store.dictionary(forKey:"bindings")
        Settings.store.set(custom,forKey:"bindings");configureKeys()
        if let item = commands.first(where:{$0.title == v[0]}),!item.keyEquivalent.isEmpty,
           let conflict = commands.first(where:{$0 !== item && $0.keyEquivalent == item.keyEquivalent && $0.keyEquivalentModifierMask == item.keyEquivalentModifierMask}) {
            Settings.store.set(previous,forKey:"bindings");configureKeys()
            NSApp.presentError(ProtectionError("Shortcut already used by "+conflict.title))
        }
    }
}

extension App {
    @objc func completeWord(_ sender:Any?) {current?.view.complete(nil)}
    @objc func addCursor(_ sender:Any?) {
        guard let v = current?.view else {return}
        let source = v.textStorage!.mutableString
        if v.selectedRange().length == 0 {v.selectWord(nil);return}
        let selections = v.selectedRanges
        let last = selections.last!.rangeValue.upperBound
        let term = source.substring(with:v.selectedRange())
        let hit = source.range(of:term,options:.literal,range:NSRange(location:last,length:source.length-last))
        guard hit.location != NSNotFound else {NSSound.beep();return}
        v.selectedRanges = selections + [NSValue(range:hit)]
        v.scrollRangeToVisible(hit)
    }
}
