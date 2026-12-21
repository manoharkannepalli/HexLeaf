import AppKit

final class Gutter: NSRulerView {
    weak var editor: NSTextView?
    var marks = Set<Int>()
    var rows = [(CGFloat,Int)]()
    override func mouseDown(with event:NSEvent) {
        let y = convert(event.locationInWindow,from:nil).y
        if let row = rows.min(by:{abs($0.0-y)<abs($1.0-y)}), abs(row.0-y) <= 12 {
            guard let owner = editor?.delegate as? Editor, starts.indices.contains(row.1) else {return}
            if event.modifierFlags.contains(.option) || owner.folds.contains(where:{index($0.location)==row.1}) {
                editor?.setSelectedRange(NSRange(location:starts[row.1],length:0))
                owner.toggleFold()
            } else {owner.mark(row.1)}

        }
    }
    var starts = [0]
    func index(_ position: Int) -> Int {
        var low = 0, high = starts.count
        while low + 1 < high {
            let mid = (low + high) / 2
            if starts[mid] <= position { low = mid } else { high = mid }
        }
        return low
    }
    // Reindex only the edited suffix. Offsets use TextKit's UTF-16 coordinates.
    func update(_ text: NSString, from offset: Int) {
        let line = index(offset)
        starts.removeSubrange((line + 1)..<starts.count)
        var pos = starts[line]
        while pos < text.length {
            pos = text.lineRange(for: NSRange(location: pos, length: 0)).upperBound
            if pos < text.length || [10,13,8232,8233].contains(text.character(at: pos-1)) { starts.append(pos) }
        }
        let width = CGFloat(max(4, String(starts.count).count)) * 9 + 16
        if ruleThickness != width { ruleThickness = width }
        needsDisplay = true
    }
    override func drawHashMarksAndLabels(in rect: NSRect) {
        guard let view = editor, let layout = view.layoutManager, let box = view.textContainer else { return }
        rows.removeAll(); NSColor.controlBackgroundColor.setFill()
        bounds.fill()
        let visible = layout.glyphRange(forBoundingRect: view.visibleRect, in: box)
        let chars = layout.characterRange(forGlyphRange: visible, actualGlyphRange: nil)
        let style: [NSAttributedString.Key: Any] = [.font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular), .foregroundColor: NSColor.secondaryLabelColor]
        for i in index(chars.location)..<starts.count {
            let p = starts[i]
            if p > view.textStorage!.length || p > chars.upperBound { break }
            let owner = view.delegate as? Editor
            if owner?.folded.contains(p) == true || (p > 0 && owner?.folded.contains(p-1) == true) {continue}
            let line = p == view.textStorage!.length ? layout.extraLineFragmentRect :
                layout.lineFragmentRect(forGlyphAt: layout.glyphIndexForCharacter(at: p), effectiveRange: nil)
            let y = convert(NSPoint(x: 0, y: line.midY + view.textContainerOrigin.y), from: view).y
            rows.append((y,i))
            if marks.contains(p) {
                NSColor.systemBlue.setFill()
                NSBezierPath(ovalIn:NSRect(x:3,y:y-4,width:8,height:8)).fill()
            }
            let collapsed = owner?.folds.contains(where:{index($0.location)==i}) == true
                        if collapsed {
                NSColor.systemOrange.setFill()
                let marker = NSBezierPath()
                marker.move(to:NSPoint(x:14,y:y-5))
                marker.line(to:NSPoint(x:22,y:y))
                marker.line(to:NSPoint(x:14,y:y+5))
                marker.close()
                marker.fill()
            }
            let label = String(i+1) as NSString


            label.draw(at: NSPoint(x: ruleThickness - label.size(withAttributes: style).width - 9, y: y - 7), withAttributes: style)
        }
    }
}

final class Editor: NSObject, NSTextViewDelegate, NSWindowDelegate {
    let root = NSView(frame:NSRect(x:0,y:0,width:900,height:600))
    let history = UndoManager()
    func undoManager(for view: NSTextView) -> UndoManager? { locked ? nil:history }
    var privateTab = false
    var alias = ""
    var tint = "Default"
    var savedOrigin:NSPoint?
    var name:String { (privateTab ? "Private • ":"") + (alias.isEmpty ? (url?.lastPathComponent ?? title):alias) }
    var locked:Bool {
        get {!view.isEditable}
        set {view.isEditable = !newValue; refresh()}
    }

