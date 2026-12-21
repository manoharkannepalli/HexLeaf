import AppKit

extension App {
    @objc func findFiles(_ sender:Any?) {
        if editors.isEmpty { show() }
        panel.present()
    }
}

final class SearchPanel: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    unowned let app:App
    let stack = NSStackView()
    let query = NSTextField(string:"")
    let folder = NSTextField(string:"")
    let filters = NSTextField(string:"*")
    let recursive = NSButton(checkboxWithTitle:"Subfolders",target:nil,action:nil)
    let sensitive = NSButton(checkboxWithTitle:"Match case",target:nil,action:nil)
    let regex = NSButton(checkboxWithTitle:"Regex",target:nil,action:nil)
    let message = NSTextField(labelWithString:"Double-click a result to open it.")
    let table = NSTableView()
    let queue = OperationQueue()
    var job:BlockOperation?
    var hits = [FileHit]()
    var base = ""
    var height:NSLayoutConstraint!
    lazy var run = NSButton(title:"Find All",target:self,action:#selector(start))
    init(_ app:App) {
        self.app = app
        super.init()
        queue.maxConcurrentOperationCount = 1
        queue.qualityOfService = .userInitiated
    }

    func install(in root:NSView) {
        stack.orientation = .vertical
        stack.spacing = 4
        stack.alignment = .leading
        stack.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(stack)
        height = app.host.bottomAnchor.constraint(equalTo:root.bottomAnchor)
        height.isActive = true
        stack.isHidden = true
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo:root.leadingAnchor,constant:7),
            stack.trailingAnchor.constraint(equalTo:root.trailingAnchor,constant:-7),
            stack.bottomAnchor.constraint(equalTo:root.bottomAnchor,constant:-5),
            stack.heightAnchor.constraint(equalToConstant:224)])
        let browse = NSButton(title:"Browse…",target:self,action:#selector(choose))
        let hide = NSButton(title:"Close",target:self,action:#selector(dismiss))
        recursive.state = .on
        query.placeholderString = "Find what"
        folder.placeholderString = "Folder path"
        filters.placeholderString = "*.swift;*.txt"
        filters.toolTip = "Filename patterns separated by semicolons"
        for f in [query,folder,filters] {
            f.target = self
            (f.cell as? NSTextFieldCell)?.sendsActionOnEndEditing = false
            f.action = #selector(start)
            f.setContentHuggingPriority(.defaultLow,for:.horizontal)
            f.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        }
        message.lineBreakMode = .byTruncatingTail
        message.font = .systemFont(ofSize:11)
        message.textColor = .secondaryLabelColor
        message.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        func row(_ items:[NSView]) {
            let line = NSStackView(views:items)
            line.spacing = 6
            stack.addArrangedSubview(line)
            line.widthAnchor.constraint(equalTo:stack.widthAnchor).isActive = true
        }
        let title = NSTextField(labelWithString:"Find in Files")
        title.font = .boldSystemFont(ofSize:12)
        row([title,query,sensitive,regex,run,hide])
        filters.widthAnchor.constraint(equalToConstant:120).isActive = true
        row([NSTextField(labelWithString:"Folder"),folder,browse,NSTextField(labelWithString:"Filters"),filters,recursive])
        row([message])
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        for (name,width) in [("File",245),("Line",58),("Matching text",420)] {
            let col = NSTableColumn(identifier:.init(name))
            col.title = name
            col.width = CGFloat(width)
            col.minWidth = 45
            table.addTableColumn(col)
        }
        table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        table.usesAlternatingRowBackgroundColors = true
        table.delegate = self
        table.dataSource = self
        table.target = self
        table.doubleAction = #selector(openHit)
        scroll.documentView = table
        stack.addArrangedSubview(scroll)
        scroll.widthAnchor.constraint(equalTo:stack.widthAnchor).isActive = true
        scroll.heightAnchor.constraint(greaterThanOrEqualToConstant:88).isActive = true
    }
    func present() {
        if app.current?.privateTab != true,folder.stringValue.isEmpty { folder.stringValue = app.current?.url?.deletingLastPathComponent().path ?? "" }
        if app.current?.privateTab != true,let v = app.current?.view {
            let r = v.selectedRange()
            if r.length > 0 && r.length < 512 {
                let selected = (v.string as NSString).substring(with:r)
                if selected.rangeOfCharacter(from:.newlines) == nil { query.stringValue = selected }
            }
        }
        app.window.minSize = NSSize(width:650,height:425)
        if app.window.frame.height < 425 { app.window.setContentSize(NSSize(width:app.window.frame.width,height:425)) }
        height.constant = -234
        stack.isHidden = false
        app.window.makeKeyAndOrderFront(nil)
        app.window.makeFirstResponder(query)
        query.selectText(nil)
    }
    @objc func dismiss() {
        job?.cancel()
        job = nil
        hits.removeAll()
        table.reloadData()
        run.title = "Find All"
        message.stringValue = "Double-click a result to open it."
        stack.isHidden = true
        height.constant = 0
        app.window.minSize = NSSize(width:650,height:280)
        app.window.makeFirstResponder(app.current?.view)
    }
    @objc func choose() {
        let picker = NSOpenPanel()
        picker.canChooseDirectories = true
        picker.canChooseFiles = false
        if !folder.stringValue.isEmpty { picker.directoryURL = URL(fileURLWithPath:folder.stringValue) }
        if picker.runModal() == .OK, let url = picker.url { folder.stringValue = url.path }
    }
    @objc func start() {
        if let job { job.cancel(); self.job = nil; run.title = "Find All"; message.stringValue = "Stopped    \(hits.count) matches"; return }
        guard !query.stringValue.isEmpty else { message.stringValue = "Enter text to find."; return }
        let path = (folder.stringValue as NSString).expandingTildeInPath
        var directory:ObjCBool = false
        guard path.hasPrefix("/"), FileManager.default.fileExists(atPath:path,isDirectory:&directory),directory.boolValue else {
            message.stringValue = "Choose a folder to search."; return
        }
        let url = URL(fileURLWithPath:path,isDirectory:true).standardizedFileURL
        var drafts = [String:String]()
        for e in app.editors where e.dirty && !e.privateTab {
            if let file = e.url { drafts[file.standardizedFileURL.path] = e.view.string }
        }
        do {
            let search = try FolderSearch(folder:url,query:query.stringValue,masks:filters.stringValue,
                recursive:recursive.state == .on,matchCase:sensitive.state == .on,regex:regex.state == .on,drafts:drafts)
            base = url.path == "/" ? "/" : url.path + "/"
            hits.removeAll()
            table.reloadData()
            message.stringValue = "Searching…"
            run.title = "Stop"
            let task = BlockOperation()
            job = task
            task.addExecutionBlock { [weak task,weak self] in
                search.scan(cancelled:{ task?.isCancelled != false }) { batch,status,done in
                    DispatchQueue.main.async { [weak self,weak task] in
                        guard let self, let task, self.job === task else { return }
                        self.hits.append(contentsOf:batch)
                        self.table.reloadData()
                        self.message.stringValue = status
                        if done { self.job = nil; self.run.title = "Find All" }
                    }
                }
            }
            queue.addOperation(task)
        } catch { message.stringValue = "Invalid expression. " + error.localizedDescription }
    }
    func numberOfRows(in tableView:NSTableView) -> Int { hits.count }
    func tableView(_ tableView:NSTableView,viewFor column:NSTableColumn?,row:Int) -> NSView? {
        guard let column, hits.indices.contains(row) else { return nil }
        let cell = tableView.makeView(withIdentifier:column.identifier,owner:nil) as? NSTextField ?? NSTextField(labelWithString:"")
        cell.identifier = column.identifier
        let hit = hits[row]
        cell.font = .monospacedSystemFont(ofSize:12,weight:.regular)
        cell.lineBreakMode = .byTruncatingMiddle
        switch column.title {
        case "File": cell.stringValue = hit.url.path.hasPrefix(base) ? String(hit.url.path.dropFirst(base.count)) : hit.url.lastPathComponent; cell.textColor = .systemBlue
        case "Line": cell.stringValue = String(hit.line); cell.textColor = .secondaryLabelColor
        default:
            let text = NSMutableAttributedString(string:hit.preview,attributes:[
                .font:NSFont.monospacedSystemFont(ofSize:12,weight:.regular),.foregroundColor:NSColor.labelColor])
            text.addAttributes([.backgroundColor:NSColor.systemYellow.withAlphaComponent(0.55),
                .font:NSFont.monospacedSystemFont(ofSize:12,weight:.bold)],range:hit.emphasis)
            cell.attributedStringValue = text

        }
        cell.toolTip = cell.stringValue
        return cell
    }
    @objc func openHit() { jump(table.clickedRow) }
    func jump(_ row:Int) {
        guard hits.indices.contains(row) else { return }
        let hit = hits[row]
        if let e = app.editors.first(where:{$0.url?.standardizedFileURL.path == hit.url.standardizedFileURL.path}) { app.select(e) }
        else { app.show(hit.url) }
        guard let e = app.current, e.url?.standardizedFileURL.path == hit.url.standardizedFileURL.path else { return }
        guard e.view.string.hashValue == hit.revision else {
            message.stringValue = "This file changed. Run Find All again to refresh matches."
            return
        }
        e.view.setSelectedRange(hit.range)
        e.view.scrollRangeToVisible(hit.range)
    }
}
