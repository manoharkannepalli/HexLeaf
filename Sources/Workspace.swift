import AppKit

final class Workspace:NSView {
    weak var app:App?
    var secondary:Editor?
    var preview:NSView?
    var sidebar:Grid?
    var rail:Grid?
    var map:Mini?
    var focusWidth:Int {max(400,Settings.store.integer(forKey:"focusWidth") == 0 ? 850:Settings.store.integer(forKey:"focusWidth"))}
    var focus = false
    var previewKind = ""
    var refreshTimer:Timer?
    override func layout() {
        super.layout()
        guard let current = app?.current else {return}
        let tabWidth:CGFloat = rail != nil && !focus ? min(165,bounds.width*0.20):0
        let folderWidth:CGFloat = sidebar != nil && !focus ? min(215,bounds.width*0.22):0
        let side = tabWidth+folderWidth
        let mapWidth:CGFloat = map != nil && !focus ? 72:0
        rail?.isHidden = focus
        rail?.frame = NSRect(x:0,y:0,width:tabWidth,height:bounds.height)
        map?.isHidden = focus
        map?.frame = NSRect(x:bounds.width-mapWidth,y:0,width:mapWidth,height:bounds.height)
        sidebar?.isHidden = focus
        sidebar?.frame = NSRect(x:tabWidth,y:0,width:folderWidth,height:bounds.height)
        let other = secondary?.root ?? preview
        other?.isHidden = focus
        let half = other != nil && !focus ? floor((bounds.width-side-mapWidth)/2):bounds.width-side-mapWidth
        let x:CGFloat = secondary.map { (subviews.firstIndex(of:$0.root) ?? 0) < (subviews.firstIndex(of:current.root) ?? 0) ? half : 0 } ?? 0
        let margin = focus ? max(0,(bounds.width-CGFloat(focusWidth))/2):0
        current.root.frame = NSRect(x:side+margin+(focus ? 0:x),y:0,width:max(1,half-margin*2),height:bounds.height)
        if !focus { other?.frame = NSRect(x:side+(x == 0 ? half+2:0),y:0,width:max(1,half-2),height:bounds.height) }
    }
    override func draggingEntered(_ sender:NSDraggingInfo)->NSDragOperation {.copy}
    override func performDragOperation(_ sender:NSDraggingInfo)->Bool {acceptFiles(sender.draggingPasteboard)}
    func clear() {
        refreshTimer?.invalidate()
        secondary?.root.removeFromSuperview()
        secondary = nil
        preview?.removeFromSuperview()
        preview = nil
        previewKind = ""
        needsLayout = true
    }
    func render(_ mode:String) throws {
        guard let editor = app?.current else {return}
        let text = editor.view.string
        if mode != "CSV Table" && editor.gutter.starts.count > 5000 {throw ProtectionError("Markdown preview supports up to 5,000 lines.")}
        guard text.utf8.count <= 2_097_152 else {throw ProtectionError("Preview limit is 2 MiB.")}
        let content:NSView
        if mode == "CSV Table" {
            let rows = try Utility.csv(text)
            let n = rows.map{$0.count}.max() ?? 0
            content = Grid(titles:(0..<n).map{"Column \($0+1)"},rows:rows)
        } else {
            let scroll = NSTextView.scrollableTextView()
            let view = scroll.documentView as! NSTextView
            view.isEditable = false
            view.textContainerInset = NSSize(width:14,height:14)
            let result = NSMutableAttributedString()
            var code = false
            for part in text.split(omittingEmptySubsequences:false,whereSeparator:{$0.isNewline}) {
                var line = String(part)
                if line.hasPrefix("```") {code.toggle();continue}
                let level = code ? 0:line.prefix(while:{$0 == "#"}).count
                if level > 0 && level <= 6 && line.dropFirst(level).first == " " {line = String(line.dropFirst(level+1))}
                if !code && (line.hasPrefix("- ") || line.hasPrefix("* ")) {line = "• " + line.dropFirst(2)}
                let font:NSFont = code ? .monospacedSystemFont(ofSize:13,weight:.regular) : level > 0 ? .boldSystemFont(ofSize:CGFloat(max(15,28-level*3))) : .systemFont(ofSize:15)
                let span = NSMutableAttributedString(string:line+"\n",attributes:[.font:font,.foregroundColor:NSColor.textColor])
                if !code, let parsed = try? AttributedString(markdown:line,options:.init(interpretedSyntax:.inlineOnlyPreservingWhitespace)) {
                    let body = NSMutableAttributedString()
                    for run in parsed.runs {
                        let intent = run.inlinePresentationIntent
                        let style:NSFont = intent?.contains(.code) == true ? .monospacedSystemFont(ofSize:14,weight:.regular) : intent?.contains(.stronglyEmphasized) == true ? .boldSystemFont(ofSize:font.pointSize) : intent?.contains(.emphasized) == true ? NSFontManager.shared.convert(font,toHaveTrait:.italicFontMask):font
                        body.append(NSAttributedString(string:String(parsed.characters[run.range]),attributes:[.font:style,.foregroundColor:run.link == nil ? NSColor.textColor:NSColor.linkColor]))
                    }
                    body.append(NSAttributedString(string:"\n"))
                    span.setAttributedString(body)
                }
                result.append(span)
            }
            view.textStorage?.setAttributedString(result)
            content = scroll
        }
        let origin = (preview as? NSScrollView)?.contentView.bounds.origin
        clear()
        preview = content;previewKind = mode
        addSubview(content);needsLayout = true
        layoutSubtreeIfNeeded()
        if let origin { (content as? NSScrollView)?.contentView.scroll(to:origin) }
    }
    func changed() {
        map?.needsDisplay = true
        guard !previewKind.isEmpty else {return}
        refreshTimer?.invalidate()
        refreshTimer = Timer.scheduledTimer(withTimeInterval:0.4,repeats:false) { [weak self] _ in
            guard let self else {return}
            do {try self.render(self.previewKind)}
            catch {self.preview?.removeFromSuperview(); let label = NSTextField(wrappingLabelWithString:error.localizedDescription);self.preview = label;self.addSubview(label);self.needsLayout = true}
        }
    }
}

