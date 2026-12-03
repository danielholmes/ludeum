import Foundation
import GRDB

/// The LaunchBox Games Database: retail box scans for nearly every Platform, and Screenshots: the source of every Game's
/// Box art, and of its LaunchBox players' score. The whole database is one dump, `Metadata.zip` (about 110 MB, 575 MB
/// unzipped), made daily. It's read at most every 30 days, by the launch refresh, downloaded to a file and streamed out of
/// the zip without unpacking it, and only what finds a Game's images and score is kept, in the cache: each game on a
/// Platform `platforms` maps, with its year, community rating, names and their title keys, and its Box - Front and
/// Screenshot images (about 73 MB). Images come from `images.launchbox-app.com` by file name, downloaded the first time
/// one's shown.
public final class LaunchBoxGamesDB: Sendable {
    let cache: CacheStore
    let transport: HTTPTransport

    /// How long a dump is kept before the launch refresh reads LaunchBox's again.
    static let maxAge: TimeInterval = 30 * 86_400
    /// How long after a dump couldn't be downloaded or read before it's tried again, rather than at every launch.
    static let retryAfter: TimeInterval = 86_400
    static let dumpURL = URL(string: "https://gamesdb.launchbox-app.com/Metadata.zip")!
    /// The cache entry whose `fetched_at` says when the dump was last read. Its number goes up whenever what's kept of a
    /// dump changes, so the next launch reads it again rather than wait for it to be 30 days old.
    static let readKey = "launchbox:metadata:3"
    /// The cache entry whose `fetched_at` says when a dump last couldn't be downloaded or read.
    static let failedKey = "launchbox:failed"

    public init(cache: CacheStore, transport: HTTPTransport = URLSessionTransport()) {
        self.cache = cache
        self.transport = transport
    }

    /// True when no dump has been read, or the last was read more than 30 days ago, unless one couldn't be downloaded or
    /// read in the last day.
    public func isStale() throws -> Bool {
        let entries = try cache.entries([Self.readKey, Self.failedKey])
        let now = cache.clock.now()
        if let failed = entries[Self.failedKey], now.timeIntervalSince(failed.fetchedAt) < Self.retryAfter { return false }
        guard let read = entries[Self.readKey] else { return true }
        return now.timeIntervalSince(read.fetchedAt) > Self.maxAge
    }

    /// When what's kept was read: nil before any dump has been. A new date means a new dump, whose games may score
    /// differently.
    public func readAt() throws -> Date? {
        try cache.entries([Self.readKey])[Self.readKey]?.fetchedAt
    }

    /// Downloads the dump and replaces what's kept of the last one. One that can't be downloaded or read throws
    /// `LaunchBoxDumpError` and leaves the last one in place, to be tried again a day later.
    public func refresh() async throws {
        let zip = FileManager.default.temporaryDirectory.appending(path: "ludeum-launchbox-\(UUID().uuidString).zip")
        defer { try? FileManager.default.removeItem(at: zip) }
        do {
            let response: HTTPURLResponse
            do {
                response = try await transport.download(URLRequest(url: Self.dumpURL), to: zip)
            } catch let error as URLError where error.code == .cancelled {
                throw CancellationError()
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                throw LaunchBoxDumpError.notDownloaded(error.localizedDescription)
            }
            guard response.statusCode == 200 else { throw LaunchBoxDumpError.notDownloaded("HTTP \(response.statusCode)") }
            try cache.replaceLaunchBox(try LaunchBoxDump.read(zip: zip))
        } catch {
            try? cache.store([Self.failedKey: Data()])
            throw error
        }
    }

    /// The launch warning about a dump that couldn't be downloaded or read: what went wrong, and what Box art shows until
    /// one is read: the last dump kept, when there is one (with when it was read, unless what's kept has changed since),
    /// else what it would without LaunchBox.
    public func warning(_ error: LaunchBoxDumpError) -> (title: String, message: String) {
        let meanwhile: String
        if (try? cache.hasLaunchBoxGames()) == false {
            meanwhile = "Until one is read, a Game LaunchBox would have a box for shows what it would without LaunchBox."
        } else if let read = try? cache.entries([Self.readKey])[Self.readKey]?.fetchedAt {
            meanwhile = "Box art from LaunchBox keeps using the one read on \(read.formatted(date: .long, time: .omitted))."
        } else {
            meanwhile = "Box art from LaunchBox keeps using the last one read."
        }
        return (
            "LaunchBox's games database couldn't be updated",
            [error.description, meanwhile, "It's tried again tomorrow."].joined(separator: "\n\n")
        )
    }

