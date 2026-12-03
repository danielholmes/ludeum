import AppKit
import LudeumCore
import SwiftUI

/// Game detail: the editable right-hand pane. Every change is saved straight away.
struct GameDetailView: View {
    let services: Services
    let id: GameID
    /// Opens the Library with a filter, e.g. every Game in this one's series.
    let browse: (LibraryFilter) -> Void
    /// Opens another Game, e.g. an Expansion's Base game.
    let open: (GameID) -> Void
    /// Shows a List it's in.
    let openList: (GameList) -> Void
    /// Called after the Game is deleted.
    let deleted: () -> Void

    @State private var game: Game?
    @State private var platform: IGDBPlatform?
    @State private var history: [RatingEntry] = []
    @State private var playthroughs: [Playthrough] = []
    @State private var players: [Player] = []
    @State private var roms: [LudeumROM] = []
    /// The ROMs Play can open: its own, else its Bundles' too (`romsToPlay`).
    @State private var playROMs: [LudeumROM] = []
    /// The Discs its Play can start on, when it opens a multi-disc ROM.
    @State private var discs: [PlayDisc] = []
    /// The Resume state its Play starts from, when its Emulator keeps one (ADR 0034): read when the ROMs change, when a
    /// state is deleted here and whenever Ludeum becomes active, back from the Emulator that saves it.
    @State private var resume: SaveState?
    /// The hand-recorded Copies; the ROMs are Copies too.
    @State private var copies: [Copy] = []
    @State private var editingCopy: CopyEdit?
    @State private var deletingCopy: Copy?
    @State private var deletingROM: LudeumROM?
    /// A ROM picked to Add to this Game, until it's Added or cancelled.
    @State private var pickedROM: PickedROM?
    @State private var emulatorSettings = EmulatorSettings()
    @State private var showingHistory = false
    @State private var showingReviewNotes = false
    /// Each present ROM file's created and modified dates, by ROM id, read from disk.
    /// Each present ROM's files on disk, read off the main thread.
    @State private var romFiles: [Int64: [ROMFileInfo]] = [:]
    /// What's inside each of those files that's an archive, by its file.
    @State private var archiveListings: [URL: ArchiveListing] = [:]
    /// ROMs whose files are shown.
    @State private var expandedROMs: Set<Int64> = []
    @State private var facts = GameFacts.none
    /// How long RetroAchievements' players take with the set for its Platform, shown under IGDB's time to beat.
    @State private var retroAchievementsTime: RetroAchievementsTime?
    /// What its RetroAchievements time is found by: the Game, its IGDB link and its ROMs.
    private var retroAchievementsLookup: [Int64] { [id, game?.igdbGameId ?? -1] + roms.map(\.id) }
    /// LaunchBox's community rating: its LaunchBox players' score, shown beside IGDB's.
    @State private var launchBoxScore: CommunityScore?
    /// LaunchBox's Screenshots for it that IGDB doesn't have, shown after IGDB's; whether they couldn't be looked up.
    @State private var launchBoxScreenshots: [String] = []
    @State private var launchBoxScreenshotsFailed = false
    /// What it's an Expansion of, if it's one; and its Expansions in the journal, if it has any.
    @State private var baseGame: BaseGameLine?
    @State private var expansions: [Game] = []
    /// The Bundles containing it, with what of theirs it shows: Copies, Attachments, Highlight notes.
    @State private var bundles: [BundleShare] = []
    @State private var editing: PlaythroughEdit?
    @State private var linking = false
    @State private var editingGame = false
    @State private var deletion: DeletionSummary?
    @State private var deletingPlaythrough: Playthrough?
    /// A ROM about to be Renamed, with the name it's offered, for the confirmation.
    @State private var renaming: RenameOffer?
    /// A delete is running: nothing here can be changed until it's done.
    @State private var deleteRunning = false
    @State private var error: String?
    /// Why the last Play didn't open, shown under Play.
    @State private var playError: String?
    /// An Emulator version problem found on Play: refused (too old), or a once-per-launch warning.
    @State private var versionAlert: (title: String, message: String)?

    var body: some View {
        if let game {
            form(game).disabled(deleteRunning)
        } else {
            ContentUnavailableView(
                error == nil ? "Game not found" : "Couldn't read this Game", systemImage: "gamecontroller",
                description: error.map(Text.init)
            )
            .task(id: id) { load() }
        }
    }

    private func form(_ game: Game) -> some View {
        Form {
            // Identity and actions: what the Game is, and playing it.
            Section {
                HStack(alignment: .top, spacing: 16) {
                    // The Cover in its own shape (SNES boxes are wide), at the top of its column.
                    CoverView(services: services, game: id, name: game.name, fitsImage: true)
                        .frame(width: 150).frame(maxHeight: 200, alignment: .top)
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(game.name).font(.title).bold().textSelection(.enabled)
                            Spacer()
                            Button("Edit Game", systemImage: "pencil") { editingGame = true }
                                .labelStyle(.iconOnly).buttonStyle(.hover).help("Name, Highlight note, Cover, IGDB link and deleting")
                        }
                        if let platform {
                            Text([platform.name, facts.releaseYear.map(String.init)].compactMap { $0 }.joined(separator: " · "))
                                .foregroundStyle(.secondary)
                        }
                        if let baseGame { ExpansionOfLine(line: baseGame, open: open) }
                        if !expansions.isEmpty { ExpansionsLine(games: expansions, open: open) }
                        if !bundles.isEmpty { BundledInLine(bundles: bundles.map(\.bundle), open: open) }
                        OpenManualButton(services: services, game: id)
                        if !game.isBundle, !playROMs.isEmpty, !playROMs.allSatisfy(\.missing) {
                            playControls
                            if let message = playError ?? emulator.flatMap(services.versions.refusalMessage) {
                                ErrorText(message)
                            }
                        }
                    }
                }
                if let note = game.highlightNote { HighlightNote(text: note) }
                ForEach(bundles) { share in
                    if let note = share.bundle.highlightNote { HighlightNote(text: "\(share.bundle.name): \(note)") }
                }
            }

            if game.isBundle {
                // A Bundle has no journal of its own: its Games do (ADR 0016).
                BundleContentsSection(services: services, bundle: game, open: open)
            } else {
                // My journal: what I think of it and when I played it.
                Section("My journal") {
                    // Mine, the players' and the critics' alike: a label above the value, lined up along the bottom.
                    HStack(alignment: .lastTextBaseline, spacing: 28) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Mine").font(FactStyle.label).foregroundStyle(.secondary)
                            RatingEditor(
                                rating: game.rating, hasHistory: !history.isEmpty, hasReviewNotes: game.reviewNotes != nil,
                                set: { rating in save { try $0.setRating(id, rating) } }, showHistory: { showingHistory = true },
                                showReviewNotes: { showingReviewNotes = true })
                        }
                        CommunityScores(
                            igdbPlayers: facts.playerScore(ownOnly: game.ownScoresOnly), launchBoxPlayers: launchBoxScore,
                            critics: facts.criticScore,
                            stacked: true)
                    }
                    IntentRow(
                        intent: Binding(get: { game.intent }, set: { new in save { try $0.setIntent(id, new) } }),
                        intentSetAt: game.intentSetAt,
                        wantToBuy: Binding(get: { game.wantToBuy }, set: { new in save { try $0.setWantToBuy(id, new) } }),
                        childhood: Binding(get: { game.childhood }, set: { new in save { try $0.setChildhood(id, new) } }))
                    ForEach(playthroughs, id: \.id) { p in
                        // Click to edit; delete from the right-click menu or the edit sheet.
                        Button {
                            editing = PlaythroughEdit(id: p.id, draft: p.draft)
                        } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(playthroughTitle(p.draft))
                                    if let details = playthroughDetails(p.draft, roms: allROMs, copies: allCopies) {
                                        Text(details).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                PlayerBadges(ids: p.draft.players, players: players)
                                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .help("Edit this Playthrough")
                        .contextMenu {
                            Button("Edit…") { editing = PlaythroughEdit(id: p.id, draft: p.draft) }
                            Button("Delete…", role: .destructive) { deletingPlaythrough = p }
                        }
                    }
                    Button("Add Playthrough…", systemImage: "plus") { editing = PlaythroughEdit(id: nil, draft: nil) }
                        .buttonStyle(.hover)
                }

