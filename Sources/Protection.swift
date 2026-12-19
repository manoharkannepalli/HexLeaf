import Foundation
import CryptoKit
import Security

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

struct Vault {
    let key:SymmetricKey
    init(folder:URL,create:Bool) throws {
        #if SMOKE
        // Isolated test processes never access the login Keychain.
        let path = folder.appendingPathComponent("test-only-key")
        if create && !FileManager.default.fileExists(atPath:path.path) {
            let fresh = SymmetricKey(size:.bits256)
            try fresh.withUnsafeBytes { try Data($0).write(to:path) }
        }
        key = SymmetricKey(data:try Data(contentsOf:path))
        #else
        let item:[String:Any] = [
            kSecClass as String:kSecClassGenericPassword,
            kSecAttrService as String:"org.sprigtext.editor.recovery.v1",
            kSecAttrAccount as String:"local-session"]
        var query = item
        query[kSecReturnData as String] = true
        var value:CFTypeRef?
        var status = SecItemCopyMatching(query as CFDictionary,&value)
        if status == errSecItemNotFound && create {
            let fresh = SymmetricKey(size:.bits256)
            var add = item
            add[kSecAttrLabel as String] = "HexLeaf encrypted recovery"
            add[kSecValueData as String] = fresh.withUnsafeBytes { Data($0) }
            status = SecItemAdd(add as CFDictionary,nil)
            if status == errSecSuccess { key = fresh; return }
        }
        guard status == errSecSuccess, let data = value as? Data, data.count == 32 else {
            throw ProtectionError("Could not access the session key in Keychain (\(status)). Unlock your login keychain and try again.")
        }
        key = SymmetricKey(data:data)
        #endif
    }
    func store(_ data:Data,at url:URL,limit:Int) throws {
        guard data.count <= limit else { throw ProtectionError("Recovery data too large. Save your document to disk.") }
        let box = try AES.GCM.seal(data,using:key,authenticating:Data(url.lastPathComponent.utf8))
        guard let bytes = box.combined else { throw ProtectionError("Unable to encrypt recovery data.") }
        try bytes.write(to:url,options:.atomic)
    }
    func load(_ url:URL,limit:Int) throws -> Data {
        let box = try AES.GCM.SealedBox(combined:SafeFile.read(url,limit:limit+28))
        return try AES.GCM.open(box,using:key,authenticating:Data(url.lastPathComponent.utf8))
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