    /// The file name of a game's Box - Front, matched by title on the Platform (`TitleKey`), each of `titles` in turn, by
    /// title key, then by loose title key. Of several, a game's own name beats another's alternate name, then the game
    /// released closest to `year` is preferred (one with no year last), then the box for `regions`, else North
    /// America's, the World's, one with no region, Europe's, Japan's; then the shortest name, then the first in the dump.
    /// Nil when nothing matches, before any dump has been read, or for a Platform LaunchBox has none for.
    public func boxart(platform: Int64, titles: [String], regions: Set<NameRegion>, year: Int?) throws -> String? {
        guard let platforms = Self.platforms[platform] else { return nil }
        let regionOrder = Self.regionOrder(regions)
        let boxes = try images(of: [.boxFront], platforms: platforms, titles: titles)
        return boxes.min { a, b in
            func rank(_ box: LaunchBoxImage) -> (Int, Int, Int, Int, Int) {
                (
                    box.own ? 0 : 1, Self.yearsApart(box.year, from: year),
                    regionOrder.firstIndex { $0.contains(box.region) } ?? regionOrder.count, box.nameLength, box.position
                )
            }
            return rank(a) < rank(b)
        }?.fileName
    }

    /// The file names of a game's Screenshots: one title screen, then every gameplay shot, of the one game matched by
    /// title as for its Box art: its own name beats another's alternate name, then the game released closest to `year`
    /// is preferred, then the shortest name, then the lowest LaunchBox id. LaunchBox has a title screen for each region
    /// a game came out in, and the one shown is the one for `regions`, else Australia's, the World's, the US's, the
    /// UK's, Europe's, one with no region, any other's (`titleScreenOrder`), then the first in the dump. Empty when
    /// nothing matches.
    public func screenshots(platform: Int64, titles: [String], regions: Set<NameRegion>, year: Int?) throws -> [String] {
        guard let platforms = Self.platforms[platform] else { return [] }
        let shots = try images(of: LaunchBoxImageType.screenshots, platforms: platforms, titles: titles)
        guard let best = shots.min(by: { Self.rank($0.match, year) < Self.rank($1.match, year) }) else { return [] }
        let its = shots.filter { $0.gameID == best.gameID }
        let ownRegions = Self.ownTitleScreenRegions(regions)
        let titleScreen = its.filter { $0.type == .titleScreen }.min { a, b in
            func rank(_ shot: LaunchBoxImage) -> (Int, Int, Int) {
                (
                    ownRegions.contains(shot.region) ? 0 : 1,
                    Self.titleScreenOrder.firstIndex { $0.contains(shot.region) } ?? Self.titleScreenOrder.count, shot.position
                )
            }
            return rank(a) < rank(b)
        }
        var shown: [LaunchBoxImage] = []
        if let titleScreen { shown.append(titleScreen) }
        shown += its.filter { $0.type == .gameplay }.sorted { $0.position < $1.position }
        var seen: Set<String> = []
        return shown.filter { seen.insert($0.fileName).inserted }.map(\.fileName)
    }

    /// LaunchBox's community rating for each of `games`, its LaunchBox players' score: that of the
    /// one game matched by title as for its Screenshots, by the Game's names, else (only once they match nothing) IGDB's
    /// alternative names for it. A Game whose game has no ratings, or that matches nothing, is absent, unless it borrows
    /// its Original's (`CommunityScore.shown`): that of the one game the Original's name finds on the Platforms IGDB has
    /// it on (the Game's own when IGDB names none LaunchBox has), the one released nearest the Original's year, then the shortest
    /// name, then the most rated.
    public func playerScores(_ games: [GameID: LaunchBoxLookup]) throws -> [GameID: CommunityScore] {
        try cache.db.read { db in
            var scores: [GameID: CommunityScore] = [:]
            for (game, lookup) in games {
                var own: CommunityScore?
                for titles in [lookup.titles, lookup.alternatives] where !titles.isEmpty {
                    let found = try Self.matches(db, platforms: Self.platforms[lookup.platform] ?? [], titles: titles)
                    guard let best = found.min(by: { Self.rank($0, lookup.year) < Self.rank($1, lookup.year) }) else { continue }
                    own = best.score
                    break
                }
                var originals: CommunityScore?
                // Looked for only when it could be borrowed.
                if let original = lookup.original, (own?.count ?? 0) < CommunityScore.reliableCount {
                    var platforms = original.platforms.flatMap { Self.platforms[$0] ?? [] }
                    if platforms.isEmpty { platforms = Self.platforms[lookup.platform] ?? [] }
                    originals = try Self.matches(db, platforms: platforms, titles: [original.name])
                        .min { a, b in
                            func rank(_ match: LaunchBoxGameMatch) -> (Int, Int, Int, Int, Int) {
                                let (byOwnName, years, length, id) = Self.rank(match, original.releaseYear)
                                return (byOwnName, years, length, -match.ratingCount, id)
                            }
                            return rank(a) < rank(b)
                        }?.score
                }
                scores[game] = .shown(own: own, originals: originals, named: lookup.original?.name ?? "")
            }
            return scores
        }
    }

