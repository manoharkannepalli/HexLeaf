import AppKit

final class CodeView:NSTextView {
    static let pairs = ["(":")","[":"]","{":"}","\"":"\"","'":"'"]
    override func keyDown(with event:NSEvent) {
        if !hasMarkedText(), event.modifierFlags.intersection([.command,.control,.option]).isEmpty,
           let key = event.characters, handle(key) {return}
        super.keyDown(with:event)
    }
    func handle(_ key:String) -> Bool {
        guard isEditable, selectedRanges.count == 1, let s = textStorage?.mutableString else {return false}
        guard key == "\u{7f}" || key == "\r" || key == "\n" || Self.pairs[key] != nil || Self.pairs.values.contains(key) else {return false}
        let r = selectedRange()

        let prev = r.location > 0 ? s.substring(with:s.rangeOfComposedCharacterSequence(at:r.location-1)) : ""
        let next = r.upperBound < s.length ? s.substring(with:s.rangeOfComposedCharacterSequence(at:r.upperBound)) : ""
        let paired = Self.pairs[prev] == next
        if key == "\u{7f}", paired, r.length == 0 {
            insertText("",replacementRange:NSRange(location:r.location-1,length:2))
            return true
        }
        if key == "\r" || key == "\n" {
            let beginning = s.lineRange(for:NSRange(location:r.location,length:0)).location
            let prefix = s.substring(with:NSRange(location:beginning,length:r.location-beginning))
            let base = String(prefix.prefix { $0 == " " || $0 == "\t" })
            let python = (delegate as? Editor)?.language == "Python"
            let extra = ["(","[","{"].contains(prev) || (python && prev == ":")
            let indent = base + (extra ? (base.contains("\t") ? "\t":"    ") : "")
            let line = "\n" + indent
            insertText(line + (extra && paired ? "\n"+base : ""),replacementRange:r)
            setSelectedRange(NSRange(location:r.location+line.utf16.count,length:0))
            return true
        }

        if (key == "'" || key == "\"") && prev == "\\" {return false}
        if r.length == 0 && key == next && Self.pairs.values.contains(key) {
            setSelectedRange(NSRange(location:r.location+1,length:0))
            return true
        }
        guard let close = Self.pairs[key] else {return false}
        if key == close && r.length == 0 && (prev.last?.isLetter == true || prev.last?.isNumber == true) {return false}
        insertText(key+s.substring(with:r)+close,replacementRange:r)
        setSelectedRange(NSRange(location:r.location+1,length:r.length))
        return true
    }
}

