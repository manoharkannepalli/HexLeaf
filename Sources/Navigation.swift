import AppKit

func acceptFiles(_ pasteboard:NSPasteboard)->Bool {
    guard let urls = pasteboard.readObjects(forClasses:[NSURL.self],options:[.urlReadingFileURLsOnly:true]) as? [URL],
          !urls.isEmpty,urls.count <= 32,let app = NSApp.delegate as? App else {return false}
    for url in urls where url.isFileURL {app.show(url)}
    return true
}

final class Mini:NSView {
    weak var app:App?
    override var isFlipped:Bool {true}
    override func draw(_ dirtyRect:NSRect) {
        NSColor.controlBackgroundColor.setFill();bounds.fill()
        guard let e = app?.current else {return}
        let starts = e.gutter.starts
        let rows = min(starts.count,max(1,Int(bounds.height/2)))
        let step = min(3,bounds.height/CGFloat(rows))
        NSColor.secondaryLabelColor.withAlphaComponent(0.5).setFill()
        for i in 0..<rows {
            let j = i*starts.count/rows
            let end = j+1 < starts.count ? starts[j+1]-1:e.view.textStorage!.length
            NSRect(x:4,y:CGFloat(i)*step,width:min(64,CGFloat(max(0,end-starts[j]))*0.8),height:1).fill()
        }
        let index = e.gutter.index(e.view.selectedRange().location)
        NSColor.controlAccentColor.withAlphaComponent(0.45).setFill()
        NSRect(x:0,y:CGFloat(index*rows)/CGFloat(starts.count)*step,width:bounds.width,height:4).fill()
    }
    override func mouseDown(with event:NSEvent) {
        guard let e = app?.current else {return}
        let lines = e.gutter.starts
        let h = max(1,min(bounds.height,CGFloat(lines.count)*3))
        let y = convert(event.locationInWindow,from:nil).y
        let i = min(lines.count-1,max(0,Int(y/h*CGFloat(lines.count))))
        let r = NSRange(location:lines[i],length:0)
        e.view.setSelectedRange(r);e.view.scrollRangeToVisible(r)
    }
    override func mouseDragged(with event:NSEvent) {mouseDown(with:event)}
}
extension Workspace {
    func updateRail() {
        guard let rail,let app else {return}
        rail.rows = app.editors.map{[($0 === app.current ? "▸ ":"")+($0.dirty ? "● ":"")+$0.name]}
        rail.table.reloadData()
        if let i = app.editors.firstIndex(where:{$0 === app.current}) {rail.table.scrollRowToVisible(i)}
    }
}
extension App {
    @objc func vertical(_ item:NSMenuItem) {
        if let grid = host.rail {grid.removeFromSuperview();host.rail = nil}
        else {
            let grid = Grid(titles:["Open tabs"],rows:[])
            grid.table.tableColumns[0].width = 146
            grid.activate = { [weak self] i in
                guard let self,self.editors.indices.contains(i) else {return}
                self.select(self.editors[i])
            }
            host.rail = grid;host.addSubview(grid);host.updateRail()
        }
        item.state = host.rail == nil ? .off:.on
        strip.isHidden = host.focus || host.rail != nil
        top.constant = host.focus ? -59:(host.rail == nil ? 0:-28)
        host.needsLayout = true
    }
    @objc func mini(_ item:NSMenuItem) {
        if let map = host.map {map.removeFromSuperview();host.map = nil}
        else {let map = Mini();map.app = self;host.map = map;host.addSubview(map)}
        item.state = host.map == nil ? .off:.on
        host.needsLayout = true
    }
    @objc func lineLight(_ item:NSMenuItem) {
        let on = !Settings.store.bool(forKey:"lineLight")
        Settings.store.set(on,forKey:"lineLight")
        item.state = on ? .on:.off
        for e in editors {e.view.needsDisplay = true}
    }
    @objc func duplicates(_ sender:Any?) {
        guard let e = current,e.view.textStorage!.length <= 2097152,e.gutter.starts.count <= 100000 else {NSSound.beep();return}
        let s = e.view.textStorage!.mutableString
        let layout = e.view.layoutManager
        e.occurrenceTimer?.invalidate()
        layout?.removeTemporaryAttribute(.backgroundColor,forCharacterRange:NSRange(location:0,length:s.length))
        var seen = [String:NSRange](),count = 0
        for start in e.gutter.starts where start < s.length {
            let r = s.lineRange(for:NSRange(location:start,length:0))
            let key = s.substring(with:r).trimmingCharacters(in:.newlines)
            guard !key.isEmpty else {continue}
            if let first = seen[key] {
                for range in [first,r] {layout?.addTemporaryAttribute(.backgroundColor,value:NSColor.systemOrange.withAlphaComponent(0.32),forCharacterRange:range)}
                count += 1
                if count == 5000 {break}
            } else {seen[key] = r}
        }
        e.showingMatches = true
    }
}