                // A List holds Games, and a Bundle isn't one.
                GameListsSection(services: services, game: id, open: openList)
            }

            // About: what IGDB says about it, and RetroAchievements' time to beat.
            if facts != .none || retroAchievementsTime != nil {
                Section("About") {
                    IGDBFactsRows(
                        services: services, facts: facts, browse: browse, showsScores: false, retroAchievements: retroAchievementsTime)
                }
            }
            // Screenshots: IGDB's, then LaunchBox's title screens and gameplay that IGDB doesn't have.
            let screenshots =
                (services.igdb == nil ? [] : facts.screenshots.map { ShownScreenshot.igdb(imageID: $0) })
                + launchBoxScreenshots.map { .launchBox(file: $0) }
            if !screenshots.isEmpty || launchBoxScreenshotsFailed {
                ScreenshotsSection(
                    loader: ScreenshotLoader(igdb: services.igdb, covers: services.covers), screenshots: screenshots,
                    shape: screenshotShape, note: launchBoxScreenshotsFailed ? "Couldn't look up LaunchBox's Screenshots." : nil)
            }

            // Copies: the ROMs (checked now and then), then the ones recorded by hand.
            Section("Copies") {
                romRows
                copyRows
                BundleCopyRows(shares: bundles, open: open)
                Button("Add Copy…", systemImage: "plus") { editingCopy = .new }
                    .buttonStyle(.hover).help("A physical or digital Copy I own, or once owned")
                if ROMPlatform.all[game.platformId] != nil {
                    Button("Add ROM…", systemImage: "plus") { addROM(to: game) }
                        .buttonStyle(.hover).help("Choose a ROM for this Game: it goes into its ROM folder, with no search")
                }
            }

            // Save states: DuckStation's, backed up into the Data folder.
            if !game.isBundle, emulator == .duckStation, !saveStateSerials.isEmpty {
                SaveStatesSection(
                    services: services, serials: saveStateSerials, discs: discs, refusal: playing.availability.refusal?.message
                ) { state in play(in: .duckStation, from: state.file) }
            }
            // Memory card: each ROM's, in the Data folder where DuckStation's pointed at it.
            if !game.isBundle, emulator == .duckStation, !memoryCardROMs.isEmpty {
                MemoryCardSection(services: services, roms: memoryCardROMs)
            }
            // Save states and Game saves: PCSX2's, by the ROMs' Serials, in the Data folder.
            if !game.isBundle, emulator == .pcsx2, !saveStateSerials.isEmpty {
                PCSX2SavesSection(services: services, serials: saveStateSerials, refusal: playing.availability.refusal?.message) {
                    state in play(in: .pcsx2, from: state.file)
                }
            }
            // Save states and Game saves: Ymir's, by the ROMs' Serials, in the Data folder.
            if !game.isBundle, emulator == .ymir, !saveStateSerials.isEmpty {
                YmirSavesSection(services: services, serials: saveStateSerials)
            }
            // Save states and Game saves: MesenCE's, in its Platform's folders in the Data folder.
            if !game.isBundle, emulator == .mesenCE, playROMs.contains(where: { !$0.missing && !$0.archived }) {
                MesenSavesSection(
                    services: services, platformId: game.platformId, roms: playROMs, plays: playing.rom,
                    refusal: playing.availability.refusal?.message
                ) { state in play(in: .mesenCE, from: state.file) }
            }
            // Save states and Game saves: ares's, in its system's folder in the Data folder.
            if !game.isBundle, emulator == .ares, playROMs.contains(where: { !$0.missing && !$0.archived }) {
                AresSavesSection(
                    services: services, platformId: game.platformId, roms: playROMs, plays: playing.rom,
                    refusal: playing.availability.refusal?.message
                ) { state in play(in: .ares, from: state.file) }
            }

            // Game disk: the installed Windows game and what it has written, in the Data folder (ADR 0041).
            if !game.isBundle, emulator == .eightySixBox, playROMs.contains(where: { !$0.missing }) {
                GameDiskSection(services: services, roms: playROMs.filter { !$0.missing })
            }
            // Game save: what a DOS game has written over its drive C, in the Data folder (ADR 0042).
            if !game.isBundle, emulator == .dosBoxStaging, playROMs.contains(where: { !$0.missing }) {
                DOSGameSaveSection(services: services, roms: playROMs.filter { !$0.missing })
            }
            // Game saves: what a Java phone game's MIDlets have saved, in the Data folder (ADR 0044).
            if !game.isBundle, emulator == .kemulator, playROMs.contains(where: { !$0.missing }) {
                MobileGameSavesSection(services: services, roms: playROMs.filter { !$0.missing })
            }

            // Attachments: files about it, Manuals first.
            AttachmentsSection(services: services, game: id)
            ForEach(bundles.filter { !$0.attachments.isEmpty }) { BundleAttachmentsSection(share: $0, open: open) }

            if let error { ErrorText(error) }
        }
        .formStyle(.grouped)
        .task(id: services.changes.revision) { load() }
        .task(id: ResumeKey(roms: playROMs, revision: services.changes.savesRevision)) { await loadResume() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await loadResume() }
        }
        .onChange(of: id) {
            playError = nil
            // The last Game's Resume state isn't this one's.
            resume = nil
        }
        .errorAlert($versionAlert)
        // Again when a ROM changes file (Archive, Compact), not only when the ROMs do.
        .task(id: roms) {
            // Off the main thread: it reads the ROM folders and the files' attributes.
            let locator = self.locator
            let present = roms.filter { !$0.missing }
            romFiles = await Task.detached(priority: .utility) {
                var out: [Int64: [ROMFileInfo]] = [:]
                for rom in present { out[rom.id] = locator.files(of: rom) }
                return out
            }.value
            // Then what's inside the archives, from their indexes, for the folded lines' savings.
            var listings: [URL: ArchiveListing] = [:]
            for file in romFiles.values.joined() where file.isArchive {
                listings[file.url] = await ArchiveListing.read(file.url)
                if Task.isCancelled { return }
            }
            archiveListings = listings
        }
        .task(id: game.igdbGameId) {
            facts = .none
            if let link = game.igdbGameId, let igdb = services.igdb { facts = (try? await igdb.facts(igdbGameId: link)) ?? .none }
            readExpansions()
        }
        // Found by its ROMs' checksums, else its IGDB link, so again when either changes. One that can't be looked up
        // shows none, and is looked up again the next time.
        .task(id: retroAchievementsLookup) {
            retroAchievementsTime = nil
            guard let times = services.retroAchievementsTimes else { return }
            retroAchievementsTime = try? await times.time(of: id)
        }
        // Found by its names and IGDB's facts for it, so again when it's renamed or linked to another, and when it
        // starts or stops borrowing its Original's.
        .task(id: LaunchBoxScoreKey(name: game.name, facts: facts, ownScoresOnly: game.ownScoresOnly)) {
            launchBoxScore = nil
            guard let journal = services.journal, let launchBox = services.launchBox else { return }
            let (id, facts) = (id, facts)
            launchBoxScore = try? await offMain {
                try launchBox.playerScores([id: try journal.launchBoxLookup(id, facts: facts)])[id]
            }
        }
        // Again when its Covers change: its names or IGDB link, which LaunchBox's are found by.
        .task(id: LaunchBoxScreenshotsKey(game: id, igdbGameId: game.igdbGameId, coverRevision: services.changes.coverRevision)) {
            await lookUpLaunchBoxScreenshots(igdbGameId: game.igdbGameId)
        }
        .sheet(isPresented: $editingGame) {
            EditGameSheet(
                services: services, game: game, original: facts.original?.name,
                canLink: services.gameSearch != nil && platform != nil,
                link: { linking = true },
                delete: {
                    do { deletion = try services.journal?.deletionSummary(id) } catch { self.error = journalErrorText(error) }
                })
        }
        .sheet(isPresented: $showingHistory) {
            RatingHistorySheet(history: history) { entry in save { try $0.deleteRatingEntry(entry.id) } }
        }
        .sheet(isPresented: $showingReviewNotes) {
            ReviewNotesSheet(name: game.name, notes: game.reviewNotes ?? "") { notes in save { try $0.setReviewNotes(id, notes) } }
        }
        .sheet(item: $editing) { edit in
            PlaythroughSheet(services: services, game: id, edit: edit) {
                editing = nil
                services.changes.changed()
            }
        }
        .sheet(item: $pickedROM) { picked in
            AddROMToGameSheet(services: services, game: game, picked: picked, missingROMs: roms.filter(\.missing).count)
        }
        .sheet(item: $editingCopy) { edit in
            CopySheet(services: services, game: id, edit: edit) {
                editingCopy = nil
                // A Game with no ROM finds its Box art by its Copies' Regions.
                if roms.isEmpty { services.changes.coverChanged() } else { services.changes.changed() }
            }
        }
        .confirmationDialog(
            "Delete this Copy?",
            isPresented: Binding(get: { deletingCopy != nil }, set: { if !$0 { deletingCopy = nil } })
        ) {
            Button("Delete Copy", role: .destructive) {
                if let c = deletingCopy {
                    delete({ try $0.deleteCopy(c.id) }, then: { if roms.isEmpty { services.changes.coverChanged() } })
                }
            }
        } message: {
            Text("It leaves the journal for good, unlike marking it no longer owned. There's no undo; a backup is taken first.")
        }
        .confirmationDialog(
            deletingROM.map { $0.missing ? "Delete \($0.name)?" : "Send \($0.name) to the Trash?" } ?? "",
            isPresented: Binding(get: { deletingROM != nil }, set: { if !$0 { deletingROM = nil } })
        ) {
            Button("Delete ROM", role: .destructive) {
                if let rom = deletingROM {
                    let folders = services.settings.romFolders
                    // Its Box art goes with it, and the last one's leaves its Game finding Box art by name.
                    delete({ try $0.deleteROM(rom.id, romFolders: folders) }, then: { services.changes.coverChanged() })
                }
            }
        } message: {
            Text(
                deletingROM?.missing == true
                    ? "Its file is gone already. The ROM leaves the journal with its Copy details; if the file comes back, it waits in the Review queue as a Stray file."
                    : "Its files go to the Trash (one Dropbox keeps online only is deleted in Dropbox, which keeps it for a while), and the ROM leaves the journal with its Copy details. There's no undo; a backup is taken first."
            )
        }
        .sheet(isPresented: $linking) {
            if let search = services.gameSearch, let platform {
                LinkGameSheet(search: search, game: game, platform: platform, canChangePlatform: roms.isEmpty) {
                    // The new link can bring IGDB's Cover art, and Box art found by the new IGDB name.
                    services.changes.coverChanged()
                }
            }
        }
        .sheet(item: $renaming) { offer in
            RenameROMSheet(offer: offer) { name in
                (try? services.journal?.romNameIsTaken(name, besides: offer.rom.id, on: offer.rom.platformId)) ?? false
            } rename: { name in
                rename(offer.rom, to: name)
            }
        }
        .confirmationDialog(
            "Delete this Playthrough?",
            isPresented: Binding(get: { deletingPlaythrough != nil }, set: { if !$0 { deletingPlaythrough = nil } })
        ) {
            Button("Delete Playthrough", role: .destructive) {
                if let p = deletingPlaythrough { delete { try $0.deletePlaythrough(p.id) } }
            }
        } message: {
            Text("Its dates, Outcome and notes go with it. There's no undo; a backup is taken first.")
        }
        .alert(
            deletion?.canDelete == false ? "Can't delete \(game.name)" : "Delete \(game.name)?",
            isPresented: Binding(get: { deletion != nil }, set: { if !$0 { deletion = nil } }), presenting: deletion
        ) { summary in
            if summary.canDelete {
                Button(game.isBundle ? "Delete Bundle" : "Delete Game", role: .destructive, action: deleteGame)
                Button("Cancel", role: .cancel) {}
            } else {
                Button("OK", role: .cancel) {}
            }
        } message: { summary in
            Text(deletionMessage(summary, isBundle: game.isBundle))
        }
    }

    private func load() {
        guard let journal = services.journal else { return }
        error = nil
        do {
            let game = try journal.game(id)
            self.game = game
            platform = try journal.platform(game.platformId)
            history = try journal.ratingHistory(id)
            playthroughs = try journal.playthroughs(id)
            players = try journal.players()
            roms = try journal.roms(of: id)
            playROMs = try journal.romsToPlay(of: id)
            copies = try journal.copies(of: id)
            emulatorSettings = try journal.emulatorSettings(id)
            discs = playing.discs(locator: locator)
            bundles = game.isBundle ? [] : try BundleShare.of(id, services: services)
            readExpansions()
        } catch LudeumError.gameNotFound {
            self.game = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// The Expansion lines, from IGDB's facts and the journal as they are now.
    private func readExpansions() {
        guard let journal = services.journal, let game else { return }
        baseGame = try? journal.baseGame(of: game, facts: facts)
        expansions = (try? journal.expansions(of: game, facts: facts)) ?? []
    }

    /// Asks for a ROM to Add to this Game, then confirms where it goes.
    private func addROM(to game: Game) {
        Task {
            do {
                guard let picked = try await pickROM(for: game) else { return }
                error = nil
                pickedROM = picked
            } catch {
                self.error = journalErrorText(error)
            }
        }
    }

    /// Runs a journal change, then reloads every screen showing the journal.
    private func save(_ change: (LudeumStore) throws -> Void) {
        guard let journal = services.journal else { return }
        do {
            try change(journal)
            error = nil
            services.changes.changed()
        } catch {
            self.error = journalErrorText(error)
        }
    }

    /// Runs a delete, then reloads every screen showing the journal. Off the main thread, as a backup of the whole
    /// journal is taken first.
    private func delete(_ change: @escaping @Sendable (LudeumStore) throws -> Void, then done: @escaping () -> Void = {}) {
        guard let journal = services.journal, !deleteRunning else { return }
        deleteRunning = true
        Task {
            defer { deleteRunning = false }
            do {
                try await offMain { try change(journal) }
                error = nil
                services.changes.changed()
                done()
            } catch {
                self.error = journalErrorText(error)
            }
        }
    }

    /// ▶ Play in the Platform's Emulator, and beside it the Emulator's settings, or under it when the panel's too
    /// narrow for both. A Platform with no Emulator says so instead.
    @ViewBuilder private var playControls: some View {
        let refusal = playing.availability.refusal
        if refusal == .archived {
            SideBySideOrStacked {
                // Stacked and still too wide, it wraps rather than being cut short.
                Label(Play.Refusal.archived.message, systemImage: "archivebox").foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                if let rom = playROMs.first(where: { !$0.missing && $0.archived }) { archiveButton(rom) }
            }
        } else if let emulator, let platformId = game?.platformId {
            let start = playing.start(discs: discs, resume: resume)
            let starts = playing.starts(discs: discs, resume: resume)
            SideBySideOrStacked {
                HStack(spacing: 2) {
                    // Resume from the Resume state when there is one (ADR 0034), else a multi-disc ROM starts on the
                    // Disc it last started on (ADR 0026).
                    Button {
                        play(in: emulator, start: start)
                    } label: {
                        Label(starts.count > 1 ? start.title : "Play", systemImage: start.saveState == nil ? "play.fill" : "memories")
                    }
                    .buttonStyle(.borderedProminent)
                    // The menu has every way it can start. It's a chevron beside Play rather than a split button, as
                    // macOS draws a split button unfilled, whatever its style, and Play stays blue.
                    if starts.count > 1 {
                        Menu {
                            ForEach(starts) { choice in Button(choice.menuTitle) { play(in: emulator, start: choice) } }
                        } label: {
                            EmptyView()
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                        .accessibilityLabel("Ways to Play")
                    }
                }
                .tint(services.versions.refusalMessage(emulator) == nil ? nil : .red)
                .disabled(refusal == .busy)
                .help(refusal?.message ?? playHelp(start, in: emulator))
                // Dolphin has no per-Game settings, and DuckStation's are its own (ADR 0029). A DOS Game's are the program
                // it starts with and its ROM's own settings file (ADR 0042).
                if emulator == .dosBoxStaging {
                    DOSBoxStagingSettingsButton(services: services, rom: playing.rom, settings: emulatorSettings) { settings in
                        save { try $0.setEmulatorSettings(id, settings) }
                    }
                } else if !EmulatorSettingRow.rows(for: emulator, platformId: platformId).isEmpty {
                    EmulatorSettingsButton(emulator: emulator, platformId: platformId, settings: emulatorSettings) { settings in
                        save { try $0.setEmulatorSettings(id, settings) }
                    }
                }
            }
        } else if let refusal {
            Text(refusal.message).foregroundStyle(.secondary)
        }
    }

    /// Its ROMs and its Bundles', for naming a Playthrough's Copy.
    private var allROMs: [LudeumROM] { roms + bundles.flatMap(\.roms) }

    /// Its hand-recorded Copies and its Bundles', for naming a Playthrough's Copy.
    private var allCopies: [Copy] { copies + bundles.flatMap(\.copies) }

    /// This Game's Play, with the ROMs a Background task is working on.
    private var playing: Play {
        Play(
            platformId: game?.platformId ?? 0, platformName: platform?.name ?? "", roms: playROMs, settings: emulatorSettings,
            busyROMs: Set(playROMs.map(\.id).filter { services.tasks.isActive(.rom($0)) }))
    }

    @ViewBuilder private var romRows: some View {
        if roms.isEmpty {
            // Hand-recorded Copies have their own rows, so only a Game with none of either says so.
            if copies.isEmpty, bundles.allSatisfy({ $0.roms.isEmpty && $0.copies.isEmpty }) {
                Text("No Copies").foregroundStyle(.secondary)
            }
        } else {
            if roms.allSatisfy(\.missing) {
                Text("No ROM in its ROM folder").foregroundStyle(.orange)
            }
            ForEach(roms) { rom in
                let offer = renameOffer(for: rom)
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        VStack(alignment: .leading) {
                            // Its subfolder, whose files show when it's opened; else its file's full name, extension and all.
                            Group {
                                if let subfolder = rom.subfolder {
                                    Text("\(Image(systemName: "folder")) \(subfolder)")
                                } else {
                                    Text(rom.fileName)
                                }
                            }
                            .strikethrough(rom.missing)
                            Text(
                                [
                                    readableVersion(rom.version), rom.disc.map { "Disc \($0)" },
                                    rom.missing ? "missing" : rom.archived ? "archived" : nil,
                                ]
                                .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
                            )
                            .font(.callout).foregroundStyle(.secondary)
                            if let offer, offer.changesName {
                                Text("→ \(offer.name)\(offer.taken ? " · another ROM has this name" : "")")
                                    .font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                                    .help("The name Rename would give it")
                            }
                            if let main = romFiles[rom.id]?.first {
                                Text(
                                    [
                                        main.created.map { "Created \($0.formatted(date: .abbreviated, time: .omitted))" },
                                        main.modified.map { "Modified \($0.formatted(date: .abbreviated, time: .omitted))" },
                                    ].compactMap { $0 }.joined(separator: " · ")
                                )
                                .font(.callout).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        if let offer {
                            Button("Rename…", systemImage: "character.cursor.ibeam") { renaming = offer }
                                .disabled(offer.taken)
                                .help(offer.help)
                        }
                        if ROMArchiving.action(for: rom) != nil { archiveButton(rom) }
                        if !rom.missing {
                            Button("Show in Finder", systemImage: "folder") { showInFinder(rom) }
                                .labelStyle(.iconOnly).buttonStyle(.hover).help("Show in Finder")
                        }
                        Button("Edit Copy details", systemImage: "pencil") { editingCopy = .rom(rom) }
                            .labelStyle(.iconOnly).buttonStyle(.hover).help(
                                "Its Regions, where, when and for how much it was acquired, and Notes")
                        // A missing ROM is one gone from its ROM folder for good, e.g. replaced by a renamed file Import
                        // found as a new ROM; a present one's files go to the Trash.
                        Button("Delete ROM", systemImage: "trash") { deletingROM = rom }
                            .labelStyle(.iconOnly).buttonStyle(.hover).disabled(services.tasks.isActive(.rom(rom.id)))
                            .help(rom.missing ? "Delete this missing ROM from the journal" : "Send its files to the Trash and delete it")
                    }
                    if let details = copyDetailsText(rom.details, serials: rom.serials.known) {
                        Text(details).font(.callout).foregroundStyle(.secondary)
                    }
                    if let notes = rom.details.notes { Text(notes).font(.callout).foregroundStyle(.secondary) }
                    if let files = romFiles[rom.id], !files.isEmpty { fileList(rom, files) }
                }
            }
        }
    }

    /// The hand-recorded Copies, Owned before Gone. Click to edit; delete from the right-click menu or the edit sheet.
    @ViewBuilder private var copyRows: some View {
        ForEach(copies) { copy in
            Button {
                editingCopy = .copy(copy)
            } label: {
                HStack {
                    VStack(alignment: .leading) {
                        Text(copyKindText(copy.draft.kind)).strikethrough(copy.draft.gone != nil)
                        if let details = [copyDetailsText(copy.draft.details), copy.draft.gone.map(goneText)].compactMap({ $0 })
                            .joined(separator: " · ").nilIfEmpty
                        {
                            Text(details).font(.callout).foregroundStyle(.secondary)
                        }
                        if let notes = copy.draft.details.notes {
                            Text(notes).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                        }
                    }
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .foregroundStyle(copy.draft.gone == nil ? .primary : .secondary)
            .help(copy.draft.gone == nil ? "Edit this Copy" : "No longer owned. Edit this Copy")
            .contextMenu {
                Button("Edit…") { editingCopy = .copy(copy) }
                Button("Delete…", role: .destructive) { deletingCopy = copy }
            }
        }
    }

    /// The ROM's files, folded away: "3 files · 702 MB", or for an archive "1 file · 390 KB (57% smaller)", that in
    /// green, or red when the archive is bigger than what's inside. Opening it shows each file and its size; an
    /// archive's size is its compressed one, and it lists what's inside, each file at its uncompressed size.
    /// The whole line is the button, not just the chevron.
    private func fileList(_ rom: LudeumROM, _ files: [ROMFileInfo]) -> some View {
        let total = files.compactMap(\.size).reduce(0, +)
        let expanded = expandedROMs.contains(rom.id)
        let saving = SevenZip.saving(files: files, contents: archiveListings.compactMapValues(\.entries))
        // Its saving can't be read from an archive Dropbox keeps online-only.
        let onlineOnly = files.allSatisfy(\.isArchive) && files.contains { archiveListings[$0.url] == .onlineOnly }
        return VStack(alignment: .leading, spacing: 4) {
            Button {
                if expanded { expandedROMs.remove(rom.id) } else { expandedROMs.insert(rom.id) }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.right").rotationEffect(.degrees(expanded ? 90 : 0)).frame(width: 12)
                    Text(
                        "\(files.count) file\(files.count == 1 ? "" : "s") · \(ByteCountFormatter.string(fromByteCount: total, countStyle: .file))"
                    )
                    if let saving {
                        savingText(saving)
                    } else if onlineOnly {
                        Text("(online-only in Dropbox)").help("Download it to see how much room its archive saves.")
                    }
                    Spacer()
                }
                .font(.callout).foregroundStyle(.secondary)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(expanded ? "Hide its files" : "Show its files")
            if expanded {
                ForEach(files, id: \.url) { file in
                    HStack {
                        Text(file.name).fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        if let size = file.size {
                            Text(ByteCountFormatter.string(fromByteCount: size, countStyle: .file) + (file.isArchive ? " compressed" : ""))
                                .foregroundStyle(.secondary).monospacedDigit().fixedSize()
                        }
                    }
                    .font(.callout)
                    .padding(.leading, 18)
                    if file.isArchive { ArchiveContentsList(listing: archiveListings[file.url]) }
                }
            }
        }
    }

    /// "(57% smaller)" in green, or "(12% bigger)" in red when packing made it take more room.
    private func savingText(_ saving: Double) -> some View {
        // A few bytes either way reads "<1%", not "0%".
        let percent = abs(saving) < 0.005 ? "<1%" : abs(saving).formatted(.percent.precision(.fractionLength(0)))
        return Text("(\(percent) \(saving < 0 ? "bigger" : "smaller"))")
            .foregroundStyle(saving < 0 ? .red : .green).monospacedDigit()
            .help(saving < 0 ? "The archive takes more room than its files unpacked." : "How much room the archive saves.")
    }

    // MARK: Archive, Unarchive and Compact

    /// What Unarchive unpacks the ROM to.
    private func unarchiveHelp(_ rom: LudeumROM) -> String {
        switch ROMArchiving.unpacking(rom) {
        case .oneFile: "Unpack its file, so it can be Played. The .7z goes to the Trash."
        case .folder: "Unpack it into a folder named after it, so it can be Played. The .7z goes to the Trash."
        case .oneFileOrDiscs:
            "Unpack its file, or its Discs into a folder named after it, so it can be Played. The .7z goes to the Trash."
        }
    }

    /// Archive, Unarchive or Compact, as a Background task; while it's queued or running, its progress.
    @ViewBuilder private func archiveButton(_ rom: LudeumROM) -> some View {
        if let task = services.tasks.active(.rom(rom.id)) {
            BackgroundTaskProgress(task: task, tasks: services.tasks)
        } else {
            switch ROMArchiving.action(for: rom) {
            case .unarchive:
                Button("Unarchive", systemImage: "archivebox") { startArchiving(rom) }
                    .help(unarchiveHelp(rom))
            case .archive:
                Button("Archive", systemImage: "archivebox") { startArchiving(rom) }
                    .help("Pack it into a .7z at maximum compression. What it packed goes to the Trash.")
            case .compact:
                Button("Compact", systemImage: "archivebox") { startArchiving(rom) }
                    .help(
                        "Pack it into \(ROMArchiving.compactFileName(for: rom) ?? "an archive"), which its Emulator still opens. "
                            + "The file it replaces goes to the Trash.")
            case nil:
                EmptyView()
            }
        }
    }

    // MARK: Rename

    /// Rename's offer for a present ROM not yet named as it would name it, or with a tag that can be dropped from its name,
    /// while no Background task is working on it.
    private func renameOffer(for rom: LudeumROM) -> RenameOffer? {
        guard let game, !rom.missing, !services.tasks.isActive(.rom(rom.id)),
            let standard = ROMRename.standardName(
                forROM: rom.folderName, gameName: game.name, regions: rom.details.regions, platformId: game.platformId),
            standard.offersRename(forROMNamed: rom.folderName)
        else { return nil }
        let taken = (try? services.journal?.romNameIsTaken(standard.name(), besides: rom.id, on: game.platformId)) ?? false
        return RenameOffer(rom: rom, standard: standard, taken: taken)
    }

    /// Renames the ROM in its ROM folder and the journal; a MesenCE ROM's file inside its `.7z`, and its saves, too
    /// (ADR 0027), and an ares ROM's saves (ADR 0028), and an Amiberry ROM's saved disks (ADR 0035), and a Windows ROM's game
    /// disk (ADR 0041), and a DOS ROM's Game save and own settings (ADR 0042).
    private func rename(_ rom: LudeumROM, to name: String) {
        // A Background task may have started on it while the confirmation was up.
        guard let folder = locator.folder(of: rom), !services.tasks.isActive(.rom(rom.id)) else { return }
        if Emulator.of(platformId: rom.platformId) == .eightySixBox {
            // An 86Box playing it would go on writing to the game disk under its old name. One playing another ROM doesn't
            // touch this one's game disk or machine.
            let ludeum = services.settings.folder
            if EightySixBoxesOpen.now(ludeum: ludeum).isPlaying(rom.folderName) {
                error = "Shut its Windows down and quit the 86Box playing it first: it's using the ROM's game disk."
                return
            }
            save { try $0.renameEightySixBoxROM(rom.id, from: rom.folderName, to: name, in: folder, ludeum: ludeum) }
            return
        }
        if Emulator.of(platformId: rom.platformId) == .dosBoxStaging {
            // A DOSBox Staging playing it would go on writing to its Game save under its old name.
            let ludeum = services.settings.folder
            if DOSBoxStagingsOpen.now(ludeum: ludeum).isPlaying(rom.folderName) {
                error = "Quit the DOSBox Staging playing it first: it's writing to the ROM's Game save."
                return
            }
            save { try $0.renameDOSBoxStagingROM(rom.id, from: rom.folderName, to: name, in: folder, ludeum: ludeum) }
            return
        }
        if Emulator.of(platformId: rom.platformId) == .amiberry {
            // An open Amiberry would go on saving to the old folder.
            if Emulator.amiberry.isRunning {
                error = "Quit Amiberry first: it would go on saving the ROM's disks under its old name."
                return
            }
            let ludeum = services.settings.folder
            save { try $0.renameAmiberryROM(rom.id, from: rom.folderName, to: name, in: folder, ludeum: ludeum) }
            return
        }
        if Emulator.of(platformId: rom.platformId) == .ares {
            // An open ares would go on saving under the old name.
            if Emulator.ares.isRunning {
                error = "Quit ares first: it would go on saving the ROM's saves under its old name."
                return
            }
            let ludeum = services.settings.folder
            save { try $0.renameAresROM(rom.id, from: rom.folderName, to: name, in: folder, ludeum: ludeum) }
            return
        }
        guard Emulator.of(platformId: rom.platformId) == .mesenCE, let journal = services.journal else {
            save { try $0.renameROM(rom.id, to: name, in: folder) }
            return
        }
        let ludeum = services.settings.folder
        Task {
            do {
                try await journal.renameMesenROM(rom.id, from: rom.folderName, to: name, in: folder, ludeum: ludeum)
                error = nil
            } catch {
                self.error = journalErrorText(error)
            }
            services.changes.changed()
        }
    }

    private var locator: ROMLocator {
        ROMLocator(romFolders: services.settings.romFolders)
    }

    /// Archive, Unarchive or Compact, whichever it needs. Once done, whichever screen is showing sees the change.
    private func startArchiving(_ rom: LudeumROM) {
        ROMArchiving(locator: locator, journal: services.journal, tasks: services.tasks).start(rom) {
            [changes = services.changes] in
            changes.changed()
        }
    }

    private var emulator: Emulator? { game.flatMap { Emulator.of(platformId: $0.platformId) } }
    private var screenshotShape: ScreenshotShape { .of(platformId: game?.platformId) }

    /// LaunchBox's Screenshots for it that IGDB doesn't have. IGDB's are read here rather than waited for from the facts,
    /// so LaunchBox's never show before the ones of theirs IGDB has are left out. The last ones found stay until the new
    /// ones are; a look-up overtaken by another (its key changed) changes nothing.
    private func lookUpLaunchBoxScreenshots(igdbGameId: Int64?) async {
        var igdbScreenshots: [String] = []
        if let igdbGameId, let igdb = services.igdb {
            igdbScreenshots = (try? await igdb.facts(igdbGameId: igdbGameId))?.screenshots ?? []
        }
        let found: [String]?
        do {
            found = try await services.covers?.launchBoxScreenshots(for: id, besides: igdbScreenshots) ?? []
        } catch {
            found = nil
        }
        guard !Task.isCancelled else { return }
        launchBoxScreenshots = found ?? []
        launchBoxScreenshotsFailed = found == nil
    }

    /// Plays the Game in its Emulator, with every Emulator setting on the command line, from `saveState` if given, else
    /// on `disc` of a multi-disc ROM if given. A running Emulator gets the ROM in its open window.
    private func play(in emulator: Emulator, from saveState: URL? = nil, disc: Int? = nil, prompt: Bool = false) {
        playError = nil
        startPlay(
            playing, in: emulator, services: services, saveState: saveState, disc: disc, prompt: prompt, refused: { playError = $0 },
            alert: { versionAlert = ($0, $1) })
    }

    /// Plays the Game from `start`: its Resume state, a chosen Disc, just its ROM (ADR 0034), or a DOS prompt (ADR 0042).
    private func play(in emulator: Emulator, start: PlayStart) {
        play(in: emulator, from: start.saveState, disc: start.disc, prompt: start.prompt)
    }

    /// What Play's button does: resumes from where the Emulator left off, saying when that was and on which Disc, or Plays.
    /// A DOS Game with no program to start with Plays at a DOS prompt, and says where its program is chosen.
    private func playHelp(_ start: PlayStart, in emulator: Emulator) -> String {
        if emulator == .dosBoxStaging, emulatorSettings.dosProgram == nil {
            return "Play in \(emulator.name) at a DOS prompt. Choose the program it starts with in its \(emulator.name) settings."
        }
        guard case .resume(let state) = start else { return "Play in \(emulator.name)" }
        let disc = discs.first { $0.serial == state.serial }.map { " on \($0.numberAndLabel)" } ?? ""
        return
            "Resume in \(emulator.name) from where it left off\(disc), saved \(state.saved.formatted(date: .abbreviated, time: .shortened))"
    }

    /// Reads the Resume state Play would start from, off the main thread: the Emulator's state folder is in the Data
    /// folder, and MesenCE's name for a ROM in an archive comes from listing it.
    private func loadResume() async {
        let playing = playing
        guard let rom = playing.rom else {
            resume = nil
            return
        }
        let locator = locator
        let ludeum = services.settings.folder
        let found = await Task.detached(priority: .userInitiated) { await playing.resumeState(locator: locator, ludeum: ludeum) }.value
        // A read for the Game shown before this one, landing late, isn't its Resume state.
        guard !Task.isCancelled, self.playing.rom?.id == rom.id else { return }
        resume = found
    }

    /// When the Resume state is read again: the ROMs Play opens, and a Save state deleted here.
    private struct ResumeKey: Equatable {
        let roms: [LudeumROM]
        let revision: Int
    }

    /// The Serials of the ROMs Play opens, in Disc order: the ones its save states are named by.
    private var saveStateSerials: [String] {
        var serials: [String] = []
        for serial in playROMs.filter({ !$0.missing }).flatMap(\.serials.known) where !serials.contains(serial) { serials.append(serial) }
        return serials
    }

    /// The present ROMs, one for each Disc 1 Serial, which names its memory card.
    private var memoryCardROMs: [LudeumROM] {
        var roms: [LudeumROM] = []
        for rom in playROMs where !rom.missing {
            if let serial = rom.serials.first, !roms.contains(where: { $0.serials.first == serial }) { roms.append(rom) }
        }
        return roms
    }

    /// Reveals the ROM's file in its ROM folder.
    private func showInFinder(_ rom: LudeumROM) {
        do {
            guard let file = try locator.file(of: rom) else {
                error = "Couldn't find \(rom.fileName). Run an Import, then try again."
                return
            }
            NSWorkspace.shared.activateFileViewerSelecting([file])
        } catch {
            self.error = "Couldn't look for \(rom.fileName): \(error.localizedDescription)"
        }
    }

    /// Its Attachments' files go to the Trash with it.
    private func deleteGame() {
        guard let attachments = services.attachments else { return }
        delete({ [id] _ in try attachments.deleteGame(id) }, then: deleted)
    }
}

/// What a Game's LaunchBox rating is found by, beyond the Game itself: its name, and IGDB's facts for it (its other
/// names and year).
private struct LaunchBoxScoreKey: Equatable {
    let name: String
    let facts: GameFacts
    let ownScoresOnly: Bool
}

/// Intent, Want to buy and Childhood on one row while they fit; else the checkboxes go under Intent, and when even
/// Intent's label and picker don't fit side by side, the label goes above the picker. Laid out by hand rather than
/// with the Form's own label, which takes all the width it's offered and so never lets the row fit.
private struct IntentRow: View {
    @Binding var intent: Intent?
    let intentSetAt: Date?
    @Binding var wantToBuy: Bool
    @Binding var childhood: Bool

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                labelAndPicker
                checkboxes
            }
            VStack(alignment: .leading, spacing: 8) {
                labelAndPicker
                checkboxes
            }
            VStack(alignment: .leading, spacing: 8) {
                label
                picker
                checkboxes
            }
        }
    }

    private var labelAndPicker: some View {
        HStack(spacing: 0) {
            label
            Spacer(minLength: 12)
            picker
        }
    }

    /// Hidden from VoiceOver, which reads the picker's own (hidden) label instead.
    private var label: some View {
        Text("Intent").accessibilityHidden(true)
    }

    private var picker: some View {
        Picker("Intent", selection: $intent) {
            Text("None").tag(Intent?.none)
            ForEach(Intent.allCases, id: \.self) { Text(intentText($0)).tag(Intent?.some($0)) }
        }
        .pickerStyle(.segmented).labelsHidden().fixedSize()
        .help(intentSetAt.map { "Set \($0.formatted(date: .abbreviated, time: .shortened))" } ?? "")
    }

    private var checkboxes: some View {
        HStack {
            Toggle("Want to buy", isOn: $wantToBuy).toggleStyle(.checkbox).fixedSize()
            Toggle("Childhood", isOn: $childhood).toggleStyle(.checkbox).fixedSize()
        }
    }
}

/// Its views in a row while they fit unwrapped, else one above the other, so a narrow panel doesn't squeeze each into
/// a column of wrapped words.
private struct SideBySideOrStacked<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { content }
            VStack(alignment: .leading, spacing: 8) { content }
        }
    }
}

