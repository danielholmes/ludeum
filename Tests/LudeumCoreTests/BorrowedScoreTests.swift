import Foundation
import Testing

@testable import LudeumCore

@Suite struct BorrowedScoreTests {
    let h: Harness
    let j: LudeumHarness

    init() throws {
        h = try Harness()
        j = try LudeumHarness()
        try j.journal.addPlatform(id: 7, name: "PlayStation")
    }

    /// What IGDB's record of a game says of the game it's a version of.
    static func original(_ id: Int, _ name: String, rating: Double? = nil, count: Int? = nil, platforms: [Int] = [], released: Int? = nil)
        -> [String: Any]
    {
        var original: [String: Any] = ["id": id, "name": name, "platforms": platforms]
        if let rating { original["rating"] = rating }
        if let count { original["rating_count"] = count }
        if let released { original["first_release_date"] = released }
        return original
    }

    @discardableResult func add(_ id: Int, _ name: String, _ fields: [String: Any] = [:]) throws -> GameID {
        h.internet.addGame(id, name, fields: fields)
        return try j.journal.addGame(platformId: 7, name: name, igdbGameId: Int64(id), igdbName: name)
    }

    func rows(sort: LibrarySort = .name, ascending: Bool = true) async throws -> [LibraryRow] {
        let facts = try await LibraryFacts(igdb: h.igdb).byGame(Array(try j.journal.linkedIGDBGames()))
        return try j.journal.library(LibraryFilter(), sort: sort, ascending: ascending, facts: facts)
    }