final class Playground:NSObject,NSTextFieldDelegate {
    let field = NSTextField(string:"")
    let label = NSTextField(labelWithString:"Type a regular expression")
    let scroll = NSTextView.scrollableTextView()
    let queue = OperationQueue()
    var generation = 0
    var view:NSTextView {scroll.documentView as! NSTextView}
    func controlTextDidChange(_ notification:Notification) {
        generation += 1
        let id = generation,pattern = field.stringValue,text = view.string
        queue.cancelAllOperations()
        view.layoutManager?.removeTemporaryAttribute(.backgroundColor,forCharacterRange:NSRange(location:0,length:text.utf16.count))
        guard !pattern.isEmpty,pattern.utf8.count <= 1024 else {label.stringValue = "Enter a pattern up to 1 KiB";return}
        label.stringValue = "Searching…"
        let task = BlockOperation()
        task.addExecutionBlock { [weak self,weak task] in
            let result = Result {try matches(pattern,text){task?.isCancelled != false}}
            OperationQueue.main.addOperation { [weak self] in
                guard let self,id == self.generation else {return}
                do {
                    let ranges = try result.get()
                    for r in ranges {self.view.layoutManager?.addTemporaryAttribute(.backgroundColor,value:NSColor.systemYellow.withAlphaComponent(0.45),forCharacterRange:r)}
                    self.label.stringValue = "\(ranges.count) matches (up to 2,000)"
                } catch {self.label.stringValue = error.localizedDescription}
            }
        }
        queue.addOperation(task)
    }
    func run(_ text:String) {
        queue.maxConcurrentOperationCount = 1
        let a = NSAlert()
        a.messageText = "Regex Playground"
        let box = NSView(frame:NSRect(x:0,y:0,width:520,height:360))
        field.frame = NSRect(x:0,y:332,width:520,height:25)
        label.frame = NSRect(x:0,y:304,width:520,height:22)
        scroll.frame = NSRect(x:0,y:0,width:520,height:300)
        for v in [field,label,scroll] as [NSView] {box.addSubview(v)}
        view.isEditable = false;view.string = text
        field.delegate = self
        a.accessoryView = box;a.window.initialFirstResponder = field
        a.runModal()
        generation += 1;queue.cancelAllOperations()
    }
}
func matches(_ pattern:String,_ text:String,_ cancelled:@escaping ()->Bool) throws ->[NSRange] {
    let deadline = ProcessInfo.processInfo.systemUptime+0.5
    let regex = try NSRegularExpression(pattern:pattern,options:.anchorsMatchLines)
    var hits = [NSRange](),aborted = false
    regex.enumerateMatches(in:text,options:.reportProgress,range:NSRange(location:0,length:text.utf16.count)) { result,_,stop in
        if cancelled() || ProcessInfo.processInfo.systemUptime > deadline {aborted = true;stop.pointee = true;return}
        if let r = result?.range {hits.append(r)}
        if hits.count == 2000 {stop.pointee = true}
    }
    if aborted {throw ProtectionError("Search cancelled or timed out.")}
    return hits
}
extension App {
    @objc func playground(_ sender:Any?) {
        guard let v = current?.view else {return}
        let r = v.selectedRange()
        let target = r.length == 0 ? NSRange(location:0,length:v.textStorage!.length):r
        guard target.length <= 262144 else {NSApp.presentError(ProtectionError("Select up to 262,144 characters."));return}
        let tool = Playground()
        withExtendedLifetime(tool) {tool.run(v.textStorage!.mutableString.substring(with:target))}
    }
}