extension Editor: NSTextStorageDelegate {
    func textStorage(_ storage:NSTextStorage,didProcessEditing mask:NSTextStorageEditActions,range:NSRange,changeInLength delta:Int) {
        guard mask.contains(.editedCharacters) else { return }
        let oldEnd = range.upperBound-delta
        gutter.marks = Set(gutter.marks.compactMap { p in
            if p < range.location {return p}
            if p >= oldEnd {return p+delta}
            return range.length > 0 ? range.location : nil
        })
        if !folds.isEmpty { folds.removeAll(); folded = IndexSet(); DispatchQueue.main.async { [weak self] in self?.redrawFolds() } }
    }
    func mark(_ line:Int) {
        guard gutter.starts.indices.contains(line) else {return}
        let p = gutter.starts[line]
        if !gutter.marks.insert(p).inserted {gutter.marks.remove(p)}
        gutter.needsDisplay = true
        (NSApp.delegate as? App)?.scheduleSession()
    }
    func jumpMark(backward:Bool) {
        let here = gutter.starts[gutter.index(view.selectedRange().location)]
        let ordered = gutter.marks.sorted()
        let target = backward ? (ordered.last(where:{$0 < here}) ?? ordered.last) : (ordered.first(where:{$0 > here}) ?? ordered.first)
        guard let p = target else {NSSound.beep(); return}
        let range = NSRange(location:p,length:0)
        view.setSelectedRange(range)
        view.scrollRangeToVisible(range)
    }
    func selectionChanged() {
        refresh()
        (NSApp.delegate as? App)?.scheduleSession()
        let r = view.selectedRange()
        if folds.contains(where:{ NSLocationInRange(r.location,$0) || NSIntersectionRange($0,r).length > 0 }) {unfoldAll()}
        occurrenceTimer?.invalidate()
        if showingMatches {
            view.layoutManager?.removeTemporaryAttribute(.backgroundColor,forCharacterRange:NSRange(location:0,length:view.textStorage!.length))
            showingMatches = false
        }
        if (1...512).contains(r.length) {
            occurrenceTimer = Timer.scheduledTimer(withTimeInterval:0.1,repeats:false) { [weak self] _ in self?.showMatches() }
        }
    }
    func showMatches() {
        let s = view.textStorage!.mutableString
        let r = view.selectedRange()
        guard r.length > 0, r.upperBound <= s.length else { return }
        let term = s.substring(with:r)
        guard !term.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else {return}
        var p = 0, count = 0
        while p < s.length && count < 5000 {
            let hit = s.range(of:term,options:.literal,range:NSRange(location:p,length:s.length-p))
            if hit.location == NSNotFound { break }
            if hit != r {
                view.layoutManager?.addTemporaryAttribute(.backgroundColor,value:NSColor.systemGreen.withAlphaComponent(0.32),forCharacterRange:hit)
                showingMatches = true
            }
            count += 1
            p = hit.upperBound
        }
    }
    func transform(_ action:String) throws {
        let r = view.selectedRange()
        let s = view.textStorage!.mutableString
        let target = r.length == 0 ? NSRange(location:0,length:s.length) : (action == "unique" ? s.lineRange(for:r) : r)
        if action == "unique" && target.length > 4*1024*1024 {
            throw ProtectionError("Select up to 4 million characters to remove duplicate lines.")
        }
        let input = s.substring(with:target)

        let result:String
        if action == "unique" {
            result = uniqueLines(input)
        } else {
            var tool = JSONTool(input,pretty:action == "format")
            result = try tool.run()
            if action == "validate" {return}
        }
        guard input != result else {return}
        view.breakUndoCoalescing()
        view.insertText(result,replacementRange:target)
        view.breakUndoCoalescing()
        if r.length > 0 {view.setSelectedRange(NSRange(location:target.location,length:result.utf16.count))}
    }
}

extension App {
    func applyTheme(_ dark:Bool) {
        window.appearance = NSAppearance(named:dark ? .darkAqua:.aqua)
        window.contentView?.layer?.backgroundColor = NSColor(white:dark ? 0.16:0.945,alpha:1).cgColor
        strip.needsDisplay = true
        for e in editors { e.view.needsDisplay = true; e.gutter.needsDisplay = true }
    }
    @objc func darkMode(_ item:NSMenuItem) {
        let dark = item.state != .on
        item.state = dark ? .on:.off
        UserDefaults.standard.set(dark,forKey:"darkMode")
        applyTheme(dark)
    }
    @objc func bookmarkLine(_ sender:Any?) {
        guard let e = current else {return}
        e.mark(e.gutter.index(e.view.selectedRange().location))
    }
    @objc func nextBookmark(_ sender:Any?) {current?.jumpMark(backward:false)}
    @objc func previousBookmark(_ sender:Any?) {current?.jumpMark(backward:true)}
    @objc func toggleFold(_ sender:Any?) {current?.toggleFold()}
    @objc func unfold(_ sender:Any?) {current?.unfoldAll()}
    @objc func removeDuplicates(_ sender:Any?) {
        do { try current?.transform("unique") } catch { NSApp.presentError(error) }
    }

    @objc func json(_ item:NSMenuItem) {
        guard let e = current else {return}
        let check = item.title == "Validate JSON"
        let a = NSAlert()
        do {
            try e.transform(check ? "validate":"format")
            if !check {return}
            a.messageText = "Valid JSON"
        } catch {
            a.messageText = "JSON check failed"
            a.informativeText = error.localizedDescription
        }
        a.runModal()
    }
}
