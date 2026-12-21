import AppKit

struct FilePage {
    static let size = 32768
    let offset:Int64
    let length:Int64
    let bytes:Data
    init(_ url:URL,at requested:Int64?,width:Int = size) throws {
        guard url.isFileURL,(1...Self.size).contains(width) else {throw ProtectionError("Choose a regular file.")}
        let fd = Darwin.open(url.path,O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK)
        guard fd >= 0 else {throw NSError(domain:NSPOSIXErrorDomain,code:Int(errno))}
        let file = FileHandle(fileDescriptor:fd,closeOnDealloc:true)
        defer {try? file.close()}
        var info = stat()
        guard fstat(fd,&info) == 0,info.st_mode & S_IFMT == S_IFREG else {throw ProtectionError("Only regular files are supported.")}
        length = info.st_size
        offset = min(max(0,requested ?? (length-Int64(width))),max(0,length-1))
        try file.seek(toOffset:UInt64(offset))
        bytes = try file.read(upToCount:width) ?? Data()
    }
    var hex:String {
        var lines = [String]()
        for i in stride(from:0,to:bytes.count,by:16) {
            let slice = bytes[i..<min(i+16,bytes.count)]
            let ascii = String(decoding:slice.map{(32...126).contains($0) ? $0:46},as:UTF8.self)
            let digits = slice.map{String(format:"%02X",Int($0))}.joined(separator:" ")
            lines.append(String(format:"%012llX  ",offset+Int64(i))+digits.padding(toLength:48,withPad:" ",startingAt:0)+" "+ascii)
        }
        return lines.joined(separator:"\n")
    }
}

final class PageWindow:NSObject,NSWindowDelegate {
    let panel = NSPanel(contentRect:NSRect(x:0,y:0,width:790,height:520),styleMask:[.titled,.closable,.resizable],backing:.buffered,defer:false)
    let scroll = NSTextView.scrollableTextView()
    let jump = NSTextField(string:"0")
    let follow = NSButton(checkboxWithTitle:"Follow end",target:nil,action:nil)
    let url:URL
    let hex:Bool
    var page:FilePage?
    var timer:Timer?
    init(_ url:URL,hex:Bool,tail:Bool) {
        self.url = url
        self.hex = hex
        super.init()
        panel.delegate = self
        panel.isReleasedWhenClosed = false
        panel.minSize = NSSize(width:600,height:260)
        let root = panel.contentView!
        follow.state = tail ? .on:.off
        follow.target = self
        follow.action = #selector(toggle)
        follow.isHidden = hex
        let row = NSStackView(views:[NSTextField(labelWithString:"Byte"),jump])
        jump.widthAnchor.constraint(equalToConstant:146).isActive = true
        for name in ["Go","Previous","Next","End"] {
            row.addArrangedSubview(NSButton(title:name,target:self,action:#selector(move(_:))))
        }
        row.addArrangedSubview(follow)
        row.frame = NSRect(x:10,y:483,width:550,height:30)
        row.autoresizingMask = [.minYMargin]
        scroll.frame = NSRect(x:0,y:0,width:790,height:478)
        scroll.autoresizingMask = [.width,.height]
        root.addSubview(row)
        root.addSubview(scroll)
        let v = scroll.documentView as! NSTextView
        v.isEditable = false
        v.font = .monospacedSystemFont(ofSize:13,weight:.regular)
        panel.center()
        panel.makeKeyAndOrderFront(nil)
        toggle()
    }
    func windowWillClose(_ notification:Notification) {
        timer?.invalidate()
        page = nil
        (scroll.documentView as? NSTextView)?.string = ""
    }
    @objc func toggle() {
        timer?.invalidate()
        if follow.state == .on {
            load(nil)
            if follow.state == .on {
                timer = Timer.scheduledTimer(withTimeInterval:1,repeats:true) { [weak self] _ in self?.load(nil) }
            }
        } else {load(page?.offset ?? 0)}
    }
    @objc func move(_ button:NSButton) {
        timer?.invalidate()
        follow.state = .off
        let p = page?.offset ?? 0
        switch button.title {
        case "Go":if let n = Int64(jump.stringValue) {load(n)}
        case "Next":if let page,page.offset+Int64(page.bytes.count)<page.length {load(p+Int64(page.bytes.count))}
        case "Previous":load(max(0,p-Int64(hex ? 4096:FilePage.size)))
        default:load(nil)
        }
    }
    func load(_ at:Int64?) {
        do {
            let next = try FilePage(url,at:at,width:hex ? 4096:FilePage.size)
            let v = scroll.documentView as! NSTextView
            if page?.bytes != next.bytes || page?.offset != next.offset {
                v.string = hex ? next.hex:String(decoding:next.bytes,as:UTF8.self)
            }
            page = next
            jump.stringValue = String(next.offset)
            panel.title = "\(url.lastPathComponent)  •  Read only  •  \(next.length) bytes"
            v.scrollRangeToVisible(NSRange(location:at == nil ? v.textStorage!.length:0,length:0))
        } catch {
            follow.state = .off
            timer?.invalidate()
            NSApp.presentError(error)
        }
    }
}

extension App {
    @objc func openPage(_ item:NSMenuItem) {
        let picker = NSOpenPanel()
        if picker.runModal() == .OK,let file = picker.url {
            pageWindow?.panel.close()
            pageWindow = PageWindow(file,hex:item.title == "Hex Viewer…",tail:item.title == "Follow Log…")
        }
    }
    func route(_ url:URL) -> Bool {
        if url.hasDirectoryPath {browse(url,root:url);return true}
        guard let size = try? url.resourceValues(forKeys:[.fileSizeKey]).fileSize,size >= 8388608 else {return false}
        let alert = NSAlert()
        alert.messageText = "Large file • \(ByteCountFormatter.string(fromByteCount:Int64(size),countStyle:.file))"
        alert.informativeText = "Read one page at a time to keep memory use low. Editing is limited to 32 MiB."
        alert.addButton(withTitle:"View Pages")
        alert.addButton(withTitle:"Cancel")
        if size <= SafeFile.documentLimit {alert.addButton(withTitle:"Edit Entire File")}
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            pageWindow?.panel.close()
            pageWindow = PageWindow(url,hex:false,tail:false)
        case .alertThirdButtonReturn:return false
        default:break
        }
        return true
    }
}
