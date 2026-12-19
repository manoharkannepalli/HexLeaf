import Foundation

struct ProtectionError: LocalizedError {
    let errorDescription: String?
    init(_ text:String) { errorDescription = text }
}

enum SafeFile {
    static let documentLimit = 32 * 1024 * 1024
    static let draftLimit = 128 * 1024 * 1024
    // Check the opened descriptor and cap the read even if a file grows.
    static func read(_ url:URL, limit:Int = documentLimit) throws -> Data {
        guard url.isFileURL else { throw ProtectionError("Choose a local file.") }
        let fd = Darwin.open(url.path,O_RDONLY | O_CLOEXEC | O_NONBLOCK | O_NOFOLLOW)
        guard fd >= 0 else { throw NSError(domain:NSPOSIXErrorDomain,code:Int(errno)) }
        let handle = FileHandle(fileDescriptor:fd,closeOnDealloc:true)
        defer { try? handle.close() }
        var info = stat()
        guard fstat(fd,&info) == 0, (info.st_mode & S_IFMT) == S_IFREG else {
            throw ProtectionError("Only regular files can be opened.")
        }
        let tooBig = ProtectionError("File exceeds the \(limit / 1048576) MiB limit.")
        guard info.st_size <= limit else { throw tooBig }
        var result = Data()
        while let part = try handle.read(upToCount:min(262144,limit+1-result.count)), !part.isEmpty {
            result.append(part)
            if result.count > limit { throw tooBig }
        }
        return result
    }
}

struct LocalDrafts {
    func store(_ data:Data,at url:URL,limit:Int) throws {
        guard data.count <= limit else { throw ProtectionError("Recovery data too large. Save your document to disk.") }
        let temp = url.deletingLastPathComponent().appendingPathComponent(UUID().uuidString + ".tmp")
        let fd = Darwin.open(temp.path,O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC | O_NOFOLLOW,0o600)
        guard fd >= 0 else { throw NSError(domain:NSPOSIXErrorDomain,code:Int(errno)) }
        let handle = FileHandle(fileDescriptor:fd,closeOnDealloc:true)
        defer { try? handle.close(); try? FileManager.default.removeItem(at:temp) }
        try handle.write(contentsOf:data)
        try handle.synchronize()
        try handle.close()
        guard Darwin.rename(temp.path,url.path) == 0 else { throw NSError(domain:NSPOSIXErrorDomain,code:Int(errno)) }
    }
    func load(_ url:URL,limit:Int) throws -> Data {
        try SafeFile.read(url,limit:limit)
    }
}

final class DocumentAccess {
    let url:URL
    init?(_ bookmark:Data?) {
        guard let bookmark else { return nil }
        var stale = false
        guard let file = try? URL(resolvingBookmarkData:bookmark,options:[.withSecurityScope,.withoutUI,.withoutMounting],
                                  relativeTo:nil,bookmarkDataIsStale:&stale),
              file.isFileURL, file.startAccessingSecurityScopedResource() else { return nil }
        url = file
    }
    deinit { url.stopAccessingSecurityScopedResource() }
}