/// What's inside an Archived or Compacted ROM's archive, read from its index when Game detail opens. An online-only
/// archive isn't read: that would download all of it just to list it.
private enum ArchiveListing: Equatable {
    case onlineOnly
    case listed([SevenZip.Entry])
    case failed(String)

    var entries: [SevenZip.Entry]? {
        if case .listed(let entries) = self { entries } else { nil }
    }

    static func read(_ archive: URL) async -> ArchiveListing {
        guard let sevenZip = SevenZip.find() else { return .failed("Install 7-Zip (`brew install sevenzip`) to see what's inside.") }
        guard SevenZip.isOnDisk(archive) else { return .onlineOnly }
        do {
            return .listed(try await sevenZip.contents(of: archive))
        } catch {
            return .failed("Couldn't read what's inside: \(error.localizedDescription)")
        }
    }
}

/// An archive's files, each at its uncompressed size; nil while it's still being read.
private struct ArchiveContentsList: View {
    let listing: ArchiveListing?

    var body: some View {
        Group {
            switch listing {
            case nil: ProgressView().controlSize(.small)
            case .onlineOnly:
                Text("Online-only in Dropbox: what's inside shows once it's downloaded.").foregroundStyle(.secondary)
            case .listed(let entries):
                ForEach(entries, id: \.path) { entry in
                    HStack {
                        Text(entry.path).fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Text(ByteCountFormatter.string(fromByteCount: entry.size, countStyle: .file)).foregroundStyle(.secondary)
                            .monospacedDigit().fixedSize()
                    }
                }
            case .failed(let message): Text(message).foregroundStyle(.secondary)
            }
        }
        .font(.callout)
        .padding(.leading, 36)
    }
}