    /// The order the one game matched by title is picked in: a game's own name beats another's alternate name, then the
    /// game released closest to `year`, then the shortest name, then the lowest LaunchBox id.
    static func rank(_ match: LaunchBoxGameMatch, _ year: Int?) -> (Int, Int, Int, Int) {
        (match.own ? 0 : 1, yearsApart(match.year, from: year), match.nameLength, match.gameID)
    }

    /// How many years a game released in `released` is from `year`, for ranking: a regional release or a port can be a
    /// year or two from IGDB's year for the Game, and a reboot of the same name many. A game with no year comes after any
    /// that has one; with no `year`, every game is as near as any other.
    static func yearsApart(_ released: Int?, from year: Int?) -> Int {
        guard let year else { return 0 }
        guard let released else { return Int.max }
        return abs(released - year)
    }

    /// Every image of `types` of the games on `platforms` that the first title to match any finds: each of `titles` in
    /// turn (then spelled out), by title key, then by loose title key.
    private func images(of types: [LaunchBoxImageType], platforms: [String], titles: [String]) throws -> [LaunchBoxImage] {
        for (tier, key) in Self.keys(titles) {
            let found = try cache.launchBoxImages(types, tier, key, platforms: platforms)
            if !found.isEmpty { return found }
        }
        return []
    }

    /// The games on `platforms` that the first title to match any finds, tried in the order `images` tries them.
    private static func matches(_ db: Database, platforms: [String], titles: [String]) throws -> [LaunchBoxGameMatch] {
        for (tier, key) in keys(titles) {
            let found = try CacheStore.launchBoxGames(db, tier, key, platforms: platforms)
            if !found.isEmpty { return found }
        }
        return []
    }

    /// The title keys a Game's `titles` are looked for by, in turn: each title (then each spelled out) by title key, then
    /// all again by loose title key.
    private static func keys(_ titles: [String]) -> [(TitleKey, String)] {
        let spelled = titles.map(TitleKey.spelledOut).filter { !titles.contains($0) }
        return TitleKey.allCases.flatMap { tier in (titles + spelled).map { (tier, tier.of($0)) } }.filter { !$0.1.isEmpty }
    }

    /// An image by its file name, from the cache or downloaded the first time.
    public func image(_ fileName: String) async throws -> URL {
        try await cache.image(at: "launchbox/\(fileName)") {
            let url = URL(string: "https://images.launchbox-app.com")!.appending(path: fileName)
            let (data, response) = try await transport.send(URLRequest(url: url))
            guard response.statusCode == 200 else { throw HTTPStatusError(status: response.statusCode, url: url) }
            return data
        }
    }

    /// The regions a box can be for, best first: `own`'s, then North America's, the World's, none, Europe's, Japan's,
    /// Korea's, each by LaunchBox's `names` for it.
    static func regionOrder(_ own: Set<NameRegion>) -> [Set<String?>] {
        let preferred: [NameRegion] = [.usa, .europe, .japan, .korea]
        return preferred.filter(own.contains).map(names)
            + [names(.usa), ["World"], [nil], names(.europe), names(.japan), names(.korea)]
    }

    /// The regions a title screen can be for after a Game's own, best first: Australia's (and Oceania's), the World's,
    /// the US's, the UK's, Europe's, one with no region, which is often the English one; any other region's (Japan's,
    /// a European country's) comes after them all. Only one title screen shows, and these are the English ones.
    static let titleScreenOrder: [Set<String?>] = [
        ["Australia", "Oceania"], ["World"], names(.usa), ["United Kingdom"], ["Europe"], [nil],
    ]

