import Foundation
import GRDB

/// The Library's filters. Nil (or empty, for genres and themes) means "any"; set filters combine.
public struct LibraryFilter: Sendable, Equatable {
    public var platformId: Int64?
    /// Games on a Platform whose ROMs can be Archived (`ROMPlatform.archiving`).
    public var archivablePlatforms = false
    public var rating: RatingFilter?
    /// `.some(nil)` is "no Intent"; `nil` is any.
    public var intent: Intent??
    public var player: PlayerFilter?
    public var outcome: OutcomeFilter?
    public var childhood: Bool?
    public var wantToBuy: Bool?
    public var roms: ROMFilter?
    public var copies: CopiesFilter?
    /// IGDB genres, which stack: a Game must have every one. Empty is no filter. Not applied by
    /// `library(_:sort:ascending:)`: genres live in the cache, so the caller narrows the rows with `having(_:in:)`.
    public var genres: Set<String> = []
    /// IGDB themes, stacking like `genres`.
    public var themes: Set<String> = []
    /// An IGDB franchise or series, one each, applied by `having(_:in:)` like `genres`.
    public var franchise: String?
    public var series: String?
    /// A company involved in any role.
    public var company: String?
    /// The Games in a List.
    public var listId: Int64?
    /// Games with names (override, IGDB's or their own) containing each of its words, ignoring ASCII case. Empty is no filter.
    public var name = ""

    public init(
        platformId: Int64? = nil, archivablePlatforms: Bool = false, rating: RatingFilter? = nil, intent: Intent?? = nil,
        player: PlayerFilter? = nil, outcome: OutcomeFilter? = nil, childhood: Bool? = nil, wantToBuy: Bool? = nil,
        roms: ROMFilter? = nil, copies: CopiesFilter? = nil, genres: Set<String> = [],
        themes: Set<String> = [], franchise: String? = nil, series: String? = nil, company: String? = nil,
        listId: Int64? = nil, name: String = ""
    ) {
        self.company = company
        self.listId = listId
        self.name = name
        self.genres = genres
        self.themes = themes
        self.franchise = franchise
        self.series = series
        self.platformId = platformId
        self.archivablePlatforms = archivablePlatforms
        self.rating = rating
        self.intent = intent
        self.player = player
        self.outcome = outcome
        self.childhood = childhood
        self.wantToBuy = wantToBuy
        self.roms = roms
        self.copies = copies
    }
}

extension LibraryFilter {
    /// The words of the name search. A Game matches when it has every one, in any order and not
    /// necessarily together: "streets rage" finds Streets of Rage.
    public var searchWords: [String] { name.split(whereSeparator: \.isWhitespace).map(String.init) }

    /// These filters within a screen's fixed scope (a Platform, a theme, Finished…): whatever the scope
    /// sets wins, and the rest combine with it. Genres and themes stack, so the scope's join the ones added.
    public func scoped(by scope: LibraryFilter) -> LibraryFilter {
        var f = self
        if let v = scope.platformId { f.platformId = v }
        if scope.archivablePlatforms { f.archivablePlatforms = true }
        if let v = scope.rating { f.rating = v }
        if let v = scope.intent { f.intent = v }
        if let v = scope.player { f.player = v }
        if let v = scope.outcome { f.outcome = v }
        if let v = scope.childhood { f.childhood = v }
        if let v = scope.wantToBuy { f.wantToBuy = v }
        if let v = scope.roms { f.roms = v }
        if let v = scope.copies { f.copies = v }
        f.genres.formUnion(scope.genres)
        f.themes.formUnion(scope.themes)
        if let v = scope.franchise { f.franchise = v }
        if let v = scope.series { f.series = v }
        if let v = scope.company { f.company = v }
        if let v = scope.listId { f.listId = v }
        if !scope.name.isEmpty { f.name = scope.name }
        return f
    }
}

public enum RatingFilter: Sendable, Hashable {
    case unrated
    case atLeast(Rating)
}

/// Games with a Playthrough that includes a Player, or a Solo one.
public enum PlayerFilter: Sendable, Hashable {
    case player(Int64)
    case solo
}