/// "9.5" → 95 tenths. Nil for anything else, including a second decimal place.
func parseRating(_ text: String) -> Rating? {
    let text = text.trimmed
    guard text.wholeMatch(of: /\d{1,2}(\.\d)?/) != nil, let value = Double(text) else { return nil }
    return Rating(tenths: Int((value * 10).rounded()))
}

private func deletionMessage(_ s: DeletionSummary, isBundle: Bool) -> String {
    if s.containingBundles > 0 {
        return
            "It's in \(s.containingBundles == 1 ? "a Bundle" : "\(s.containingBundles) Bundles"). Take it out first, on the Bundle's page."
    }
    guard s.canDelete else {
        let copies = [
            s.roms > 0 ? "\(s.roms) ROM\(s.roms == 1 ? "" : "s")" : nil,
            s.copies > 0 ? "\(s.copies) other Cop\(s.copies == 1 ? "y" : "ies")" : nil,
        ].compactMap { $0 }.joined(separator: " and ")
        return "It has \(copies). Only a \(isBundle ? "Bundle" : "Game") with no Copies can be deleted: delete them first, under Copies."
    }
    var parts: [String] = []
    if s.ratingEntries > 0 { parts.append("its Rating history (\(s.ratingEntries))") }
    if s.playthroughs > 0 { parts.append("\(s.playthroughs) Playthrough\(s.playthroughs == 1 ? "" : "s")") }
    if s.attachments > 0 { parts.append("\(s.attachments) Attachment\(s.attachments == 1 ? "" : "s"), whose files go to the Trash") }
    if s.lists > 0 { parts.append("its place in \(s.lists) List\(s.lists == 1 ? "" : "s")") }
    parts.append(
        isBundle
            ? "its IGDB link and any uploaded Cover. Its Games stay"
            : "its Intent, Want to buy, Childhood, IGDB link and any uploaded Cover")
    return "This deletes " + parts.joined(separator: ", ") + ". There's no undo; a backup is taken first."
}