final class Grid:NSScrollView,NSTableViewDataSource,NSTableViewDelegate {
    let table = NSTableView()
    var rows:[[String]]
    var activate:((Int)->Void)?
    init(titles:[String],rows:[[String]]) {
        self.rows = rows
        super.init(frame:.zero)
        for (i,title) in titles.enumerated() {
            let col = NSTableColumn(identifier:.init(String(i)))
            col.title = title
            col.width = titles.count == 1 ? 200 : 155
            table.addTableColumn(col)
        }
        table.usesAlternatingRowBackgroundColors = true
        table.delegate = self;table.dataSource = self
        table.target = self; table.doubleAction = #selector(openRow)
        hasHorizontalScroller = true;hasVerticalScroller = true
        documentView = table
    }
    required init?(coder:NSCoder) {fatalError()}
    @objc func openRow() {if rows.indices.contains(table.clickedRow) {activate?(table.clickedRow)}}
    func numberOfRows(in tableView:NSTableView)->Int {rows.count}
    func tableView(_ tableView:NSTableView,viewFor column:NSTableColumn?,row:Int)->NSView? {
        guard let id = column?.identifier,let i = Int(id.rawValue), rows[row].indices.contains(i) else {return nil}
        let cell = tableView.makeView(withIdentifier:id,owner:nil) as? NSTextField ?? NSTextField(labelWithString:"")
        cell.identifier = id;cell.stringValue = rows[row][i];cell.toolTip = cell.stringValue
        cell.lineBreakMode = .byTruncatingTail
        if table.tableColumns.first?.title == "Change" {
            cell.drawsBackground = true
            cell.backgroundColor = (rows[row][0] == "Added" ? NSColor.systemGreen : rows[row][0] == "Removed" ? .systemRed:.systemOrange).withAlphaComponent(0.25)
        }
        return cell
    }
}

