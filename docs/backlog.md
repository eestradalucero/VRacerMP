# VRacerMP — Backlog

What is pending, in progress and done. Living document: update it whenever we agree on,
start or finish something. Agreed details live here until the item is built; then they move
into [requirements](requirements.md) / [protocol](protocol.md) and the item is marked done.

**Status:** `Next` (agreed, in the work order) · `In progress` · `Testing` (built, waiting for an
in-game test) · `Done` · `Waiting` (needs input) · `Later` (idea, not scheduled).

---

## 1. Work order (agreed 2026-11-16)

Build one step at a time; stop after each step so it can be tested in game.

| # | Item | Status |
|---|------|--------|
| B-1 | Stop sending vehicle configs | Done (tested 2026-11-16) |
| B-5 | DNF time 0 = no limit | Done (tested 2026-11-16) |
| B-6 | Close results with a bindable control; auto-close after 30 s | Done (tested 2026-11-16) |
| B-7 | Results highlight the local player | Done (tested 2026-11-16) |
| B-8 | Server lap record | Done (tested 2026-11-16) |
| B-3 | Missed checkpoint: catch-up + penalties | Dropped (2026-11-16): penalty framework kept |
| B-4 | Commands (console, chat, plugins) + `docs/commands.md` | Done (tested 2026-11-16) |
| B-2 | Race information UI changes | Done (tested 2026-11-16) |
| B-9 | English and Spanish translations (BabelEdit) | Later (last, maybe a future session) |
| B-10 | Ranking divisions by horsepower, plus overall | Waiting (user researches off-road horsepower classes) |
| B-11 | Race-only prefabs, loaded on racing clients and removed at the end | Done (tested 2026-12-16) |
| B-12 | VracerControl requests: plugin queries + `tracksUpdated` (v2), `remove --all`, `finish` | Done (tested 2026-11-23) |
| B-13 | Track picker at start areas shared by several tracks | Done (tested 2026-11-23) |
| B-14 | Rename the zips: `VRacerMP-client.zip` and `VRacerMP-server.zip` | Done (tested 2026-11-23) |
| B-15 | Hotfix: host refused v0.1.1 (`package.path`); host-rules check | Done (accepted by the host and tested there, 2026-11-30) |
| B-16 | Vracer look for the apps (identity guidelines); bigger lap count | Done (tested 2026-12-02) |
| B-17 | Top 10 lap times per track (all cars), shown in the lobby; `build.bat` | Done (tested 2026-12-14, also on the hosted server) |
| B-18 | Keep the top lap times across server restarts, within the host's upload rules | Temporary file ranking done (tested 2026-12-25); website later |
| B-19 | Finish banner ("FINISHED 1st" / "DNF"); results key: close, or hold to show | Done (tested 2026-12-25) |
| B-20 | Own UI layout "VracerMP", selected on our server; our apps leave the player's other layouts | Done (tested 2026-12-25) |
| B-21 | Multiplayer drag racing: duels with a queue, on the map's own drag strips | Done, passed in game 2026-12-27 (one player and fake drivers; two real players still to be tried) |
| B-22 | Hotfix: hidden apps blocked the buttons of the apps behind them | Done (tested 2026-12-27) |

---

## 2. Agreed details

### B-1 Stop sending vehicle configs
A customized, unsaved vehicle's config is its whole serialized setup; sending it made every
race message huge and froze the game at race end (found at the Baja 1000 event, 2026-11-15).
- The client sends only the vehicle **model**. The server keeps only a model name (max 64
  characters) and ignores anything else, so older clients cannot cause it either.
- Results: `vehicle: { model }`.

### B-5 DNF time 0 = no limit
- The owner can set the DNF time to 0 ("No limit"): nobody is disqualified by time. The race
  ends when everyone finished, retired or disconnected.
- Allowed values: 0, or 10–3600 s. The lobby's −/+ buttons step 30 s and reach 0 below 30 s.

### B-6 Close results by control, auto-close
- A BeamNG input action "Close VRacerMP results" that players can bind (keyboard, wheel
  button…) in Options → Controls, in its own **VRacerMP** section. The on-screen Close button
  stays.
- The results close by themselves after 30 s; the panel shows the seconds left.

