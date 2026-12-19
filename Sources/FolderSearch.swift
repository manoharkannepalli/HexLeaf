import Foundation

struct FileHit {
    let url: URL
    let range: NSRange
    let line: Int
    let preview: String
    let emphasis: NSRange
    let revision: Int
}

struct FolderSearch {
    let folder: URL
    let filters: [String]
    let pattern: NSRegularExpression
    let recursive: Bool
    let drafts: [String:String]
    static let limit = 5000
    static let maxBytes = 8 * 1024 * 1024

    init(folder:URL, query:String, masks:String, recursive:Bool, matchCase:Bool,
         regex:Bool, drafts:[String:String]) throws {
        guard query.utf8.count <= 4096 else { throw ProtectionError("Search text is limited to 4 KiB.") }
        self.folder = folder
        self.recursive = recursive
        self.drafts = drafts
        filters = masks.lowercased().split(separator:";").map { $0.trimmingCharacters(in:.whitespaces) }.filter { !$0.isEmpty }
        var options: NSRegularExpression.Options = [.anchorsMatchLines]
        if !matchCase { options.insert(.caseInsensitive) }
        pattern = try NSRegularExpression(pattern:regex ? query : NSRegularExpression.escapedPattern(for:query),options:options)
    }

    func scan(cancelled:@escaping ()->Bool, publish:([FileHit],String,Bool)->Void) {
        var options: FileManager.DirectoryEnumerationOptions = [.skipsHiddenFiles,.skipsPackageDescendants]
        if !recursive { options.insert(.skipsSubdirectoryDescendants) }
        var skipped = 0, searched = 0, total = 0, matching = 0
        let keys: Set<URLResourceKey> = [.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey]
        guard let files = FileManager.default.enumerator(at:folder,includingPropertiesForKeys:Array(keys),options:options,errorHandler:{ _,_ in
            skipped += 1
            return true
        }) else { publish([],"Unable to read the selected folder.",true); return }
        var batch = [FileHit]()
        var last = Date()
        func report(_ done:Bool) {
            let state = cancelled() ? "Stopped" : total >= Self.limit ? "Limit reached" : done ? "Done" : "Searching…"
            publish(batch,"\(state)    \(total) matches in \(matching) files    •    \(searched) searched    •    \(skipped) skipped",done)
            batch.removeAll()
            last = Date()
        }
        for case let url as URL in files {
            if cancelled() || total >= Self.limit { break }
            autoreleasepool {
                let name = url.lastPathComponent.lowercased()
                guard filters.isEmpty || filters.contains(where:{ fnmatch($0,name,0) == 0 }) else { return }
                do {
                    let info = try url.resourceValues(forKeys:keys)
                    guard info.isRegularFile == true, info.isSymbolicLink != true else { return }
                    var format = FileText()
                    let text: String
                    if let draft = drafts[url.standardizedFileURL.path] { text = draft }
                    else {
                        guard let size = info.fileSize, size <= Self.maxBytes else { skipped += 1; return }
                        text = try format.read(SafeFile.read(url,limit:Self.maxBytes))
                    }
                    searched += 1
                    let source = text as NSString
                    let revision = text.hashValue
                    let deadline = ProcessInfo.processInfo.systemUptime + 2
                    var line = 1, next = 0, found = false
                    pattern.enumerateMatches(in:text,options:.reportProgress,range:NSRange(location:0,length:source.length)) { match,_,stop in
                        if cancelled() { stop.pointee = true; return }
                        if ProcessInfo.processInfo.systemUptime >= deadline { skipped += 1; stop.pointee = true; return }
                        guard let r = match?.range else { return }
                        while next <= r.location && next < source.length {
                            if next > 0 { line += 1 }
                            next = source.lineRange(for:NSRange(location:next,length:0)).upperBound
                        }
                        let atEnd = r.location == source.length && source.length > 0 && [10,13,8232,8233].contains(source.character(at:source.length-1))
                        let start = max(0,r.location-48)
                        let snippet = source.substring(with:NSRange(location:start,length:min(180,source.length-start)))
                        let before = snippet as NSString
                        let left = before.substring(to:r.location-start).components(separatedBy:.newlines).last ?? ""
                        let right = before.substring(from:r.location-start).components(separatedBy:.newlines).first ?? ""
                        if !found { matching += 1; found = true }
                        batch.append(FileHit(url:url,range:r,line:line+(atEnd ? 1:0),preview:left+right,emphasis:NSRange(location:left.utf16.count,length:min(right.utf16.count,r.length)),revision:revision))
                        total += 1
                        if total >= Self.limit { stop.pointee = true }
                    }
                } catch { skipped += 1 }
            }
            if batch.count >= 128 || Date().timeIntervalSince(last) > 0.2 { report(false) }
        }
        report(true)
    }
}
