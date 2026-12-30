import Darwin

/// Tells whether the file at a path is still the one that was there at the start.
///
/// An update puts a new app bundle in place of the old one, so the daemon's executable becomes another file while the
/// running process keeps the old one.
public struct ReplacedFile: Sendable {
    private struct Identity: Equatable, Sendable {
        let device: dev_t
        let inode: ino_t
    }

    private let path: String
    private let original: Identity?

    public init(path: String) {
        self.path = path
        original = Self.identity(of: path)
    }

    /// False while the file is missing: an app being deleted or halfway through being replaced has nothing to run yet.
    public var isReplaced: Bool {
        guard let original, let current = Self.identity(of: path) else { return false }
        return current != original
    }

    private static func identity(of path: String) -> Identity? {
        var info = stat()
        guard stat(path, &info) == 0 else { return nil }
        return Identity(device: info.st_dev, inode: info.st_ino)
    }
}