public enum OutcomeFilter: String, Sendable, CaseIterable {
    /// A Playthrough in progress.
    case playing
    /// At least one Playthrough with that Outcome.
    case finished, dropped
    /// No Playthroughs at all.
    case notPlayed
}

/// Games by what their present ROMs let me do. A Game with no present ROM is neither.
public enum ROMFilter: Sendable {
    /// At least one present ROM isn't Archived, so it can be Played.
    case playable
    /// Every present ROM is Archived: nothing to Play until one is Unarchived (or Compacted).
    case archived
}

/// Games by the Copies I have: ones that aren't Gone. A ROM is a Copy, present or missing.
public enum CopiesFilter: String, Sendable, CaseIterable {
    /// At least one ROM.
    case hasROM
    /// At least one ROM, and no hand-recorded Copy that isn't Gone.
    case onlyROM
    /// A hand-recorded Copy that isn't Gone.
    case hasNonROM
    /// A hand-recorded Copy that isn't Gone, and no ROM.
    case onlyNonROM
    /// No Copy at all, not even a Gone one: a plain journal entry.
    case noCopies
    /// No Copy that isn't Gone: Not owned, though I may once have had it.
    case notOwned
}

public enum LibrarySort: String, Sendable, CaseIterable {
    case name, platform, rating
    /// When the Intent was set.
    case intentSet
    /// IGDB's first release year. It lives in the cache, so only `library(_:sort:ascending:facts:)`
    /// applies it; without facts the order is by name.
    case year
    /// IGDB's players' score, counting only scores with 10 or more ratings. From the cache, like `year`. Its raw value is
    /// from when this was the one Players sort, so a Library saved sorted by that stays sorted by players.
    case igdbPlayers = "players"
    /// LaunchBox's players' score, the same way.
    case launchBoxPlayers
    /// Playing, then Finished, Dropped and never played.
    case played
    case childhood
    /// When it was last Finished: the latest end date among its Finished Playthroughs.
    case lastFinished
    /// When it was first Finished: the earliest end date among its Finished Playthroughs. A Game Finished once sorts
    /// the same by either; one Finished again sorts by its first finish here and its latest by `lastFinished`.
    case firstFinished

    /// The order choosing this sort starts in: A–Z for names and Platforms, oldest first for years and first finishes,
    /// best and newest first otherwise.
    public var defaultAscending: Bool {
        switch self {
        case .name, .platform, .year, .firstFinished: true
        case .rating, .intentSet, .igdbPlayers, .launchBoxPlayers, .played, .childhood, .lastFinished: false
        }
    }

    /// Whether it sorts by something from the cache, not the journal, so needs the facts to sort at all.
    public var comesFromCache: Bool {
        switch self {
        case .year, .igdbPlayers, .launchBoxPlayers: true
        case .name, .platform, .rating, .intentSet, .played, .childhood, .lastFinished, .firstFinished: false
        }
    }
}

/// A Game as the Library lists it.
public struct LibraryRow: Sendable, Equatable, Identifiable {
    public let id: GameID
    public let name: String
    public let platformId: Int64
    public let platformName: String
    public let igdbGameId: Int64?
    public let rating: Rating?
    public let intent: Intent?
    public let intentSetAt: Date?
    public let childhood: Bool
    public let wantToBuy: Bool
    /// Own scores only: its players' scores are never its Original's, borrowed.
    public let ownScoresOnly: Bool
    /// Playing: a Playthrough in progress.
    public let isPlaying: Bool
    /// The latest start among its in-progress Playthroughs.
    public let playingSince: PartialDate?
    /// The Outcomes of its finished and dropped Playthroughs, without repeats.
    public let outcomes: Set<Outcome>
    public let roms: LibraryROMState
    /// Owned: it has a Copy that isn't Gone (a ROM, or a hand-recorded one).
    public let owned: Bool
    /// IGDB's first release year, when the rows came with IGDB's facts (`withIGDBFacts(_:launchBox:)`).
    public var releaseYear: Int? = nil
    /// IGDB's players' score and LaunchBox's, each on its own, with the same proviso.
    public var igdbPlayerScore: CommunityScore? = nil
    public var launchBoxPlayerScore: CommunityScore? = nil

