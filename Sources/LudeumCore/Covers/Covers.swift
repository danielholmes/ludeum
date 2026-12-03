import CryptoKit
import Foundation
import GRDB
import ImageIO
import UniformTypeIdentifiers

public enum CoverError: Error, Equatable {
    case notAnImage
}

/// A journal-owned Cover after normalising: JPEG at quality 0.9, at most 1,200 px on its long edge.
public struct NormalisedCover: Sendable, Equatable {
    public let jpeg: Data
    public let width: Int
    public let height: Int
    public let sha256: String
}

public enum CoverImage {
    public static let maxLongEdge = 1_200

    /// Decodes anything macOS can (PNG, HEIC, WebP, …), shrinks it to fit a 1,200 px long edge
    /// (never enlarging it) and re-encodes it as JPEG at quality 0.9.
    public static func normalise(_ data: Data) throws -> NormalisedCover {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(source) > 0,
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let pixelWidth = properties[kCGImagePropertyPixelWidth] as? Int,
            let pixelHeight = properties[kCGImagePropertyPixelHeight] as? Int
        else { throw CoverError.notAnImage }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: min(maxLongEdge, max(pixelWidth, pixelHeight)),
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { throw CoverError.notAnImage }
        let jpeg = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(jpeg, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw CoverError.notAnImage
        }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw CoverError.notAnImage }
        let bytes = jpeg as Data
        return NormalisedCover(
            jpeg: bytes, width: image.width, height: image.height,
            sha256: SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined())
    }
}

extension LudeumStore {
    /// The Cover I uploaded for a Game, if any.
    public func uploadedCover(_ game: GameID) throws -> NormalisedCover? {
        try db.read { db in
            try Row.fetchOne(db, sql: "SELECT * FROM cover WHERE gameId = ?", arguments: [game]).map { row in
                NormalisedCover(jpeg: row["jpeg"], width: row["width"], height: row["height"], sha256: row["sha256"])
            }
        }
    }

    /// Stores (or replaces) a Game's uploaded Cover.
    public func storeCover(_ game: GameID, _ cover: NormalisedCover) throws {
        try db.write { db in
            try db.execute(
                sql: """
                    INSERT INTO cover (gameId, jpeg, width, height, sha256) VALUES (?, ?, ?, ?, ?)
                    ON CONFLICT (gameId) DO UPDATE SET
                        jpeg = excluded.jpeg, width = excluded.width, height = excluded.height, sha256 = excluded.sha256
                    """,
                arguments: [game, cover.jpeg, cover.width, cover.height, cover.sha256])
        }
    }

    public func deleteCover(_ game: GameID) throws {
        try db.write { db in try db.execute(sql: "DELETE FROM cover WHERE gameId = ?", arguments: [game]) }
    }

    /// What a Game's Box art is looked up by, by title: its Platform, its names (the one shown, then IGDB's, then its
    /// own) and its Copies' Regions, Gone ones and its ROMs' included, as the box is the one I had.
    func boxArtLookup(_ game: GameID) throws -> BoxArtLookup {
        try db.read { db in
            let row = try Row.fetchOne(
                db, sql: "SELECT platformId, name, nameOverride, igdbName FROM game WHERE id = ?", arguments: [game])!
            let regions = try String?.fetchAll(
                db, sql: "SELECT regions FROM copy WHERE gameId = ? UNION ALL SELECT regions FROM rom WHERE gameId = ?",
                arguments: [game, game]
            ).flatMap(Regions.decode)
            return BoxArtLookup(platform: row["platformId"], titles: Self.titles(row), regions: ROMName.regions(named: regions) ?? [])
        }
    }

    /// What every Game is found in LaunchBox by for its LaunchBox players' score, as its Box art is but for Regions: its names,
    /// then IGDB's alternative names for it, near IGDB's release year, both from `facts` (by IGDB game id), with its
    /// Original from them to borrow from, unless it's set to Own scores only.
    public func launchBoxLookups(facts: [Int64: GameFacts]) throws -> [GameID: LaunchBoxLookup] {
        try db.read { db in
            var lookups: [GameID: LaunchBoxLookup] = [:]
            let sql = "SELECT id, platformId, name, nameOverride, igdbName, igdbGameId, ownScoresOnly FROM game"
            for row in try Row.fetchAll(db, sql: sql) {
                let f = (row["igdbGameId"] as Int64?).flatMap { facts[$0] }
                lookups[row["id"]] = LaunchBoxLookup(
                    platform: row["platformId"], titles: Self.titles(row), alternatives: f?.alternativeNames ?? [],
                    year: f?.releaseYear, original: row["ownScoresOnly"] ? nil : f?.original)
            }
            return lookups
        }
    }