    /// The regions a title screen for a Game's own Regions can be for: LaunchBox's `names` for each, but for Europe
    /// only the English-speaking ones (Europe's, the UK's, Australia's, Oceania's): a (Europe) ROM's title screen is
    /// English, while a German or French one is that country's own release, in its language.
    static func ownTitleScreenRegions(_ own: Set<NameRegion>) -> Set<String?> {
        own.reduce(into: []) { regions, region in
            regions.formUnion(region == .europe ? ["Europe", "United Kingdom", "Australia", "Oceania"] : names(region))
        }
    }

    /// LaunchBox's names for a ROM's region: it names countries as well as regions; a European country counts as
    /// Europe, as do Australia and Oceania, which get PAL releases.
    static func names(_ region: NameRegion) -> Set<String?> {
        switch region {
        case .usa: ["North America", "United States", "Canada"]
        case .europe:
            [
                "Europe", "United Kingdom", "Germany", "France", "Spain", "Italy", "The Netherlands", "Sweden",
                "Finland", "Norway", "Greece", "Russia", "Australia", "Oceania",
            ]
        case .japan: ["Japan"]
        case .korea: ["Korea"]
        }
    }

    /// LaunchBox's platforms for each IGDB platform it has games for. IGDB splits some it doesn't (the Famicom and NES,
    /// the Super Famicom and SNES, the DSi and DS, the New 3DS and 3DS), and LaunchBox splits some IGDB doesn't
    /// (Windows 3.x, MSX2+, PSP minis). PC looks in MS-DOS too, where LaunchBox files the games IGDB has as PC ones from
    /// before Windows 95: its Windows Syndicate is only 2012's reboot, and its Windows Descent 2014's re-release.
    static let platforms: [Int64: [String]] = [
        3: ["Linux"], 4: ["Nintendo 64"], 5: ["Nintendo Wii"], 6: ["Windows", "Windows 3.X", "MS-DOS"], 7: ["Sony Playstation"],
        8: ["Sony Playstation 2"], 9: ["Sony Playstation 3"], 11: ["Microsoft Xbox"], 12: ["Microsoft Xbox 360"],
        13: ["MS-DOS"], 14: ["Apple Mac OS"], 15: ["Commodore 64", "Commodore 128", "Commodore MAX Machine"],
        16: ["Commodore Amiga"], 18: ["Nintendo Entertainment System"], 19: ["Super Nintendo Entertainment System"],
        20: ["Nintendo DS"], 21: ["Nintendo GameCube"], 22: ["Nintendo Game Boy Color"], 23: ["Sega Dreamcast"],
        24: ["Nintendo Game Boy Advance"], 25: ["Amstrad CPC"], 26: ["Sinclair ZX Spectrum"], 27: ["Microsoft MSX"],
        29: ["Sega Genesis"], 30: ["Sega 32X"], 32: ["Sega Saturn"], 33: ["Nintendo Game Boy"], 34: ["Android"],
        35: ["Sega Game Gear"], 37: ["Nintendo 3DS"], 38: ["Sony PSP", "Sony PSP Minis"], 39: ["Apple iOS"],
        41: ["Nintendo Wii U"], 42: ["Nokia N-Gage"], 44: ["Tapwave Zodiac"], 46: ["Sony Playstation Vita"],
        48: ["Sony Playstation 4"], 49: ["Microsoft Xbox One"], 50: ["3DO Interactive Multiplayer"],
        51: ["Nintendo Famicom Disk System"], 52: ["Arcade"], 53: ["Microsoft MSX2", "Microsoft MSX2+"], 57: ["WonderSwan"],
        58: ["Super Nintendo Entertainment System"], 59: ["Atari 2600"], 60: ["Atari 7800"], 61: ["Atari Lynx"],
        62: ["Atari Jaguar"], 63: ["Atari ST"], 64: ["Sega Master System"], 65: ["Atari 800", "Atari XEGS"],
        66: ["Atari 5200"], 67: ["Mattel Intellivision"], 68: ["ColecoVision"], 69: ["BBC Microcomputer System"],
        70: ["GCE Vectrex"], 71: ["Commodore VIC-20"], 72: ["Ouya"], 75: ["Apple II"], 77: ["Sharp X1"], 78: ["Sega CD"],
        79: ["SNK Neo Geo MVS"], 80: ["SNK Neo Geo AES"], 82: ["Web Browser"], 84: ["Sega SG-1000"],
        86: ["NEC TurboGrafx-16"], 87: ["Nintendo Virtual Boy"], 88: ["Magnavox Odyssey"], 90: ["Commodore PET"],
        91: ["Bally Astrocade"], 94: ["Commodore Plus 4"], 99: ["Nintendo Entertainment System"],
        114: ["Commodore Amiga CD32"], 115: ["Apple IIGS"], 116: ["Acorn Archimedes"], 117: ["Philips CD-i"],
        118: ["Fujitsu FM Towns Marty"], 119: ["SNK Neo Geo Pocket"], 120: ["SNK Neo Geo Pocket Color"],
        121: ["Sharp X68000"], 122: ["Nuon"], 123: ["WonderSwan Color"], 125: ["NEC PC-8801"], 126: ["Tandy TRS-80"],
        127: ["Fairchild Channel F"], 128: ["PC Engine SuperGrafx"], 129: ["Texas Instruments TI 99/4A"],
        130: ["Nintendo Switch"], 133: ["Magnavox Odyssey 2"], 134: ["Acorn Electron"], 136: ["SNK Neo Geo CD"],
        137: ["Nintendo 3DS"], 138: ["Interton VC 4000"], 149: ["NEC PC-9801"], 150: ["NEC TurboGrafx-CD"],
        151: ["TRS-80 Color Computer"], 152: ["Fujitsu FM-7"], 153: ["Dragon 32/64"], 158: ["Commodore CDTV"],
        159: ["Nintendo DS"], 166: ["Nintendo Pokemon Mini"], 167: ["Sony Playstation 5"],
        169: ["Microsoft Xbox Series X/S"], 236: ["Exidy Sorcerer"], 274: ["NEC PC-FX"], 306: ["Nintendo Satellaview"],
        307: ["Nintendo Game & Watch"], 339: ["Sega Pico"], 373: ["Sinclair ZX-81"], 376: ["Epoch Super Cassette Vision"],
        379: ["Tiger Game.com"], 380: ["Casio Loopy"], 407: ["Mattel HyperScan"], 408: ["Mega Duck"],
        410: ["Atari Jaguar CD"], 415: ["Watara Supervision"], 416: ["Nintendo 64DD"], 438: ["Arduboy"],
        439: ["VTech V.Smile"], 440: ["Sega Dreamcast VMU"], 441: ["Sony PocketStation"], 473: ["Emerson Arcadia 2001"],
        480: ["Funtech Super Acan"], 481: ["Tomy Tutor"], 482: ["Sega CD 32X"], 487: ["Pioneer LaserActive"],
        504: ["Uzebox"], 506: ["Amstrad GX4000"], 508: ["Nintendo Switch 2"],
    ]
}

