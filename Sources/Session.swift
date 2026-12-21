import AppKit

struct Session: Codable {
    struct Tab: Codable {
        let number: Int
        let path: String?
        let bookmark: Data?
        let draft: UUID?
        let modified: Date?
        let encoding: UInt
        let prefix: Data
        let newline: String
        var origin:NSPoint? = nil
        var alias:String? = nil
        var tint:String? = nil
        var locked:Bool? = nil
        let pinned:Bool?
        let marks: [Int]?
        let selection: NSRange
        let language: String
        let wrapped: Bool
        let size: CGFloat
    }
    let tabs: [Tab]
    let active: Int
}

final class Recovery {
    let folder: URL
    let drafts = LocalDrafts()
    private(set) var locked = false
    let indexLimit = 16 * 1024 * 1024
    var manifest: URL { folder.appendingPathComponent("Session.plist") }
    private var lock: Int32 = -1
    private var previous = Set<UUID>()
    var ready = false
    var timer: Timer?
    init() {
        #if SMOKE
        folder = URL(fileURLWithPath:ProcessInfo.processInfo.environment["TEST_SESSION"]!)
        #else
        folder = FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]
            .appendingPathComponent("HexLeaf/Recovery",isDirectory:true)
        #endif
    }
    func file(_ id:UUID) -> URL { folder.appendingPathComponent(id.uuidString + ".draft") }
    func load() throws -> Session? {
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        lock = Darwin.open(folder.appendingPathComponent("lock").path,O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC,0o600)
        guard lock >= 0, flock(lock,LOCK_EX | LOCK_NB) == 0 else {
            throw NSError(domain:"Recovery",code:1,userInfo:[NSLocalizedDescriptionKey:"Cannot lock the session. Check for another running copy of HexLeaf."])
        }
        let existing = FileManager.default.fileExists(atPath:manifest.path)
        locked = true
        guard existing else { return nil }
        let session = try PropertyListDecoder().decode(Session.self,from:drafts.load(manifest,limit:indexLimit))

        previous = Set(session.tabs.compactMap { $0.draft })
        return session
    }
    func preserve(_ id:UUID) { previous.remove(id) }
    // Publish the new index only after all referenced drafts are on disk.
    func write(_ editors:[Editor], active:Editor?) throws {
        guard locked else { throw ProtectionError("Session lock unavailable.") }
        let editors = editors.filter{!$0.privateTab}
        var tabs = [Session.Tab]()

        for e in editors {
            var id = e.dirty ? e.draft : nil
            if e.dirty && (id == nil || e.changed || !FileManager.default.fileExists(atPath:file(id!).path)) {
                let fresh = UUID()
                try drafts.store(Data(e.view.string.utf8),at:file(fresh),limit:SafeFile.draftLimit)
                id = fresh
            }
            #if !SMOKE
            if let url = e.url, e.bookmark == nil {
                e.bookmark = try? url.bookmarkData(options:.withSecurityScope,includingResourceValuesForKeys:nil,relativeTo:nil)
            }
            #endif
            tabs.append(.init(number:e.number,path:e.url?.path,bookmark:e.bookmark,draft:id,modified:e.modified,

                encoding:e.format.encoding.rawValue,prefix:e.format.prefix,newline:e.format.newline,
                origin:e.savedOrigin ?? e.scroll.contentView.bounds.origin,alias:e.alias,tint:e.tint,locked:e.locked,pinned:e.pinned,marks:e.gutter.marks.map { e.gutter.index($0) },selection:e.view.selectedRange(),language:e.language,wrapped:e.wrapped,size:e.view.font?.pointSize ?? 14))
        }
        let session = Session(tabs:tabs,active:editors.firstIndex(where:{$0 === active}) ?? 0)
        try drafts.store(PropertyListEncoder().encode(session),at:manifest,limit:indexLimit)
        for (e,t) in zip(editors,tabs) { e.draft = t.draft; e.changed = false }
        let keep = Set(tabs.compactMap { $0.draft })
        for id in previous.subtracting(keep) { try? FileManager.default.removeItem(at:file(id)) }
        previous = keep
    }
}

