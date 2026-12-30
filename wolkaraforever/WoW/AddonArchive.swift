import Foundation
import ZIPFoundation

private func TooLargeForSpace(_ needed: UInt64, _ budget: UInt64) -> String {
    let format = ByteCountFormatter()
    format.countStyle = .file
    return "This add-on needs at least \(format.string(fromByteCount: Int64(clamping: needed))) of space, and this device has \(format.string(fromByteCount: Int64(clamping: budget))) to spare (1 GB is always kept free)."
}

@objc(TKAddonArchive)
final class TKAddonArchive: NSObject {
    // Personal branch: no fixed limits (they were 128 MiB compressed, 512 MiB expanded, 64 MiB a
    // file and 20,000 entries; a voice pack has more files than that). What an archive really
    // takes on disk must fit in this device's free space with spaceReserve to spare, and no entry
    // may expand past the size its header declares. Every entry is charged whole blocks, and at
    // least one, so an archive of countless empty files runs into the same check.
    private static let spaceReserve: UInt64 = 1024 * 1024 * 1024
    private static let blockSize: UInt64 = 4096

    // What an entry of this size takes on disk. The size is the archive's own claim and can be
    // any 64-bit number, so nothing here may overflow.
    private static func onDisk(_ size: UInt64) -> UInt64 {
        let blocks = max(1, size / blockSize + (size % blockSize == 0 ? 0 : 1))
        return blocks.multipliedReportingOverflow(by: blockSize).overflow ? .max : blocks * blockSize
    }

    // Bytes this extraction may write: the free space for important data where the staging
    // directory will be created, less the reserve (0 when that cannot be read).
    private static func spaceBudget(near directoryURL: URL) -> UInt64 {
        var probe = directoryURL.deletingLastPathComponent()
        while !FileManager.default.fileExists(atPath: probe.path) && probe.pathComponents.count > 1 {
            probe = probe.deletingLastPathComponent()
        }
        guard let values = try? probe.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
              let available = values.volumeAvailableCapacityForImportantUsage, available > 0 else { return 0 }
        let free = UInt64(available)
        return free > spaceReserve ? free - spaceReserve : 0
    }

    private static func failure(_ message: String, _ output: NSErrorPointer) -> Bool {
        output?.pointee = NSError(domain: "WolkaraForever.AddOns", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
        return false
    }

    private static func safePath(_ path: String) -> Bool {
        // ZIPFoundation reports directory entries with a trailing slash. It is
        // structural metadata, not an empty path component; reject all other
        // empty components so traversal and doubled separators stay forbidden.
        let normalized = path.hasSuffix("/") ? String(path.dropLast()) : path
        if normalized.isEmpty || normalized.hasPrefix("/") || normalized.contains(":") || normalized.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) { return false }
        return !normalized.split(separator: "/", omittingEmptySubsequences: false).contains { $0.isEmpty || $0 == "." || $0 == ".." }
    }

    @objc(extractArchiveAtURL:toDirectoryURL:error:)
    static func extract(archiveURL: URL, to directoryURL: URL, error output: NSErrorPointer) -> Bool {
        let manager = FileManager.default
        // The extractor owns only a new staging directory. Never remove or write
        // through an existing directory (which could contain files or symlinks).
        guard !manager.fileExists(atPath: directoryURL.path) else {
            return failure("The extraction destination already exists.", output)
        }
        let archive: Archive
        do { archive = try Archive(url: archiveURL, accessMode: .read) }
        catch { return failure("The selected file is not a supported ZIP archive.", output) }
        let budget = spaceBudget(near: directoryURL)
        var expanded: UInt64 = 0
        var paths = Set<String>()
        var entries: [Entry] = []
        for entry in archive {
            // Nothing but a regular file or a directory is created. ZIPFoundation reports a
            // unix entry whose mode says symlink as `.symlink`, and any other mode it cannot
            // identify - a FIFO, a device node - as an ordinary `.file`, so what lands on
            // disk is a regular file holding the entry's bytes. The fixture asserts that this
            // is what happens; this guard is what keeps a type it does not name yet out of
            // the tree.
            guard entry.type == .file || entry.type == .directory else { return failure("The ZIP archive contains an unsafe entry.", output) }
            guard safePath(entry.path) else { return failure("The ZIP archive contains an unsafe entry.", output) }
            let (sum, overflow) = expanded.addingReportingOverflow(onDisk(entry.uncompressedSize))
            expanded = overflow ? .max : sum
            guard paths.insert(entry.path.precomposedStringWithCanonicalMapping.lowercased()).inserted else { return failure("The ZIP archive contains colliding paths.", output) }
            guard expanded <= budget else { return failure(TooLargeForSpace(expanded, budget), output) }
            entries.append(entry)
        }
        var expandedForReal: UInt64 = 0
        do {
            // First pass: decompress every entry to nothing, to measure what the archive
            // really expands to. The sizes in a ZIP header are the archive's own claim about
            // itself, and the check above can only compare that claim with the free space - it
            // is not a bound on what is written, because the compressed stream is read to its
            // end, so one entry that declares ten bytes and inflates to ten gigabytes passes
            // it. An entry that expands past what it declares is refused, and so is an archive
            // whose real size would not fit; measuring first means either is refused before a
            // byte of it is on disk, rather than written and then removed.
            for entry in entries where entry.type == .file {
                var fromThisEntry: UInt64 = 0
                let declared = entry.uncompressedSize
                _ = try archive.extract(entry, bufferSize: 1 << 20, skipCRC32: true, consumer: { chunk in
                    fromThisEntry += UInt64(chunk.count); expandedForReal += UInt64(chunk.count)
                    guard fromThisEntry <= declared else {
                        throw NSError(domain: "WolkaraForever.AddOns", code: 4, userInfo: [NSLocalizedDescriptionKey: "The ZIP archive expands past its declared size."])
                    }
                    guard expandedForReal <= budget else {
                        throw NSError(domain: "WolkaraForever.AddOns", code: 5, userInfo: [NSLocalizedDescriptionKey: TooLargeForSpace(expandedForReal, budget)])
                    }
                })
            }
            try manager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
            for entry in entries {
                // The library's own writer is kept for the second pass, so the entry's
                // attributes and its checksum are handled exactly as before.
                let checksum = try archive.extract(entry, to: directoryURL.appendingPathComponent(entry.path))
                guard checksum == entry.checksum else {
                    throw NSError(domain: "WolkaraForever.AddOns", code: 2,
                                  userInfo: [NSLocalizedDescriptionKey: "The ZIP archive failed its integrity check."])
                }
            }
            return true
        } catch let caught {
            try? manager.removeItem(at: directoryURL)
            output?.pointee = caught as NSError
            return false
        }
    }
}
