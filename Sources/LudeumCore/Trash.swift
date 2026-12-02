import Foundation

/// Sending a file or folder to the Trash. One Dropbox keeps online only, or a folder holding one, can't go there (macOS
/// says the volume has no Trash), so a cloud item that can't is deleted in Dropbox instead, which keeps it recoverable on
/// dropbox.com for a while. One whose access list (`com.apple.macl`) names another app, as the files DuckStation writes
/// do, can't go there from Dropbox either (macOS says Ludeum hasn't permission), though it can be moved: so it's moved out
/// of Dropbox and sent to the Trash from there, under its own name, or put back if that fails too, the error then saying
/// why the Trash refused it (or where it's been left, should it not go back). Anything else that can't go to the Trash
/// stays, and the error says why.
public enum Trash {
    public static func move(_ item: URL) throws {
        try move(
            item, trash: { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) },
            remove: { try FileManager.default.removeItem(at: $0) }, isCloud: isCloud)
    }

    /// `outsideFolder` makes the name of a folder out of the cloud folder, not there yet, that an item the Trash refuses
    /// there is moved to.
    static func move(
        _ item: URL, trash: (URL) throws -> Void, remove: (URL) throws -> Void, isCloud: (URL) -> Bool,
        outsideFolder: () -> URL = {
            FileManager.default.temporaryDirectory.appending(path: "Ludeum Trash \(UUID().uuidString)")
        }
    ) throws {
        do {
            try trash(item)
        } catch let error as CocoaError where error.code == .featureUnsupported && isCloud(item) {
            try remove(item)
        } catch let error as CocoaError where error.code == .fileWriteNoPermission && isCloud(item) {
            try trashFromOutside(item, folder: outsideFolder(), trash: trash, refusal: error)
        }
    }

    /// Moves it into `folder`, sends it to the Trash from there, and puts it back if the Trash won't take it. Should it
    /// not move, `refusal`, why the Trash wouldn't take it where it was, says why.
    private static func trashFromOutside(_ item: URL, folder: URL, trash: (URL) throws -> Void, refusal: CocoaError) throws {
        let files = FileManager.default
        // Only once it's empty: should it fail to go back, it's still here.
        defer {
            if (try? files.contentsOfDirectory(atPath: folder.path(percentEncoded: false)))?.isEmpty == true {
                try? files.removeItem(at: folder)
            }
        }
        let moved = folder.appending(path: item.lastPathComponent)
        do {
            try files.createDirectory(at: folder, withIntermediateDirectories: true)
            try files.moveItem(at: item, to: moved)
        } catch {
            throw refusal
        }
        do {
            try trash(moved)
        } catch {
            do {
                try files.moveItem(at: moved, to: item)
            } catch {
                throw CocoaError(
                    .fileWriteUnknown,
                    userInfo: [
                        NSLocalizedDescriptionKey:
                            "“\(item.lastPathComponent)” couldn’t go to the Trash, nor back where it was: it’s in \(folder.path(percentEncoded: false))"
                    ])
            }
            throw error
        }
    }

    /// Whether it's in a cloud folder (Dropbox, iCloud).
    static func isCloud(_ item: URL) -> Bool {
        (try? item.resourceValues(forKeys: [.isUbiquitousItemKey]).isUbiquitousItem) == true
    }
}