private func playthroughTitle(_ d: PlaythroughDraft) -> String {
    let outcome = d.outcome.map { $0 == .finished ? "Finished" : "Dropped" } ?? "In progress"
    // The same start and end shows once: "Finished, 2021", not "2021 – 2021".
    let dates = [d.start.text, d.start == d.end ? nil : d.end?.text].compactMap { $0 }.joined(separator: " – ")
    return dates.isEmpty ? outcome : "\(outcome), \(dates)"
}

private func playthroughDetails(_ d: PlaythroughDraft, roms: [LudeumROM], copies: [Copy]) -> String? {
    let parts = [d.copy.flatMap { copyLabel($0, roms: roms, copies: copies) }, d.notes].compactMap { $0 }.filter { !$0.isEmpty }
    return parts.isEmpty ? nil : parts.joined(separator: " · ")
}

/// A Copy in a line, to say which one a Playthrough was played on: a ROM by its name, one recorded by hand by its Kind
/// and Regions. Nil for one the Game no longer shows.
func copyLabel(_ copy: CopyID, roms: [LudeumROM], copies: [Copy]) -> String? {
    switch copy {
    case .rom(let id):
        return roms.first { $0.id == id }.map { $0.missing ? "\($0.name) (missing)" : $0.name }
    case .copy(let id):
        guard let c = copies.first(where: { $0.id == id })?.draft else { return nil }
        let regions = c.details.regions.isEmpty ? nil : c.details.regions.joined(separator: ", ")
        return ([copyKindText(c.kind), regions].compactMap { $0 } + (c.gone == nil ? [] : ["no longer owned"]))
            .joined(separator: " · ")
    }
}

