import Testing

@testable import LudeumCore

@Suite struct GameTests {
    @Test func keepsAGameAcrossARelaunch() throws {
        let h = try LudeumHarness()
        let id = try h.addGame("Super Metroid")
        try h.reopen()

        let game = try h.journal.game(id)

        #expect(game.name == "Super Metroid")
        #expect(game.platformId == 19)
        #expect(game.rating == nil)
        #expect(game.intent == nil)
        #expect(!game.childhood)
    }

    @Test func showsTheOverrideThenIGDBsNameThenItsOwnName() throws {
        let h = try LudeumHarness()
        try h.journal.addPlatform(id: 19, name: "Super Nintendo Entertainment System")
        let linked = try h.journal.addGame(platformId: 19, name: "Super Metroid (Japan, USA)", igdbGameId: 1103, igdbName: "Super Metroid")
        #expect(try h.journal.game(linked).name == "Super Metroid")

        try h.journal.setNameOverride(linked, "Metroid 3")

        #expect(try h.journal.game(linked).name == "Metroid 3")
    }

    @Test func keepsAHighlightNoteUntilItIsCleared() throws {
        let h = try LudeumHarness()
        let id = try h.addGame("Super Metroid")
        #expect(try h.journal.game(id).highlightNote == nil)

        try h.journal.setHighlightNote(id, "  Press Select for the map.\nThe X-ray scope finds hidden blocks.  ")
        try h.reopen()

        #expect(try h.journal.game(id).highlightNote == "Press Select for the map.\nThe X-ray scope finds hidden blocks.")

        try h.journal.setHighlightNote(id, " \n ")

        #expect(try h.journal.game(id).highlightNote == nil)
    }

    @Test func keepsReviewNotesUntilTheyAreCleared() throws {
        let h = try LudeumHarness()
        let id = try h.addGame("Super Metroid")
        #expect(try h.journal.game(id).reviewNotes == nil)

        try h.journal.setReviewNotes(id, "  The map is the best in the series.\n\nMaridia drags.  ")
        try h.reopen()

        #expect(try h.journal.game(id).reviewNotes == "The map is the best in the series.\n\nMaridia drags.")

        try h.journal.setReviewNotes(id, " \n ")

        #expect(try h.journal.game(id).reviewNotes == nil)
    }

    @Test func refusesASecondGameWithTheSameIGDBLinkOnOnePlatform() throws {
        let h = try LudeumHarness()
        try h.journal.addPlatform(id: 19, name: "Super Nintendo Entertainment System")
        try h.journal.addPlatform(id: 5, name: "Wii")
        _ = try h.journal.addGame(platformId: 19, name: "Super Metroid", igdbGameId: 1103, igdbName: "Super Metroid")

        #expect(throws: LudeumError.igdbLinkTaken) {
            try h.journal.addGame(platformId: 19, name: "Super Metroid", igdbGameId: 1103, igdbName: "Super Metroid")
        }
        _ = try h.journal.addGame(platformId: 5, name: "Super Metroid", igdbGameId: 1103, igdbName: "Super Metroid")
    }
}
