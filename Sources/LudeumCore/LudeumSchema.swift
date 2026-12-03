import Foundation
import GRDB

/// The journal's migrations. Append-only since the first real Import into the production database.
enum LudeumSchema {
    /// A migration that drops OpenEmu was asked to run while ROMs are still OpenEmu's.
    struct OpenEmuROMsRemain: Error {}

    /// ROMs keyed by Platform: an unmatched ROM's OpenEmu system has no Platform this build knows, so nothing was changed.
    public struct UnknownOpenEmuSystems: Error, Equatable, CustomStringConvertible {
        public let systems: [String]
        public var description: String {
            "Unmatched ROMs of OpenEmu systems Ludeum has no Platform for: \(systems.joined(separator: ", ")). Match them first."
        }
    }

    /// A Partial date column holds `YYYY`, `YYYY-MM` or `YYYY-MM-DD`, or nothing.
    private static func partialDateCheck(_ column: String) -> String {
        let year = "[0-9][0-9][0-9][0-9]"
        let pair = "-[0-9][0-9]"
        return "\(column) IS NULL OR "
            + ["\(year)", "\(year)\(pair)", "\(year)\(pair)\(pair)"].map { "\(column) GLOB '\($0)'" }
            .joined(separator: " OR ")
    }

    static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1") { db in
            try db.create(table: "platform") { t in
                t.primaryKey("id", .integer)  // IGDB platform id
                t.column("name", .text).notNull()
            }
            try db.create(table: "game") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("platformId", .integer).notNull().references("platform")
                t.column("igdbGameId", .integer)
                t.column("igdbName", .text)
                t.column("name", .text)
                t.column("nameOverride", .text)
                t.column("childhood", .boolean).notNull().defaults(to: false)
                t.column("intent", .text).check { ["backlog", "upNext"].contains($0) }
                t.column("intentSetAt", .datetime)
                t.uniqueKey(["igdbGameId", "platformId"])
                t.check(sql: "COALESCE(nameOverride, igdbName, name) IS NOT NULL")
                t.check(sql: "intent IS NOT NULL OR intentSetAt IS NULL")
            }
            try db.create(table: "ratingEntry") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("gameId", .integer).notNull().indexed().references("game", onDelete: .cascade)
                t.column("day", .text).notNull()
                t.column("rating", .integer).check { $0 >= 0 && $0 <= 100 }  // tenths; NULL = cleared
                t.column("imported", .boolean).notNull().defaults(to: false)
                t.uniqueKey(["gameId", "day", "imported"])
            }
            try db.create(table: "playthrough") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("gameId", .integer).notNull().indexed().references("game", onDelete: .cascade)
                t.column("start", .text).check(sql: partialDateCheck("start"))
                t.column("end", .text).check(sql: partialDateCheck("end"))
                t.column("outcome", .text).check { ["finished", "dropped"].contains($0) }
                t.column("notes", .text)
                t.column("version", .text)
                t.column("playedVia", .text)
                t.check(sql: "outcome IS NOT NULL OR start IS NOT NULL")
            }
            try db.create(table: "list") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("name", .text).notNull().unique()
            }
            try db.create(table: "listGame") { t in
                t.column("listId", .integer).notNull().references("list", onDelete: .cascade)
                t.column("gameId", .integer).notNull().indexed().references("game", onDelete: .cascade)
                t.primaryKey(["listId", "gameId"])
            }
            try db.create(table: "cover") { t in
                t.primaryKey("gameId", .integer).references("game", onDelete: .cascade)
                t.column("jpeg", .blob).notNull()
                t.column("width", .integer).notNull()
                t.column("height", .integer).notNull()
                t.column("origin", .text).notNull().check { ["carried", "uploaded"].contains($0) }
                t.column("sha256", .text).notNull()
            }
            try db.create(table: "rom") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("openEmuPk", .integer).notNull().unique()
                t.column("md5", .text).notNull()
                t.column("fileName", .text).notNull()
                t.column("name", .text)  // OpenEmu's name for it (ZGAME.ZNAME); the file name when unknown
                t.column("systemId", .text).notNull()
                t.column("missing", .boolean).notNull().defaults(to: false)
                t.column("version", .text)
                t.column("discNumber", .integer)
                t.column("discLabel", .text)
                t.column("gameId", .integer).indexed().references("game", onDelete: .cascade)
                t.column("matchKind", .text).check { ["automatic", "confirmed", "manual"].contains($0) }
                t.column("matchedAt", .datetime)
                t.column("suggestedIgdbGameId", .integer)
                t.column("suggestionKind", .text).check { ["checksum", "name"].contains($0) }
                t.column("checksumIgdbGameId", .integer)
                t.column("namesAgree", .boolean)
                t.check(sql: "(gameId IS NULL) = (matchKind IS NULL) AND (gameId IS NULL) = (matchedAt IS NULL)")
            }
            try db.create(table: "import") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("startedAt", .datetime).notNull()
                t.column("isFirst", .boolean).notNull()
            }
            try db.create(table: "activitySnapshot") { t in
                t.column("importId", .integer).notNull().references("import", onDelete: .cascade)
                t.column("romId", .integer).notNull().indexed().references("rom", onDelete: .cascade)
                t.column("playCount", .integer).notNull()
                t.column("lastPlayedAt", .datetime)
                t.column("playTimeSeconds", .double).notNull()
                t.primaryKey(["importId", "romId"])
            }
            try db.create(table: "syncedCollection") { t in
                t.primaryKey("openEmuPk", .integer)
                t.column("listId", .integer).unique().references("list", onDelete: .setNull)
                t.column("special", .text).unique().check { ["_TODO", "_TODO Next", "_Current", "_Completed"].contains($0) }
                t.check(sql: "listId IS NULL OR special IS NULL")
            }
            try db.create(table: "syncedCover") { t in
                t.primaryKey("openEmuImagePk", .integer)
                t.column("romId", .integer).notNull().indexed().references("rom", onDelete: .cascade)
                t.column("coverKey", .text).notNull()
            }
            try db.create(table: "openEmuLibrary") { t in
                t.primaryKey("id", .integer).check { $0 == 1 }
                t.column("storeUUID", .text).notNull()
            }
            // An unmatched ROM's OpenEmu data from the first Import, applied when the Review queue
            // resolves it: stars (0–5), collection names (JSON array) and a `_Current` start date
            // answer (a Partial date, or 'notPlaying').
            try db.create(table: "heldOpenEmuData") { t in
                t.primaryKey("romId", .integer).references("rom", onDelete: .cascade)
                t.column("stars", .integer).notNull()
                t.column("collections", .text).notNull()
                t.column("currentStart", .text)
            }
        }
        // Box-art Covers: libretro-thumbnails names and the cached OpenEmu Box art on each ROM;
        // the `cover` table holds uploads only, so carried-over Covers go (the cache copy replaces them).
        migrator.registerMigration("v2 box art") { db in
            try db.alter(table: "rom") { t in
                t.add(column: "libretroLookedUp", .boolean).notNull().defaults(to: false)
                t.add(column: "libretroBoxart", .text)
                t.add(column: "libretroSnap", .text)
                t.add(column: "libretroTitle", .text)
                t.add(column: "openEmuBoxArt", .text)  // ZIMAGE.ZRELATIVEPATH, copied into the cache
            }
            try db.create(table: "newCover") { t in
                t.primaryKey("gameId", .integer).references("game", onDelete: .cascade)
                t.column("jpeg", .blob).notNull()
                t.column("width", .integer).notNull()
                t.column("height", .integer).notNull()
                t.column("sha256", .text).notNull()
            }
            try db.execute(
                sql: """
                    INSERT INTO newCover SELECT gameId, jpeg, width, height, sha256 FROM cover WHERE origin = 'uploaded';
                    DROP TABLE cover;
                    ALTER TABLE newCover RENAME TO cover;
                    """)
        }
        // Franchises and series pinned to the sidebar, by IGDB name.
        migrator.registerMigration("v3 pins") { db in
            try db.create(table: "pin") { t in
                t.column("kind", .text).notNull().check { ["franchise", "series"].contains($0) }
                t.column("name", .text).notNull()
                t.primaryKey(["kind", "name"])
            }
        }
        // Themes can be pinned too: the kind's CHECK widened, which SQLite does by rebuilding the table.
        migrator.registerMigration("v4 theme pins") { db in
            try db.create(table: "newPin") { t in
                t.column("kind", .text).notNull().check { ["franchise", "series", "theme"].contains($0) }
                t.column("name", .text).notNull()
                t.primaryKey(["kind", "name"])
            }
            try db.execute(sql: "INSERT INTO newPin SELECT kind, name FROM pin; DROP TABLE pin; ALTER TABLE newPin RENAME TO pin")
        }
        // Companies can be pinned too.
        migrator.registerMigration("v5 company pins") { db in
            try db.create(table: "newPin") { t in
                t.column("kind", .text).notNull().check { ["franchise", "series", "theme", "company"].contains($0) }
                t.column("name", .text).notNull()
                t.primaryKey(["kind", "name"])
            }
            try db.execute(sql: "INSERT INTO newPin SELECT kind, name FROM pin; DROP TABLE pin; ALTER TABLE newPin RENAME TO pin")
        }
        // Game Boy Color ROMs filed under Game Boy were looked up in Game Boy first, and some took a
        // Game Boy game's box: look them up again at the next Import.
        migrator.registerMigration("v6 relook up colour ROMs") { db in
            try db.execute(
                sql: """
                    UPDATE rom SET libretroLookedUp = 0
                    WHERE systemId = 'openemu.system.gb' AND (fileName LIKE '%.gbc' OR fileName LIKE '%[C]%')
                    """)
        }
        // Activity is gone (ADR 0007).
        migrator.registerMigration("v7 no activity") { db in
            try db.drop(table: "activitySnapshot")
        }
        migrator.registerMigration("v8 emulator settings") { db in
            try db.alter(table: "game") { t in t.add(column: "runAheadFrames", .integer) }
        }
        // Every Playthrough has a start date: the column becomes NOT NULL, which SQLite does by rebuilding the table.
        migrator.registerMigration("v9 playthrough start required") { db in
            try db.create(table: "newPlaythrough") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("gameId", .integer).notNull().indexed().references("game", onDelete: .cascade)
                t.column("start", .text).notNull().check(sql: partialDateCheck("start"))
                t.column("end", .text).check(sql: partialDateCheck("end"))
                t.column("outcome", .text).check { ["finished", "dropped"].contains($0) }
                t.column("notes", .text)
                t.column("version", .text)
                t.column("playedVia", .text)
            }
            try db.execute(
                sql: """
                    INSERT INTO newPlaythrough SELECT id, gameId, start, end, outcome, notes, version, playedVia FROM playthrough;
                    DROP TABLE playthrough;
                    ALTER TABLE newPlaythrough RENAME TO playthrough;
                    """)
        }
        // Ratings are no longer imported from OpenEmu stars: imported entries go, with the flag and held stars.
        migrator.registerMigration("v10 no imported ratings") { db in
            try db.create(table: "newRatingEntry") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("gameId", .integer).notNull().indexed().references("game", onDelete: .cascade)
                t.column("day", .text).notNull()
                t.column("rating", .integer).check { $0 >= 0 && $0 <= 100 }  // tenths; NULL = cleared
                t.uniqueKey(["gameId", "day"])
            }
            try db.execute(
                sql: """
                    INSERT INTO newRatingEntry SELECT id, gameId, day, rating FROM ratingEntry WHERE NOT imported;
                    DROP TABLE ratingEntry;
                    ALTER TABLE newRatingEntry RENAME TO ratingEntry;
                    """)
            try db.alter(table: "heldOpenEmuData") { t in t.drop(column: "stars") }
        }
        migrator.registerMigration("v11 game boy model") { db in
            try db.alter(table: "game") { t in t.add(column: "gameBoyModel", .text) }
        }
        // ROM folders: a ROM is OpenEmu's (Z_PK and MD5) or a ROM folder's (its name), and a folder
        // ROM can be archived. Loosening NOT NULL is a table rebuild in SQLite.
        migrator.registerMigration("v12 rom folders") { db in
            try db.create(table: "newRom") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("openEmuPk", .integer).unique()
                t.column("md5", .text)
                t.column("folderName", .text)
                t.column("archived", .boolean).notNull().defaults(to: false)
                t.column("fileName", .text).notNull()
                t.column("name", .text)
                t.column("systemId", .text).notNull()
                t.column("missing", .boolean).notNull().defaults(to: false)
                t.column("version", .text)
                t.column("discNumber", .integer)
                t.column("discLabel", .text)
                t.column("gameId", .integer).references("game", onDelete: .cascade)
                t.column("matchKind", .text).check { ["automatic", "confirmed", "manual"].contains($0) }
                t.column("matchedAt", .datetime)
                t.column("suggestedIgdbGameId", .integer)
                t.column("suggestionKind", .text).check { ["checksum", "name"].contains($0) }
                t.column("checksumIgdbGameId", .integer)
                t.column("namesAgree", .boolean)
                t.column("libretroLookedUp", .boolean).notNull().defaults(to: false)
                t.column("libretroBoxart", .text)
                t.column("libretroSnap", .text)
                t.column("libretroTitle", .text)
                t.column("openEmuBoxArt", .text)
                t.uniqueKey(["systemId", "folderName"])
                t.check(sql: "(gameId IS NULL) = (matchKind IS NULL) AND (gameId IS NULL) = (matchedAt IS NULL)")
                t.check(sql: "(openEmuPk IS NULL) = (md5 IS NULL) AND (openEmuPk IS NULL) <> (folderName IS NULL)")
                t.check(sql: "NOT archived OR folderName IS NOT NULL")
            }
            let columns = """
                id, openEmuPk, md5, fileName, name, systemId, missing, version, discNumber, discLabel, gameId, matchKind,
                matchedAt, suggestedIgdbGameId, suggestionKind, checksumIgdbGameId, namesAgree, libretroLookedUp,
                libretroBoxart, libretroSnap, libretroTitle, openEmuBoxArt
                """
            try db.execute(
                sql: """
                    INSERT INTO newRom (\(columns)) SELECT \(columns) FROM rom;
                    DROP TABLE rom;
                    ALTER TABLE newRom RENAME TO rom;
                    CREATE INDEX rom_on_gameId ON rom(gameId);
                    """)
        }
        migrator.registerMigration("v13 players") { db in
            try db.create(table: "player") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("firstName", .text).notNull()
                t.column("lastName", .text).notNull()
                t.column("colour", .text).notNull()
            }
            try db.execute(sql: "CREATE UNIQUE INDEX player_on_name ON player(firstName COLLATE NOCASE, lastName COLLATE NOCASE)")
            try db.create(table: "playthroughPlayer") { t in
                t.column("playthroughId", .integer).notNull().references("playthrough", onDelete: .cascade)
                t.column("playerId", .integer).notNull().indexed().references("player", onDelete: .cascade)
                t.primaryKey(["playthroughId", "playerId"])
            }
        }
        // ROMs are keyed by Platform (ADR 0009): one ROM folder per IGDB Platform, a ROM known by its name in it.
        // `systemId` goes; a ROM folder's ROM (PS2's) keeps its folder's Platform, and an OpenEmu ROM takes its Game's
        // Platform, else its OpenEmu system's most likely one.
        // md5 stays, optional on any ROM. An OpenEmu ROM keeps `openEmuPk` (and no folder name) until
        // `migrate-openemu` moves its file into its Platform's ROM folder.
        migrator.registerMigration("v14 roms keyed by platform") { db in
            // Frozen here, so later changes to the app's tables can't change what this migration did.
            let systemDefaults: [String: Int] = [
                "openemu.system.gb": 33, "openemu.system.snes": 19, "openemu.system.nes": 18, "openemu.system.psx": 7,
                "openemu.system.sg": 29, "openemu.system.gba": 24, "openemu.system.nds": 20, "openemu.system.psp": 38,
                "openemu.system.n64": 4, "openemu.system.gc": 21, "openemu.system.sms": 64, "openemu.system.scd": 78,
                "openemu.system.saturn": 32, "openemu.system.gg": 35, "openemu.system.pcecd": 150, "ludeum.folder.ps2": 8,
            ]
            let names: [Int: String] = [
                33: "Game Boy", 19: "Super Nintendo Entertainment System", 18: "Nintendo Entertainment System", 7: "PlayStation",
                29: "Sega Mega Drive/Genesis", 24: "Game Boy Advance", 20: "Nintendo DS", 38: "PlayStation Portable",
                4: "Nintendo 64", 21: "Nintendo GameCube", 64: "Sega Master System/Mark III", 78: "Sega CD", 32: "Sega Saturn",
                35: "Sega Game Gear", 150: "Turbografx-16/PC Engine CD", 8: "PlayStation 2",
            ]
            // An unmatched ROM needs its system's Platform: one this table doesn't know stops the migration by name.
            let unknown = try String.fetchAll(
                db,
                sql: """
                    SELECT DISTINCT systemId FROM rom WHERE gameId IS NULL
                    AND systemId NOT IN (\(databaseQuestionMarks(count: systemDefaults.count))) ORDER BY systemId
                    """, arguments: StatementArguments(Array(systemDefaults.keys)))
            if !unknown.isEmpty { throw UnknownOpenEmuSystems(systems: unknown) }
            // An unmatched ROM's Platform, and a ROM folder's, recorded if the journal doesn't know it yet.
            for (system, id) in systemDefaults {
                try db.execute(
                    sql: """
                        INSERT OR IGNORE INTO platform (id, name)
                        SELECT ?, ? WHERE EXISTS (SELECT 1 FROM rom WHERE systemId = ? AND (gameId IS NULL OR folderName IS NOT NULL))
                        """, arguments: [id, names[id], system])
            }
            try db.create(table: "newRom") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("platformId", .integer).notNull().references("platform")
                t.column("folderName", .text)
                t.column("openEmuPk", .integer).unique()
                t.column("md5", .text)
                t.column("archived", .boolean).notNull().defaults(to: false)
                t.column("fileName", .text).notNull()
                t.column("name", .text)
                t.column("missing", .boolean).notNull().defaults(to: false)
                t.column("version", .text)
                t.column("discNumber", .integer)
                t.column("discLabel", .text)
                t.column("gameId", .integer).references("game", onDelete: .cascade)
                t.column("matchKind", .text).check { ["automatic", "confirmed", "manual"].contains($0) }
                t.column("matchedAt", .datetime)
                t.column("suggestedIgdbGameId", .integer)
                t.column("suggestionKind", .text).check { ["checksum", "name"].contains($0) }
                t.column("checksumIgdbGameId", .integer)
                t.column("namesAgree", .boolean)
                t.column("libretroLookedUp", .boolean).notNull().defaults(to: false)
                t.column("libretroBoxart", .text)
                t.column("libretroSnap", .text)
                t.column("libretroTitle", .text)
                t.column("openEmuBoxArt", .text)
                t.uniqueKey(["platformId", "folderName"])
                t.check(sql: "(gameId IS NULL) = (matchKind IS NULL) AND (gameId IS NULL) = (matchedAt IS NULL)")
                t.check(sql: "(openEmuPk IS NULL) <> (folderName IS NULL)")
                t.check(sql: "NOT archived OR folderName IS NOT NULL")
            }
            let systemDefault =
                "CASE r.systemId "
                + systemDefaults.map { "WHEN '\($0.key)' THEN \($0.value)" }.joined(separator: " ") + " END"
            let columns = [
                "id", "folderName", "openEmuPk", "md5", "archived", "fileName", "name", "missing", "version", "discNumber",
                "discLabel", "gameId", "matchKind", "matchedAt", "suggestedIgdbGameId", "suggestionKind", "checksumIgdbGameId",
                "namesAgree", "libretroLookedUp", "libretroBoxart", "libretroSnap", "libretroTitle", "openEmuBoxArt",
            ]
            try db.execute(
                sql: """
                    INSERT INTO newRom (platformId, \(columns.joined(separator: ", ")))
                    SELECT COALESCE(CASE WHEN r.folderName IS NOT NULL THEN \(systemDefault) END, g.platformId, \(systemDefault)),
                        \(columns.map { "r.\($0)" }.joined(separator: ", "))
                    FROM rom r LEFT JOIN game g ON g.id = r.gameId;
                    DROP TABLE rom;
                    ALTER TABLE newRom RENAME TO rom;
                    CREATE INDEX rom_on_gameId ON rom(gameId);
                    """)
        }
        // Covers no longer fall back to OpenEmu's Box art: upload, then libretro, then IGDB.
        migrator.registerMigration("v15 no openemu box art") { db in
            try db.alter(table: "rom") { t in t.drop(column: "openEmuBoxArt") }
        }
        // OpenEmu is gone (ADR 0009): every ROM is a ROM folder's, known by its name, so `openEmuPk` goes and
        // `folderName` is required; Sync's tables go too. Only once no ROM is OpenEmu's (the since-removed
        // `migrate-openemu` moved them): this refuses rather than lose a ROM.
        migrator.registerMigration("v16 no openemu") { db in
            if try Bool.fetchOne(db, sql: "SELECT EXISTS (SELECT 1 FROM rom WHERE openEmuPk IS NOT NULL)")! {
                throw OpenEmuROMsRemain()
            }
            for table in ["syncedCollection", "syncedCover", "openEmuLibrary"] { try db.execute(sql: "DROP TABLE IF EXISTS \(table)") }
            try db.create(table: "newRom") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("platformId", .integer).notNull().references("platform")
                t.column("folderName", .text).notNull()
                t.column("md5", .text)
                t.column("archived", .boolean).notNull().defaults(to: false)
                t.column("fileName", .text).notNull()
                t.column("name", .text)
                t.column("missing", .boolean).notNull().defaults(to: false)
                t.column("version", .text)
                t.column("discNumber", .integer)
                t.column("discLabel", .text)
                t.column("gameId", .integer).references("game", onDelete: .cascade)
                t.column("matchKind", .text).check { ["automatic", "confirmed", "manual"].contains($0) }
                t.column("matchedAt", .datetime)
                t.column("suggestedIgdbGameId", .integer)
                t.column("suggestionKind", .text).check { ["checksum", "name"].contains($0) }
                t.column("checksumIgdbGameId", .integer)
                t.column("namesAgree", .boolean)
                t.column("libretroLookedUp", .boolean).notNull().defaults(to: false)
                t.column("libretroBoxart", .text)
                t.column("libretroSnap", .text)
                t.column("libretroTitle", .text)
                t.uniqueKey(["platformId", "folderName"])
                t.check(sql: "(gameId IS NULL) = (matchKind IS NULL) AND (gameId IS NULL) = (matchedAt IS NULL)")
            }
            let columns = [
                "id", "platformId", "folderName", "md5", "archived", "fileName", "name", "missing", "version", "discNumber",
                "discLabel", "gameId", "matchKind", "matchedAt", "suggestedIgdbGameId", "suggestionKind", "checksumIgdbGameId",
                "namesAgree", "libretroLookedUp", "libretroBoxart", "libretroSnap", "libretroTitle",
            ].joined(separator: ", ")
            try db.execute(
                sql: """
                    INSERT INTO newRom (\(columns)) SELECT \(columns) FROM rom;
                    DROP TABLE rom;
                    ALTER TABLE newRom RENAME TO rom;
                    CREATE INDEX rom_on_gameId ON rom(gameId);
                    """)
        }
        // A ROM whose subfolder holds its Discs but no playlist, for the Review queue. The next Import sets it.
        migrator.registerMigration("v17 rom needs playlist") { db in
            try db.alter(table: "rom") { t in t.add(column: "needsPlaylist", .boolean).notNull().defaults(to: false) }
        }
        migrator.registerMigration("v18 rom in both forms") { db in
            try db.alter(table: "rom") { t in t.add(column: "inBothForms", .boolean).notNull().defaults(to: false) }
        }
        // An archived ROM's checksum: the CRC32 its archive's index gives its dump, where a loose one has an MD5.
        migrator.registerMigration("v19 rom crc") { db in
            try db.alter(table: "rom") { t in t.add(column: "crc", .text) }
        }
        // Face-off: Battles (`result` says which of `gameAId` and `gameBId` won, or `same`), skipped pairs, and
        // Kept Ratings, set aside until their Game fights a Battle after `afterBattleId`. Days are local, like Ratings'.
        migrator.registerMigration("v20 face-off") { db in
            try db.create(table: "battle") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("gameAId", .integer).notNull().indexed().references("game", onDelete: .cascade)
                t.column("gameBId", .integer).notNull().indexed().references("game", onDelete: .cascade)
                t.column("result", .text).notNull().check { ["a", "b", "same"].contains($0) }
                t.column("day", .text).notNull()
                t.check(sql: "gameAId <> gameBId")
            }
            try db.create(table: "battleSkip") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("gameAId", .integer).notNull().indexed().references("game", onDelete: .cascade)
                t.column("gameBId", .integer).notNull().indexed().references("game", onDelete: .cascade)
                t.column("day", .text).notNull()
            }
            try db.create(table: "keptRating") { t in
                t.primaryKey("gameId", .integer).references("game", onDelete: .cascade)
                t.column("afterBattleId", .integer).notNull()
            }
        }
        // Want to buy joins the Intents. SQLite can't change a CHECK in place, so `game` is rebuilt as it stands, keeping
        // its AUTOINCREMENT high-water mark so a new Game never takes a deleted one's id.
        migrator.registerMigration("v21 want to buy") { db in
            let seq = try Int64.fetchOne(db, sql: "SELECT seq FROM sqlite_sequence WHERE name = 'game'")
            try db.create(table: "newGame") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("platformId", .integer).notNull().references("platform")
                t.column("igdbGameId", .integer)
                t.column("igdbName", .text)
                t.column("name", .text)
                t.column("nameOverride", .text)
                t.column("childhood", .boolean).notNull().defaults(to: false)
                t.column("intent", .text).check { ["backlog", "upNext", "wantToBuy"].contains($0) }
                t.column("intentSetAt", .datetime)
                t.column("runAheadFrames", .integer)
                t.column("gameBoyModel", .text)
                t.uniqueKey(["igdbGameId", "platformId"])
                t.check(sql: "COALESCE(nameOverride, igdbName, name) IS NOT NULL")
                t.check(sql: "intent IS NOT NULL OR intentSetAt IS NULL")
            }
            let columns = [
                "id", "platformId", "igdbGameId", "igdbName", "name", "nameOverride", "childhood", "intent", "intentSetAt",
                "runAheadFrames", "gameBoyModel",
            ].joined(separator: ", ")
            try db.execute(
                sql: """
                    INSERT INTO newGame (\(columns)) SELECT \(columns) FROM game;
                    DROP TABLE game;
                    ALTER TABLE newGame RENAME TO game;
                    """)
            if let seq {
                // An empty `game` has no row here yet.
                try db.execute(sql: "UPDATE sqlite_sequence SET seq = MAX(seq, ?) WHERE name = 'game'", arguments: [seq])
                if db.changesCount == 0 {
                    try db.execute(sql: "INSERT INTO sqlite_sequence (name, seq) VALUES ('game', ?)", arguments: [seq])
                }
            }
        }
        // Copies (ADR 0011): the ones I record by hand get their own table, and a ROM, being a Copy too, takes the same
        // fields. Every ROM's Regions start as what its name's tags say.
        migrator.registerMigration("v22 copies") { db in
            try db.create(table: "copy") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("gameId", .integer).notNull().indexed().references("game", onDelete: .cascade)
                t.column("kind", .text).notNull().check { ["physical", "digital", "physicalAndDigital"].contains($0) }
                t.column("regions", .text)
                t.column("acquiredOn", .text).check(sql: partialDateCheck("acquiredOn"))
                t.column("acquiredFrom", .text)
                t.column("price", .text)
                t.column("currency", .text)
                t.column("gone", .boolean).notNull().defaults(to: false)
                t.column("goneOn", .text).check(sql: partialDateCheck("goneOn"))
                t.column("goneTo", .text)
                t.check(sql: "(price IS NULL) = (currency IS NULL)")
                t.check(sql: "gone OR (goneOn IS NULL AND goneTo IS NULL)")
            }
            try db.alter(table: "rom") { t in
                t.add(column: "regions", .text)
                t.add(column: "acquiredOn", .text).check(sql: partialDateCheck("acquiredOn"))
                t.add(column: "acquiredFrom", .text)
                t.add(column: "price", .text)
                t.add(column: "currency", .text)
            }
            for row in try Row.fetchAll(db, sql: "SELECT id, COALESCE(name, folderName) AS name FROM rom") {
                let regions = Regions.encode(ROMName(row["name"]).regionNames)
                if regions != nil { try db.execute(sql: "UPDATE rom SET regions = ? WHERE id = ?", arguments: [regions, row["id"]]) }
            }
        }
        // A Playthrough says the Copy it was played on, which can't be deleted while it does, in place of its free-text
        // Version and Played via. A Version that's one of its Game's ROMs' becomes that ROM (a playlist before its Discs);
        // any other, and any Played via, goes into its notes, so nothing is lost.
        migrator.registerMigration("v23 playthrough copy") { db in
            try db.alter(table: "playthrough") { t in
                t.add(column: "romId", .integer).indexed().references("rom", onDelete: .restrict)
                t.add(column: "copyId", .integer).indexed().references("copy", onDelete: .restrict)
            }
            let rows = try Row.fetchAll(
                db,
                sql: """
                    SELECT id, gameId, notes, NULLIF(TRIM(version), '') AS version, NULLIF(TRIM(playedVia), '') AS playedVia
                    FROM playthrough WHERE NULLIF(TRIM(version), '') IS NOT NULL OR NULLIF(TRIM(playedVia), '') IS NOT NULL
                    """)
            for row in rows {
                var rom: Int64?
                if let version: String = row["version"] {
                    let roms = try Row.fetchAll(
                        db, sql: "SELECT id, fileName, version, discNumber FROM rom WHERE gameId = ?", arguments: [row["gameId"]])
                    rom =
                        roms.filter { r in
                            let fileName: String = r["fileName"]
                            return (r["version"] ?? ROMName((fileName as NSString).deletingPathExtension).version) == version
                        }
                        .min { a, b in
                            func key(_ r: Row) -> (Int, Int, Int64) {
                                ((r["fileName"] as String).lowercased().hasSuffix(".m3u") ? 0 : 1, r["discNumber"] ?? 0, r["id"])
                            }
                            return key(a) < key(b)
                        }?["id"]
                }
                let kept = [
                    row["notes"] as String?, rom == nil ? (row["version"] as String?).map { "Version: \($0)" } : nil,
                    (row["playedVia"] as String?).map { "Played via \($0)" },
                ]
                .compactMap { $0 }.filter { !$0.isEmpty }
                try db.execute(
                    sql: "UPDATE playthrough SET romId = ?, notes = ? WHERE id = ?",
                    arguments: [rom, kept.isEmpty ? nil : kept.joined(separator: "\n"), row["id"]])
            }
            try db.alter(table: "playthrough") { t in
                t.drop(column: "version")
                t.drop(column: "playedVia")
            }
        }
        // A title match now also tries umlauts and macrons spelled out, as Redump writes them (Einhaender, Ookami): look
        // up again, at the next Import, each ROM whose file name, name or Game's IGDB name isn't all ASCII.
        migrator.registerMigration("v24 relook up spelled-out titles") { db in
            try db.execute(
                sql: """
                    UPDATE rom SET libretroLookedUp = 0
                    WHERE fileName GLOB '*[^ -~]*' OR name GLOB '*[^ -~]*'
                        OR gameId IN (SELECT id FROM game WHERE igdbName GLOB '*[^ -~]*')
                    """)
        }
        // A ROM Matched after its Import was never looked up by its Game's IGDB name, and a title match missed No-Intro's
        // article before a subtitle (`Legend of Zelda, The - Spirit Tracks`): look up again, at the next Import, each ROM
        // with no Box art.
        migrator.registerMigration("v25 relook up ROMs with no Box art") { db in
            try db.execute(sql: "UPDATE rom SET libretroLookedUp = 0 WHERE libretroBoxart IS NULL")
        }
        // A title match now tries, last, with small words No-Intro leaves out dropped (`Spider-Man and the X-Men in
        // Arcade's Revenge`): look up again, at the next Import, each ROM with no Box art.
        migrator.registerMigration("v26 relook up ROMs with no Box art without small words") { db in
            try db.execute(sql: "UPDATE rom SET libretroLookedUp = 0 WHERE libretroBoxart IS NULL")
        }
        // A ROM is now also looked up by the name I gave its Game: look up again, at the next Import, each ROM with no Box
        // art whose Game has one.
        migrator.registerMigration("v27 relook up ROMs of renamed Games") { db in
            try db.execute(
                sql: """
                    UPDATE rom SET libretroLookedUp = 0
                    WHERE libretroBoxart IS NULL AND gameId IN (SELECT id FROM game WHERE nameOverride IS NOT NULL)
                    """)
        }
        // A name led by its title's initials (`CTR - Crash Team Racing`) is now found by the title: look up again, at the
        // next Import, each ROM with no Box art.
        migrator.registerMigration("v28 relook up ROMs with no Box art by initialed names") { db in
            try db.execute(sql: "UPDATE rom SET libretroLookedUp = 0 WHERE libretroBoxart IS NULL")
        }
        // A Game can have a Highlight note, shown at the top of its page.
        migrator.registerMigration("v29 highlight notes") { db in
            try db.alter(table: "game") { t in t.add(column: "highlightNote", .text) }
        }
        // A Game can have Attachments (ADR 0014): files about it, kept in its own folder in the Data folder's `Attachments/`,
        // which the journal names and remembers by its path there.
        migrator.registerMigration("v30 attachments") { db in
            try db.alter(table: "game") { t in t.add(column: "attachmentFolder", .text) }
            try db.execute(sql: "CREATE UNIQUE INDEX game_on_attachmentFolder ON game(attachmentFolder COLLATE NOCASE)")
            try db.create(table: "attachment") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("gameId", .integer).notNull().indexed().references("game", onDelete: .cascade)
                t.column("fileName", .text).notNull().collate(.nocase)
                t.column("manual", .boolean).notNull().defaults(to: false)
                t.column("missing", .boolean).notNull().defaults(to: false)
                t.uniqueKey(["gameId", "fileName"])
            }
        }
        // Every row says when it was added and last changed (ADR 0015). Rows from before have neither, so they take the
        // start of the day this came in, Sydney time.
        migrator.registerMigration("v31 row timestamps") { db in
            for table in try String.fetchAll(
                db, sql: "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%' AND name <> 'grdb_migrations'")
            {
                try keepTimestamps(db, on: table)
            }
        }
        // Every Copy, ROMs included, can have Notes.
        migrator.registerMigration("v32 copy notes") { db in
            for table in ["copy", "rom"] {
                try db.alter(table: table) { t in t.add(column: "notes", .text) }
                try keepTimestamps(db, on: table)
            }
        }
        // The OpenEmu data held for ROMs left unmatched by the first Import went once none were left: an answer no
        // longer applies any.
        migrator.registerMigration("v33 no held openemu data") { db in
            try db.drop(table: "heldOpenEmuData")
        }
        // Lists went: pinned themes, franchises, series and companies took their place. The ones in my journal were exported
        // to a file before this came in, since deleted.
        migrator.registerMigration("v34 no lists") { db in
            try db.drop(table: "listGame")
            try db.drop(table: "list")
        }
        // A Bundle is a row of `game` marked as one, so it shares a Game's IGDB link, Cover, Attachments, Highlight note,
        // Copies and ROM Matching, and contains Games through `bundleGame` (ADR 0016). A Game a Bundle contains can't be
        // deleted.
        migrator.registerMigration("v35 bundles") { db in
            try db.alter(table: "game") { t in t.add(column: "bundle", .boolean).notNull().defaults(to: false) }
            try keepTimestamps(db, on: "game")
            try db.create(table: "bundleGame") { t in
                t.column("bundleId", .integer).notNull().references("game", onDelete: .cascade)
                t.column("gameId", .integer).notNull().indexed().references("game", onDelete: .restrict)
                t.primaryKey(["bundleId", "gameId"])
            }
            try keepTimestamps(db, on: "bundleGame")
        }
        // The journal says which ROMs there are (ADR 0017): a file in a ROM folder that isn't one is a Stray file, which
        // the Import lists rather than records as a ROM.
        migrator.registerMigration("v36 stray files") { db in
            try db.create(table: "strayFile") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("platformId", .integer).notNull()
                t.column("name", .text).notNull()
                t.column("fileName", .text).notNull()
                t.uniqueKey(["platformId", "name"])
            }
            try keepTimestamps(db, on: "strayFile")
        }
        // A ROM whose name has no region tag takes its Regions from its checksum, at the next Import: every ROM with
        // none is to be looked up, the ones already in the journal included. One whose name has tags `v22` couldn't
        // read, and the name reader now can (GoodTools' `(UEJ)`), takes them from its name first, as `v22` would now.
        migrator.registerMigration("v37 regions looked up") { db in
            try db.alter(table: "rom") { t in t.add(column: "regionsLookedUp", .boolean).notNull().defaults(to: false) }
            try keepTimestamps(db, on: "rom")
            for row in try Row.fetchAll(db, sql: "SELECT id, name FROM rom WHERE regions IS NULL") {
                guard let regions = Regions.encode(ROMName(row["name"] ?? "").regionNames) else { continue }
                try db.execute(sql: "UPDATE rom SET regions = ? WHERE id = ?", arguments: [regions, row["id"]])
            }
        }
        // Box art no longer comes from libretro-thumbnails (ADR 0020): what each ROM kept of it goes. Its `updatedAt`
        // trigger watches those columns, so it goes first and comes back watching the rest; no row's timestamps change.
        migrator.registerMigration("v38 no libretro") { db in
            try db.execute(sql: "DROP TRIGGER rom_updatedAt")
            try db.alter(table: "rom") { t in
                for column in ["libretroLookedUp", "libretroBoxart", "libretroSnap", "libretroTitle"] { t.drop(column: column) }
            }
            try keepTimestamps(db, on: "rom")
        }
        // A PlayStation Game can have its own CD read speedup; null is DuckStation's own setting.
        migrator.registerMigration("v39 cd read speedup") { db in
            try db.alter(table: "game") { t in t.add(column: "cdReadSpeedup", .integer) }
            try keepTimestamps(db, on: "game")
        }
        // A ROM's Serials, read off its Discs: each one's in Disc order, null for a Disc with none, or null for a ROM
        // whose Discs have none. Every PlayStation ROM's are read at the next Import (ADR 0021).
        migrator.registerMigration("v40 serials") { db in
            try db.alter(table: "rom") { t in
                t.add(column: "serials", .text)
                t.add(column: "serialsLookedUp", .boolean).notNull().defaults(to: false)
            }
            try keepTimestamps(db, on: "rom")
        }
        // A PlayStation Game can have its own CD seek speedup; null is DuckStation's own setting.
        migrator.registerMigration("v41 cd seek speedup") { db in
            try db.alter(table: "game") { t in t.add(column: "cdSeekSpeedup", .integer) }
            try keepTimestamps(db, on: "game")
        }
        // The Disc a multi-disc ROM last started on, by its number, to start on next time; null before its first Play
        // (ADR 0026).
        migrator.registerMigration("v42 last disc") { db in
            try db.alter(table: "rom") { t in t.add(column: "lastDisc", .integer) }
            try keepTimestamps(db, on: "rom")
        }
        // A PlayStation Game's own settings are DuckStation's, set in its Game Properties (ADR 0029): its CD speedups go,
        // and so does its run-ahead, which is kept for MesenCE's and ares's Games. The `updatedAt` trigger watches those
        // columns, so it goes first and comes back watching the rest; no row's timestamps change.
        migrator.registerMigration("v43 no duckstation settings") { db in
            try db.execute(sql: "DROP TRIGGER game_updatedAt")
            try db.execute(sql: "UPDATE game SET runAheadFrames = NULL WHERE platformId = 7")  // PlayStation
            try db.alter(table: "game") { t in
                t.drop(column: "cdReadSpeedup")
                t.drop(column: "cdSeekSpeedup")
            }
            try keepTimestamps(db, on: "game")
        }
        // Lists are back (ADR 0039), for groups of Games that nothing about the Games says, which pins can't give. They start
        // empty: the ones `v34 no lists` dropped stay gone.
        migrator.registerMigration("v44 lists") { db in
            try db.create(table: "list") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("name", .text).notNull().unique().collate(.nocase)
            }
            try db.create(table: "listGame") { t in
                t.column("listId", .integer).notNull().references("list", onDelete: .cascade)
                t.column("gameId", .integer).notNull().indexed().references("game", onDelete: .cascade)
                t.primaryKey(["listId", "gameId"])
            }
            try keepTimestamps(db, on: "list")
            try keepTimestamps(db, on: "listGame")
        }
        // A Windows Game's own CPU speed in 86Box (ADR 0041). The `updatedAt` trigger is made to watch every column, so it
        // comes back watching this one too; no row's timestamps change.
        migrator.registerMigration("v45 cpu speed") { db in
            try db.execute(sql: "DROP TRIGGER game_updatedAt")
            try db.alter(table: "game") { t in t.add(column: "cpuMegahertz", .integer) }
            try keepTimestamps(db, on: "game")
        }
        // The program a DOS Game starts with in DOSBox Staging (ADR 0042). The trigger comes back watching it, as in v45.
        migrator.registerMigration("v46 dos program") { db in
            try db.execute(sql: "DROP TRIGGER game_updatedAt")
            try db.alter(table: "game") { t in t.add(column: "dosProgram", .text) }
            try keepTimestamps(db, on: "game")
        }
        // Want to buy leaves the Intents for a flag of its own (ADR 0043): a Game whose Intent was Want to buy has the flag
        // and no Intent, its date dropped with it. Moved before the trigger comes back, so no row's timestamps change.
        // `intent`'s CHECK still allows `wantToBuy`, as changing it means rebuilding `game`, which so much references.
        migrator.registerMigration("v47 want to buy flag") { db in
            try db.execute(sql: "DROP TRIGGER game_updatedAt")
            try db.alter(table: "game") { t in t.add(column: "wantToBuy", .boolean).notNull().defaults(to: false) }
            try db.execute(sql: "UPDATE game SET wantToBuy = 1, intent = NULL, intentSetAt = NULL WHERE intent = 'wantToBuy'")
            try keepTimestamps(db, on: "game")
        }
        // A Finished or Dropped Playthrough has an end date (CHECK). SQLite adds a CHECK only by rebuilding the table, as in
        // v9; every row and its timestamps are kept, and its indexes and triggers come back. Fails, changing nothing, while
        // any ended Playthrough has no end date: it's given one in the app first.
        migrator.registerMigration("v48 ended playthrough has an end") { db in
            try db.create(table: "newPlaythrough") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("gameId", .integer).notNull().references("game", onDelete: .cascade)
                t.column("start", .text).notNull().check(sql: partialDateCheck("start"))
                t.column("end", .text).check(sql: partialDateCheck("end"))
                t.column("outcome", .text).check { ["finished", "dropped"].contains($0) }
                t.column("notes", .text)
                t.column("romId", .integer).references("rom", onDelete: .restrict)
                t.column("copyId", .integer).references("copy", onDelete: .restrict)
                t.column("createdAt", .datetime).notNull().defaults(sql: "'\(beforeTimestamps)'")
                t.column("updatedAt", .datetime).notNull().defaults(sql: "'\(beforeTimestamps)'")
                t.check(sql: "outcome IS NULL OR \"end\" IS NOT NULL")
            }
            try db.execute(
                sql: """
                    INSERT INTO newPlaythrough (id, gameId, start, "end", outcome, notes, romId, copyId, createdAt, updatedAt)
                        SELECT id, gameId, start, "end", outcome, notes, romId, copyId, createdAt, updatedAt FROM playthrough;
                    DROP TABLE playthrough;
                    ALTER TABLE newPlaythrough RENAME TO playthrough;
                    CREATE INDEX playthrough_on_gameId ON playthrough(gameId);
                    CREATE INDEX playthrough_on_romId ON playthrough(romId);
                    CREATE INDEX playthrough_on_copyId ON playthrough(copyId);
                    """)
            try keepTimestamps(db, on: "playthrough")
        }
        // A Game can have Review notes, written from beside its Rating.
        migrator.registerMigration("v49 review notes") { db in
            try db.alter(table: "game") { t in t.add(column: "reviewNotes", .text) }
            try keepTimestamps(db, on: "game")
        }
        // A Game can be set to Own scores only, so its players' scores are never its Original's, borrowed.
        migrator.registerMigration("v50 own scores only") { db in
            try db.alter(table: "game") { t in t.add(column: "ownScoresOnly", .boolean).notNull().defaults(to: false) }
            try keepTimestamps(db, on: "game")
        }
        return migrator
    }

    /// The time now as GRDB's `Date` encoding (UTC, to the millisecond), for SQL.
    private static let now = "strftime('%Y-%m-%d %H:%M:%f', 'now')"

    /// `createdAt` and `updatedAt` of the rows there were before `v31 row timestamps`: 00:00 on 2026-10-15 in Sydney.
    static let beforeTimestamps = "2026-10-14 13:00:00.000"

    /// Keeps `table`'s `createdAt` and `updatedAt` (ADR 0015), adding them if it hasn't got them, as `beforeTimestamps` for
    /// the rows it already has. Triggers set both on insert, and `updatedAt` on any update that changes another column, unless the
    /// update sets `updatedAt` itself; an update that changes nothing leaves it alone. Every migration that creates a table,
    /// or adds a column to one, calls this again for it, so the triggers watch every column.
    static func keepTimestamps(_ db: Database, on table: String) throws {
        let timestamps = ["createdAt", "updatedAt"]
        let columns = try db.columns(in: table).map(\.name)
        for column in timestamps where !columns.contains(column) {
            try db.execute(
                sql: "ALTER TABLE \(table.quotedDatabaseIdentifier) ADD COLUMN \(column) DATETIME NOT NULL DEFAULT '\(beforeTimestamps)'")
        }
        let watched = columns.filter { !timestamps.contains($0) }.map(\.quotedDatabaseIdentifier)
        let t = table.quotedDatabaseIdentifier
        try db.execute(
            sql: """
                DROP TRIGGER IF EXISTS \("\(table)_createdAt".quotedDatabaseIdentifier);
                CREATE TRIGGER \("\(table)_createdAt".quotedDatabaseIdentifier) AFTER INSERT ON \(t) BEGIN
                    UPDATE \(t) SET createdAt = \(now), updatedAt = \(now) WHERE rowid = NEW.rowid;
                END;
                DROP TRIGGER IF EXISTS \("\(table)_updatedAt".quotedDatabaseIdentifier);
                CREATE TRIGGER \("\(table)_updatedAt".quotedDatabaseIdentifier) AFTER UPDATE ON \(t)
                WHEN NEW.updatedAt IS OLD.updatedAt
                    AND (\(watched.map { "NEW.\($0)" }.joined(separator: ", "))) IS NOT (\(watched.map { "OLD.\($0)" }.joined(separator: ", ")))
                BEGIN
                    UPDATE \(t) SET updatedAt = \(now) WHERE rowid = NEW.rowid;
                END;
                """)
    }
}