    /// It has a ROM, on a Platform with an Emulator: Play is offered, and says why if it can't open (Archived, missing).
    public var offersPlay: Bool { roms != .noROMs && Emulator.of(platformId: platformId) != nil }
}

/// What a Library row says about its Game's ROMs.
public enum LibraryROMState: Sendable, Equatable {
    /// A present ROM to Play, and none missing.
    case playable
    /// Present ROMs, every one Archived, and none missing: nothing to Play until one is Unarchived.
    case archived
    /// At least one ROM is missing, whether or not another is present.
    case missing
    /// No ROMs at all. Whether the Game is Owned some other way is the row's `owned`.
    case noROMs

    init(hasROM: Bool, hasMissingROM: Bool, archived: Bool) {
        self = !hasROM ? .noROMs : hasMissingROM ? .missing : archived ? .archived : .playable
    }
}

extension LudeumStore {
    /// A Copy (`rom` or `copy`) belongs to Game `g`: it's its own, or a Bundle's that contains it (ADR 0016).
    static let ofGameSQL = "(gameId = g.id OR gameId IN (SELECT bundleId FROM bundleGame WHERE gameId = g.id))"
    /// Game `g` has a present ROM that isn't Archived.
    static let playableSQL = "EXISTS (SELECT 1 FROM rom WHERE \(ofGameSQL) AND NOT missing AND NOT archived)"
    /// Game `g` has present ROMs, and every one is Archived.
    static let archivedSQL = "EXISTS (SELECT 1 FROM rom WHERE \(ofGameSQL) AND NOT missing) AND NOT \(playableSQL)"
    /// Game `g` has a ROM, present or missing: a Copy either way.
    static let hasROMSQL = "EXISTS (SELECT 1 FROM rom WHERE \(ofGameSQL))"
    /// Game `g` has a hand-recorded Copy that isn't Gone.
    static let hasOwnedCopySQL = "EXISTS (SELECT 1 FROM copy WHERE \(ofGameSQL) AND NOT gone)"
    /// Game `g` has a hand-recorded Copy, Gone or not.
    static let hasCopySQL = "EXISTS (SELECT 1 FROM copy WHERE \(ofGameSQL))"