### B-7 Highlight the local player
- Your own row in the results is highlighted (instead of the winner's).

### B-8 Server lap record
- Fastest lap on each track since the server started (kept in memory; a restart resets it;
  no files).
- All laps count, penalty laps included. Fake racers (`/vracer fake`) never set records.
- Stored per track **and** vehicle model from the start, so a per-vehicle split later is
  only a display change. For now the record shown is the fastest of all vehicles.
- Shown in the lobby panel ("Server record: 1:24.120 — Name (etk800)"); a new record is
  announced in chat.

### B-3 Missed checkpoint: catch-up + penalties — dropped, framework kept
Built on 2026-11-16 and dropped after the in-game test: races finished at GO, every pathnode
counted as missed (on the first frame BeamNG's previous wheel positions are still at the map
origin). Decision: keep BeamNG's default checkpoint logic; no catch-up.

Kept as the base for future penalties (speed zones, vehicle repairs, …):
- Server: `RaceCoordinator:givePenalty(playerId, { reason, penaltyMs, details })`. A penalty
  counts for the lap it was given in and for the total time.
- Live positions and gaps stay raw; final results are ordered by total time.
- The racer gets a `penalty` message; the race info app shows "Penalty: +10\".000".
- Results screen: Time (raw), Penalties, Total columns.
- Results JSON: `raceStats` has `rawTime`, `penaltyTime`, `totalTime`, `lapPenalties` and a
  `penalties` list; each penalty has `raceTime`, `lap`, `reason`, `penalty` and reason-specific
  `details`.
- The `penaltyReason` enum (`shared/raceStates.lua`) is empty until the first penalty type.

### B-2 Race UI (agreed 2026-11-16, from two previews)
- The race panel becomes three apps, each movable in the layout editor:
  - **Race info**, top left, 5 px padding, left aligned: place (`2nd`), `Total time`,
    `Current lap`, `Best lap` (this race), `Server Record - <name>` (hidden when there is
    none). Penalty and finish/DNF rows appear only when they apply.
  - **Deltas**, centred a quarter down, no background: racer ahead in red (`+0".842`),
    racer behind in green (`-1".276`). Each fades in over 0.2 s when its gap arrives, stays
    3 s, fades out over 0.2 s, on its own.
  - **Laps and retire**, top right: `Laps: 2/3` and Retire. The confirmation ("Retire from
    the race? You'll be DNF." Yes, retire / Cancel) replaces that row in place.
- Time format: `mm'ss".fff`, with hours only past an hour (`1:04'12".880`). Used everywhere
  on screen and in chat; the results JSON keeps `mm:ss.mmm`.
- Results: the columns line up (header and rows share one grid); same time format.
- Pathnode count and racer count are no longer shown.

### B-4 Commands
- One command system, three entry points sharing one parser: the server console
  (`onConsoleInput`), chat (`/vracer …`), and other plugins (BeamMP events). A private tablet
  plugin for the sim rental business will use the plugin interface; it lives in a separate,
  private repo and depends only on the documented contract.
- `help [command]` lists commands / shows one; `help` and `docs/commands.md` come from the same
  command list, so they cannot drift apart.
- Commands (draft, agreed):

  | Command | What it does |
  |---|---|
  | `help [command]` | List commands or show one. |
  | `tracks` | Tracks on the current map (id, name, default laps). |
  | `races` | Races: id, track, state, owner, racers. |
  | `create --track <id or name> [--laps N] [--dnf S] [--players a,b,c]` | Create a race. |
  | `add [race] --players a,b` / `remove [race] --players a` | Register / unregister players. |
  | `set [race] [--laps N] [--dnf S]` | Change settings before the start (`--dnf 0` = no limit). |
  | `start [race]` | Start the race. |
  | `cancel [race]` | Cancel a race, no results. |
  | `fake [lapSeconds]` | Add a fake racer (testing). |

  `[race]` may be left out when there is one race, or in chat for the race you own. Options
  are case-insensitive (`--DNF` works); defaults are the track's laps and 120 s.
- **Owner:** the console/admin when created from the console or a plugin; the player who
  typed it when created from chat.
- **Permissions:** like the UI: only the owner (or the console) can `set`, `start`, `cancel`
  and `add` other players; any player can add or remove themselves.
- **Track list:** each client reports the tracks of the current map when it joins; the server
  keeps them in memory. (No tracks known until a player joins, which is fine: nobody can race
  before that.)
- **Players** are matched by their in-game name (case-insensitive). If two players share a
  name, both are registered; the reply lists who was registered.
- Players registered by command do not need to be at the start area; they are moved to the
  grid at start.
- **Plugin interface:** another plugin sends the event `vracerMP_command` with the command
  text and receives the reply in a reply event; VRacerMP also sends race updates and results
  as events plugins can listen to. Documented as a versioned contract.
- **Built (2026-11-16)**, documented in [commands.md](commands.md). Decided while building:
  - Races are named by id (`r-1`); `[race]` comes first, e.g. `fake r-1 60`.
  - A race created in chat is owned by its creator, who is registered too.
  - Races the server owns stay open while empty, until started or cancelled.
  - `cancel` works at any point (also during the race); nobody gets results.
  - `fake` is owner-only now (before: anyone registered), and only exists on a local test
    server: `tools/build.ps1 -ServerPath` turns it on in the installed copy
    (`serverOptions.testingCommands`); the release zip, `help` and the doc don't have it.
  - Tracks: id = mission folder (`001-Circuito`), full mission id or name; a unique part of
    the name also works.
  - Plugin events: `vracerMP_commandReply`, `vracerMP_raceUpdated`, `vracerMP_raceRemoved`,
    `vracerMP_raceResults` (JSON strings).

### B-9 Translations (last)
- English and Spanish; edited with BabelEdit (JSON files, one per language).
- BeamNG loads `locales/translations/<language>/*.translation.json` from mods.
- One `es` file covers every Spanish variant; a variant file (`es_ES`, `es_419`) is used only
  when both exist. Same rule for other languages.
- Only player-facing UI is translated. Commands, code and logs stay in English. Server notices
  are sent as a key + values so each player sees their own language.

### B-10 Ranking divisions (waiting)
- Divisions by **horsepower**, plus the overall ranking (B-17 is the overall top 10).
- Waiting: the user researches off-road horsepower categories to set the division limits.
- Earlier ideas: one entry per player; shown at registration. Open: best lap or best race time,
  and whether rankings outlive a server restart (we agreed not to write files on the server).

### B-21 Multiplayer drag racing (format agreed 2026-12-26)
**Format**
- Duels with a queue: the first two race, then the next two. Tournament bracket later.
- The tree starts by itself once both cars are staged; nobody presses Start.
- One player can run alone to set a time.
- First to the line wins (reaction time + elapsed time); a false start or leaving the lane
  loses. Handicap racing (dial-in) later.
- Top 10 of quarter-mile times per strip, saved like the lap times (B-18).

**Joining, queue, solo runs, results** (agreed 2026-12-27)
- Join in a marked area behind the start line, in the registration panel: Race someone, Run
  alone, Leave. The panel shows the strip, the queue and the strip's top 10.
- One queue per strip, first come first served. "Race someone" pairs with the next player who
  chose it, in queue order (no challenging by name). First of the pair gets the right lane.
- Somebody waiting for an opponent does not hold up solo runs behind them.
- Waiting for an opponent with nobody else in the queue: a Start race button runs alone at
  once; after 90 s it happens by itself.
- 90 s to stage once called, or you lose your place; a ready opponent keeps their turn and
  gets the next player.
- Results: our banner (winner, 2nd, false start; the time on a solo run) and BeamNG's timeslip.
  Race again rejoins the queue from anywhere.
- Top 10: quarter-mile time without reaction time, one entry per player; duels and solo runs
  count, disqualified runs don't. Chat only hears about new strip records.
- Players near the strip see the lights and boards of the run (spectators).
- Circuit races and drag run at the same time on one map; one player is in one of them.
- BeamNG's practice (staging without joining) stays; a notice and the panel say its times are
  not saved for the rankings.
- Testing alone: fake drivers that join the queue, and race each other to test spectating.

**How** (BeamNG 0.41, `lua/ge/extensions/gameplay/drag/`)
- Strips come from the map (`levels/<level>/dragstrips/`), not from missions.
- BeamNG's drag code asks a global, `multiplayer_gamemodes_drag_drag`, for a multiplayer
  mode; 0.41 ships none. We set that global only during a duel and remove it afterwards, so
  practice on the strip stays BeamNG's own, and no file of ours takes a BeamNG name.
- Our server picks the lanes, waits until both PCs report "staged", sends one start message
  with the tree's random delay, and decides the winner from the reported times.
- Each PC acts as its own "host" in BeamNG's terms: it runs the tree for both lanes itself
  and times only its own car, from its own green light. Ping doesn't change the times.
- BeamNG's multiplayer code doesn't pass on disqualifications, so we send them ourselves:
  without it the other PC could show the red-light driver as the winner.
- The opponent is a BeamNG racer without a car on our PC: their game reports their lights,
  disqualification and times. Our PC never measures their car.
- The VracerMP layout (B-20) needs BeamNG's `topCenterApps` (tree) and `dragRace`
  (timeslip); without them neither would show on our server.

**Steps**
1. **Done, passed in game 2026-12-27.** Two-player test (no UI of ours): a testing-only command starts one duel, against another
   player or a fake opponent. Passes when, on both PCs: both lanes stage and the lights
   match, a red light loses, times and winner are the same, and BeamNG's own practice still
   works afterwards. If the slot fails, fall back to our own tree and timers, using only the
   strip data.
2. **Done, passed in game 2026-12-27** (one player and fake drivers). Queue, registration at
   the strip, results, solo runs, watching, top 10 per strip.
3. Still to try: two real players, for the effect of lag.

### B-20 Own UI layout (agreed 2026-12-24)
- Problem: our apps were added to the layouts on screen (BeamMP's, freeroam, radial ...), so
  other servers showed "Unknown app" boxes.
- A "VracerMP" layout with BeamMP's **default** apps plus ours, shipped in the client mod and
  selected on joining our server. A layout the player picks there by hand is left alone.
- On the next join, our apps are taken out of every layout older versions added them to,
  copies made by players included.
- VracerControl's turn bar has the same problem; it is fixed in that project.

### B-19 Finish banner and results key (agreed 2026-12-18, from a preview)
- When our race ends, a banner pops in where the countdown shows: "FINISHED" and the place
  (2nd, 3rd ... with a small "st / nd / rd / th"), the place in Green Flag for every place; a
  white "DNF" for any DNF (retired, timeout, disconnected, stopped). Its own app,
  `vracermpBanner` (1000 x 260, centred like the countdown), part of the VracerMP layout (B-20).
- Animation, tuned in `experiments/previews/finishBanner.html`: 0.2 s opacity 0 to 1
  (exponential, strength 5.5) with scale 0.22 to 1.15 at 85% then 1.0; stays 3 s; fades out
  over 0.8 s (4 s in all).
- The results wait until the banner is gone; their 30 s start then.
- The "Close VRacerMP results" control becomes "VRacerMP results: close, or hold to show"
  (same action, so existing binds keep working): with the results up, pressing it closes them
  and its release does nothing; with them closed, holding it shows the last race's results
  (no "Closes in") until it is released. Before any race has ended it does nothing.

### B-17 Top 10 lap times per track (agreed 2026-12-02, from a preview)
- Replaces B-8's single server record: each track keeps its 10 best lap times, all cars mixed.
- **One entry per player** (their best lap); equal times keep the earlier lap ahead.
- Penalty laps count **as driven**: the penalty goes to the race total, not to the lap here.
- In memory only: a restart clears it (B-18 is about keeping it).
- Lobby order (layout A, changed): track, picture, description, status ("No race yet…"),
  race settings and racers, buttons (Register…), then the top 10 (place, name, car, time; the
  record in green, your own row marked). The panel scrolls when it does not fit.
- The race info "Server record" row and the chat line for a new record stay: they use #1.
- `build.bat` at the repository root builds both zips and runs the host-rules check.

### B-18 Keep the top lap times across restarts (temporary ranking agreed 2026-12-17)
- Temporary, until a permanent solution (a rankings website) is found. One file:
  `Resources/Server/VRacerMP/data/personalBests.json`.
- It keeps **every player's personal best** on every track (all cars mixed); the lobby still
  shows only the top 10.
- Players are matched by their **BeamMP account id**, so a rename keeps their best (the file
  shows their latest name). **Guests are not saved**: they rank until the server restarts.
- A new personal best is saved at once, with the date (UTC). Equal times keep the earlier
  lap ahead, also after a restart.
- Host (AssettoHosting) rules, from its review notes: a running plugin's top folder and .lua
  files are read-only; saves go in a code-free folder shipped in the zip with a file in it
  (`data/README.json`). **Uploading a new plugin version replaces that folder, so an update
  starts the ranking again**: accepted by the user for now. Workaround if the host panel lets
  you download files: download `personalBests.json` before an update and put it in the zip.
- The local test server keeps its file across `build.ps1 -ServerPath` installs.
- A file that cannot be read is left untouched (the ranking starts empty and is not saved
  until the file is fixed or removed).

### B-16 Vracer look (agreed 2026-12-01, from two previews)
- The six apps follow the Vracer Identity Guidelines (`Vracer Identity Guidelines/Brand
  System`, web.md "VRacerMP in-game apps"): navy HUD panels with a red top rule, uppercase
  heavy italic for the place, lap count, titles and countdown, small grey uppercase labels,
  evenly spaced figures for times.
- Green only as a spark: the server record time, the race's fastest lap, GO, the gap behind.
- Buttons: Register / Close / Yes, retire in red; Start race in green (the only green button);
  Retire, Cancel, Unregister and the steppers as white outlines.
- Results: checkered strip on the winner's row, red left rule on your row, grey DNF rows.
- Laps more visible: "2/3" large (second only to the place); "Final lap" in red on the last lap.
- Fonts: BeamNG's own (Kanit for display, Noto Sans for text), nothing downloaded.
- BeamNG's orange 3D markers stay (the guidelines keep them).

### B-15 Host refused the v0.1.1 upload (hotfix, 2026-11-30)
- The host refuses `package.path` unless it is one quoted folder ending in `?.lua`, appended:
  `package.path = package.path .. ";Resources/Server/VRacerMP/?.lua"`. v0.1.1 built it from a
  variable and put it first.
- `tools/checkHostRules.py` checks the built server zip for every host rule we know (debug,
  io, os beyond date/time/clock, loading code, `_G`, aliasing libraries, `package.*`, network)
  and runs before each upload. The local server does not check any of this.
- Hotfix from `main`; released as v0.1.2 once the host accepts it, and merged into `develop`.

### B-14 Zip names (agreed 2026-11-23)
- Client mod: `VRacerMP-client.zip`; server upload: `VRacerMP-server.zip`. Both were
  `VRacerMP.zip`, which was easy to mix up when uploading.
- The server zip keeps its `VRacerMP/` folder inside; the plugin must end up in
  `Resources/Server/VRacerMP` (check this after the first upload to the host).
- The old `VRacerMP.zip` must not stay in `Resources/Client` (players would load the mod
  twice). Removed by hand on the local server, the host and the BeamMP cache.

### B-13 Track picker at shared start areas (agreed 2026-11-23)
Found at Hirochi Raceway: several time trials start at the same spot, and the closest one was
always used.
- The lobby shows ‹ › arrows beside the track name and "Track 2 of 4 here" when several
  tracks' start areas contain the car. Everything below (status, laps, record, Register) is for
  the track shown.
- It starts on a track whose race takes registrations (so players join the same race), else on
  the closest. The pick stays while the car is in the area; once registered, the lobby shows
  your race as before.
- Each track at the spot can have its own race. Commands already pick by name
  (`create --track forgotten`).
- Markers unchanged. Possible later: a dropdown instead of arrows for spots with many tracks.
- Track names come from the mission title, translated as BeamNG's map shows it (BeamNG's own
  race files are just called "Path"); the race file's name is the fallback. BajaSur titles
  change slightly (e.g. "Rancho Probaja Time Trial"); ids, records and commands are unaffected.
- The lobby shows the mission's preview picture (`preview.jpg/.png/.jpeg`) and translated
  description under the name, when the mission has them. Default lobby height 540 px.

### B-12 VracerControl requests (agreed 2026-11-16)
From `VracerControl/docs/raceMP-requests.md` (R-1 to R-3). VracerControl is a separate plugin
plus a web app for the venue; it only uses the documented plugin interface.
- **R-1 (plugin interface v2):** event `vracerMP_query` (`tracks`, `races`) answered with
  `vracerMP_queryReply` `{ version: 2, requestId, ok, query, data: [...], error }`; event
  `vracerMP_tracksUpdated` when a track report adds tracks. `vracerMP_commandReply` reports
  version 2.
- **R-2:** `remove [race] --all`: before GO everyone is unregistered (a server race stays open);
  from the grid on everyone not finished retires and FIN-9 ends the race. Owner only in chat.
  "Nobody to remove" when empty.
- **R-3:** `finish [race]`: only while running ("The race has not started; use cancel" before
  GO); finishers keep their result, the rest are DNF `stopped`; ends like a normal finish.
  Owner only in chat.
- Later (not requested yet): a `vracerMP_standingsUpdated` plugin event for a live leaderboard.

### B-11 Race-only prefabs (agreed 2026-12-16)
- A track can have prefabs (cones, barriers, props…) used only for its races: the mission's
  `mainPrefab.prefab.json` and `forwardPrefab.prefab.json` (or the older `.prefab`), as
  BeamNG's own time trials load them. Our races always run forward, so `reversePrefab` is
  never used.
- Only players in the race see them: they appear on a player's client when they register
  (from the lobby or by a command), and go away when they unregister, retire, finish or
  become DNF, or when the race ends or is cancelled. Leaving the level removes them too.
- Prefabs with vehicles are refused (a warning in the log): BeamMP would sync those vehicles
  as the player's cars.
- The player's copy of the map is never changed: the prefab lives in the running game only,
  is marked not to be saved even from the World Editor, and leftovers from a Lua reload are
  deleted by name. Collision is rebuilt after spawning and removing (a short stutter).

---

## 3. Later (ideas, not scheduled)

- Changes to how live gaps (deltas) are shown — user has ideas.
- Penalty types on the penalty framework: speed zones (`speedZoneViolation`), vehicle repairs
  (`vehicleRepair`), …
- Multiple races on the same track at the same time.
- Branching tracks.
- Grid freeze (START-3), jump-start penalty (START-7), continuous positions (UI-3), finish
  line marker (VIS-4), optional results file (LOG-3), BeamMP-only track config (TRK-8),
  reset/recover policy as a race setting (TIME-6).
- From [requirements §7](requirements.md#7-future-not-in-the-first-version): staggered starts,
  rolling starts, reverse direction, spectator view, collisions on/off between racers.

---

## 4. Done

| Date | Item |
|------|------|
| 2026-11-08 | MVP: registration, grid, countdown, timing, standings, gaps, DNF, results in chat. |
| 2026-11-08 | BeamNG-native UI apps (race panel, lobby, countdown, results). |
| 2026-11-08 | Published as its own project; hosted-server zip; no debug library. |
| 2026-11-09 | Start-area mission markers, Retire button, race ends when everyone drops out. |
| 2026-11-15 | Live use at the Baja 1000 event: about 300 races with 3 players. |
| 2026-11-16 | B-1 vehicle configs no longer sent; B-5 DNF 0 = no limit; B-7 own row highlighted in results. |
| 2026-11-16 | B-3 missed-checkpoint catch-up dropped; penalty framework kept for future penalty types. |
| 2026-11-16 | B-6 results close by a bindable control (own VRacerMP controls section) and after 30 s; B-8 server lap record. |
| 2026-11-16 | B-4 commands for the console, chat and plugins (`--all`, test-only `fake`); clients resend their tracks until the server welcomes them. |
| 2026-11-16 | B-2 race UI: race info, deltas and laps-and-retire apps; new time format; aligned results columns. |
| 2026-11-23 | B-12 plugin interface v2 (queries, `tracksUpdated`), `remove --all`, `finish` (DNF `stopped`). |
| 2026-11-23 | B-13 track picker at shared start areas; tracks named after their mission, with its picture and description. |
| 2026-11-23 | B-14 zips renamed: `VRacerMP-client.zip` and `VRacerMP-server.zip`. |
| 2026-11-30 | B-15 hotfix: `package.path` in the form the host accepts; `tools/checkHostRules.py` before uploads. |
| 2026-12-02 | B-16 Vracer look for the six apps (identity guidelines, BeamNG fonts); bigger lap count with "Final lap". |
| 2026-12-14 | B-17 top 10 lap times per track in the lobby (one per player, laps as driven); `build.bat`. |
| 2026-12-16 | B-11 race-only prefabs: a mission's `mainPrefab` / `forwardPrefab` shown only to its registered racers, removed when they leave the race; prefabs with vehicles refused. |
| 2026-12-25 | B-18 personal bests saved on the server across restarts (accounts only; temporary until the website). |
| 2026-12-25 | B-19 finish banner ("FINISHED 1st" / "DNF"); results key closes the results, or shows them while held. |
| 2026-12-25 | B-20 own UI layout "VracerMP", selected on our server; our apps removed from the player's other layouts. |