/// The image types kept from a dump, each stored as its raw value; Screenshots in the order they're shown, title screens
/// first.
enum LaunchBoxImageType: Int, CaseIterable, Sendable {
    case boxFront, titleScreen, gameplay

    static let screenshots: [LaunchBoxImageType] = [.titleScreen, .gameplay]

    /// Its name in the dump.
    var name: String {
        switch self {
        case .boxFront: "Box - Front"
        case .titleScreen: "Screenshot - Game Title"
        case .gameplay: "Screenshot - Gameplay"
        }
    }

    init?(name: String) {
        guard let type = Self.allCases.first(where: { $0.name == name }) else { return nil }
        self = type
    }
}

/// One image a title key found.
struct LaunchBoxImage: Sendable {
    let gameID: Int
    let type: LaunchBoxImageType
    let fileName: String
    let region: String?
    /// Found by the game's own name, not an alternate one.
    let own: Bool
    let year: Int?
    /// The length of the name it was found by.
    let nameLength: Int
    /// Its place in the dump.
    let position: Int

    /// Its game, as found, for picking the one game of several (`LaunchBoxGamesDB.rank`).
    var match: LaunchBoxGameMatch {
        LaunchBoxGameMatch(gameID: gameID, own: own, year: year, nameLength: nameLength, rating: nil, ratingCount: 0)
    }
}