/// Messages for the journal's rules, as the UI says them.
func journalErrorText(_ error: Error) -> String {
    if let error = error as? ReviewError { return reviewErrorText(error) }
    return switch error as? LudeumError {
    case .endBeforeStart: "The end date can't come before the start date."
    case .endRequired: "A Finished or Dropped Playthrough needs an end date."
    case .endWhileInProgress: "A Playthrough in progress can't have an end date. Choose Finished or Dropped, or clear the end date."
    case .playerNameTaken: "There's already a Player with that name."
    case .gameHasCopies: "This Game has Copies. Delete them first, under Copies."
    case .gameInBundle: "This Game is in a Bundle. Take it out first, on the Bundle's page."
    case .cantBeInBundle: "Only a Game of the Bundle's Platform can be in it."
    case .goneBeforeAcquired: "A Copy can't be gone before it was acquired."
    case .igdbLinkTaken: "Another Game already has that IGDB link."
    case .alreadyLinked: "This Game already has an IGDB link. Use Change IGDB link… to replace it."
    case .gameHasROMs: "This Game has ROMs, so its Platform can't change."
    case .nameRequired: "A name is required."
    case .gameNotFound: "That Game no longer exists."
    case .runAheadOutOfRange: "Run-ahead is 0 to 10 frames."
    case .cpuSpeedNotOffered: "86Box doesn't offer that CPU speed."
    case .copyPlayedOn: "A Playthrough was played on this Copy. Change that Playthrough's Copy first."
    case .copyNotOfGame: "That Copy isn't one of this Game's."
    case .listNameTaken: "There's already a List with that name."
    case .cantBeInList: "A Bundle can't be in a List: its Games can."
    case nil: error.localizedDescription
    }
}

