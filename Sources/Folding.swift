import AppKit

extension Editor:NSLayoutManagerDelegate {
    // Suppress glyphs only. Saving, searching and recovery still see every character.
    func layoutManager(_ manager:NSLayoutManager,shouldGenerateGlyphs glyphs:UnsafePointer<CGGlyph>,
                       properties props:UnsafePointer<NSLayoutManager.GlyphProperty>,
                       characterIndexes indexes:UnsafePointer<Int>,font:NSFont,forGlyphRange range:NSRange) -> Int {
        guard !folds.isEmpty,range.length > 0 else {return 0}
        var flags = Array(UnsafeBufferPointer(start:props,count:range.length))
        for i in flags.indices where folded.contains(indexes[i]) { flags[i] = .null }
        flags.withUnsafeBufferPointer {
            manager.setGlyphs(glyphs,properties:$0.baseAddress!,characterIndexes:indexes,font:font,forGlyphRange:range)
        }
        return range.length
    }
    func redrawFolds() {
        folded = IndexSet()
        for r in folds {folded.insert(integersIn:r.location..<r.upperBound)}
        let all = NSRange(location:0,length:view.textStorage!.length)
        view.layoutManager?.invalidateGlyphs(forCharacterRange:all,changeInLength:0,actualCharacterRange:nil)
        view.layoutManager?.invalidateLayout(forCharacterRange:all,actualCharacterRange:nil)
        view.needsDisplay = true
        gutter.needsDisplay = true
    }
    func unfoldAll() {
        guard !folds.isEmpty else {return}
        folds.removeAll()
        redrawFolds()
    }
    func toggleFold() {
        let s = view.textStorage!.mutableString
        let line = gutter.index(view.selectedRange().location)
        if let i = folds.firstIndex(where:{gutter.index($0.location) == line}) {
            folds.remove(at:i); redrawFolds(); return
        }
        guard s.length <= 2_000_000 else {NSSound.beep();return}
        var stack = [(Int,UInt16)]()
        var quote:UInt16 = 0, comment = false, escaped = false, block = false
        var match:NSRange?
        let python = ["Python","Shell","Ruby"].contains(language)
        var i = 0
        while i < s.length {
            let c = s.character(at:i)
            let next = i+1 < s.length ? s.character(at:i+1) : 0
            defer {i += 1}
            if c == 10 || c == 13 {comment = false; quote = 0; escaped = false;continue}
            if comment {continue}
            if block {if c == 42 && next == 47 {block = false;i += 1};continue}
            if quote != 0 {
                if escaped {escaped = false}
                else if c == 92 {escaped = true}
                else if c == quote {quote = 0}
                continue
            }
            if (python && c == 35) || (!python && c == 47 && next == 47) {comment = true;continue}
            if c == 47 && next == 42 {block = true;i += 1;continue}
            if c == 34 || c == 39 || c == 96 {quote = c;continue}
            if c == 123 || c == 91 || c == 40 {
                stack.append((i,c == 40 ? 41:c+2))
            } else if let (p,end) = stack.last, c == end {
                stack.removeLast()
                let from = gutter.index(p), to = gutter.index(i)
                if from < to && from <= line && line <= to {
                    match = NSRange(location:p+1,length:i-p-1)
                    break
                }
            }
        }
        guard let r = match else {NSSound.beep();return}
        folds.removeAll {NSIntersectionRange($0,r).length > 0}
        view.setSelectedRange(NSRange(location:r.location-1,length:0))
        folds.append(r)
        redrawFolds()
        view.scrollRangeToVisible(view.selectedRange())
    }
}