/// One game a title key found, with its community rating.
struct LaunchBoxGameMatch: Sendable {
    let gameID: Int
    /// Found by the game's own name, not an alternate one.
    let own: Bool
    let year: Int?
    /// The length of the name it was found by.
    let nameLength: Int
    /// 0–5, from `ratingCount` ratings.
    let rating: Double?
    let ratingCount: Int

    /// LaunchBox's players' score for it, its rating out of 100; nil with no ratings.
    var score: CommunityScore? {
        guard let rating, ratingCount > 0 else { return nil }
        return CommunityScore(score: rating * 20, count: ratingCount, source: .launchBox)
    }
}

/// What a Game is found in LaunchBox by, for its LaunchBox players' score: its Platform, its names (the one shown, IGDB's and its
/// own), IGDB's alternative names for it, tried only once its names find nothing, and IGDB's release year for it.
public struct LaunchBoxLookup: Sendable, Equatable {
    public let platform: Int64
    public let titles: [String]
    public let alternatives: [String]
    public let year: Int?
    /// Its Original, whose score it borrows when its own has too few ratings; nil with none, or for a Game set to Own
    /// scores only.
    public let original: Original?

    public init(platform: Int64, titles: [String], alternatives: [String] = [], year: Int? = nil, original: Original? = nil) {
        self.platform = platform
        self.titles = titles
        self.alternatives = alternatives.filter { !titles.contains($0) }
        self.year = year
        self.original = original
    }
}

/// What's kept of a dump: the games on the Platforms `LaunchBoxGamesDB.platforms` maps that have an image of a kept type,
/// each game's names and those images.
struct LaunchBoxDump: Sendable {
    struct Game: Sendable {
        let id: Int
        let platform: String
        let year: Int?
        /// Its community rating, 0–5, from `ratingCount` ratings: nil with none.
        var rating: Double? = nil
        var ratingCount: Int = 0
    }

    struct Name: Sendable {
        let gameID: Int
        let name: String
        let own: Bool
    }

    struct Image: Sendable {
        let gameID: Int
        let type: LaunchBoxImageType
        let region: String?
        let fileName: String
    }

    var games: [Game] = []
    var names: [Name] = []
    var images: [Image] = []

    /// `Metadata.xml`, streamed out of the zip by the system's `unzip`, so the 575 MB is never written out.
    static func read(zip: URL) throws -> LaunchBoxDump {
        let unzip = Process()
        unzip.executableURL = URL(filePath: "/usr/bin/unzip")
        unzip.arguments = ["-p", zip.path(percentEncoded: false), "Metadata.xml"]
        let pipe = Pipe()
        unzip.standardOutput = pipe
        unzip.standardError = FileHandle.nullDevice
        do { try unzip.run() } catch { throw LaunchBoxDumpError.unreadable("unzip couldn't run: \(error.localizedDescription)") }
        try? pipe.fileHandleForWriting.close()
        let dump: LaunchBoxDump
        do {
            guard let stream = InputStream(fileAtPath: "/dev/fd/\(pipe.fileHandleForReading.fileDescriptor)") else {
                throw LaunchBoxDumpError.unreadable("its unzipped output couldn't be opened")
            }
            dump = try read(stream)
        } catch {
            unzip.terminate()
            unzip.waitUntilExit()
            throw error
        }
        unzip.waitUntilExit()
        guard unzip.terminationStatus == 0 else {
            throw LaunchBoxDumpError.unreadable("unzip exited with status \(unzip.terminationStatus)")
        }
        return dump
    }

    /// The dump's XML. One with no game kept throws rather than leave nothing to look in.
    static func read(_ stream: InputStream) throws -> LaunchBoxDump {
        let reader = DumpReader()
        let parser = XMLParser(stream: stream)
        parser.delegate = reader
        guard parser.parse() else {
            throw LaunchBoxDumpError.unreadable(
                "it isn't the XML expected, so LaunchBox may have changed its format (\(parser.parserError?.localizedDescription ?? "no reason given"))"
            )
        }
        let dump = reader.kept()
        guard !dump.games.isEmpty else {
            throw LaunchBoxDumpError.unreadable("it has no games on the platforms looked in, so LaunchBox may have changed its format")
        }
        return dump
    }
}

