import Foundation
import Testing

@testable import LudeumCore

/// Sending to the Trash: a cloud item macOS won't trash (Dropbox keeps it online only) is deleted in Dropbox instead.
@Suite struct TrashTests {
    let item = URL(fileURLWithPath: "/ROMs/PSP/Tomb Raider - Anniversary (USA).7z")
    let unsupported = CocoaError(.featureUnsupported)

    @Test func itGoesToTheTrashWhenItCan() throws {
        var trashed: [URL] = []
        var removed: [URL] = []
        try Trash.move(item, trash: { trashed.append($0) }, remove: { removed.append($0) }, isCloud: { _ in true })
        #expect(trashed == [item])
        #expect(removed.isEmpty)
    }

    @Test func aCloudItemTheTrashWontTakeIsDeleted() throws {
        var removed: [URL] = []
        try Trash.move(item, trash: { _ in throw unsupported }, remove: { removed.append($0) }, isCloud: { _ in true })
        #expect(removed == [item])
    }

    @Test func anItemOnAVolumeWithNoTrashStays() {
        var removed: [URL] = []
        #expect(throws: CocoaError.self) {
            try Trash.move(item, trash: { _ in throw unsupported }, remove: { removed.append($0) }, isCloud: { _ in false })
        }
        #expect(removed.isEmpty)
    }

    @Test func anyOtherFailureStays() {
        var removed: [URL] = []
        #expect(throws: CocoaError.self) {
            try Trash.move(
                item, trash: { _ in throw CocoaError(.fileWriteUnknown) }, remove: { removed.append($0) },
                isCloud: { _ in true })
        }
        #expect(removed.isEmpty)
    }
}

/// A file in Dropbox that names another app in its access list (`com.apple.macl`, as DuckStation's Save states do) can't
/// go to the Trash from there, macOS says for want of permission, yet it can be moved out and trashed: so it is.
@Suite struct TrashOutsideTests {
    let root: URL
    let cloud: URL
    let outside: URL
    let item: URL

    init() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "TrashOutsideTests-\(UUID().uuidString)")
        cloud = root.appending(path: "Dropbox/Save States")
        outside = root.appending(path: "outside")
        try FileManager.default.createDirectory(at: cloud, withIntermediateDirectories: true)
        item = cloud.appending(path: "SLUS-00923_1.bak")
        try Data("state".utf8).write(to: item)
    }

    /// What's in the folder.
    func names(_ folder: URL) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? []).sorted()
    }

    func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) }

    func isIn(_ folder: URL) -> (URL) -> Bool {
        { $0.path(percentEncoded: false).hasPrefix(folder.path(percentEncoded: false)) }
    }

    /// The Trash refuses it where it is, and takes it from anywhere else, as it would.
    func refusedInTheCloud(_ trashed: @escaping (URL) -> Void) -> (URL) throws -> Void {
        { url in
            if isIn(cloud)(url) { throw CocoaError(.fileWriteNoPermission) }
            trashed(url)
            try FileManager.default.removeItem(at: url)
        }
    }

    @Test func aCloudItemTheTrashRefusesIsTrashedFromOutsideTheCloudFolderUnderItsOwnName() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var trashed: [URL] = []
        var removed: [URL] = []
        try Trash.move(
            item, trash: refusedInTheCloud { trashed.append($0) }, remove: { removed.append($0) },
            isCloud: { _ in true }, outsideFolder: { outside })
        #expect(trashed.map(\.lastPathComponent) == ["SLUS-00923_1.bak"])
        #expect(trashed.allSatisfy(isIn(outside)))
        #expect(removed.isEmpty)
        #expect(names(cloud).isEmpty)
        // Nothing's left behind where it was moved to.
        #expect(!exists(outside))
    }

    @Test func itsBackWhereItWasWhenTheTrashWontTakeItFromOutsideEither() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        #expect(throws: CocoaError(.fileWriteUnknown)) {
            try Trash.move(
                item,
                trash: { url in throw CocoaError(isIn(cloud)(url) ? .fileWriteNoPermission : .fileWriteUnknown) },
                remove: { _ in }, isCloud: { _ in true }, outsideFolder: { outside })
        }
        #expect(names(cloud) == ["SLUS-00923_1.bak"])
        #expect(try Data(contentsOf: item) == Data("state".utf8))
        #expect(!exists(outside))
    }

    @Test func whenItWontMoveOutTheErrorIsWhyTheTrashRefusedIt() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        // A folder can't be made inside a file.
        let unmakeable = item.appending(path: "outside")
        #expect(throws: CocoaError(.fileWriteNoPermission)) {
            try Trash.move(
                item, trash: refusedInTheCloud { _ in }, remove: { _ in }, isCloud: { _ in true },
                outsideFolder: { unmakeable })
        }
        #expect(names(cloud) == ["SLUS-00923_1.bak"])
    }

    @Test func whenItWontGoBackTheErrorSaysWhereItIs() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var error: (any Error)?
        do {
            try Trash.move(
                item,
                trash: { url in
                    if isIn(cloud)(url) { throw CocoaError(.fileWriteNoPermission) }
                    // Where it was is gone, so it can't go back.
                    try FileManager.default.removeItem(at: cloud)
                    throw CocoaError(.fileWriteUnknown)
                }, remove: { _ in }, isCloud: { _ in true }, outsideFolder: { outside })
        } catch let thrown {
            error = thrown
        }
        #expect(names(outside) == ["SLUS-00923_1.bak"])
        #expect(error?.localizedDescription.contains(outside.path(percentEncoded: false)) == true)
    }

    @Test func anItemNotInTheCloudTheTrashRefusesStays() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var trashed: [URL] = []
        #expect(throws: CocoaError.self) {
            try Trash.move(
                item, trash: refusedInTheCloud { trashed.append($0) }, remove: { _ in }, isCloud: { _ in false },
                outsideFolder: { outside })
        }
        #expect(trashed.isEmpty)
        #expect(names(cloud) == ["SLUS-00923_1.bak"])
        #expect(!exists(outside))
    }
}