private func reviewErrorText(_ error: ReviewError) -> String {
    switch error {
    case .alreadyMatched: "This ROM was already answered."
    case .suggestionGone: "IGDB no longer has the suggested game."
    case .alreadyInROMFolder: "Its ROM folder already has a ROM by that name. Nothing was changed."
    case .romFilesNotFound: "A ROM's files aren't in its ROM folder, so nothing was changed. Check again first."
    case .noROMFolder: "That Platform has no ROM folder."
    case .bothFormsChanged: "This ROM's copies have changed in its ROM folder. Nothing went to the Trash."
    case .duplicateVersionsChanged: "This Game's ROMs have changed since they were shown. Nothing was changed."
    case .notMissing: "That ROM isn't missing any more. Nothing was changed."
    case .strayFileGone: "That file isn't in its ROM folder any more. Check again."
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

struct PlaythroughEdit: Identifiable {
    /// Both nil for a new Playthrough.
    let id: Int64?
    let draft: PlaythroughDraft?
}

/// Adding or editing a Playthrough. Every field is optional except the start date.
struct PlaythroughSheet: View {
    let services: Services
    let game: GameID
    let edit: PlaythroughEdit
    let done: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var start = ""
    @State private var end = ""
    @State private var outcome: Outcome?
    @State private var notes = ""
    @State private var copy: CopyID?
    @State private var roms: [LudeumROM] = []
    @State private var copies: [Copy] = []
    @State private var players: [Player] = []
    @State private var selectedPlayers: Set<Int64> = []
    @State private var error: String?
    @State private var confirmingDelete = false
    @State private var deleteRunning = false

    var body: some View {
        Form {
            PartialDateField("Start", text: $start)
            PartialDateField("End", text: $end)
            Picker("Outcome", selection: $outcome) {
                Text("In progress").tag(Outcome?.none)
                Text("Finished").tag(Outcome?.some(.finished))
                Text("Dropped").tag(Outcome?.some(.dropped))
            }
            PlayerPicker(players: players, selected: $selectedPlayers)
            if !roms.isEmpty || !copies.isEmpty {
                Picker("Copy", selection: $copy) {
                    Text("None").tag(CopyID?.none)
                    ForEach(roms) { rom in Text(copyLabel(.rom(rom.id), roms: roms, copies: copies) ?? "").tag(CopyID?.some(.rom(rom.id))) }
                    ForEach(copies) { c in Text(copyLabel(.copy(c.id), roms: roms, copies: copies) ?? "").tag(CopyID?.some(.copy(c.id))) }
                }
                .help("The Copy it was played on. While a Playthrough says it, that Copy can't be deleted.")
            }
            TextField("Notes", text: $notes, axis: .vertical).lineLimit(3...8)
            if let error { ErrorText(error) }
            HStack {
                if edit.id != nil { Button("Delete…", role: .destructive) { confirmingDelete = true } }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                Button("Save", action: save).keyboardShortcut(.defaultAction)
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .disabled(deleteRunning)
        .confirmationDialog("Delete this Playthrough?", isPresented: $confirmingDelete) {
            Button("Delete Playthrough", role: .destructive, action: delete)
        } message: {
            Text("Its dates, Outcome and notes go with it. There's no undo; a backup is taken first.")
        }
        .onAppear {
            if let d = edit.draft {
                start = d.start.text
                end = d.end?.text ?? ""
                outcome = d.outcome
                notes = d.notes ?? ""
                copy = d.copy
                selectedPlayers = Set(d.players)
            }
            // Its Bundles' Copies are its Copies too.
            let shares = (try? BundleShare.of(game, services: services)) ?? []
            roms = ((try? services.journal?.roms(of: game)) ?? []) + shares.flatMap(\.roms)
            copies = ((try? services.journal?.copies(of: game)) ?? []) + shares.flatMap(\.copies)
            players = (try? services.journal?.players()) ?? []
        }
    }

    private func save() {
        guard let journal = services.journal else { return }
        func date(_ text: String, _ label: String) throws -> PartialDate? {
            guard !text.trimmed.isEmpty else { return nil }
            guard let d = PartialDate(text.trimmed) else { throw DateError(label: label) }
            return d
        }
        guard !start.trimmed.isEmpty else {
            error = "A start date is required."
            return
        }
        do {
            let draft = PlaythroughDraft(
                start: try date(start, "start")!, end: try date(end, "end"), outcome: outcome, notes: notes.trimmed.nilIfEmpty,
                copy: copy, players: selectedPlayers.sorted())
            if let id = edit.id { try journal.updatePlaythrough(id, draft) } else { try journal.addPlaythrough(game, draft) }
            done()
        } catch let e as DateError {
            error = "The \(e.label) date should look like 1996, 1996-03 or 1996-03-17."
        } catch {
            self.error = journalErrorText(error)
        }
    }

    /// Off the main thread, as a backup of the whole journal is taken first.
    private func delete() {
        guard let journal = services.journal, let id = edit.id, !deleteRunning else { return }
        deleteRunning = true
        Task {
            defer { deleteRunning = false }
            do {
                try await offMain { try journal.deletePlaythrough(id) }
                done()
            } catch {
                self.error = journalErrorText(error)
            }
        }
    }

    private struct DateError: Error { let label: String }
}

extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

/// What Game detail's LaunchBox Screenshots are looked up again for.
private struct LaunchBoxScreenshotsKey: Hashable {
    let game: GameID
    let igdbGameId: Int64?
    let coverRevision: Int
}
