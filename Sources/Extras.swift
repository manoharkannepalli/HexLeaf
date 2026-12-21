import AppKit
import CryptoKit

final class Extras {
    static let colors:[String:NSColor] = ["Blue":.systemBlue,"Green":.systemGreen,"Purple":.systemPurple,"Red":.systemRed,"Pink":.systemPink]
    var snippets = NSMenu()
    var copies = [String]()
    var expiry:Timer?
    var recording = false
    var steps = [(Int,Int,String)]()
    var base:Int?
    weak var source:Editor?
    func capture(_ e:Editor,_ range:NSRange,_ delta:Int) {
        guard recording,!e.privateTab,let app = NSApp.delegate as? App,app.current === e else {return}
        if base == nil {base = range.location;source = e}
        guard source === e,steps.count < 500,range.length <= 65536,
              steps.reduce(range.length,{$0+$1.2.utf16.count}) <= 65536 else {
            steps.removeAll();recording = false
            app.commands.first{$0.title == "Record Macro"}?.state = .off
            app.updateTitle();NSSound.beep();return
        }
        steps.append((range.location-base!,range.length-delta,e.view.textStorage!.mutableString.substring(with:range)))
    }
    func replay(_ e:Editor) throws {
        guard !e.locked,!recording,!steps.isEmpty else {throw ProtectionError("Stop recording and select an editable tab first.")}
        let v = e.view, start = v.selectedRange().location
        guard v.textStorage!.length <= 2097152 else {throw ProtectionError("Macro playback is limited to 2 million characters.")}
        let copy = NSMutableString(string:v.string)
        var end = start,changedEnd = start
        for (offset,length,text) in steps {
            let r = NSRange(location:start+offset,length:length)
            guard r.location >= start,length >= 0,r.upperBound <= copy.length,
                  Range(r,in:copy as String) != nil else {throw ProtectionError("Macro does not fit at this cursor.")}
            changedEnd = max(changedEnd,r.upperBound - (copy.length-v.textStorage!.length))
            copy.replaceCharacters(in:r,with:text)
            end = r.location+text.utf16.count
        }
        v.breakUndoCoalescing()
        let span = changedEnd-start
        let replacement = copy.substring(with:NSRange(location:start,length:span+copy.length-v.textStorage!.length))
        v.insertText(replacement,replacementRange:NSRange(location:start,length:span))
        v.setSelectedRange(NSRange(location:end,length:0))
        v.breakUndoCoalescing()
    }
    func clearCopies() {expiry?.invalidate();copies.removeAll()}
    func expireCopies() {
        expiry?.invalidate()
        let minutes = Settings.store.integer(forKey:"expiry")
        if minutes > 0 {
            expiry = Timer.scheduledTimer(withTimeInterval:Double(minutes)*60,repeats:false) { [weak self] _ in self?.clearCopies() }
        }
    }
}

extension CodeView {
    func rememberCopy() {
        guard Settings.store.bool(forKey:"copies"),let e = delegate as? Editor,!e.privateTab,
              let x = (NSApp.delegate as? App)?.extras,(1...32768).contains(selectedRange().length) else {return}
        let s = textStorage!.mutableString.substring(with:selectedRange())
        x.copies.removeAll{$0 == s}
        x.copies.insert(s,at:0)
        if x.copies.count > 20 {x.copies.removeLast()}
        x.expireCopies()
    }
}

