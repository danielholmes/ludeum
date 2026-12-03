# Ludeum

A personal record of the games I play across every platform (retro via per-Platform emulators, PC, Xbox, and others): what I thought of them, when I played them, and what I want to play next. The journal, not any emulator library, is the source of truth for this data.

## Language

### Games

**Game**:
A title as played on one Platform. Regional releases, revisions and fan translations of that title on the same Platform are the same Game. A port to a different Platform is a different Game, and so is an enhanced re-release that IGDB lists separately (e.g. Link's Awakening vs Link's Awakening DX).
_Avoid_: Title, entry, ROM

**Expansion**:
A Game whose IGDB link is to an expansion, a standalone expansion or a DLC of another IGDB game: its Base game. IGDB's line between DLC and expansion is fuzzy (The Delicious Last Course is DLC), so both count. In every other way it is a Game like any other. A Game with no IGDB link is never an Expansion. Packs, seasons and updates are never Games at all.
_Avoid_: DLC (that's one of IGDB's kinds of Expansion), add-on, expansion pack

**Base game**:
The IGDB game an Expansion expands. It may or may not be a Game in the journal.
_Avoid_: Parent game, main game

**Bundle**:
One release of several games that were each also released on their own, on its Platform or another, e.g. Command & Conquer: The First Decade, Super Mario All-Stars or Ninja Gaiden Trilogy (whose games came out alone only on NES). It is not a Game: it contains Games (Expansions included) on its Platform, and has Copies, Attachments, a Highlight note and an IGDB link (or none, for one IGDB doesn't have, made by hand), but nothing about playing or rating it. A release that is one game, however IGDB types it (Kirby Super Star), is a Game. Games bought together, or with a console, are separate Copies, not a Bundle. A Bundle can't be Deleted while it has a Copy, nor can a Game while a Bundle contains it, and a Game can't leave a Bundle while a Playthrough of it names one of the Bundle's Copies.
_Avoid_: Compilation, collection, anthology, pack

**Platform**:
The hardware or ecosystem a Game was made for, e.g. SNES, Game Boy, PC, Xbox 360. It is never the device or service the Game was actually played on. The Platforms are exactly IGDB's platforms. Every Game has one, including a Game with no IGDB link.
_Avoid_: System, console

**Version**:
One specific edition of a Game, e.g. a region, a revision, or a fan translation ("Europe Rev 1", "Japan + English translation").
_Avoid_: Release, revision, dump

**ROM**:
A game file in a ROM folder that the journal has recorded, and a Copy of the Game or Bundle it's Matched to. Only Ludeum makes one: Add ROM, or Adding a Stray file; a file in a ROM folder isn't a ROM until then. A ROM identifies a Version of a Game or Bundle, and is linked to it automatically or by hand; its Copy details (Regions, where and when it was acquired) belong to the ROM and go with it through any change of Match, so an unmatched ROM is a Copy of no Game. Removing or replacing the file loses nothing: the ROM is kept as missing, with its details, until I put a file back or Delete it. Deleting a ROM is the only way it leaves the journal: by hand (or by Keeping only another Version of its Game), which sends any files it still has to the Trash (one Dropbox keeps online only can't go there, so it's deleted in Dropbox, which keeps it recoverable for a while, as is anything else Ludeum sends to the Trash); the move from OpenEmu, and the recovery of its renamed files after it, also deleted a ROM found to duplicate a playlist's disc. Nothing deletes a ROM on its own, and a Game can't be deleted while it has any Copy.
_Avoid_: File, image

**ROM folder**:
The folder of one Platform's ROMs. The journal says which ROMs there are, and the folder says how their files are now (present or missing, Archived, Compacted). Every Platform with ROMs has exactly one, named for the Platform, in the Data folder's `ROMs/`, and the folder alone gives a ROM its Platform. A ROM is known by its name within its Platform's folder: a file's without the extension, or a subfolder's when the subfolder holds the game (one image, a cue sheet with its tracks, or a playlist with its Discs, alongside anything else). Disc Platforms' ROMs (PS1, Sega CD, Saturn, PC Engine CD) each have a subfolder, and so does a GameCube ROM of several Discs; an Amiga ROM is one `.7z`, however many Discs it has. A DOS ROM is a subfolder of drives: its `C/` is drive C, the game's files, and its `CD/` holds its Discs, for drive D; either may be missing, not both, and no loose file is one (ADR 0042). A Legacy Mobile Device ROM is a `.jar`, or a subfolder of a game's jars as its Discs, with a playlist (ADR 0044). So Unarchiving `Okami (USA).7z` into `Okami (USA)/`, or Archiving it again, is the same ROM changing state, and so is Compacting `Tetris (World).gb` into `Tetris (World).7z`. A ROM is never kept in both forms at once (a Compacted `.7z` alone is one form): when it is, it waits in the Review queue.
_Avoid_: Library folder, watch folder

**Archived ROM**:
A ROM that is still in its library but packed in a form its Platform's Emulator can't open, so it can't be Played until I Unarchive it (or, on N64 and Mega Drive, Compact it). It is present, not missing. Whether a ROM is archived depends on the Emulator: a `.7z` that one Emulator opens directly is a Playable ROM there.
_Avoid_: Compressed, needs extraction (that's the fix, not the state)

**Playable ROM**:
A present ROM that isn't Archived. Every present ROM is either Playable or Archived.
_Avoid_: Active, unarchived, ordinary ROM

**Archive / Unarchive**:
Packing a ROM folder ROM into a `.7z`, or unpacking all of it into a folder named after the ROM so it can be Played (a PSP, Vita, GameCube, Wii or Xbox ROM, one file, unpacks to that file, named after the ROM; a GameCube ROM of several Discs unpacks into its folder). Either way its Clutter is left out, and only one copy is kept: the file it replaces goes to the Trash once the new one checks out. Only PS2, PSP, Vita, GameCube, Wii, Xbox, Windows, DOS and the Disc Platforms' (PS1, Sega CD, Saturn, PC Engine CD) ROMs can be Archived or Unarchived so far; a DOS ROM's empty folders go with it.
_Avoid_: Extract, compress, decompress

**Compact**:
Packing a ROM into the archive its Platform's Emulator opens directly, so it takes less room and still Plays: a `.7z`, or a `.zip` on N64 and Mega Drive, whose Emulator (ares) can't open a `.7z`. An Archived `.7z` there is repacked as a `.zip`. Clutter is left out, and only one copy is kept, as with Archive. Only Platforms whose Emulator opens an archive can be Compacted: the cartridge ones (NES, SNES, the Game Boys, Master System, Game Gear, N64, Mega Drive), DS and Amiga. A present ROM there that isn't Compacted waits in the Review queue, and on Amiga can't be Played until it is, as a game would write over its loose disk (ADR 0035).
_Avoid_: Compress, zip, Archive (that leaves it unplayable)

**Clutter**:
A file that comes with a downloaded game but isn't part of it: a readme or link back to where it came from (`.txt`, `.nfo`, `.htm`, `.html`, `.url`), a document (`.md`, `.pdf`, `.doc`, `.docx`), a font (`.otf`), a picture, or a hidden file such as Finder's `.DS_Store`. A kind its Platform's Emulator opens is never Clutter (a Mega Drive game is a `.md`, a PS1 disc can be an `.img`). In a DOS ROM only Finder's hidden files are: a DOS game's texts and pictures are its own. Add ROM, Archive, Unarchive and Compact leave it out of what they make; Import doesn't look for it, so Clutter put there some other way stays until I take it out.
_Avoid_: Extra (that's an Attachment's), junk

**Standard name**:
The name No-Intro would give a ROM (Redump, on disc Platforms): its Game's (or Bundle's) name written their way, its Regions as its region tag, and the rest of what its name says about its Version and Disc in their form, without what says nothing about them. So `Super Mario World (U) [!]` with Regions USA has the Standard name `Super Mario World (USA)`, and `The Legend of Zelda: Spirit Tracks`' ROM `Legend of Zelda, The - Spirit Tracks (…)`. A ROM with no Regions has no region tag. A tag it can't place, such as a scene group's or an edition's, is kept at a Rename unless I choose to drop it, and dropped at Add ROM unless I choose to keep it. Its languages tag is kept at both unless I choose to drop it; dropped at a Rename, its Version still has them.
_Avoid_: Proposed name, canonical name, No-Intro name

**Rename**:
Renaming a ROM to its Standard name in every form it's kept in: its subfolder, its file, its `.7z` and its Compacted copy, and anything else of its name beside them. It stays the same ROM, with its Match. Changing a ROM's Regions never renames it; it only makes Rename offered. The one exception is Add ROM, which gives a new ROM it names with its Standard name the Regions it's given once it's in as its region tag. A name another ROM has, present or missing, is refused. It's offered while the ROM's name isn't its Standard name, or has a tag I can drop, so a tag kept at Add ROM or an earlier Rename can still go.
_Avoid_: Move, retitle

**Disc**:
One of several disc images that together make up a single Version of a multi-disc game, e.g. "Resident Evil 2 (Disc 1) (Leon)" and "(Disc 2) (Claire)". A floppy set's "(Disk 1)", "(Disk 2)" or "(Disk 1 of 3)" are Discs too. On a disc Platform, and on GameCube, they're one ROM, and so one Copy: a subfolder holding the Discs and a playlist that loads them. On Amiga too they're one ROM: one Compacted `.7z` holding them. On DOS they're one ROM, in its `CD/`, all in drive D at once. A Java phone game released as several jars, its episodes, has them as Discs: one ROM, a subfolder of the jars and a playlist, which only Ludeum reads, opening each Disc's jar (ADR 0044). Elsewhere each Disc is a ROM of its own, and a playlist ROM that loads them belongs to the same Version. Any Disc can be the one a Play starts on, and the others can still be swapped in.
_Avoid_: Part, volume, CD

**Disc label**:
What a Disc's name says is on it, beyond its number, e.g. "Leon" and "Claire", or "Arcade Mode Disc" and "Gran Turismo Mode". Most Discs have none. A tag of the Version (a revision, `v1.1`, languages) is never a Disc label.
_Avoid_: Disc name, disc title

**IGDB link**:
An optional reference from a Game to one IGDB game on the Game's Platform, used for metadata, the Game's name and its Cover. A Game a Bundle contains may link to an IGDB game that isn't on its Platform, as Metal Slug 6 in the PSP's Metal Slug Anthology does. A Bundle has an IGDB link the same way. A Game has at most one, and no two Games on a Platform share one. A Game with no IGDB link can gain one later, and a mistaken link can be changed to another (never removed).
_Avoid_: Anchor, source game

**Match**:
The link between a ROM and its Game or Bundle, together with how it was made and when. It is Automatic (the checksum identifies the game *and* the names agree), Confirmed (I accepted a suggestion from the Review queue), or Manual (I searched IGDB myself).
_Avoid_: Mapping, association

### Journal data

**Rating**:
My score for how much I liked a Game, from 0.0 to 10.0 in steps of 0.1. A Game with no Rating is unrated, which is different from a Rating of 0.0. It is the latest entry in the Game's Rating history.
_Avoid_: Stars, score

**Players' score**:
How much other players liked a Game, from 0.0 to 10.0, as one source has it: IGDB's players' score, or the LaunchBox Games Database's (its community rating, out of 5, doubled). A Game has up to two, shown side by side and never combined, as the two can differ a lot; each ranks only with 10 or more ratings at its own source. LaunchBox's is that of the game its names find on its Platform, as its Screenshots are found, so an unlinked Game can have one too. Either can be a Borrowed score. The critics' score beside them is IGDB's alone.
_Avoid_: Community rating, user score (a Rating is mine)

**Original**:
The IGDB game a Game's IGDB game is a version of: the one it's an edition of (Half-Life for its Game of the Year Edition), else the one it's a port, a remaster or an expanded game of (Resident Evil 2 for its Dual Shock Ver.). A remake has none, as it's a different game, and nor has an Expansion, which has a Base game. It may or may not be a Game in the journal.
_Avoid_: Parent game, base game (that's an Expansion's)

**Borrowed score**:
A Players' score that is the Original's, standing in for the Game's own at one source when the Game has fewer than 10 ratings there and its Original has more. It is shown naming the Original, and ranks like a Game's own. IGDB's comes from the Game's IGDB record; LaunchBox's is that of the game the Original's name finds on the Original's Platforms. A Game set to **Own scores only** never borrows, for one IGDB calls a port that's really another game (Max Payne on Game Boy Advance).
_Avoid_: Fallback score, inherited score

**Time to beat**:
How long other players take with a Game, from two sources shown side by side, each named: IGDB's (rushed, normally and 100%, what its players say they took; normally is what What to play next adds up) and RetroAchievements' (the median time its players spent in the emulator to beat the set for the Game's Platform, and to master it, each from at least 5 players). RetroAchievements' set is found by the Game's ROMs' checksums at Hasheous, else by its IGDB game at Wikidata, and needs a RetroAchievements key (ADR 0030).
_Avoid_: Length, playtime, HowLongToBeat (not a source: its terms forbid it)

**Rating history**:
Every Rating a Game has had, each with the date it was set, including being cleared back to unrated. There is at most one entry per day: changing a Rating again that day replaces the day's entry.
_Avoid_: Rating log, previous ratings

**Playthrough**:
One time I played a Game. Every Playthrough has a start date; the rest is optional (end date, Outcome, notes, and the Copy I played it on: one of the Game's ROMs or hand-recorded Copies). One with an Outcome has an end date too, and one in progress has none. An end date can't come before its start date. A Game can have any number. A Copy a Playthrough was played on can't be deleted, or Split off into another Game, until that Playthrough says another Copy or none.
_Avoid_: Completion, run, session

**Outcome**:
How a Playthrough ended: Finished or Dropped. A Playthrough with no Outcome is still in progress.
_Avoid_: Status, result

**Player**:
Someone besides me who took part in a Playthrough, whether playing or watching. I'm never a Player: I'm in every Playthrough, so one with no Players is Solo. A Playthrough can have any number of Players. Deleting a Player removes them from their Playthroughs. Each has a first and last name (both required, and no two Players share both) and a colour, and is shown as a badge of their initials in that colour.
_Avoid_: Person, companion, friend

**Solo**:
A Playthrough with no Players.

**List**:
A named group of Games I put together by hand, for a reason of my own that nothing about the Games says, e.g. games to play with my daughter. Any Game can be in any number of them, on any Platform, Owned or not, Expansions included; a Bundle can't, not being a Game, though its Games can. A List isn't ordered, and no two share a name. It shows as the Library scoped to it, with its count in the sidebar. Deleting a List leaves its Games. Different from a Pin, which follows what IGDB says about Games (ADR 0039).
_Avoid_: Collection, playlist (that's a multi-disc ROM's)

**Partial date**:
A date known only to the day, month or year, e.g. "2024-03-17", "2024-03" or "1996". Best guesses are recorded the same way. A less precise date sorts before the more precise dates within it: "2024" before "2024-01" before "2024-01-05".
_Avoid_: Approximate date, fuzzy date

**Intent**:
What I plan to play next: Backlog, Up next, or nothing. Intent doesn't depend on Playthroughs, so a finished Game can still be Up next, or on owning the Game, so one I Want to buy can be too. It remembers when it was set, except Intent brought over from OpenEmu, which is undated.
_Avoid_: Status, queue, TODO

**Want to buy**:
A flag on a Game meaning I don't own it yet and mean to, beside its Intent rather than one of its values (until v47 it was one), so I can want to play a Game soon that I haven't bought. Recording a Copy doesn't clear it.
_Avoid_: Wishlist

**Playing**:
A Game with a Playthrough in progress, whatever its Intent.
_Avoid_: Current, in progress (for a Game)

**Review notes**:
What I'd say of a Game in a review: free text, written from the icon beside its Rating, which is solid when it has some and faint when it has none. A Game has at most one set, with no history; clearing the text removes them. A Bundle has none. Nothing to do with the Review queue.
_Avoid_: Review (alone), comments

**Childhood**:
A flag on a Game meaning I played it as a child, at some unknown time.
_Avoid_: Childhood Played

**Highlight note**:
A note on a Game or Bundle that I want to see first whenever I open it (a tip, a warning, where I got to), shown at the top of its page. A Bundle's also shows on each Game it contains. Each has at most one; clearing its text removes it.
_Avoid_: Pinned note, comment

**Cover**:
The one image a Game shows. In order: an image I uploaded, else its Box art, else the Cover of the first Bundle that contains it (the box it came in), else IGDB's Cover art. A Game can have no Cover at all. A Bundle has a Cover the same way.
_Avoid_: Artwork, box image, thumbnail

**Box art**:
A scan of a game's retail box, with the platform's branding (the NES banner, the Game Boy stripe, the Xbox One's green bar). It comes from the LaunchBox Games Database, which has boxes for nearly every Platform, Windows and the newer Xboxes, PlayStations and Switches among them, found by the Game's names, for its Copies' Regions.
_Avoid_: Cover (that's what's shown, whatever its source)

**Cover art**:
IGDB's clean artwork for a game, without the box's branding. Kept for every linked Game; shown as the Cover only when there's no upload, no Box art and no Bundle's Cover.
_Avoid_: Box art

**Screenshot**:
An image of a game being played, or its title screen. From IGDB (several per game) and the LaunchBox Games Database (any number of gameplay shots and one title screen, the one for the Game's Regions, else the first of Australia's, the World's, the US's, the UK's, Europe's, one with no region, any other's), less those of LaunchBox's that are the same as one of IGDB's.

### Copies

**Copy**:
One instance of a Game that I have, or once had. A Bundle's Copy is one Copy, and a Copy of every Game the Bundle contains. A Copy is one of four Kinds: a ROM, or one I record by hand as Physical, Digital, or Physical + digital (a disc that came with a linked digital licence is one Copy, not two). A Game can have any number. Every Copy can say where, when (a Partial date) and for how much it was acquired, which Regions it is for, and anything else about it in Notes. A hand-recorded Copy is Owned until I mark it Gone. A ROM is a Copy with those same fields and more of its own (where its file is, whether it's Archived or Compacted), and is Owned for as long as it's in the journal, present or missing: a missing ROM is a problem to fix, never a Copy I've lost. Any Copy can be Deleted, which is different from Gone: it leaves the journal for good, and a ROM's files go to the Trash with it.
_Avoid_: Ownership (that's the Game's status), purchase, edition, licence, forget (for a ROM)

**Region**:
Where a Copy was released for, e.g. Europe, USA, World, Australia or Japan: the usual ones are offered, but any is allowed. A Copy can have any number of Regions, or none. A ROM's Regions are read from its name's tags when it first appears, else, when its name has none, from its Serials, else from the DAT entry its checksum is in Hasheous; they can be edited after.
_Avoid_: Territory, locale

**Serial**:
The product code a disc is pressed with, e.g. SLUS-00551, as the disc itself says it: for a PlayStation disc, the executable its `SYSTEM.CNF` boots, named as DuckStation names it, and for a PlayStation 2 disc the one its `BOOT2` line boots, named as PCSX2 names it, and for a Saturn disc the Product Number in its header, e.g. MK-81802. A ROM has one per Disc, in Disc order, read off its Discs once (PlayStation's, PlayStation 2's and Saturn's so far, and only Disc 1's of a multi-disc Saturn ROM); a Disc can have none. They tell exactly which version a ROM is, name DuckStation's per-game settings file for it, and find PCSX2's and Ymir's Save states and Game saves for it. They're never typed in or taken from a ROM's name.
_Avoid_: Product code, game ID, catalogue number, serial number

**Gone**:
A hand-recorded Copy I no longer have, with (optionally) where it went and when, a Partial date that can't come before the Copy was acquired. A Gone Copy is kept, not deleted, and can be made Owned again. A ROM is never Gone: it leaves only by being Deleted.
_Avoid_: Sold, disposed, lost, deleted

**Owned**:
A Game with at least one Copy that isn't Gone. Since every ROM is a Copy, a Game with a ROM is Owned whether the ROM is present or missing. A Game is Owned as a ROM (it has one), Owned only as a non-ROM Copy (hand-recorded Copies but no ROM), or Not owned (no Copy that isn't Gone). A Not owned Game is in the journal because I'm interested in it or have something to record about it; nothing about it needs fixing.
_Avoid_: Have, in the collection, journal-only (for the status)

### Attachments

**Attachment**:
A file about a Game or Bundle that I keep with it, such as its manual, a map or a guide, opened in whatever app the system uses for it. A Game can have any number, Owned or not; a Bundle's also show on each Game it contains. An Attachment is never a copy of the Game itself: an image of the game, even one no Emulator can Play yet, is a Copy.
_Avoid_: Additional file, extra, document

**Manual**:
An Attachment I've marked as a Game's instruction manual, whichever Version or Copy it came from. A Game can have any number, and any Attachment can be marked or unmarked.
_Avoid_: Booklet, instructions

### Face-off

**Face-off**:
Checking my Ratings against each other: I'm shown two rated Games at a time, without their Ratings, and pick the one I liked more. Every rated Game takes part. My current Ratings are the starting belief, so pairs go where they're most likely wrong. I can stop at any point and still see its Disagreements.
_Avoid_: Calibration, ranking, Match (that's a ROM's link to its Game)

**Battle**:
One pick in a Face-off between two Games: one wins, or they're About the same. A skipped pair isn't a Battle. Battles are kept with the day they were fought and build up across Face-offs, but older ones count for less: half as much after a week, a quarter after two. A Game that becomes unrated keeps its Battles, and they count again if it's rated again. Deleting a Game deletes its Battles.
_Avoid_: Comparison, Match, Duel, vote

**Disagreement**:
A rated Game whose Battles consistently place it among different Ratings than the one it has, e.g. one rated 8.0 that beats Games rated up to 7.0 but loses to most rated 7.5 or more, so it belongs around 7.0–7.5. Until it has a Battle on the far side too (a win, or About the same, for one rated too high; a loss for one rated too low), it can only say which way: "belongs below 8.5". Any gap counts, however small, as long as the Battles show it consistently: so does a Game I keep preferring to one with the same Rating, since I could have called them About the same. I resolve it by changing the Rating, or by Keeping it: standing by the Rating, which sets the Disagreement aside until the Game fights another Battle. Battles outlive a Rating change, since they record what I prefer, not what I rated.
_Avoid_: Conflict, inconsistency

**Upset**:
A Battle won by the lower-rated Game, or won by either when the two share a Rating. One Upset can't say which of the two Ratings is wrong, so it isn't a Disagreement until more Battles settle it.
_Avoid_: Disagreement (that's about one Game, and needs more evidence)

### Playing

**Emulator**:
The app a Platform's Games are played in, e.g. MesenCE for NES and SNES. Each Platform has at most one. Ludeum installs and keeps DuckStation, MesenCE, ares, PCSX2, Amiberry, Ymir, 86Box, DOSBox Staging and KEmulator itself, in the Ludeum folder at the release it chooses, and none can be Played with until that's done; the others I install. Always a whole app, its author's release, never a core run inside Ludeum (ADR 0038); KEmulator, a Java program, is the one Ludeum makes into an app, with a Java runtime of its own (ADR 0044). An Emulator's own settings are changed in it, during a Play; but how a DOS game plays is set in its ROM's own DOSBox Staging settings file, as DOSBox Staging can't keep one game's changes apart (ADR 0042).
_Avoid_: Core, player

**Standing settings**:
The settings of an Emulator that Ludeum fixes the same for every Game, e.g. where DuckStation keeps its Save states and Game saves, and that it doesn't update itself. Ludeum sets them before each Play, so a change made in the Emulator itself lasts only until then. DuckStation's are only where it keeps things, its game list's folder and no self-updating; how it plays, fast boot and frame pacing included, is set in DuckStation and stays (ADR 0033). Not Emulator settings, which are one Game's own. Only DuckStation, MesenCE, ares, PCSX2, Amiberry, Ymir, 86Box and DOSBox Staging have them so far; MesenCE's say the Play's Platform's folders, as it names what it keeps by the ROM's file name alone, ares makes its own folders, one for the Mega Drive and Sega CD and one for the N64, Amiberry's are all for the one launch, its home folder in the environment and the ROM's own folder of save images on the command line, and 86Box's are its one machine, written before each Play. DOSBox Staging's are all for the one launch too: a home folder of its own, its own settings files ignored, and a settings file of Ludeum's, General MIDI through the SoundFont Ludeum installs, laid under the ROM's own.
_Avoid_: Global settings, defaults, config

**Emulator settings**:
The few settings of a Game's Emulator that the journal chooses on each Play, e.g. run-ahead frames. A Game without its own value gets the Emulator's default. Every Play sets all of them, so one Game's settings never carry into the next. Only MesenCE's, ares's, 86Box's and DOSBox Staging's Games have them: a DOS Game's is the program it starts with, none being a DOS prompt. A PlayStation Game's own settings are DuckStation's, set in its Game Properties, and how a DOS game plays (its CPU cycles, its sound card) is set in its ROM's own DOSBox Staging settings file in the Data folder.
_Avoid_: Config, overrides

**Game Boy Model**:
An Emulator setting for Game Boy and Game Boy Color Games: the hardware the Emulator pretends to be on Play. It is Auto, Game Boy, Game Boy Color or Super Game Boy, and defaults to Auto. It never changes the Game's Platform.
_Avoid_: Forced platform, hardware mode

**Save state**:
A snapshot of a game mid-play that DuckStation, MesenCE, ares, PCSX2 or Ymir saves and loads, in one of a ROM's slots (1 to 10, ares's 1 to 9), or as its Resume state, which DuckStation and PCSX2 save on closing the game and MesenCE every minute of play, or as DuckStation's or PCSX2's Previous one of a slot, kept when it's saved over. Save states are made and managed in the Emulator, which keeps them in the Data folder, as its Standing settings say: DuckStation names them by the disc's Serial, PCSX2 by the disc's Serial and its boot program's checksum, MesenCE by the ROM's file name, in a folder for each Platform, ares by the ROM's file name, the Mega Drive and Sega CD in one folder and the N64 in another, and Ymir by what's on the disc, in a folder for each that names its Serial. Ludeum lists a Game's, Plays from one and deletes one, but for Ymir's, which load only with Ymir's own keys once the Game is running. A save state has no name: it's its slot, when it was saved and its screenshot (ares's and Ymir's have none). One of ares's loads only in the ares release that saved it. Not a Game save, which the game writes itself.
_Avoid_: Snapshot, save (alone), quick save

**Game save**:
The file or folder where an Emulator keeps what one Game has saved itself, as the real hardware would on a memory card or in the cartridge's battery-backed memory, e.g. a PlayStation Game's memory card, the `.srm` MesenCE keeps for a Game Boy cartridge, or the `.ram` ares keeps for a Mega Drive one. A container every game saves into, such as a PS2 memory card kept as one file or the Sega CD's backup RAM, is no one Game's Game save; a PlayStation 2 Game's Game saves are its Card saves on PCSX2's folder memory cards, each a folder of its own. An Amiga game saves to its disk, so an Amiga ROM's Game saves are its disks' save images, each `<disk>_save.adf`, what's been written over that disk, in a folder of the ROM's name. A Saturn Game has backup RAM of its own, which Ymir keeps by its Serial, so its Game saves are the saves in it. A Windows Game's is its game disk. A DOS Game's is a folder of everything its game has written, laid over its drive C so its ROM is never written to: its saves, its settings and a CD game's install, together. Not a Save state.
_Avoid_: Save (alone), battery save, save file, SRAM

**Windows base**:
The one read-only Windows 98 SE every Windows Game stands on, on 86Box's one machine, prepared by hand once outside Ludeum and chosen in the Emulators sheet. It can't be changed or replaced once a game disk stands on it. Ludeum keeps it in the Data folder, beside the game disks.
_Avoid_: Box, image, VM

**Game disk**:
A Windows ROM's own file of differences over the Windows base: the installed game and everything it has written, so also its Game save. 86Box makes it at the ROM's first Play. It stays in the one folder with the base, and deleting it loses the install and the Game saves together. A Windows ROM itself is only its disc, never written to.
_Avoid_: Hard disk image, VHD, save disk

**Card save**:
One save inside a memory card, made by a game: its title as the game wrote it, its icon and the blocks it takes. A card can hold another game's Card saves too. On a PCSX2 folder memory card each is a folder, named as the game named it with the disc's Serial in the name, and PCSX2 shows a running game only its own.
_Avoid_: Save slot, block, file

**Play**:
Opening a present ROM of a Game, or of a Bundle that contains it, in its Platform's Emulator, with the Game's Emulator settings, or from one of its Save states. A press of Play, or a double-click on the Game's Cover, starts from the Game's Resume state when its Emulator keeps one (ADR 0034); else a multi-disc ROM starts on the Disc it last started on (Disc 1 at first); Play's menu offers every way it can start, a fresh start and each Disc, and the button says which it will take. A DOS Game that starts with a program can start at a DOS prompt instead, from Play's menu. Play changes no journal data but the last Disc. A Game can't be Played while a Background task is working on one of its ROMs.
_Avoid_: Launch, run

**Background task**:
Long-running work the app does while I carry on, such as Archiving a ROM or refreshing the cache. Tasks queue and run one at a time, and keep running when I move to another screen. A task may be working on a ROM; while it is queued or running, that ROM's Game can't be Played.
_Avoid_: Job, operation

### Where things live

**Ludeum folder**:
The one place on this Mac where Ludeum keeps everything it owns: the live journal, the Data folder, and the Emulators it installs along with what they keep for themselves. The cache sits outside it, since it can always be rebuilt.
_Avoid_: App folder, library

**Data folder**:
The part of the Ludeum folder that must survive losing this Mac: the ROM folders, the Attachments' files, the Backups, the Game saves and Save states of PlayStation Games, of PlayStation 2 Games, of MesenCE's Platforms' (each of those Platforms' apart), of ares's and of Ymir's, DuckStation's, PCSX2's and Ymir's BIOS files, per-game settings, input profiles and screenshots (PCSX2's cheats, patches and textures too), ares's Sega CD BIOS files, everything Amiberry keeps (its Kickstarts, saved disks and Save states among it), 86Box's Windows base and game disks, and DOSBox Staging's Game saves, DOS ROMs' own settings files, SoundFonts and MT-32 ROMs, and KEmulator's Game saves and a copy of its own settings files. Ludeum doesn't keep it safe; I do, by linking it into Dropbox. The live journal stays outside it and is kept through its Backups. Nothing works until the Data folder can be found.
_Avoid_: Kept folder, backup-worthy, Library folder

**Backup**:
A snapshot of the journal, kept in the Data folder. Taken routinely and before anything that changes the journal wholesale, such as a schema change or the move from OpenEmu.
_Avoid_: Snapshot, backed up (for the Data folder being in Dropbox)

### Working with ROMs

**Import**:
Reading the ROM folders against the journal: how each ROM's files are now, and which files aren't ROMs (Stray files). It makes a ROM only of a Stray file I've asked it to add. Import never changes the folders.
_Avoid_: Scan, pull

**Stray file**:
A game file in a ROM folder that isn't a ROM in the journal, such as one put there by hand, or by another Mac through Dropbox. It waits in the Review queue until I Add it as a ROM (Matched automatically, or waiting there to be Matched like any new ROM), give it to a missing ROM whose file it is (renamed in Finder, or replaced), or take it out of the folder.
_Avoid_: Orphan, unknown file, new ROM

**Add ROM**:
Putting a game from elsewhere (its file, an archive of it, its folder, or its Discs) into its Platform's ROM folder in the form that Platform keeps, then Matching it by hand: to an IGDB game I choose, to a Game whose ROMs are all missing, or to a new Game I make by hand with no IGDB link, for a game IGDB doesn't have. A Compactable Platform's ROM goes in Compacted (on Amiga its Discs together, picked loose, in one archive or in an archive each), a disc Platform's in a subfolder with a playlist for its Discs, and anything else as one Playable file; on a Platform whose ROMs can be Archived, I can have it Archived once it's in. Once it's Matched it can be given its Standard name (on unless I turn it off), which, for a new ROM with no Regions, takes any its Serials or Hasheous give it once it's in as its region tag, unless another ROM has that name; and a missing ROM of that Game with either name, the picked one or that one, comes back, named from its own Regions. Its Clutter is left out, even from an archive that could otherwise go in as it is. I choose whether the picked files are copied or moved (moved ones go to the Trash once the ROM is in). Several ROMs picked at once are Added one at a time, each Matched by hand the same way; one can instead go in without a Match, for the Import that follows to add as a ROM and Match automatically or through the Review queue.
_Avoid_: Import (that only reads the ROM folders), upload

**Review queue**:
Things the journal won't decide on its own and waits for me to resolve: unmatched ROMs (each with a suggested match, by name or from a checksum whose names don't agree, or none), Duplicate Versions, Games whose ROMs are all missing, old missing ROMs of Games that still have a present one, ROMs kept in both forms, ROMs that could be Compacted but aren't, Attachments whose file is missing, and Stray files.
_Avoid_: Inbox, conflicts

**Duplicate Versions**:
Two or more present ROMs that belong to one Game but aren't Discs of the same Version. Missing ROMs never count, and nor do the ROMs of a Bundle that contains the Game. It's resolved by leaving the Game one Version: I Keep only one Version (the others' ROMs are Deleted: their files go to the Trash), Split a Version into its own Game (its ROMs lose their Match and wait in the Review queue to be Matched again, e.g. to a re-release IGDB lists apart), or remove ROMs from the ROM folder myself.
_Avoid_: Duplicates, merge

**Search**:
Finding Games by text across the whole Library, from wherever I am: on Return it opens the Library with every filter cleared and the text as its Text filter. Text matches names, companies, franchises, series and keywords.
_Avoid_: Find, global search

**Text filter**:
Narrowing the view I'm already looking at by the same kind of text a Search matches, keeping its scope and other filters.
_Avoid_: Search (that's the fresh, Library-wide one), name filter