/// Why a dump couldn't be kept: the two failures the launch refresh warns about.
public enum LaunchBoxDumpError: LocalizedError, CustomStringConvertible {
    /// It couldn't be downloaded: no connection, or LaunchBox didn't serve it.
    case notDownloaded(String)
    /// It was downloaded but couldn't be read: not a zip, not the XML expected, or no games in it, as when LaunchBox
    /// changes its format.
    case unreadable(String)

    public var description: String {
        switch self {
        case .notDownloaded(let why): "LaunchBox's Metadata.zip couldn't be downloaded: \(Self.sentence(why))"
        case .unreadable(let why): "LaunchBox's Metadata.zip was downloaded but couldn't be read: \(Self.sentence(why))"
        }
    }

    /// `why` ending in one full stop, as a system error's description often already does.
    private static func sentence(_ why: String) -> String { why.hasSuffix(".") ? why : why + "." }

    public var errorDescription: String? { description }
}

/// Collects the fields wanted from each `Game`, `GameAlternateName` and `GameImage`, skipping the rest (overviews and
/// the like) unread.
private final class DumpReader: NSObject, XMLParserDelegate {
    private static let fields: [String: Set<String>] = [
        "Game": ["DatabaseID", "Name", "Platform", "ReleaseDate", "ReleaseYear", "CommunityRating", "CommunityRatingCount"],
        "GameAlternateName": ["DatabaseID", "AlternateName"],
        "GameImage": ["DatabaseID", "FileName", "Type", "Region"],
    ]
    private static let platforms = Set(LaunchBoxGamesDB.platforms.values.joined())

    private var games: [Int: (game: LaunchBoxDump.Game, name: String)] = [:]
    private var gameOrder: [Int] = []
    private var alternateNames: [(gameID: Int, name: String)] = []
    private var images: [LaunchBoxDump.Image] = []

    private var section: String?
    private var field: String?
    private var text = ""
    private var values: [String: String] = [:]

    func parser(
        _ parser: XMLParser, didStartElement element: String, namespaceURI: String?, qualifiedName: String?,
        attributes: [String: String] = [:]
    ) {
        if let section {
            if Self.fields[section]!.contains(element) {
                field = element
                text = ""
            }
        } else if Self.fields[element] != nil {
            section = element
            values = [:]
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if field != nil { text += string }
    }

    func parser(_ parser: XMLParser, didEndElement element: String, namespaceURI: String?, qualifiedName: String?) {
        if element == field {
            values[element] = text.trimmingCharacters(in: .whitespacesAndNewlines)
            field = nil
        } else if element == section {
            finish(element)
            section = nil
        }
    }

    private func finish(_ section: String) {
        guard let id = values["DatabaseID"].flatMap(Int.init) else { return }
        switch section {
        case "Game":
            guard let platform = values["Platform"], Self.platforms.contains(platform), let name = values["Name"], !name.isEmpty
            else { return }
            let year = values["ReleaseDate"].flatMap { Int($0.prefix(4)) } ?? values["ReleaseYear"].flatMap(Int.init)
            if games[id] == nil { gameOrder.append(id) }
            // A rating with no count, or a count of none, is no rating.
            let count = values["CommunityRatingCount"].flatMap(Int.init) ?? 0
            let rating = count > 0 ? values["CommunityRating"].flatMap(Double.init).flatMap { (0...5).contains($0) ? $0 : nil } : nil
            games[id] = (
                LaunchBoxDump.Game(id: id, platform: platform, year: year, rating: rating, ratingCount: rating == nil ? 0 : count),
                name
            )
        case "GameAlternateName":
            if let name = values["AlternateName"], !name.isEmpty { alternateNames.append((id, name)) }
        case "GameImage":
            guard let type = values["Type"].flatMap(LaunchBoxImageType.init(name:)), let file = values["FileName"], !file.isEmpty
            else { return }
            images.append(
                LaunchBoxDump.Image(gameID: id, type: type, region: values["Region"].flatMap { $0.isEmpty ? nil : $0 }, fileName: file))
        default: break
        }
    }

    /// The games on mapped Platforms with an image kept, whatever order the dump gave them in.
    func kept() -> LaunchBoxDump {
        let keptImages = images.filter { games[$0.gameID] != nil }
        let withImages = Set(keptImages.map(\.gameID))
        let ids = gameOrder.filter(withImages.contains)
        return LaunchBoxDump(
            games: ids.map { games[$0]!.game },
            names: ids.map { LaunchBoxDump.Name(gameID: $0, name: games[$0]!.name, own: true) }
                + alternateNames.filter { withImages.contains($0.gameID) }.map {
                    LaunchBoxDump.Name(gameID: $0.gameID, name: $0.name, own: false)
                },
            images: keptImages)
    }
}

extension CacheStore {
    /// Replaces what's kept of the last dump with `dump`, all at once, and notes when it was read.
    func replaceLaunchBox(_ dump: LaunchBoxDump) throws {
        let readAt = clock.now().timeIntervalSince1970
        try db.write { db in
            try db.execute(sql: "DELETE FROM launchbox_game; DELETE FROM launchbox_name; DELETE FROM launchbox_image")
            let game = try db.makeStatement(
                sql: "INSERT INTO launchbox_game (id, platform, year, rating, rating_count) VALUES (?, ?, ?, ?, ?)")
            for g in dump.games { try game.execute(arguments: [g.id, g.platform, g.year, g.rating, g.ratingCount]) }
            let name = try db.makeStatement(
                sql: "INSERT INTO launchbox_name (game_id, own, length, title_key, loose_title_key) VALUES (?, ?, ?, ?, ?)")
            for n in dump.names {
                try name.execute(
                    arguments: [n.gameID, n.own, n.name.count, TitleKey.title.of(n.name), TitleKey.loose.of(n.name)])
            }
            let image = try db.makeStatement(
                sql: "INSERT INTO launchbox_image (game_id, type, region, file_name, position) VALUES (?, ?, ?, ?, ?)")
            for (position, i) in dump.images.enumerated() {
                try image.execute(arguments: [i.gameID, i.type.rawValue, i.region, i.fileName, position])
            }
            try db.execute(
                sql: "INSERT OR REPLACE INTO entry (key, payload, fetched_at) VALUES (?, ?, ?)",
                arguments: [LaunchBoxGamesDB.readKey, Data(), readAt])
        }
    }