    var folds = [NSRange]()
    var folded = IndexSet()
    var occurrenceTimer:Timer?
    var showingMatches = false
    let scroll = CodeView.scrollableTextView()

    var view: NSTextView { scroll.documentView as! NSTextView }
    lazy var gutter = Gutter(scrollView: scroll, orientation: .verticalRuler)
    let fields = (0..<6).map { _ in NSTextField(labelWithString:"") }
    var url: URL?
    var access: DocumentAccess?
    var bookmark: Data?
    var format = FileText()
    let number: Int
    var draft: UUID?
    var changed = false
    var pendingReveal = false
    var modified: Date?
    var pinned = false
    var diskWarning = false
    var dirty = false { didSet { if oldValue != dirty { (NSApp.delegate as? App)?.updateTitle() } } }
    var language = "Plain Text"
    var timer: Timer?
    var wrapped = true
    let title: String
    static let patterns: [(NSRegularExpression, NSColor)] = [
        (#"(?<!\w)\d+(?:\.\d+)?\b"#, NSColor.systemOrange),
        (#"\b(?:class|func|function|def|let|var|const|if|else|elif|for|while|do|return|in|import|from|switch|case|break|continue|struct|enum|public|private|static|new|true|false|null|nil|None|True|False|try|catch|throw|async|await|void|int|string|SELECT|FROM|WHERE|JOIN|AND|OR)\b"#, NSColor.systemBlue),
        (#""(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'"#,NSColor.systemRed),
        (#"(?m)(?://|#).*?$"#,NSColor(name:nil) { $0.bestMatch(from:[.aqua,.darkAqua]) == .darkAqua ? .systemGreen : NSColor(srgbRed:0.03,green:0.45,blue:0.2,alpha:1) })
    ].map { (try! NSRegularExpression(pattern: $0.0), $0.1) } as [(NSRegularExpression, NSColor)]

    init(number: Int, url: URL?) throws {
        self.number = number
        title = "new \(number)"
        self.url = url
        super.init()
        var contents = ""
        if let url {
            modified = try url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            contents = try format.read(SafeFile.read(url))
            language = Self.languages[url.pathExtension.lowercased()] ?? "Plain Text"
        }
        root.autoresizingMask = [.width,.height]
        let status = NSStackView()
        status.spacing = 7
        for (i,field) in fields.enumerated() {
            if i > 0 {
                let separator = NSBox()
                separator.boxType = .separator
                separator.heightAnchor.constraint(equalToConstant:16).isActive = true
                status.addArrangedSubview(separator)
            }
            field.font = .monospacedDigitSystemFont(ofSize:11,weight:.regular)
            field.lineBreakMode = .byTruncatingTail
            field.setContentHuggingPriority(.init(i == 0 ? 100:250),for:.horizontal)
            field.setContentCompressionResistancePriority(.init(i == 0 ? 100:750),for:.horizontal)
            status.addArrangedSubview(field)
        }
        for v in [scroll,status] as [NSView] {
            root.addSubview(v)
            v.translatesAutoresizingMaskIntoConstraints = false
        }
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo:root.topAnchor),
            scroll.leadingAnchor.constraint(equalTo:root.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo:root.trailingAnchor),
            status.topAnchor.constraint(equalTo:scroll.bottomAnchor,constant:3),
            status.leadingAnchor.constraint(equalTo:root.leadingAnchor,constant:8),
            status.trailingAnchor.constraint(equalTo:root.trailingAnchor,constant:-8),
            status.bottomAnchor.constraint(equalTo:root.bottomAnchor,constant:-3)])
        view.isRichText = false
        view.registerForDraggedTypes(view.registeredDraggedTypes + [.fileURL])
        view.allowsUndo = true
        view.usesFindBar = true
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticSpellingCorrectionEnabled = false
        view.isAutomaticTextReplacementEnabled = false
        view.font = Settings.font(Settings.size)
        view.textContainerInset = NSSize(width: 5,height: 8)
        view.string = contents
        style()
        view.delegate = self
        view.textColor = .textColor
        view.backgroundColor = .textBackgroundColor
        view.insertionPointColor = .textColor
        view.layoutManager?.delegate = self
        view.textStorage?.delegate = self

        gutter.toolTip = "Click to toggle a bookmark. Option-click to fold a block."
        gutter.editor = view
        gutter.clientView = view
        scroll.verticalRulerView = gutter
        scroll.hasVerticalRuler = true
        scroll.rulersVisible = true
        gutter.update(view.textStorage!.mutableString, from: 0)
        refresh()
        highlight()

    }
    static let languages = ["swift":"Swift","js":"JavaScript","ts":"TypeScript","c":"C","cpp":"C++","h":"C","py":"Python","json":"JSON","java":"Java","sh":"Shell","sql":"SQL","rb":"Ruby","go":"Go","rs":"Rust"]
    func refresh() {
        let r = view.selectedRange()
        let i = gutter.index(r.location)
        let values = [locked ? "Read only" : privateTab ? "Private" : diskWarning ? "Changed on disk" : language == "Plain Text" ? "Normal text file" : language,
            "length : \(view.textStorage!.length)    lines : \(gutter.starts.count)",
            "Ln : \(i+1)   Col : \(r.location-gutter.starts[i]+1)   Sel : \(r.length)",
            format.newline == "\r\n" ? "Windows (CR LF)" : format.newline == "\r" ? "Mac (CR)" : "Unix (LF)",
            format.label.components(separatedBy:"    ")[0],wrapped ? "Wrap   INS":"INS"]
        for (field,value) in zip(fields,values) where field.stringValue != value { field.stringValue = value }

    }
    func textViewDidChangeSelection(_ notification: Notification) { selectionChanged() }
    var editStart = 0
    func textView(_ textView: NSTextView, shouldChangeTextIn affectedCharRange: NSRange, replacementString: String?) -> Bool {
        guard !locked else {return false}
        unfoldAll()
        editStart = affectedCharRange.location
        return true
    }
    func textDidChange(_ notification: Notification) {
        (NSApp.delegate as? App)?.host.changed()
        changed = true
        (NSApp.delegate as? App)?.scheduleSession()
        dirty = true
        gutter.update(view.textStorage!.mutableString, from: min(editStart,view.textStorage!.length))
        gutter.marks = Set(gutter.marks.map {gutter.starts[gutter.index($0)]})
        editStart = 0
        refresh()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.16, repeats: false) { [weak self] _ in self?.highlight() }
    }
    func highlight() {
        guard let layout = view.layoutManager else { return }
        let range = NSRange(location: 0,length: view.textStorage!.length)
        layout.removeTemporaryAttribute(.foregroundColor, forCharacterRange: range)
        guard language != "Plain Text", range.length < 250000 else { return }
        let text = view.string
        for (pattern,color) in Self.patterns {
            pattern.enumerateMatches(in: text, range: range) { result,_,_ in
                if let result { layout.addTemporaryAttribute(.foregroundColor, value: color, forCharacterRange: result.range) }
            }
        }
    }
    @discardableResult func save(as copy: Bool = false) -> Bool {
        guard !locked else {NSSound.beep();return false}
        var target = url
        if copy || target == nil {
            let panel = NSSavePanel()
            panel.nameFieldStringValue = url?.lastPathComponent ?? "Untitled.txt"
            guard panel.runModal() == .OK else { return false }
            target = panel.url
        }
        guard let file = target else { return false }
        do {
            if file == url, FileManager.default.fileExists(atPath: file.path),
               try URL(fileURLWithPath:file.path).resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate != modified {
                let alert = NSAlert()
                alert.messageText = "This file changed on disk. Overwrite it?"
                alert.addButton(withTitle: "Cancel")
                alert.addButton(withTitle: "Overwrite")
                guard alert.runModal() == .alertSecondButtonReturn else { return false }
            }
            let data = try format.encode(view.string)
            if file == url && !privateTab {try (NSApp.delegate as? App)?.snapshot(file)}
            try data.write(to:file,options:.atomic)
            modified = try URL(fileURLWithPath:file.path).resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            if file != url { access = nil; bookmark = nil; language = Self.languages[file.pathExtension.lowercased()] ?? language }
            url = file
            (NSApp.delegate as? App)?.updateTitle()
            if !privateTab {NSDocumentController.shared.noteNewRecentDocumentURL(file)}
            diskWarning = false
            dirty = false
            (NSApp.delegate as? App)?.checkpoint()
            refresh()
            highlight()
            return true
        } catch { NSApp.presentError(error); return false }
    }
    func canClose() -> Bool {
        if !dirty { return true }
        (NSApp.delegate as? App)?.select(self)
        let alert = NSAlert()
        alert.messageText = "Save changes to “\(name)”?"
        for title in ["Save","Cancel","Discard"] { alert.addButton(withTitle: title) }
        switch alert.runModal() {
        case .alertFirstButtonReturn: return save()
        case .alertThirdButtonReturn: return true
        default: return false
        }
    }
}
