import AppKit

final class ClassicStrip: NSView {
    weak var app: App?
    var first = 0
    weak var moving:Editor?
    var hits = [(NSRect,Editor)]()
    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        guard let app, let current = app.current,
              let index = app.editors.firstIndex(where: { $0 === current }) else { return }
        let dark = effectiveAppearance.bestMatch(from:[.aqua,.darkAqua]) == .darkAqua
        NSColor(white:dark ? 0.11:0.86,alpha:1).setFill()
        bounds.fill()
        let count = max(1,Int((bounds.width-4)/120))
        first = max(0,min(first,app.editors.count-count,index))
        first = max(first,index-count+1)
        hits.removeAll()
        for (i,e) in app.editors.dropFirst(first).prefix(count).enumerated() {
            let active = e === current
            let x = CGFloat(i*120)+3
            let rect = NSRect(x:x,y:active ? 1:4,width:119,height:active ? 27:24)
            hits.append((rect,e))
            NSColor(white:dark ? (active ? 0.24:0.16) : (active ? 1:0.93),alpha:1).setFill()
            rect.fill()
            if active {
                (Extras.colors[e.tint] ?? NSColor.orange).setFill()
                NSRect(x:x,y:1,width:119,height:3).fill()
            }
            if let tint = Extras.colors[e.tint] {tint.setFill();NSRect(x:x,y:rect.minY,width:119,height:3).fill()}
            (e.dirty ? NSColor.systemRed : NSColor.systemBlue).setFill()
            NSRect(x:x+6,y:10,width:13,height:13).fill()
            NSColor.white.setFill()
            NSRect(x:x+9,y:10,width:6,height:4).fill()
            NSRect(x:x+8,y:17,width:9,height:5).fill()
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineBreakMode = .byTruncatingMiddle
            ((e.pinned ? "◆ "+e.name:e.name) as NSString).draw(in:NSRect(x:x+24,y:8,width:74,height:18),withAttributes:[
                .font:NSFont.systemFont(ofSize:12,weight:active ? .medium:.regular),
                .foregroundColor:NSColor.labelColor,.paragraphStyle:paragraph])
            ("×" as NSString).draw(at:NSPoint(x:x+101,y:5),withAttributes:[.font:NSFont.systemFont(ofSize:17),.foregroundColor:NSColor.secondaryLabelColor])
        }
    }
    override func mouseDown(with event:NSEvent) {
        let p = convert(event.locationInWindow,from:nil)
        for (rect,e) in hits where rect.contains(p) {
            if p.x > rect.maxX-21 { app?.close(e) } else { moving = e; app?.select(e) }
            return
        }
        if event.clickCount == 2 { app?.show() }
    }
    override func otherMouseDown(with event:NSEvent) {
        let p = convert(event.locationInWindow,from:nil)
        if event.buttonNumber == 2,let e = hits.first(where:{$0.0.contains(p)})?.1 {app?.close(e)}
    }
    override func mouseUp(with event:NSEvent) {moving = nil}
    override func mouseDragged(with event:NSEvent) {
        let p = convert(event.locationInWindow,from:nil)
        guard let app,let moving,let target = hits.first(where:{$0.0.contains(p)})?.1,
              moving !== target, moving.pinned == target.pinned,
              let a = app.editors.firstIndex(where:{$0 === moving}),let b = app.editors.firstIndex(where:{$0 === target}) else {return}
        app.editors.insert(app.editors.remove(at:a),at:b)
        app.host.updateRail();needsDisplay = true; app.scheduleSession()
    }
    override func rightMouseDown(with event:NSEvent) {
        let p = convert(event.locationInWindow,from:nil)
        guard let app, let e = hits.first(where:{$0.0.contains(p)})?.1 else {return}
        app.select(e)
        let menu = NSMenu()
        menu.addItem(withTitle:e.pinned ? "Unpin Tab":"Pin Tab",action:#selector(App.pin(_:)),keyEquivalent:"").target = app
        menu.addItem(withTitle:"Tab Name and Color…",action:#selector(App.tabStyle(_:)),keyEquivalent:"").target = app
        NSMenu.popUpContextMenu(menu,with:event,for:self)
    }
    override func scrollWheel(with event:NSEvent) {
        if event.phase == .began || event.phase.isEmpty && event.momentumPhase.isEmpty {
            app?.step(event.deltaY + event.deltaX > 0 ? -1:1)
        }
    }
}

extension App {
    func setupWindow() {
        window.isRestorable = false
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.tabbingMode = .disallowed
        window.appearance = NSAppearance(named:.aqua)
        window.minSize = NSSize(width:650,height:280)
        window.center()
        let root = window.contentView!
        root.wantsLayer = true
        root.layer?.backgroundColor = NSColor(white:0.945,alpha:1).cgColor
        let bar = NSStackView()
        bar.spacing = 3
        func group(_ items:[(String,String,String,NSColor)]) {
            if !bar.arrangedSubviews.isEmpty {
                let line = NSBox()
                line.boxType = .separator
                line.widthAnchor.constraint(equalToConstant:1).isActive = true
                line.heightAnchor.constraint(equalToConstant:20).isActive = true
                bar.addArrangedSubview(line)
            }
            for (label,symbol,action,color) in items {
                let image = NSImage(systemSymbolName:symbol,accessibilityDescription:label) ?? NSImage(named:NSImage.actionTemplateName)!
                let button = NSButton(image:image,target:self,action:NSSelectorFromString(action+":"))
                button.isBordered = false
                button.toolTip = label
                button.contentTintColor = color
                button.imageScaling = .scaleProportionallyDown
                button.symbolConfiguration = .init(pointSize:15,weight:.medium)
                button.widthAnchor.constraint(equalToConstant:26).isActive = true
                button.heightAnchor.constraint(equalToConstant:27).isActive = true
                bar.addArrangedSubview(button)
            }
        }
        group([("New","doc.badge.plus","newFile",.systemGreen),("Open","folder.fill","openFile",.systemOrange),("Save","square.and.arrow.down.fill","saveFile",.systemBlue),("Save All","square.stack.fill","saveAll",.systemIndigo),("Close","xmark.square","closeTab",.systemRed)])
        group([("Cut","scissors","cutText",.systemRed),("Copy","doc.on.doc.fill","copyText",.systemBlue),("Paste","doc.on.clipboard.fill","pasteText",.systemOrange)])
        group([("Undo","arrow.uturn.backward","undoEdit",.systemGreen),("Redo","arrow.uturn.forward","redoEdit",.systemBlue)])
        group([("Find","binoculars.fill","findText",.labelColor),("Find in Files","folder.fill","findFiles",.systemOrange),("Replace","arrow.left.arrow.right","replaceText",.systemTeal),("Go to Line","arrow.right.to.line","goLine",.systemBlue)])
        group([("Zoom In","plus.magnifyingglass","larger",.systemBlue),("Zoom Out","minus.magnifyingglass","smaller",.systemBlue),("Word Wrap","text.alignleft","wrapText",.systemPurple)])
        group([("Previous Tab","chevron.left","previous",.labelColor),("Next Tab","chevron.right","next",.labelColor)])
        host.app = self
        chrome = [bar,strip]
        applyBar()
        host.registerForDraggedTypes([.fileURL])
        top = host.topAnchor.constraint(equalTo:strip.bottomAnchor)
        strip.app = self
        for v in [bar,strip,host] as [NSView] {
            root.addSubview(v)
            v.translatesAutoresizingMaskIntoConstraints = false
        }
        NSLayoutConstraint.activate([
            bar.leadingAnchor.constraint(equalTo:root.leadingAnchor,constant:4),
            bar.topAnchor.constraint(equalTo:root.topAnchor,constant:2),
            strip.topAnchor.constraint(equalTo:bar.bottomAnchor,constant:2),
            strip.heightAnchor.constraint(equalToConstant:28),
            strip.leadingAnchor.constraint(equalTo:root.leadingAnchor),
            strip.trailingAnchor.constraint(equalTo:root.trailingAnchor),
            top,
            host.leadingAnchor.constraint(equalTo:root.leadingAnchor),
            host.trailingAnchor.constraint(equalTo:root.trailingAnchor)])
        applyTheme(UserDefaults.standard.bool(forKey:"darkMode"))
        panel.install(in:root)
        root.layoutSubtreeIfNeeded()
    }
    func select(_ e:Editor) {
        if host.secondary === e || current === e {
            window.makeKeyAndOrderFront(nil)
            window.makeFirstResponder(e.view)
            activate(e)
            return
        }
        if host.secondary != nil {host.clear()}
        window.makeFirstResponder(nil)

        current?.root.removeFromSuperview()
        current = e
        e.root.frame = host.bounds
        host.addSubview(e.root)
        host.needsLayout = true
        host.changed()
        updateTitle()
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(e.view)
        if e.pendingReveal {
            e.root.layoutSubtreeIfNeeded()
            if let origin = e.savedOrigin,origin.x.isFinite,origin.y.isFinite {
                if origin.y > 0 {e.view.layoutManager?.ensureLayout(forBoundingRect:NSRect(origin:origin,size:e.scroll.contentSize),in:e.view.textContainer!)}
                e.scroll.contentView.scroll(to:origin)
                e.savedOrigin = nil
            } else {e.view.scrollRangeToVisible(e.view.selectedRange())}
            e.pendingReveal = false
        }
        scheduleSession()

    }
    func updateTitle() {
        guard let e = current else { return }
        host.updateRail()
        host.map?.needsDisplay = true
        NSApp.mainMenu?.item(withTitle:"File")?.submenu?.item(withTitle:"Read Only")?.state = e.locked ? .on:.off
        window.title = (extras.recording ? "Recording • ":"") + (e.privateTab && e.url != nil ? "Private • ":"") + (e.locked ? "Read only • ":"") + (e.diskWarning ? "Changed on disk • ":"") + (e.url?.path ?? e.name) + " - HexLeaf"
        window.isDocumentEdited = e.dirty
        strip.needsDisplay = true
    }
    func close(_ e:Editor) {
        guard !e.pinned, let i = editors.firstIndex(where:{$0 === e}), e.canClose() else {return}

        if e.privateTab {comparison?.close();comparison = nil}
        else if let url = e.url {closed.append((url,e.bookmark)); if closed.count > 15 {closed.removeFirst()}}
        else if !e.dirty {closed.append((nil,nil))}
        if host.secondary === e || current === e {host.clear()}
        editors.remove(at:i)

        strip.hits.removeAll()
        host.updateRail()
        if editors.isEmpty { show() }
        else if current === e { select(editors[min(i,editors.count-1)]) }
        strip.needsDisplay = true
        checkpoint()
    }
    func windowShouldClose(_ sender:NSWindow) -> Bool {
        if checkpoint() { sender.orderOut(nil) }
        return false

    }
    func step(_ n:Int) {
        guard let i = editors.firstIndex(where:{$0 === current}) else {return}
        select(editors[(i+n+editors.count)%editors.count])
    }
    @objc func previous(_ sender:Any?) { step(-1) }
    @objc func next(_ sender:Any?) { step(1) }
    @objc func closeTab(_ sender:Any?) { if let current { close(current) } }
    @objc func cutText(_ sender:Any?) { current?.view.cut(nil) }
    @objc func copyText(_ sender:Any?) { current?.view.copy(nil) }
    @objc func pasteText(_ sender:Any?) { current?.view.paste(nil) }
    @objc func larger(_ sender:Any?) { resizeFont("=") }
    @objc func smaller(_ sender:Any?) { resizeFont("-") }
}