    /// One Game's `launchBoxLookups`, with its IGDB `facts`.
    public func launchBoxLookup(_ game: GameID, facts: GameFacts) throws -> LaunchBoxLookup {
        let row = try boxArtLookup(game)
        return LaunchBoxLookup(
            platform: row.platform, titles: row.titles, alternatives: facts.alternativeNames, year: facts.releaseYear,
            original: try self.game(game).ownScoresOnly ? nil : facts.original)
    }

    /// A Game's names, each once: the one shown, then IGDB's, then its own.
    private static func titles(_ row: Row) -> [String] {
        var titles: [String] = []
        for title in [row["nameOverride"], row["igdbName"], row["name"]] as [String?] {
            if let title, !titles.contains(title) { titles.append(title) }
        }
        return titles
    }
}

/// What a Game's Box art is looked up by, by title (`LudeumStore.boxArtLookup`).
struct BoxArtLookup {
    let platform: Int64
    let titles: [String]
    let regions: Set<NameRegion>

    /// The same lookup by other names.
    func titled(_ titles: [String]) -> BoxArtLookup { BoxArtLookup(platform: platform, titles: titles, regions: regions) }
}

/// What a Game shows as its Cover.
public enum CoverSource: Sendable, Equatable {
    case upload(NormalisedCover)
    /// The LaunchBox Games Database's Box art in the cache, by its file name there.
    case launchBox(URL, file: String)
    /// IGDB's Cover art in the cache.
    case igdb(URL, imageID: String)
    case placeholder
}

/// A Game's Cover: my upload, else LaunchBox's Box art, else the Cover of the first Bundle that contains it, else IGDB's
/// Cover art, else a placeholder. Everything but uploads lives in the cache, downloaded the first time it's shown.
public struct Covers: Sendable {
    let journal: LudeumStore
    let igdb: IGDBClient?
    let launchBox: LaunchBoxGamesDB?

    /// Without a client (no cache, no credentials) its source is skipped.
    public init(journal: LudeumStore, igdb: IGDBClient?, launchBox: LaunchBoxGamesDB?) {
        self.journal = journal
        self.igdb = igdb
        self.launchBox = launchBox
    }

    /// The Cover to show, downloading it on demand. A failed download throws rather than falling
    /// down the order, so a Game never flickers between sources.
    public func cover(for game: GameID) async throws -> CoverSource {
        if let upload = try journal.uploadedCover(game) { return .upload(upload) }
        // By the Game's own names, else by IGDB's alternative names for it: they reach further (Commander Keen in
        // Invasion of the Vorticons: Marooned on Mars is `Commander Keen 1 - Marooned on Mars`), but can be a working
        // title another game has (Command & Conquer: Renegade was Commando).
        if let found = try await byNamesThenAlternatives(
            game,
            { lookup, record in
                try await launchBoxBoxArt(lookup, year: record?.releaseYear)
            })
        {
            return found
        }
        // A Game a Bundle contains, with no Box art, shows the first Bundle's Cover: the box it came in.
        if let bundle = try journal.bundles(containing: game).first {
            let cover = try await cover(for: bundle.id)
            if cover != .placeholder { return cover }
        }
        return try await coverArt(for: game) ?? .placeholder
    }

    /// IGDB's Cover art for the Game, whatever its Cover is: nil for a Game not linked to IGDB, or whose IGDB game has
    /// none.
    public func coverArt(for game: GameID) async throws -> CoverSource? {
        guard let igdb, let id = try journal.game(game).igdbGameId.map(Int.init), let imageID = try await igdb.coverImageID(game: id)
        else { return nil }
        return .igdb(try await igdb.cover(imageID: imageID), imageID: imageID)
    }