    @Test func theOriginalIsWhatAnExpandedGameAPortARemasterOrAnEditionIsAVersionOf() async throws {
        let original = Self.original(2, "Resident Evil 2", rating: 84.2, count: 603, platforms: [7, 6], released: 885_340_800)
        h.internet.addGame(10, "Resident Evil 2: Dual Shock Ver.", fields: ["game_type": 10, "parent_game": original])
        h.internet.addGame(11, "Resident Evil 2", fields: ["game_type": 11, "parent_game": original])
        h.internet.addGame(12, "Resident Evil 2 HD", fields: ["game_type": 9, "parent_game": original])
        h.internet.addGame(13, "Resident Evil 2: Platinum", fields: ["game_type": 0, "version_parent": original])
        h.internet.addGame(14, "Resident Evil 2", fields: ["game_type": 8, "parent_game": original])
        h.internet.addGame(15, "Resident Evil 2: Extreme Battle", fields: ["game_type": 2, "parent_game": original])
        h.internet.addGame(16, "Resident Evil 2 Beta", fields: ["game_type": 12, "parent_game": original])
        h.internet.addGame(17, "Resident Evil 3: Nemesis")
        h.internet.addGame(18, "Extreme Battle: Gold", fields: ["game_type": 2, "version_parent": original])

        let facts = try await LibraryFacts(igdb: h.igdb).byGame([10, 11, 12, 13, 14, 15, 16, 17, 18])

        let expected = Original(
            id: 2, name: "Resident Evil 2", playerScore: CommunityScore(score: 84.2, count: 603), platforms: [7, 6], releaseYear: 1998)
        for version in [10, 11, 12, 13] as [Int64] { #expect(facts[version]?.original == expected) }
        // A remake is another game, an Expansion has a Base game, and a fork is nobody's version.
        for other in [14, 15, 16, 17, 18] as [Int64] { #expect(facts[other]?.original == nil) }
    }

    @Test func anEditionsOriginalIsWhatItsAnEditionOfBeforeWhatThatIsAVersionOf() async throws {
        h.internet.addGame(
            10, "Resident Evil 4: Wii Edition (Platinum)",
            fields: [
                "game_type": 11, "parent_game": Self.original(2, "Resident Evil 4", rating: 87, count: 1692),
                "version_parent": Self.original(3, "Resident Evil 4: Wii Edition", rating: 85, count: 35),
            ])

        let facts = try await h.igdb.facts(igdbGameId: 10)

        #expect(facts.original?.name == "Resident Evil 4: Wii Edition")
    }

    @Test func aRecordFetchedBeforeItsOriginalsScoreWasAskedForHasAnOriginalWithNoScore() async throws {
        h.internet.addGame(
            10, "Resident Evil 2: Dual Shock Ver.", fields: ["game_type": 10, "parent_game": ["id": 2, "name": "Resident Evil 2"]])

        let facts = try await h.igdb.facts(igdbGameId: 10)

        #expect(facts.original == Original(id: 2, name: "Resident Evil 2", playerScore: nil, platforms: [], releaseYear: nil))
        #expect(facts.playerScore(ownOnly: false) == nil)
    }

    @Test func igdbIsAskedForTheOriginalsScorePlatformsAndYear() {
        for parent in ["parent_game", "version_parent"] {
            for field in ["name", "rating", "rating_count", "platforms", "first_release_date"] {
                #expect(IGDBClient.gameFields.split(separator: ",").contains("\(parent).\(field)"))
            }
        }
    }

    @Test func aGameWithFewerThanTenRatingsBorrowsItsOriginalsWhenThatHasMore() async throws {
        let re2 = Self.original(2, "Resident Evil 2", rating: 84.2, count: 603)
        try add(10, "Dual Shock Ver.", ["game_type": 10, "parent_game": re2])
        try add(11, "Nine of Its Own", ["game_type": 10, "parent_game": re2, "rating": 50.0, "rating_count": 9])
        try add(12, "Ten of Its Own", ["game_type": 10, "parent_game": re2, "rating": 50.0, "rating_count": 10])
        try add(
            13, "More Than Its Original",
            ["game_type": 11, "parent_game": Self.original(3, "Obscure", rating: 90, count: 4), "rating": 60.0, "rating_count": 5])
        try add(
            14, "As Many As Its Original",
            ["game_type": 11, "parent_game": Self.original(3, "Obscure", rating: 90, count: 5), "rating": 60.0, "rating_count": 5])
        try add(15, "Unrated Original", ["game_type": 11, "parent_game": Self.original(4, "Nobody Rated")])
        try add(
            16, "Barely Rated Original",
            ["game_type": 11, "parent_game": Self.original(3, "Obscure", rating: 90, count: 4), "rating": 60.0, "rating_count": 3])

        let rows = Dictionary(uniqueKeysWithValues: try await rows().map { ($0.name, $0.igdbPlayerScore) })

        let borrowed = CommunityScore(score: 84.2, count: 603, borrowedFrom: "Resident Evil 2")
        #expect(rows["Dual Shock Ver."] == borrowed)
        #expect(rows["Nine of Its Own"] == borrowed)
        #expect(rows["Ten of Its Own"] == CommunityScore(score: 50, count: 10))
        #expect(rows["More Than Its Original"] == CommunityScore(score: 60, count: 5))
        #expect(rows["As Many As Its Original"] == CommunityScore(score: 60, count: 5))
        #expect(rows["Unrated Original"] == .some(nil))
        // Borrowed, though still too few to rank by.
        #expect(rows["Barely Rated Original"] == CommunityScore(score: 90, count: 4, borrowedFrom: "Obscure"))
        #expect(borrowed.countText("player rating") == "603 player ratings of Resident Evil 2 on IGDB")
        #expect(borrowed.isReliable)
    }

    @Test func aBorrowedScoreRanksLikeAGamesOwn() async throws {
        try add(10, "Dual Shock Ver.", ["game_type": 10, "parent_game": Self.original(2, "Resident Evil 2", rating: 84.2, count: 603)])
        try add(11, "Better", ["rating": 90.0, "rating_count": 20])
        try add(12, "Worse", ["rating": 70.0, "rating_count": 20])
        try add(13, "Unrated")

        let best = try await rows(sort: .igdbPlayers, ascending: false)

        #expect(best.map(\.name) == ["Better", "Dual Shock Ver.", "Worse", "Unrated"])
    }

    @Test func aGameSetToOwnScoresOnlyNeverBorrows() async throws {
        let id = try add(10, "Resident Evil", ["game_type": 11, "parent_game": Self.original(2, "Resident Evil", rating: 78, count: 450)])
        #expect(try j.journal.game(id).ownScoresOnly == false)

        try j.journal.setOwnScoresOnly(id, true)
        try j.reopen()

        #expect(try j.journal.game(id).ownScoresOnly)
        #expect(try await rows().first?.igdbPlayerScore == nil)
        #expect(try await rows().first?.ownScoresOnly == true)

        try j.journal.setOwnScoresOnly(id, false)

        #expect(try await rows().first?.igdbPlayerScore == CommunityScore(score: 78, count: 450, borrowedFrom: "Resident Evil"))
    }

    // MARK: - LaunchBox

    func launchBoxScores() async throws -> [String: CommunityScore] {
        try await h.launchBox.refresh()
        let facts = try await LibraryFacts(igdb: h.igdb).byGame(Array(try j.journal.linkedIGDBGames()))
        let scores = try h.launchBox.playerScores(try j.journal.launchBoxLookups(facts: facts))
        return try Dictionary(uniqueKeysWithValues: scores.map { (try j.journal.game($0.key).name, $0.value) })
    }

    func launchBoxGame(_ id: Int, _ name: String, _ platform: String, released: String? = nil, rating: String? = nil, count: String? = nil)
        -> LaunchBoxGame
    {
        LaunchBoxGame(
            id: id, name: name, platform: platform, released: released, boxes: [(nil, "\(id).jpg")], rating: rating, ratingCount: count)
    }

    @Test func launchBoxsScoreIsBorrowedFromTheOriginalFoundByItsNameOnItsPlatforms() async throws {
        let half = Self.original(2, "Half-Life", platforms: [6, 8], released: 911_433_600)
        try add(10, "Half-Life: Game of the Year Edition", ["version_parent": half])
        try add(11, "Max Payne Advance", ["game_type": 11, "parent_game": Self.original(3, "Max Payne", platforms: [6])])
        try add(12, "Tekken 3 Plus", ["game_type": 10, "parent_game": Self.original(4, "Tekken 3", platforms: [7])])
        h.internet.setLaunchBox([
            // Nothing of the edition's own, and the original is on another Platform.
            launchBoxGame(1, "Half-Life", "Windows", released: "1998-11-19", rating: "4.5", count: "300"),
            // Its own has too few, and its original's more.
            launchBoxGame(2, "Max Payne Advance", "Sony Playstation", rating: "3", count: "4"),
            launchBoxGame(3, "Max Payne", "Windows", rating: "4", count: "200"),
            // Its own has enough.
            launchBoxGame(4, "Tekken 3 Plus", "Sony Playstation", rating: "3.5", count: "10"),
            launchBoxGame(5, "Tekken 3", "Sony Playstation", rating: "4.5", count: "500"),
        ])

        let scores = try await launchBoxScores()

        #expect(
            scores["Half-Life: Game of the Year Edition"]
                == CommunityScore(score: 90, count: 300, source: .launchBox, borrowedFrom: "Half-Life"))
        #expect(scores["Max Payne Advance"] == CommunityScore(score: 80, count: 200, source: .launchBox, borrowedFrom: "Max Payne"))
        #expect(scores["Tekken 3 Plus"] == CommunityScore(score: 70, count: 10, source: .launchBox))
        #expect(
            scores["Max Payne Advance"]?.countText("player rating") == "200 player ratings of Max Payne on LaunchBox")
    }

