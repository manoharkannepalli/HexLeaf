import AppKit

extension App {
    @objc func regexSearch(_ sender: Any?) {
        guard let editor = current else { return }
        let view = editor.view
        let alert = NSAlert()
        alert.messageText = "Regular expression search"
        alert.informativeText = "Search the current tab. Use $1, $2, … for capture groups in the replacement."
        let pattern = NSTextField(string: editor.privateTab ? "":lastPattern)
        pattern.placeholderString = "Pattern"
        let replacement = NSTextField(string: "")
        replacement.placeholderString = "Replacement"
        let insensitive = NSButton(checkboxWithTitle:"Ignore case",target:nil,action:nil)
        let stack = NSStackView(views:[pattern,replacement,insensitive])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.frame = NSRect(x:0,y:0,width:340,height:96)
        for field in [pattern,replacement] {
            field.widthAnchor.constraint(equalToConstant:340).isActive = true
        }
        alert.accessoryView = stack
        alert.window.initialFirstResponder = pattern
        for title in ["Find Next","Cancel","Replace All"] { alert.addButton(withTitle:title) }
        let choice = alert.runModal()
        guard choice == .alertFirstButtonReturn || choice == .alertThirdButtonReturn, !pattern.stringValue.isEmpty else { return }
        if !editor.privateTab {lastPattern = pattern.stringValue}
        let progress = NSAlert()
        progress.messageText = "Searching…"
        progress.addButton(withTitle:"Cancel")
        let task = BlockOperation()
        let text = view.string
        let start = view.selectedRange().upperBound
        let expression = pattern.stringValue
        let template = choice == .alertThirdButtonReturn ? replacement.stringValue : nil
        let ignoreCase = insensitive.state == .on
        progress.beginSheetModal(for:window) { _ in task.cancel() }
        task.addExecutionBlock { [weak task] in
            let result = Result {
                try RegexResult.run(expression,text:text,start:start,template:template,ignoreCase:ignoreCase,
                                    cancelled:{ task?.isCancelled != false })
            }
            DispatchQueue.main.async { [weak task] in
                guard let task, !task.isCancelled, progress.window.sheetParent != nil else { return }
                self.window.endSheet(progress.window)
                guard self.current === editor, view.string.utf8.elementsEqual(text.utf8) else { return }
                do {
                    switch try result.get() {
                    case .none: NSSound.beep()
                    case .match(let range):
                        view.setSelectedRange(range)
                        view.scrollRangeToVisible(range)
                    case .replace(let count,let output):
                        let confirm = NSAlert()
                        confirm.messageText = "Replace all \(count) matches in this tab?"
                        confirm.addButton(withTitle:"Replace")
                        confirm.addButton(withTitle:"Cancel")
                        guard confirm.runModal() == .alertFirstButtonReturn else { return }
                        view.insertText(output,replacementRange:NSRange(location:0,length:view.textStorage!.length))
                    }
                } catch { NSApp.presentError(error) }
            }
        }
        regexQueue.addOperation(task)
    }
}

enum RegexResult {
    case none, match(NSRange), replace(Int,String)
    static func run(_ pattern:String,text:String,start:Int,template:String?,ignoreCase:Bool,
                    cancelled:@escaping ()->Bool) throws -> RegexResult {
        guard pattern.utf8.count <= 4096, (template?.utf8.count ?? 0) <= 4096 else {
            throw ProtectionError("Patterns and replacement templates are limited to 4 KiB each.")
        }
        let deadline = ProcessInfo.processInfo.systemUptime + 3
        let regex = try NSRegularExpression(pattern:pattern,options:ignoreCase ? [.caseInsensitive,.anchorsMatchLines] : [.anchorsMatchLines])
        let source = text as NSString
        var count = 0, offset = 0
        var first:NSRange?, next:NSRange?
        let output = NSMutableString(capacity:0)
        var aborted = false
        let limit = 16 * 1024 * 1024
        regex.enumerateMatches(in:text,options:.reportProgress,range:NSRange(location:0,length:source.length)) { result,_,stop in
            if cancelled() || ProcessInfo.processInfo.systemUptime >= deadline {
                aborted = true
                stop.pointee = true
                return
            }
            guard let match = result else { return }
            guard let template else {
                if first == nil { first = match.range }
                if match.range.location >= start { next = match.range; stop.pointee = true }
                return
            }
            count += 1
            let gap = match.range.location-offset
            // Bound the expansion before calling Foundation's template renderer.
            var potential = template.utf16.count
            if template.contains("$") {
                var longest = 0
                for i in 0..<match.numberOfRanges { longest = max(longest,match.range(at:i).length) }
                potential += longest * template.utf8.filter { $0 == 36 }.count
            }
            if count > 100000 || output.length + gap + potential > limit {
                aborted = true; stop.pointee = true; return
            }
            output.append(source.substring(with:NSRange(location:offset,length:gap)))
            output.append(regex.replacementString(for:match,in:text,offset:0,template:template))
            offset = match.range.upperBound
        }
        if aborted || cancelled() || ProcessInfo.processInfo.systemUptime >= deadline {
            throw ProtectionError("Search cancelled or exceeded the time, match or output limit. Narrow your search.")
        }
        if let r = next ?? first { return .match(r) }
        guard count > 0 else { return .none }
        guard output.length + source.length-offset <= limit else { throw ProtectionError("Replacement output is too large.") }
        output.append(source.substring(from:offset))
        return .replace(count,output as String)
    }
}