extension App {
    @objc func record(_ item:NSMenuItem) {
        guard extras.recording || current?.privateTab == false else {NSSound.beep();return}
        extras.recording.toggle()
        if extras.recording {extras.steps.removeAll();extras.base = nil}
        item.state = extras.recording ? .on:.off
        updateTitle()
    }
    @objc func play(_ sender:Any?) {
        guard let e = current else {return}
        do {try extras.replay(e)} catch {NSApp.presentError(error)}
    }
    @objc func privateFile(_ sender:Any?) {
        show()
        current?.privateTab = true
        current?.view.isContinuousSpellCheckingEnabled = false
        current?.refresh()
        updateTitle()
    }
    @objc func toggleLock(_ item:NSMenuItem) {
        guard let e = current else {return}
        e.locked.toggle()
        item.state = e.locked ? .on:.off
        updateTitle();scheduleSession()
    }
    @objc func historySettings(_ sender:Any?) {
        let store = Settings.store
        let modes = ["Off","On"]
        guard let values = choose("Local history • File copies are unencrypted",[
            ("Copied text",modes,store.bool(forKey:"copies") ? "On":"Off"),
            ("Expire (min)",["0","1","5","15","30"],String(store.integer(forKey:"expiry"))),
            ("File versions",modes,store.bool(forKey:"versions") ? "On":"Off")
        ]) else {return}
        store.set(values[0] == "On",forKey:"copies")
        store.set(Int(values[1]) ?? 0,forKey:"expiry")
        store.set(values[2] == "On",forKey:"versions")
        if values[0] == "Off" {extras.clearCopies()} else {extras.expireCopies()}
    }
    @objc func clips(_ sender:Any?) {
        if extras.copies.isEmpty {historySettings(nil);return}
        let labels = ["Clear History"] + extras.copies.map{String($0.prefix(100))}
        if let i = pick("Clipboard History",labels) {
            if i == 0 {extras.clearCopies()}
            else if extras.copies.indices.contains(i-1),let v = current?.view {v.insertText(extras.copies[i-1],replacementRange:v.selectedRange())}
        }
    }
    func versionFiles(_ url:URL?) throws -> [URL] {
        let prefix = url.map{SHA256.hash(data:Data($0.path.utf8)).map{String(format:"%02x",Int($0))}.joined()+"-"} ?? ""
        return try FileManager.default.contentsOfDirectory(at:recovery.folder,includingPropertiesForKeys:nil)
            .filter{$0.pathExtension == "version" && $0.lastPathComponent.hasPrefix(prefix)}
            .sorted{$0.lastPathComponent.suffix(61) > $1.lastPathComponent.suffix(61)}
    }
    func snapshot(_ file:URL) throws {
        guard Settings.store.bool(forKey:"versions"),FileManager.default.fileExists(atPath:file.path),
              let size = try file.resourceValues(forKeys:[.fileSizeKey]).fileSize,size <= 2097152 else {return}
        let prefix = SHA256.hash(data:Data(file.path.utf8)).map{String(format:"%02x",Int($0))}.joined()
        let name = "\(prefix)-\(Int64(Date().timeIntervalSince1970*1000000))-\(UUID().uuidString).version"
        try recovery.drafts.store(SafeFile.read(file,limit:2097152),at:recovery.folder.appendingPathComponent(name),limit:2097152)
        for old in try versionFiles(file).dropFirst(5) {try FileManager.default.removeItem(at:old)}
        for old in try versionFiles(nil).dropFirst(25) {try FileManager.default.removeItem(at:old)}
    }
    @objc func versions(_ sender:Any?) {
        do {
            let files = try current?.url.map{try versionFiles($0)} ?? []
            let labels = try files.map{try $0.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate?.description ?? "Previous save"}
            guard let i = pick("File History • Open a copy",labels+["History Settings…","Clear All Saved Versions…"]) else {return}
            if i == files.count {historySettings(nil);return}
            if i > files.count {
                let a = NSAlert();a.messageText = "Remove saved versions for all files?"
                a.addButton(withTitle:"Cancel");a.addButton(withTitle:"Remove")
                if a.runModal() == .alertSecondButtonReturn {for url in try versionFiles(nil) {try FileManager.default.removeItem(at:url)}}
                return
            }
            var format = FileText()
            let text = try format.read(SafeFile.read(files[i],limit:2097152))
            privateFile(nil)
            current?.view.insertText(text,replacementRange:NSRange(location:0,length:0))
        } catch {NSApp.presentError(error)}
    }
    @objc func updates(_ sender:Any?) {
        let alert = NSAlert()
        let version = Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "0.8.0"
        alert.messageText = "Installed version • HexLeaf "+version
        alert.informativeText = "Check the latest preview and stable versions on GitHub in your browser."
        alert.addButton(withTitle:"View Releases")
        alert.addButton(withTitle:"Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else {return}
        NSWorkspace.shared.open(URL(string:"https://github.com/manoharkannepalli/HexLeaf/releases")!)
    }
}