extension App {
    @objc func browseFolder(_ sender:Any?) {
        let picker = NSOpenPanel()
        picker.canChooseFiles = false; picker.canChooseDirectories = true
        if picker.runModal() == .OK,let url = picker.url {browse(url,root:url)}
    }
    func browse(_ folder:URL,root:URL) {
        do {
            let urls = try FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:[.isDirectoryKey,.isSymbolicLinkKey],options:.skipsHiddenFiles).filter {
                (try? $0.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink) == false
            }.sorted{$0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending}
            let hasParent = folder.standardizedFileURL.path != root.standardizedFileURL.path
            let nodes = (hasParent ? [folder.deletingLastPathComponent()]:[]) + urls
            let grid = Grid(titles:[folder.lastPathComponent],rows:nodes.enumerated().map{ i,url in
                [i == 0 && hasParent ? "↑  Parent folder":(url.hasDirectoryPath ? "▸  ":"    ")+url.lastPathComponent]
            })
            grid.activate = { [weak self] i in
                let url = nodes[i]
                if url.hasDirectoryPath { self?.browse(url,root:root) } else { self?.show(url) }
            }
            host.sidebar?.removeFromSuperview()
            host.sidebar = grid;host.addSubview(grid);host.needsLayout = true
        } catch {NSApp.presentError(error)}
    }
    @objc func hideFolder(_ sender:Any?) {host.sidebar?.removeFromSuperview();host.sidebar = nil;host.needsLayout = true}
    @objc func previewDocument(_ item:NSMenuItem) {
        do { try host.render(item.title) } catch {NSApp.presentError(error)}
    }
    @objc func singlePane(_ sender:Any?) {host.clear()}
    @objc func splitPane(_ sender:Any?) {
        guard let e = current else {return}
        let choices = editors.filter{$0 !== e}
        if choices.isEmpty {show();select(e);return splitPane(sender)}
        let alert = NSAlert()
        alert.messageText = "Choose a second tab"
        let list = NSPopUpButton(frame:NSRect(x:0,y:0,width:320,height:28))
        for (i,other) in choices.enumerated() {list.addItem(withTitle:"\(i+1)  "+(other.url?.path ?? other.name))}
        alert.accessoryView = list
        alert.addButton(withTitle:"Split");alert.addButton(withTitle:"Cancel")
        if alert.runModal() == .alertFirstButtonReturn {split(choices[list.indexOfSelectedItem])}
    }
    func split(_ other:Editor) {
        host.clear();host.secondary = other;host.addSubview(other.root);host.needsLayout = true
    }
    @objc func compare(_ sender:Any?) {
        guard let a = current else {return}
        if host.secondary == nil { splitPane(sender) }
        guard let b = host.secondary else {return}
        let left = a.view.string, right = b.view.string
        guard left.utf8.count + right.utf8.count <= 2_097_152, a.gutter.starts.count + b.gutter.starts.count <= 5000 else {
            NSApp.presentError(ProtectionError("Compare up to 5,000 combined lines and 2 MiB."));return
        }
        let rows = differences(left,right)
        let grid = Grid(titles:["Change",a.name,b.name],rows:rows)
        grid.table.tableColumns[0].width = 95
        for col in grid.table.tableColumns.dropFirst() {col.width = 365}
        let panel = NSPanel(contentRect:NSRect(x:0,y:0,width:840,height:420),styleMask:[.titled,.closable,.resizable],backing:.buffered,defer:false)
        panel.title = rows.isEmpty ? "Files are identical":"\(rows.count) differences • \(a.name) → \(b.name)"
        panel.contentView = grid
        panel.isReleasedWhenClosed = false
        panel.center();panel.makeKeyAndOrderFront(nil)
        comparison = panel
    }
}

func differences(_ left:String,_ right:String)->[[String]] {
    if left == right {return []}
    let a = left.components(separatedBy:"\n"), b = right.components(separatedBy:"\n")
    var removed = Set<Int>(),added = Set<Int>()
    for change in b.difference(from:a) {
        switch change {
        case .remove(let i,_,_): removed.insert(i)
        case .insert(let i,_,_): added.insert(i)
        }
    }
    var i = 0,j = 0,rows = [[String]]()
    while i<a.count || j<b.count {
        let x = removed.contains(i),y = added.contains(j)
        if !x && !y {i += 1;j += 1;continue}
        rows.append([x && y ? "Modified":x ? "Removed":"Added",x ? "\(i+1)  "+a[i]:"",y ? "\(j+1)  "+b[j]:""])
        if x {i += 1};if y {j += 1}
    }
    return rows
}