    @Test func launchBoxsOriginalIsTheOneNearestItsYearThenTheMostRated() async throws {
        let re2 = Self.original(2, "Resident Evil 2", platforms: [7, 6, 4], released: 885_340_800)
        try add(10, "Resident Evil 2: Dual Shock Ver.", ["game_type": 10, "parent_game": re2])
        h.internet.setLaunchBox([
            launchBoxGame(1, "Resident Evil 2", "Windows", released: "1998-02-01", rating: "4.5", count: "132"),
            launchBoxGame(2, "Resident Evil 2", "Sony Playstation", released: "1998-01-21", rating: "4", count: "397"),
            launchBoxGame(3, "Resident Evil 2", "Nintendo 64", released: "1999-10-31", rating: "5", count: "900"),
            // Not one of the Original's Platforms.
            launchBoxGame(4, "Resident Evil 2", "Sega Dreamcast", released: "1998-01-21", rating: "1", count: "999"),
        ])

        let scores = try await launchBoxScores()

        #expect(
            scores["Resident Evil 2: Dual Shock Ver."]
                == CommunityScore(score: 80, count: 397, source: .launchBox, borrowedFrom: "Resident Evil 2"))
    }

    @Test func launchBoxsOriginalIsLookedForOnTheGamesOwnPlatformWhenIGDBNamesNone() async throws {
        try add(10, "Tekken 3 Plus", ["game_type": 10, "parent_game": ["id": 4, "name": "Tekken 3"]])
        h.internet.setLaunchBox([launchBoxGame(5, "Tekken 3", "Sony Playstation", rating: "4.5", count: "500")])

        let scores = try await launchBoxScores()

        #expect(scores["Tekken 3 Plus"] == CommunityScore(score: 90, count: 500, source: .launchBox, borrowedFrom: "Tekken 3"))
    }

    @Test func launchBoxsScoreIsntBorrowedWhenTheOriginalsHasNoMoreOrTheGameIsSetToOwnScoresOnly() async throws {
        let id = try add(10, "Tekken 3 Plus", ["game_type": 10, "parent_game": Self.original(4, "Tekken 3", platforms: [7])])
        try add(11, "Tekken 3", ["game_type": 11, "parent_game": Self.original(4, "Tekken 3", platforms: [7])])
        h.internet.setLaunchBox([launchBoxGame(5, "Tekken 3", "Sony Playstation", rating: "4.5", count: "5")])
        try j.journal.setOwnScoresOnly(id, true)

        let scores = try await launchBoxScores()

        #expect(scores["Tekken 3 Plus"] == nil)
        // The port's own game is the Original's: its own score, not one borrowed from itself.
        #expect(scores["Tekken 3"] == CommunityScore(score: 90, count: 5, source: .launchBox))
        let facts = try await h.igdb.facts(igdbGameId: 10)
        #expect(try j.journal.launchBoxLookup(id, facts: facts).original == nil)
    }
}
