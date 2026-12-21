import AppKit

final class CodeView:NSTextView {
    static let pairs = ["(":")","[":"]","{":"}","\"":"\"","'":"'"]
    private var cursors = [NSValue]()
    var editRanges:[NSValue] {cursors.isEmpty ? selectedRanges:cursors}
    func setCursors(_ ranges:[NSValue]) {
        selectedRanges = ranges
        cursors = ranges.count > 1 ? ranges:[]
        needsDisplay = true
    }
    func clearCursors() {
        if !cursors.isEmpty {cursors.removeAll();needsDisplay = true}
    }
    private var suggestion = ""
    private var pending:Timer?
    func clearHint() {
        pending?.invalidate()
        if !suggestion.isEmpty {suggestion = "";needsDisplay = true}
    }
    func suggest() {
        clearHint()
        guard selectedRange().length == 0,editRanges.count == 1,!hasMarkedText(),textStorage!.length < 250000 else {return}
        pending = Timer.scheduledTimer(withTimeInterval:0.25,repeats:false) { [weak self] _ in
            guard let self,self.window?.firstResponder === self,!self.hasMarkedText() else {return}
            let r = self.rangeForUserCompletion
            guard r.location != NSNotFound, r.length >= 3, r.upperBound == self.selectedRange().location else {return}
            let text = self.textStorage!.mutableString
            guard r.upperBound == text.length || [10,13].contains(text.character(at:r.upperBound)) else {return}
            var index = 0
            if let match = self.completions(forPartialWordRange:r,indexOfSelectedItem:&index).first {
                self.suggestion = (match as NSString).substring(from:r.length)
                self.needsDisplay = true
            }
        }
    }
    override var undoManager:UndoManager? {isEditable ? super.undoManager:nil}
    override func insertText(_ string:Any,replacementRange:NSRange) {
        guard isEditable else {return}
        super.insertText(string,replacementRange:replacementRange)
    }
    override func copy(_ sender:Any?) {
        rememberCopy()
        super.copy(sender)
    }
    override func cut(_ sender:Any?) {
        guard isEditable else {return}
        rememberCopy()
        super.cut(sender)
    }
    override func paste(_ sender:Any?) {
        if editRanges.count > 1,let content = NSPasteboard.general.string(forType:.string) {
            multiEdit(content)
        } else {super.paste(sender)}
    }
    override func performDragOperation(_ sender:NSDraggingInfo)->Bool {
        if acceptFiles(sender.draggingPasteboard) {return true}
        return super.performDragOperation(sender)
    }
    override func drawBackground(in rect:NSRect) {
        super.drawBackground(in:rect)
        guard Settings.store.bool(forKey:"lineLight"),let lm = layoutManager,let storage = textStorage else {return}
        let p = selectedRange().location
        guard p <= storage.length else {return}
        var line = p == storage.length && lm.extraLineFragmentTextContainer != nil ? lm.extraLineFragmentRect :
            (storage.length == 0 ? .zero:lm.lineFragmentRect(forGlyphAt:lm.glyphIndexForCharacter(at:min(p,storage.length-1)),effectiveRange:nil))
        line.origin.y += textContainerOrigin.y
        line.origin.x = rect.minX
        line.size.width = rect.width
        NSColor.controlAccentColor.withAlphaComponent(0.095).setFill()
        line.intersection(rect).fill()
    }
    override func draw(_ dirtyRect:NSRect) {
        super.draw(dirtyRect)
        guard let window,let layout = layoutManager,let box = textContainer else {return}
        guard !suggestion.isEmpty || !cursors.isEmpty || Settings.store.bool(forKey:"invisible") else {return}
        if !suggestion.isEmpty && window.firstResponder === self {
            let rect = convert(window.convertFromScreen(firstRect(forCharacterRange:selectedRange(),actualRange:nil)),from:nil)
            (suggestion as NSString).draw(at:rect.origin,withAttributes:[.foregroundColor:NSColor.secondaryLabelColor,.font:font ?? Settings.font(Settings.size)])
        }
        let visible = layout.characterRange(forGlyphRange:layout.glyphRange(forBoundingRect:visibleRect,in:box),actualGlyphRange:nil)
        for value in cursors.dropFirst() where value.rangeValue.length == 0 && visible.location...visible.upperBound ~= value.rangeValue.location {
            let screen = firstRect(forCharacterRange:value.rangeValue,actualRange:nil)
            var caret = convert(window.convertFromScreen(screen),from:nil)
            caret.size.width = 1.5
            NSColor.controlAccentColor.setFill();caret.fill()
        }
        guard Settings.store.bool(forKey:"invisible") else {return}
        let s = textStorage!.mutableString
        for p in visible.location..<min(visible.upperBound,s.length,visible.location+20000) {
            if (delegate as? Editor)?.folded.contains(p) == true {continue}
            let c = s.character(at:p)
            guard c == 32 || c == 9 || c == 10 || c == 13 else {continue}
            let idx = layout.glyphIndexForCharacter(at:p)
            let line = layout.lineFragmentRect(forGlyphAt:idx,effectiveRange:nil)
            let x = textContainerOrigin.x+line.minX+layout.location(forGlyphAt:idx).x
            let symbol = c == 32 ? "·":c == 9 ? "→":"¶"
            (symbol as NSString).draw(at:NSPoint(x:x,y:textContainerOrigin.y+line.minY),withAttributes:[.font:NSFont.systemFont(ofSize:11),.foregroundColor:NSColor.secondaryLabelColor])
        }
    }
    override func becomeFirstResponder() -> Bool {
        let success = super.becomeFirstResponder()
        if success,let e = delegate as? Editor {(NSApp.delegate as? App)?.activate(e)}
        return success
    }
    override func completions(forPartialWordRange range:NSRange,indexOfSelectedItem index:UnsafeMutablePointer<Int>) -> [String] {
        let source = string as NSString
        guard range.length > 0,source.length <= 2_000_000 else {return []}
        let prefix = source.substring(with:range)
        var seen = Set<String>()
        let regex = try! NSRegularExpression(pattern:#"[\p{L}_][\p{L}\p{N}_]*"#)
        regex.enumerateMatches(in:string,range:NSRange(location:0,length:source.length)) { hit,_,stop in
            guard let r = hit?.range,r.length > range.length else {return}
            let word = source.substring(with:r)
            if word.hasPrefix(prefix) {seen.insert(word)}
            if seen.count >= 100 {stop.pointee = true}
        }
        return seen.sorted()
    }
    override func insertTab(_ sender:Any?) {
        insertText(Settings.tabs ? "\t":String(repeating:" ",count:Settings.width),replacementRange:selectedRange())
    }
    override func mouseDown(with event:NSEvent) {
        guard event.modifierFlags.contains(.option) else {clearCursors();super.mouseDown(with:event);return}
        window?.makeFirstResponder(self)
        let point = convert(event.locationInWindow,from:nil)
        let start = characterIndexForInsertion(at:point)
        if event.modifierFlags.contains(.command) {
            var ranges = editRanges.map{$0.rangeValue}
            if !ranges.contains(where:{$0.location <= start && start <= $0.upperBound}) {
                ranges.append(NSRange(location:start,length:0))
                setCursors(ranges.sorted{$0.location < $1.location}.map{NSValue(range:$0)})
            }
            return
        }
        while let drag = window?.nextEvent(matching:[.leftMouseDragged,.leftMouseUp]) {
            let end = characterIndexForInsertion(at:convert(drag.locationInWindow,from:nil))
            rectangle(start,end)
            if drag.type == .leftMouseUp {break}
        }
    }
    func rectangle(_ a:Int,_ b:Int) {
        guard let e = delegate as? Editor else {return}
        let s = textStorage!.mutableString
        let first = e.gutter.index(a),last = e.gutter.index(b)
        let x = a-e.gutter.starts[first],y = b-e.gutter.starts[last]
        var ranges = [NSValue]()
        for line in min(first,last)...max(first,last) {
            let p = e.gutter.starts[line]
            var end = p
            s.getLineStart(nil,end:nil,contentsEnd:&end,for:NSRange(location:p,length:0))
            let l = min(end,p+min(x,y)),r = min(end,p+max(x,y))
            let range = l == r ? NSRange(location:l == end ? end:s.rangeOfComposedCharacterSequence(at:l).location,length:0) : s.rangeOfComposedCharacterSequences(for:NSRange(location:l,length:r-l))
            ranges.append(NSValue(range:range))
            if ranges.count >= 1000 {break}
        }
        setCursors(ranges)
    }
    func multiEdit(_ text:String) {
        guard isEditable else {return}
        let s = textStorage!.mutableString
        var ranges = editRanges.map{$0.rangeValue}.sorted{$0.location < $1.location}
        let deleting = text == "\u{7f}"
        if deleting {
            ranges = ranges.map{r in r.length == 0 && r.location > 0 ? s.rangeOfComposedCharacterSequence(at:r.location-1):r}
        }
        guard let first = ranges.first,let last = ranges.last else {return}
        guard last.upperBound <= s.length, last.upperBound-first.location <= 4194304 else {NSSound.beep();return}
        var cursor = first.location
        let replacement = deleting ? "":text
        var result = "", positions = [NSValue]()
        guard replacement.utf8.count * ranges.count <= 8_388_608 else {NSSound.beep();return}
        for r in ranges {
            guard r.location >= cursor else {NSSound.beep();return}
            result += s.substring(with:NSRange(location:cursor,length:r.location-cursor))+replacement
            positions.append(NSValue(range:NSRange(location:first.location+result.utf16.count,length:0)))
            cursor = r.upperBound
        }
        breakUndoCoalescing()
        insertText(result,replacementRange:NSRange(location:first.location,length:last.upperBound-first.location))
        setCursors(positions)
        breakUndoCoalescing()
    }
    override func keyDown(with event:NSEvent) {
        guard isEditable else {super.keyDown(with:event);return}
        if !suggestion.isEmpty && !event.modifierFlags.contains(.shift) {
            let hint = suggestion
            clearHint()
            if event.keyCode == 48 {insertText(hint,replacementRange:selectedRange());return}
            if event.keyCode == 53 {return}
        }
        if event.keyCode == 53 && editRanges.count > 1 {clearCursors();setSelectedRange(selectedRange());return}
        if editRanges.count > 1, !hasMarkedText(),event.modifierFlags.intersection([.command,.control,.option]).isEmpty,
           let key = event.characters,let scalar = key.unicodeScalars.first,
           scalar.value < 0xf700 || scalar.value > 0xf8ff {
            multiEdit(key == "\r" ? "\n":key)
            return
        }
        if !hasMarkedText(), event.modifierFlags.intersection([.command,.control,.option]).isEmpty,
           let key = event.characters, handle(key) {return}
        super.keyDown(with:event)
        if event.characters?.last?.isLetter == true {suggest()}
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
            let indent = base + (extra ? (base.contains("\t") || Settings.tabs ? "\t":String(repeating:" ",count:Settings.width)) : "")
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
        (view as? CodeView)?.clearCursors()
        (NSApp.delegate as? App)?.extras.capture(self,range,delta)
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
        (view as? CodeView)?.clearHint()
        (view as? CodeView)?.clearCursors()
        refresh()
        (NSApp.delegate as? App)?.host.map?.needsDisplay = true
        if Settings.store.bool(forKey:"lineLight") {view.needsDisplay = true}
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
        guard !locked || action == "validate" else {return}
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
        Settings.store.set("Classic",forKey:"palette")
        for e in editors {e.style()}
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