    /// Whether any dump's games are kept.
    func hasLaunchBoxGames() throws -> Bool {
        try db.read { try Bool.fetchOne($0, sql: "SELECT EXISTS (SELECT 1 FROM launchbox_game)") ?? false }
    }

    /// Every game on `platforms` with a name whose `titleKey` is `key`, once for each such name.
    static func launchBoxGames(_ db: Database, _ titleKey: TitleKey, _ key: String, platforms: [String]) throws
        -> [LaunchBoxGameMatch]
    {
        try Row.fetchAll(
            db,
            sql: """
                SELECT g.id, n.own, g.year, n.length, g.rating, g.rating_count
                FROM launchbox_name n
                JOIN launchbox_game g ON g.id = n.game_id
                WHERE n.\(titleKey.rawValue) = ? AND g.platform IN (\(platforms.map { _ in "?" }.joined(separator: ",")))
                """,
            arguments: StatementArguments([key] + platforms)
        ).map { row in
            LaunchBoxGameMatch(
                gameID: row["id"], own: row["own"], year: row["year"], nameLength: row["length"], rating: row["rating"],
                ratingCount: row["rating_count"])
        }
    }

    /// Every image of `types` of the games on `platforms` with a name whose `titleKey` is `key`.
    func launchBoxImages(_ types: [LaunchBoxImageType], _ titleKey: TitleKey, _ key: String, platforms: [String]) throws -> [LaunchBoxImage]
    {
        try db.read { db in
            try Row.fetchAll(
                db,
                sql: """
                    SELECT g.id, i.type, i.file_name, i.region, n.own, g.year, n.length, i.position
                    FROM launchbox_name n
                    JOIN launchbox_game g ON g.id = n.game_id
                    JOIN launchbox_image i
                        ON i.game_id = g.id AND i.type IN (\(types.map { _ in "?" }.joined(separator: ",")))
                    WHERE n.\(titleKey.rawValue) = ? AND g.platform IN (\(platforms.map { _ in "?" }.joined(separator: ",")))
                    """,
                arguments: StatementArguments(types.map(\.rawValue) + [key] + platforms)
            ).compactMap { row in
                LaunchBoxImageType(rawValue: row["type"]).map { type in
                    LaunchBoxImage(
                        gameID: row["id"], type: type, fileName: row["file_name"], region: row["region"], own: row["own"],
                        year: row["year"], nameLength: row["length"], position: row["position"])
                }
            }
        }
    }
}