    /// LaunchBox's Screenshots for the Game, title screens first, by their file names there: all of the one game matched,
    /// found as its Box art is, by the Game's names, else IGDB's alternative names; but not those that are the same
    /// Screenshot as one of `igdbScreenshots` (IGDB's image ids), as the two often have the same ones. Telling them apart downloads
    /// each of LaunchBox's and IGDB's originals, so there's nothing to download without IGDB's. One that can't be
    /// downloaded, or is blank, is kept (`ScreenshotFingerprint`).
    public func launchBoxScreenshots(for game: GameID, besides igdbScreenshots: [String] = []) async throws -> [String] {
        guard let launchBox else { return [] }
        let found =
            try await byNamesThenAlternatives(game) { lookup, record -> [String]? in
                let found = try launchBox.screenshots(
                    platform: lookup.platform, titles: lookup.titles, regions: lookup.regions, year: record?.releaseYear)
                return found.isEmpty ? nil : found
            } ?? []
        guard !found.isEmpty, !igdbScreenshots.isEmpty, let igdb else { return found }
        async let igdbPrints = Self.fingerprints(igdbScreenshots) { try await igdb.screenshot(imageID: $0, original: true) }
        let launchBoxPrints = await Self.fingerprints(found) { try await launchBox.image($0) }
        return ScreenshotFingerprint.unmatched(Array(zip(found, launchBoxPrints)), by: await igdbPrints.compactMap { $0 })
    }

    /// The fingerprint of each image, in order, downloaded by `file` all at once: nil for one that can't be downloaded
    /// or is blank.
    private static func fingerprints(
        _ images: [String], _ file: @escaping @Sendable (String) async throws -> URL
    ) async -> [ScreenshotFingerprint?] {
        await withTaskGroup(of: (Int, ScreenshotFingerprint?).self) { group in
            for (index, image) in images.enumerated() {
                group.addTask { (index, (try? await file(image)).flatMap { ScreenshotFingerprint(contentsOf: $0) }) }
            }
            var prints = [ScreenshotFingerprint?](repeating: nil, count: images.count)
            for await (index, print) in group { prints[index] = print }
            return prints
        }
    }

    /// One of LaunchBox's Screenshots, by its file name there, downloaded the first time: nil when LaunchBox isn't to
    /// hand (no cache).
    public func launchBoxScreenshot(_ file: String) async throws -> URL? {
        try await launchBox?.image(file)
    }

    /// What `find` finds by the Game's names, else by IGDB's alternative names for it: how its Box art and Screenshots
    /// are found.
    private func byNamesThenAlternatives<Found>(
        _ game: GameID, _ find: (BoxArtLookup, IGDBGame?) async throws -> Found?
    ) async throws -> Found? {
        let lookup = try journal.boxArtLookup(game)
        let record = try await igdbGame(game)
        for lookup in [lookup, byAlternatives(lookup, record)].compactMap({ $0 }) {
            if let found = try await find(lookup, record) { return found }
        }
        return nil
    }

    /// The lookup by IGDB's alternative names for the Game that aren't among its own, or nil when there are none.
    private func byAlternatives(_ lookup: BoxArtLookup, _ record: IGDBGame?) -> BoxArtLookup? {
        let alternatives = (record?.alternativeNames ?? []).filter { !lookup.titles.contains($0) }
        return alternatives.isEmpty ? nil : lookup.titled(alternatives)
    }

    /// A title match on `lookup` in LaunchBox: for its Copies' Regions (its ROMs' included),
    /// preferring the game released closest to IGDB's `year` for it, which picks the right one of games of the same name
    /// (Doom in 1993 or 2016).
    private func launchBoxBoxArt(_ lookup: BoxArtLookup, year: Int?) async throws -> CoverSource? {
        guard let launchBox,
            let file = try launchBox.boxart(platform: lookup.platform, titles: lookup.titles, regions: lookup.regions, year: year)
        else { return nil }
        return .launchBox(try await launchBox.image(file), file: file)
    }

    /// The Game's IGDB record, from the cache (fetched if it isn't there yet), or nil for a Game not linked to IGDB. One
    /// that can't be fetched is nil too: it only refines the lookup, and IGDB's Cover art, further down, says why.
    private func igdbGame(_ game: GameID) async throws -> IGDBGame? {
        guard let igdb, let id = try journal.game(game).igdbGameId.map(Int.init) else { return nil }
        return try? await igdb.cachedGame(id: id)
    }

    /// Uploads win over everything, on any Game.
    public func upload(_ image: Data, for game: GameID) throws {
        try journal.storeCover(game, try CoverImage.normalise(image))
    }

    /// Removing an upload falls back down the order.
    public func remove(for game: GameID) throws {
        try journal.deleteCover(game)
    }
}