    /// The condition, on `game g`, that a Game goes by `word` under any of its names, so an override doesn't hide
    /// IGDB's or the No-Intro one, or that a Bundle containing it does.
    private static func goesBy(_ word: String) -> (sql: String, arguments: [String]) {
        let escaped = word.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "%", with: "\\%")
            .replacingOccurrences(of: "_", with: "\\_")
        func named(_ t: String) -> String {
            "(\(t).nameOverride LIKE ? ESCAPE '\\' OR \(t).igdbName LIKE ? ESCAPE '\\' OR \(t).name LIKE ? ESCAPE '\\')"
        }
        return (
            "(\(named("g")) OR EXISTS (SELECT 1 FROM bundleGame bg JOIN game b ON b.id = bg.bundleId WHERE bg.gameId = g.id AND \(named("b"))))",
            Array(repeating: "%\(escaped)%", count: 6)
        )
    }

    /// Every Game that goes by `word`, as the Text filter matches a name, whatever else is filtered on.
    func games(goingBy word: String) throws -> Set<GameID> {
        let goesBy = Self.goesBy(word)
        return try db.read { db in
            Set(
                try GameID.fetchAll(db, sql: "SELECT g.id FROM game g WHERE \(goesBy.sql)", arguments: StatementArguments(goesBy.arguments))
            )
        }
    }

    /// The Library: Games matching `filter`, in `sort` order. Unset values (unrated, no Intent, never Finished) sort
    /// last either way; ties go by name.
    public func library(_ filter: LibraryFilter, sort: LibrarySort, ascending: Bool) throws -> [LibraryRow] {
        // A Bundle is never a Library row: its Games are (ADR 0016).
        var conditions = ["NOT g.bundle"]
        var arguments: [any DatabaseValueConvertible] = []
        if let platformId = filter.platformId {
            let ids = PlatformGroups.ids(shownAs: platformId)
            conditions.append("g.platformId IN (\(ids.map { _ in "?" }.joined(separator: ",")))")
            arguments += ids
        }
        if filter.archivablePlatforms {
            let ids = ROMPlatform.all.filter { $0.value.archiving != nil }.keys.sorted()
            conditions.append("g.platformId IN (\(ids.map { _ in "?" }.joined(separator: ",")))")
            arguments += ids
        }
        if let listId = filter.listId {
            conditions.append("EXISTS (SELECT 1 FROM listGame WHERE listId = ? AND gameId = g.id)")
            arguments.append(listId)
        }
        switch filter.rating {
        case .unrated: conditions.append("r.rating IS NULL")
        case .atLeast(let rating):
            conditions.append("r.rating >= ?")
            arguments.append(rating.tenths)
        case nil: break
        }
        switch filter.intent {
        case .some(.some(let intent)):
            conditions.append("g.intent = ?")
            arguments.append(intent.rawValue)
        case .some(.none): conditions.append("g.intent IS NULL")
        case .none: break
        }
        switch filter.player {
        case .player(let id):
            conditions.append(
                "EXISTS (SELECT 1 FROM playthrough p JOIN playthroughPlayer pp ON pp.playthroughId = p.id WHERE p.gameId = g.id AND pp.playerId = ?)"
            )
            arguments.append(id)
        case .solo:
            conditions.append(
                "EXISTS (SELECT 1 FROM playthrough p WHERE p.gameId = g.id AND NOT EXISTS (SELECT 1 FROM playthroughPlayer WHERE playthroughId = p.id))"
            )
        case nil: break
        }
        switch filter.outcome {
        case .playing: conditions.append("EXISTS (SELECT 1 FROM playthrough p WHERE p.gameId = g.id AND p.outcome IS NULL)")
        case .finished, .dropped:
            conditions.append("EXISTS (SELECT 1 FROM playthrough p WHERE p.gameId = g.id AND p.outcome = ?)")
            arguments.append(filter.outcome!.rawValue)
        case .notPlayed: conditions.append("NOT EXISTS (SELECT 1 FROM playthrough p WHERE p.gameId = g.id)")
        case nil: break
        }
        if let childhood = filter.childhood {
            conditions.append("g.childhood = ?")
            arguments.append(childhood)
        }
        if let wantToBuy = filter.wantToBuy {
            conditions.append("g.wantToBuy = ?")
            arguments.append(wantToBuy)
        }
        switch filter.roms {
        case .playable: conditions.append(Self.playableSQL)
        case .archived: conditions.append("(\(Self.archivedSQL))")
        case nil: break
        }
        switch filter.copies {
        case .hasROM: conditions.append(Self.hasROMSQL)
        case .onlyROM: conditions.append("(\(Self.hasROMSQL) AND NOT \(Self.hasOwnedCopySQL))")
        case .hasNonROM: conditions.append(Self.hasOwnedCopySQL)
        case .onlyNonROM: conditions.append("(\(Self.hasOwnedCopySQL) AND NOT \(Self.hasROMSQL))")
        case .noCopies: conditions.append("NOT (\(Self.hasROMSQL) OR \(Self.hasCopySQL))")
        case .notOwned: conditions.append("NOT (\(Self.hasROMSQL) OR \(Self.hasOwnedCopySQL))")
        case nil: break
        }
        for word in filter.searchWords {
            let goesBy = Self.goesBy(word)
            conditions.append(goesBy.sql)
            arguments += goesBy.arguments
        }
        let direction = ascending ? "ASC" : "DESC"
        let name = "displayName COLLATE NOCASE ASC"
        let order =
            switch sort {
            case .name: "displayName COLLATE NOCASE \(direction)"
            case .platform: "platformName COLLATE NOCASE \(direction), \(name)"
            case .rating: "r.rating IS NULL, r.rating \(direction), \(name)"
            case .intentSet: "g.intentSetAt IS NULL, g.intentSetAt \(direction), \(name)"
            case .year, .igdbPlayers, .launchBoxPlayers: name
            case .played:
                "CASE WHEN playing THEN 3 WHEN outcomes LIKE '%finished%' THEN 2 WHEN outcomes LIKE '%dropped%' THEN 1 ELSE 0 END \(direction), \(name)"
            case .childhood: "g.childhood \(direction), \(name)"
            // Partial dates sort as their text: a year-only end comes before that year's months.
            case .lastFinished: "lastFinished IS NULL, lastFinished \(direction), \(name)"
            case .firstFinished: "firstFinished IS NULL, firstFinished \(direction), \(name)"
            }
        let sql = """
            SELECT g.id, g.platformId, g.igdbGameId, g.intent, g.intentSetAt, g.childhood, g.wantToBuy,
                g.ownScoresOnly,
                COALESCE(g.nameOverride, g.igdbName, g.name) AS displayName,
                \(PlatformGroups.shownNameSQL(platformId: "g.platformId", name: "pl.name")) AS platformName,
                r.rating AS currentRating,
                EXISTS (SELECT 1 FROM playthrough p WHERE p.gameId = g.id AND p.outcome IS NULL) AS playing,
                (SELECT MAX(start) FROM playthrough p WHERE p.gameId = g.id AND p.outcome IS NULL) AS playingSince,
                (SELECT group_concat(DISTINCT outcome) FROM playthrough p WHERE p.gameId = g.id) AS outcomes,
                (SELECT MAX("end") FROM playthrough p WHERE p.gameId = g.id AND p.outcome = 'finished') AS lastFinished,
                (SELECT MIN("end") FROM playthrough p WHERE p.gameId = g.id AND p.outcome = 'finished') AS firstFinished,
                \(Self.hasROMSQL) AS hasROM,
                EXISTS (SELECT 1 FROM rom WHERE \(Self.ofGameSQL) AND missing) AS hasMissingROM,
                \(Self.archivedSQL) AS archived,
                \(Self.hasROMSQL) OR \(Self.hasOwnedCopySQL) AS owned
            FROM game g
            JOIN platform pl ON pl.id = g.platformId
            LEFT JOIN ratingEntry r ON r.id = (SELECT id FROM ratingEntry WHERE gameId = g.id \(Self.ratingOrder) LIMIT 1)
            \(conditions.isEmpty ? "" : "WHERE " + conditions.joined(separator: " AND "))
            ORDER BY \(order)
            """
        return try db.read { db in
            try Row.fetchAll(db, sql: sql, arguments: StatementArguments(arguments)).map { row in
                LibraryRow(
                    id: row["id"], name: row["displayName"], platformId: row["platformId"], platformName: row["platformName"],
                    igdbGameId: row["igdbGameId"], rating: (row["currentRating"] as Int?).flatMap { Rating(tenths: $0) },
                    intent: (row["intent"] as String?).flatMap(Intent.init(rawValue:)), intentSetAt: row["intentSetAt"],
                    childhood: row["childhood"], wantToBuy: row["wantToBuy"], ownScoresOnly: row["ownScoresOnly"],
                    isPlaying: row["playing"],
                    playingSince: (row["playingSince"] as String?).flatMap(PartialDate.init),
                    outcomes: Set(((row["outcomes"] as String?) ?? "").split(separator: ",").compactMap { Outcome(rawValue: String($0)) }),
                    roms: LibraryROMState(hasROM: row["hasROM"], hasMissingROM: row["hasMissingROM"], archived: row["archived"]),
                    owned: row["owned"])
            }
        }
    }
}

/// A Platform I have Games on, for the sidebar.
public struct PlatformCount: Sendable, Equatable {
    public let id: Int64
    public let name: String
    public let games: Int
}

extension LudeumStore {
    /// Every Platform with at least one Game, by name, with grouped platforms (DOS and Windows as PC) as one.
    public func platformCounts() throws -> [PlatformCount] {
        try db.read { db in
            let counts = try Row.fetchAll(
                db,
                sql: """
                    SELECT p.id, p.name, COUNT(*) AS games FROM game g JOIN platform p ON p.id = g.platformId WHERE NOT g.bundle
                    GROUP BY p.id ORDER BY p.name COLLATE NOCASE
                    """
            ).map { PlatformCount(id: $0["id"], name: $0["name"], games: $0["games"]) }
            // Grouped platforms show as one.
            let grouped = Dictionary(grouping: counts) { PlatformGroups.shownID($0.id) }
            return grouped.map { id, members in
                PlatformCount(
                    id: id, name: PlatformGroups.groupName(id) ?? members[0].name, games: members.reduce(0) { $0 + $1.games })
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
    }
}