extension App {
    func restore() {
        guard !recovery.ready else {return}
        if window.delegate == nil { setupWindow() }
        do {
            var selected: Editor?
            var missing = [String]()
            if let session = try recovery.load() {
                for (index,t) in session.tabs.enumerated() {
                    let scope = DocumentAccess(t.bookmark)
                    let path = scope?.url ?? t.path.map { URL(fileURLWithPath:$0) }

                    let e:Editor
                    if let id = t.draft {
                        guard let bytes = try? recovery.drafts.load(recovery.file(id),limit:SafeFile.draftLimit),
                              let text = String(data:bytes,encoding:.utf8) else {
                            recovery.preserve(id)
                            missing.append("Draft \(t.number) unreadable. Preserved \(id.uuidString).draft")
                            continue
                        }

                        e = try Editor(number:t.number,url:nil)
                        e.view.string = text
                        e.url = path
                        e.modified = t.modified
                        e.format = FileText(encoding:.init(rawValue:t.encoding),prefix:t.prefix,newline:t.newline)
                        e.dirty = true
                        e.draft = id
                        e.gutter.update(e.view.textStorage!.mutableString,from:0)
                    } else {
                        do { e = try Editor(number:t.number,url:path) }
                        catch { missing.append(t.path ?? "Unknown file"); continue }
                    }
                    for line in t.marks ?? [] where e.gutter.starts.indices.contains(line) { e.gutter.marks.insert(e.gutter.starts[line]) }
                    e.savedOrigin = t.origin
                    e.alias = t.alias ?? ""
                    e.tint = t.tint ?? "Default"
                    e.locked = t.locked ?? false
                    e.pinned = t.pinned ?? false
                    e.access = scope
                    counter = max(counter,t.number)
                    editors.append(e)
                    e.language = t.language
                    e.view.font = Settings.font(t.size)
                    if !t.wrapped { toggleWrap(e) }
                    let length = e.view.textStorage!.length
                    let start = max(0,min(length,t.selection.location))
                    let range = NSRange(location:start,length:max(0,min(length-start,t.selection.length)))
                    e.view.setSelectedRange(range)
                    e.pendingReveal = true
                    e.refresh()
                    e.highlight()
                    if index == session.active { selected = e }
                }
            }
            if let tab = selected ?? editors.first { select(tab) }
            recovery.ready = true
            if !missing.isEmpty {
                let a = NSAlert()
                a.messageText = "Some tabs could not be reopened"
                a.informativeText = missing.joined(separator:"\n")
                a.runModal()
            }
        } catch {
            let a = NSAlert()
            a.messageText = "Unable to restore the session"
            a.informativeText = error.localizedDescription + "\nRecovery files are in " + recovery.folder.path
            a.addButton(withTitle:"Quit")
            if recovery.locked {
                a.addButton(withTitle:"Keep Damaged Session and Start Fresh")
            }
            guard a.runModal() == .alertSecondButtonReturn else { exit(1) }
            do {
                let archive = recovery.folder.appendingPathComponent("Damaged-" + UUID().uuidString + ".plist")
                try FileManager.default.moveItem(at:recovery.manifest,to:archive)
                recovery.ready = true
            } catch { NSApp.presentError(error); exit(1) }

        }
    }
    func scheduleSession() {
        guard recovery.ready, recovery.timer == nil else { return }
        recovery.timer = Timer.scheduledTimer(withTimeInterval:Settings.interval,repeats:false) { [weak self] _ in
            self?.checkpoint()
        }
    }
    @discardableResult func checkpoint() -> Bool {
        guard recovery.ready else { return false }
        recovery.timer?.invalidate()
        recovery.timer = nil
        do {
            try recovery.write(editors,active:current)
            return true
        } catch {
            let a = NSAlert(error:error)
            a.messageText = "Session recovery failed. Save your work before quitting."
            a.runModal()
            return false
        }
    }
    func applicationDidResignActive(_ notification:Notification) {
        if recovery.timer != nil { checkpoint() }
    }
}
