# VRacerMP — Architecture

Living document, like [requirements.md](requirements.md). Status legend is the
same: `Agreed`, `Proposed`, `Open`. Decisions go to the
[Decision log](#9-decision-log).

---

## 1. Big picture

```mermaid
flowchart LR
  subgraph Client["Client mod (BeamNG, LuaJIT)"]
    TC[Track catalog<br/>reads race files] --> LOBBY[Registration panel]
    RS[Race session<br/>wraps BeamNG race + markers] --> NET_C[Network]
    LOBBY --> NET_C
    NET_C --> HUD[HUD / countdown / results]
  end
  subgraph Server["Server plugin (BeamMP, Lua 5.3)"]
    NET_S[Network] --> REG[Race registry]
    REG --> RACE[Race + Racers]
    RACE --> STAND[Standings + gaps]
    RACE --> CHAT[Results to chat]
  end
  NET_C <-->|JSON events| NET_S
```

| ID | Decision | Status |
|----|----------|--------|
| ARC-1 | **The server decides**: registration, owner, race state, positions, gaps, finish, DNF, results. | Agreed |
| ARC-2 | **The client detects and displays.** Each client tracks only *its own* car through the track and reports crossings; it shows what the server sends. | Agreed |
| ARC-3 | **Reuse BeamNG's race engine on the client** (see §2) instead of writing our own pathnode detection. | Agreed |
| ARC-4 | Every message carries a `raceId`, so several races can run at once (REG-11). | Agreed |

## 2. What we reuse from BeamNG

Found in the local install (`BeamNG.drive/lua/ge/extensions/`, game v0.40):

| BeamNG code | What it gives us | How we use it |
|-------------|------------------|---------------|
| `gameplay/race/race.lua` (class) | Loads a `race.race.json` (`setPathFile`), tracks vehicles through pathnodes in order, laps, sub-frame crossing times, recovery points. Fires `onRacePathnodeReached`, `onRaceComplete` hooks. | One instance per client, with **only the player's own vehicle**. Started at GO. Built-in Hotlapping already uses it outside missions (`core/hotlapping.lua`). |
| `scenario/race_marker.lua` + `scenario/raceMarkers/sideColumnMarker.lua` | The **two-pillar markers** from Time Trials, with modes (`next`, `default`, `final`, `hidden`) that change their colour. | `setupMarkers(pathnodes)` at race start, `setModes(...)` after each pathnode, cleared at the end. |
| `guihooks.trigger('ScenarioFlashMessage', ...)` | The animated 3-2-1 countdown used by scenarios, with sounds. | Countdown, if it shows in freeroam / BeamMP. Fallback: our own imgui overlay with size + transparency animation. |
| `controller.setFreeze(1/0)` (vehicle Lua) | Scenario-style freeze: car held in place, engine can rev. | Grid freeze (START-3, Later). |

Rules for using it:
- BeamNG code is under the **bCDDL licence**: we *call* it, we never copy it into this repo.
- All calls go through one adapter file per feature (`raceEngineAdapter.lua`,
  `markerAdapter.lua`, `countdownAdapter.lua`). When a game update changes the API,
  only that file changes (NFR-5).

> **Lap 1 note (affects TIME-2).** In BeamNG race files the car starts on the grid
> *behind* the start pathnode and is treated as already at it. Lap 1 therefore runs
> from GO, around the whole track, to the start pathnode, exactly like single-player
> Time Trials. TIME-2 said "GO to the first line crossing", which came from the old
> trigger design and would give a very short lap 1. **Agreed (A-2):** follow BeamNG's behaviour; TIME-2 updated.

## 3. Lua classes and JSON

### 3.1 Is "class → JSON" the standard?

Lua has no classes. The standard idiom (and the one BeamNG itself uses, e.g.
`race.lua`) is **a table of methods + a metatable**:

```lua
local Racer = {}
Racer.__index = Racer

function Racer.new(playerId, name)
  local self = setmetatable({}, Racer)
  self.playerId = playerId
  self.name = name
  self.lapTimesMs = {}
  return self
end

function Racer:getBestLapIndex()
  -- ...
end

return Racer
```

**But objects are not serialized directly.** `Util.JsonEncode` (server) and
`jsonEncode` (client) only understand plain tables: methods and metatables are
lost, and internal fields would leak into the file. Instead:

| ID | Rule | Status |
|----|------|--------|
| JSON-1 | Each model class has a `serialize()` method that returns a **plain table shaped exactly like the JSON schema** (names, ms integers, readable strings, 0-based `bestLap`). Parent objects call their children's `serialize()`. | Agreed |
| JSON-2 | Classes that are rebuilt from JSON have a `ClassName.deserialize(data)` constructor. | Agreed |
| JSON-3 | `serialize()` is the **only** place that knows the JSON shape. The schema in requirements §6 and these methods must match. | Agreed |
| JSON-4 | Lists are always sequences (1..n, no holes). Player IDs are fields, never keys. Empty lists are encoded as `[]` on purpose (both JSON libraries otherwise write `{}`). | Agreed |
| JSON-5 | Times inside the code are integer milliseconds. Readable strings are only produced in `serialize()` and the UI, using `timeFormat`. | Agreed |

This is the same pattern BeamNG uses (`path:onSerialize()` / `path:onDeserialized()`);
we use plainer names because the CLAUDE.md asks for descriptive names.

### 3.2 Models

```mermaid
classDiagram
  class Race {
    raceId
    state
    ownerId
    createdAt / startedAt / finishedAt
    register(player)
    unregister(playerId)
    isOwner(playerId)
    configure(settings)
    start()
    recordPathnode(playerId, crossing)
    markDnf(playerId, reason)
    isComplete()
    serialize()
  }
  class TrackRef {
    missionId
    level
    name
    closed
    pathnodeCount
    gridSlotCount
    serialize()
  }
  class RaceSettings {
    raceType
    laps
    dnfTimeoutSeconds
    gridOrder
    validate()
    serialize()
  }
  class Racer {
    playerId
    name
    beammpId
    vehicle
    gridSlot
    status
    dnfReason
    lapTimesMs[]
    currentLap
    pathnodesPassed
    recoveries
    completeLap(lapTimeMs)
    getBestLapIndex()
    getTotalTimeMs()
    serialize()
  }
  class RaceStats {
    totalTimeMs
    lapTimesMs[]
    bestLapIndex
    serialize()
  }
  Race "1" --> "1" TrackRef
  Race "1" --> "1" RaceSettings
  Race "1" --> "*" Racer
  Racer ..> RaceStats : serialize builds
```

Other race-rule modules:
- `standings` (plain functions) — sorts racers into positions (finished → by finish time;
  racing → by pathnode crossings, then who got there first; DNF last).
- `GapTracker` (class) — remembers the last car to reach each progress point (crossing
  number across laps); the next car to arrive gets the red gap, the car ahead the green
  gap (UI-8, UI-9). Works with lapped cars.
- `timeFormat` (shared) — `formatRaceTime(ms) → "01:24.120"` (files),
  `formatHudTime(ms) → "1:24.120"`, `formatGap(ms, isAhead) → "-0:00.214"`.

JSON keys in the results are written in alphabetical order (Lua tables have no
key order); the content matches requirements §6.

## 4. Code organisation

### 4.1 Folder layout

As built for the MVP (2026-11-08):

```
Resources/
  Server/VRacerMP/
    main.lua                          -- registers BeamMP events, forwards them (glue only)
    vracerMP/
      coordinator/raceCoordinator.lua -- player events -> race changes + messages + results
      coordinator/messageBuilder.lua  -- payloads sent to clients (pure)
      coordinator/pluginPayloads.lua  -- track and race lists for other plugins (pure, B-12)
      commands/commandEntryPoints.lua -- class: console, chat and plugin entry points (B-4)
      commands/commandRunner.lua      -- prefixes, parse, check options, run one command
      commands/commandLine.lua        -- reads "create --track X --laps 3" (pure)
      commands/commandList.lua        -- every command; help and docs/commands.md come from it
      commands/commandTargets.lua     -- which race, which players, which settings; permissions
      commands/raceCommands.lua       -- create, add, remove, set, start, cancel, fake
      commands/infoCommands.lua       -- tracks, races
      commands/dragCommands.lua       -- drag: the testing command for drag racing (B-21)
      drag/stripCoordinator.lua       -- class StripCoordinator: the queue at each strip; calls the next run (B-21)
      drag/stripQueue.lua             -- class StripQueue: who is next, and against whom (pure)
      drag/duel.lua                   -- class Duel: the rules of a run: staging, disqualification, who wins (pure)
      drag/duelCoordinator.lua        -- class DuelCoordinator: driver reports -> run changes, messages, ranking
      drag/duelMessages.lua           -- run and strip payloads (pure)
      drag/disqualification.lua       -- BeamNG's disqualification reasons and their texts (pure)
      drag/stripDirectory.lua         -- class StripDirectory: the map's drag strips, as clients report them
      testing/fakeDragDriver.lua      -- class FakeDragDriver: a pretend opponent, testing builds
      commands/pluginQueries.lua      -- vracerMP_query: tracks, races as JSON arrays (B-12)
      commands/raceText.lua           -- one-line descriptions of races and tracks (pure)
      commands/commandsDoc.lua        -- the generated part of docs/commands.md (pure)
      tracks/trackDirectory.lua       -- class TrackDirectory: tracks reported by clients (B-4)
      races/raceRegistry.lua          -- class RaceRegistry: all races; which race a player is in
      races/race.lua                  -- class Race (state machine, pure)
      races/racer.lua                 -- class Racer (pure)
      races/raceSettings.lua          -- class RaceSettings (pure)
      races/trackRef.lua              -- class TrackRef (pure)
      races/standings.lua             -- positions (pure functions); final order includes penalties
      records/personalBests.lua       -- class PersonalBests: everyone's best lap per track; top 10 shown (pure, B-18)
      records/rankingKeeper.lua       -- class RankingKeeper: ranks a time, saves and sends the top 10; laps and drag (B-21)
      records/personalBestsFile.lua   -- saves them in data/personalBests.json (edge: the only file that uses io)
      races/gapTracker.lua            -- class GapTracker (pure)
      network/serverNetwork.lua       -- send / broadcast / decode (edge: MP.*)
      network/playerDirectory.lua     -- player names and BeamMP ids (edge: MP.*)
      network/pluginEvents.lua        -- events for other server plugins (edge: MP.*)
      results/resultsAnnouncer.lua    -- sends Race:serialize() to chat as JSON when the race ends
      testing/fakeRacer.lua           -- class FakeRacer, pretend opponent (A-7)
      util/serverClock.lua            -- class ServerClock (edge: MP.CreateTimer)
      util/serverLog.lua              -- log(level, tag, ...) like the client (edge: Util.Log*)
      shared/                         -- generated: copied from /shared by the build

  Client/   (zipped as VRacerMP-client.zip; the server upload zip is VRacerMP-server.zip, B-14)
    scripts/vracerMP/modScript.lua    -- loads the extension
    lua/ge/extensions/vracerMP/
      main.lua                        -- extension vracerMP_main: game hooks -> controller (glue only)
      controller/clientController.lua -- server messages, session, UI wiring
      controller/uiActions.lua        -- what each UI button does
      network/clientNetwork.lua       -- send / listen (edge: BeamMP client API)
      tracks/trackCatalog.lua         -- finds race files for the current level (edge: files)
      tracks/trackInfo.lua            -- class TrackInfo (info.json + race.race.json, pure)
      tracks/gridBuilder.lua          -- grid slots, generated fallback (pure)
      tracks/startAreaWatcher.lua     -- which start areas the car is in, closest first (pure)
      tracks/startAreaChoice.lua      -- class: the track picked at a shared start area (pure, B-13)
      tracks/startAreaVisibility.lua  -- which start areas show a marker: open for registration (pure, REG-13)
      tracks/startAreaMarkers.lua     -- the only file that touches BeamNG's missionMarker (column fallback)
      lobby/lobbyStore.lua            -- class LobbyStore: latest lobby of every race (pure)
      lobby/topLapTimesStore.lua      -- class TopLapTimesStore: each track's top lap times (pure, B-17)
      race/raceSession.lua            -- class RaceSession: our car's race, HUD data
      race/raceEngineAdapter.lua      -- the only file that touches gameplay/race/race.lua
      race/markerAdapter.lua          -- the only file that touches race_marker / sideColumnMarker
      race/racePrefabs.lua            -- class RacePrefabs: the race-only prefabs of the track we are in (pure, B-11)
      race/prefabAdapter.lua          -- the only file that spawns and removes prefabs in BeamNG's scene (B-11)
      race/gridPlacement.lua          -- teleport to grid slot via BeamNG startPosition (freeze later)
      race/playerVehicle.lua          -- the player's vehicle: id, position, model
      drag/dragController.lua         -- class DragController: queue, driving and watching at the strips (B-21)
      drag/stripStore.lua             -- class StripStore: who races and waits at each strip (pure)
      drag/stripArea.lua              -- where the car is around a strip: joining, watching (pure)
      drag/runTracker.lua             -- class RunTracker: runs being staged, for who comes to watch (pure)
      drag/spectatorSession.lua       -- class SpectatorSession: a run we watch (pure)
      drag/practiceWatcher.lua        -- class PracticeWatcher: "this time is not saved" (pure)
      drag/duelSession.lua            -- class DuelSession: one run we drive, from the call to the timeslip (pure)
      drag/dragEngineAdapter.lua      -- the only file that runs BeamNG's drag code (gameplay/drag)
      drag/multiplayerSlot.lua        -- fills BeamNG's multiplayer drag slot during a run or while queued (edge)
      drag/stripCatalog.lua           -- the map's drag strips (edge: gameplay/drag)
      ui/lobbyView.lua                -- lobby view model (pure)
      ui/dragStripView.lua            -- drag strip view model, shown in the lobby app (pure, B-21)
      ui/dragBanner.lua               -- the finish banner after a drag run (pure, B-21)
      ui/dragText.lua                 -- drag times, clocks and disqualifications as text (pure)
      ui/raceInfoView.lua             -- race info view model: place, times, record (pure, B-2)
      ui/lapsView.lua                 -- laps-and-retire view model (pure, B-2)
      ui/deltaDisplay.lua             -- class: when each gap delta is shown (pure, B-2)
      ui/resultsView.lua              -- results view model (pure)
      ui/resultsScreen.lua            -- class ResultsScreen: when the results show; the results key (pure, B-19)
      ui/finishBanner.lua             -- class FinishBanner: "FINISHED 1st" / "DNF" for 4 s (pure, B-19)
      ui/placeText.lua                -- 1st, 2nd, 3rd ... for the apps (pure)
      ui/sampleViews.lua              -- sample content for the layout editor (pure)
      ui/countdown.lua                -- class Countdown: 3-2-1-GO timing (pure)
      ui/uiPresenter.lua              -- class UiPresenter: send views on change (pure)
      ui/uiBridge.lua                 -- guihooks + layout editor state (edge)
      ui/layoutSelector.lua           -- asks for the VracerMP layout when BeamMP asks for its own (edge, B-20)
      ui/oldLayoutCleanup.lua         -- takes our apps out of the layouts older versions changed (edge, B-20)
      ui/controlsSection.lua          -- adds the VRacerMP section to Options -> Controls (edge)
      shared/                         -- generated: copied from /shared by the build
    ui/modules/apps/VRacerMP-RaceInfo|Deltas|Laps|Lobby|Countdown|Results/  -- app.json + app.vue (UI-T3)
    gameplay/missions/<level>/timeTrial/<mission>/  -- only for tracks that are in no map (TRK-5); empty for now

shared/                               -- written once, used by both sides
  timeFormat.lua
  protocol.lua                        -- event names
  raceStates.lua                      -- enums: race states, racer statuses, DNF reasons
  jsonEncoder.lua                     -- JSON with [] for empty lists and pretty output (JSON-4)

tests/                                -- unit tests (run on Lua 5.3 and LuaJIT)
tools/build.ps1                       -- builds export/Resources, optional -ServerPath install
tools/runTests.py                     -- runs tests/runAll.lua on both Lua versions (lupa)
tools/smokeTestServer.py              -- loads the built plugin with a mock BeamMP API, plays a race
```

Two additions to the first draft:
- **Coordinators.** Pure race classes must not send messages, so each side has one
  coordinator that combines rules with edges: `raceCoordinator` (server) and
  `clientController` (client). They receive their dependencies, so the server one is
  unit-tested with fakes.
- **`GapTracker` is a class**, not a stateless module: it has to remember who crossed
  each progress point.

### 4.2 Splitting rules

| ID | Rule | Status |
|----|------|--------|
| ORG-1 | **One responsibility per file**; file name = what it does (`gapTracker`, not `utils2`). | Agreed (CLAUDE.md) |
| ORG-2 | `main.lua` on each side is **glue only**: receives events, calls modules. No race rules inside. | Agreed |
| ORG-3 | **Race rules are pure Lua** (`race`, `racer`, `standings`, `gapTracker`, `timeFormat`): no `MP.*`, no BeamNG calls. They take data in and return data out, so they can be unit-tested outside the game. | Agreed |
| ORG-4 | **Side effects live at the edges**: network, file writing, BeamNG adapters. | Agreed |
| ORG-5 | Functions read like the CLAUDE.md example: a top-level function calls well-named smaller functions. | Agreed (CLAUDE.md) |
| ORG-6 | No globals except the BeamMP event handlers, which `MP.RegisterEvent` requires by name. Handlers are named `handle<Event>` and only delegate. | Agreed |
| ORG-7 | Logging: client `log('D', logTag, ...)`; server `Util.LogInfo/LogWarn/LogError/LogDebug`, wrapped in a small `serverLog` so code reads the same on both sides. | Agreed |

### 4.3 Shared code (avoiding repetition between client and server)

The server runs Lua 5.3 and the client LuaJIT (5.1); they ship separately. Code both
need (`timeFormat`, `protocol`, enums) lives once in `/shared` and the build script
copies it into both packages.

Shared files must use the common subset of both Lua versions:
- no `//` integer division, no `utf8`, no bit operators;
- always `math.floor` a number before `string.format("%d", ...)` (5.3 errors on
  non-integer floats);
- no game or server APIs.

## 5. Runtime flow

### 5.1 Registration

1. Each client builds its **track catalog** for the loaded level from
   `gameplay/missions/<level>/timeTrial/*/` (TrackInfo: name, start area, default laps,
   closed, pathnode count, grid slots).
2. `startAreaWatcher` notices the car entered a start area → registration panel opens.
3. Register → server creates the race if none exists for that track (first player =
   owner) and broadcasts the race's lobby state. Clients show it only to players in
   that start area.
4. Owner changes laps / DNF timeout → server validates, broadcasts.

### 5.2 Start

1. Owner presses **Start** → server assigns grid slot numbers (registration order),
   state `starting`.
2. Each client computes slot positions from its own copy of the race file
   (`gridBuilder`), teleports its car and replies *ready*.
3. When all racers are ready (or after a timeout, e.g. 10 s; missing racers are DNF),
   the server runs the countdown with `MP.CreateEventTimer` and sends **GO**.
4. On GO each client starts its BeamNG race instance and markers. Race clock = 0.

### 5.3 Racing

1. BeamNG's race fires `onRacePathnodeReached` → `raceSession` sends
   `{raceId, lap, pathnodeIndex, raceTimeMs}`.
2. Server: `Race:recordPathnode` → updates the racer, `standings`, `gapTracker`.
3. Server sends that racer their **red gap**; sends the car ahead its **green gap**;
   broadcasts compact standings to the race's racers.
4. Server checks plausibility: the racer's reported race time vs. server time since GO
   (`MP.CreateTimer`), tolerance about 1 s (TIME-5).
5. Resets are counted server-side from `onVehicleReset` (TIME-7).

### 5.4 Finish

1. Last lap completed → server marks the racer finished, sends their result
   (position, total time).
2. First finisher starts the DNF timer. Timeout / disconnect → DNF.
3. All finished or DNF → state `finished`, results JSON to chat and console, results panel
   for racers, markers removed.

### 5.5 Messages (summary)

Full payloads: [protocol.md](protocol.md).

| Direction | Event | Purpose |
|-----------|-------|---------|
| C→S | `requestLobbies` | Level loaded: send me every race |
| C→S | `register` / `unregister` | Join or leave a track's race |
| C→S | `configure` | Owner changes laps / DNF timeout |
| C→S | `startRace` | Owner starts |
| C→S | `gridReady` | Car placed on its slot |
| C→S | `pathnodeReached` | Crossing with lap, index, race time |
| S→C | `lobbyUpdated` | Racers, owner, settings of a race |
| S→C | `raceStarting` | Your grid slot number |
| S→C | `countdown` / `go` | Synchronized start |
| S→C | `gap` | Red (ahead) or green (behind) gap for you |
| S→C | `standings` | Positions, laps, pathnodes for the HUD |
| S→C | `racerFinished` | Your final position and time |
| S→C | `raceResults` | Final results for the results panel |
| S→C | `raceRemoved` | A race ended or was abandoned |
| S→C | `notice` | Why a request was refused |

## 6. UI technology

| ID | Decision | Status |
|----|----------|--------|
| UI-T1 | MVP used imgui windows. **Replaced by UI-T3** (2026-11-08). | Superseded |
| UI-T2 | Countdown: our own animated app (size + transparency), timed in Lua. | Agreed |
| UI-T3 | **BeamNG-native Vue UI apps.** BeamNG 0.40 compiles `ui/modules/apps/<App>/app.vue` from mods at runtime, so we ship `.vue` files (no build step) using BeamNG's own components and colours (`BngSimpleDataDisplay`, `BngButton`, `--bng-*` CSS variables). | Agreed |
| UI-T4 | **Seven apps**, one job each: `vracermpRaceInfo` (place, times, record), `vracermpDeltas` (red / green gaps), `vracermpLaps` (laps and Retire, interactive), `vracermpLobby` (registration, interactive), `vracermpCountdown`, `vracermpBanner` (finish banner, B-19), `vracermpResults` (interactive). Until B-2 the first three were one race panel (`vracermpRacePanel`), since removed. | Agreed |
| UI-T5 | **Our own layout, "VracerMP"** (B-20; until then we added our apps to the player's layouts, and other servers showed them as "Unknown app"). `settings/ui_apps/originalLayouts/default/vracermp.uilayout.json` holds BeamMP's default apps plus ours, type `vracermp`. When BeamMP sets the game state's `appLayout` to `beammp` on join, `layoutSelector` sets it to `vracermp`; BeamMP's own request on the next server brings its layout back. BeamNG saves the player's changes in their copy and can reset it. Rules for that file: give every app of ours an `appVersion`, so BeamNG adds new apps to edited copies and respects removed ones; raising an app's `appVersion` resets its position for everyone; raising the layout's `version` resets the whole layout. If BeamMP changes its default layout, update ours by hand. | Agreed |
| UI-T6 | Apps draw nothing when they have nothing to show, but show sample content while the layout editor is open so they can be found and moved. Every app.json says `"interactive": "no"`, or BeamNG would let the empty box block the buttons behind it; panels with buttons take clicks themselves (`clickable-panel`, B-22). | Agreed |
| UI-T7 | **Lua prepares, Vue displays.** Lua builds display-ready view models (times already formatted by `shared/timeFormat`), so formatting is not duplicated in JavaScript. Vue only renders and sends button clicks back. | Agreed |

### 6.1 Data flow

```mermaid
flowchart LR
  CTRL[clientController] --> VIEWS[lobbyView / raceInfoView / lapsView / deltaDisplay / resultsView<br/>pure view models]
  VIEWS --> PRES[uiPresenter<br/>send on change, 20 Hz for the race clock]
  PRES -->|guihooks.trigger| APPS[Vue apps]
  APPS -->|engineLua vracerMP_main.handleUiAction| CTRL
```

| Lua → UI event | App | Content |
|----------------|-----|---------|
| `VRacerMPLobby` | lobby | track name, racers, laps, DNF timeout, what the player may do (register, unregister, edit, start) |
| `VRacerMPRaceInfo` | race info | place, total time, current lap, best lap, server record; penalty and finish rows when they apply |
| `VRacerMPDeltas` | deltas | `ahead` and `behind`, each `{ text, isShown }`; the app fades on `isShown` |
| `VRacerMPLaps` | laps | `Laps: 2/3` and whether Retire is offered |
| `VRacerMPCountdown` | countdown | text (`3`, `2`, `1`, `GO!`) and a counter that restarts the animation |
| `VRacerMPBanner` | finish banner | `title` (`Finished` / `DNF`), `place` `{ number, suffix }` when finished, `isDnf`, and a counter that restarts the animation (B-19) |
| `VRacerMPResults` | results | title and one row per racer |

UI → Lua: `vracerMP_main.handleUiAction({ action = ... })` with `register`, `unregister`,
`changeLaps {delta}`, `changeDnfTimeout {delta}`, `startRace`, `retire`, `closeResults`,
`resultsKeyDown` / `resultsKeyUp` (the bindable results key, B-19), `refresh`
(an app asks for the current state when it appears).

### 6.2 Default positions

Chosen to fit next to BeamMP's default layout (messages top-left, player list top-right,
session bar top-centre, chat bottom-left):

| App | Default placement |
|-----|-------------------|
| Race info | top 10px, left 10px, 340 × 190 (the panel hugs its content, anchored top left) |
| Deltas | centred, top 20%, 300 × 100 |
| Laps | top 10px, right 10px, 420 × 60 (anchored top right; the Retire question grows to the left) |
| Lobby | top 290px, right 320px, 330 × 540 (picture and description, B-13) |
| Countdown | centred, top 18%, 420 × 260 |
| Results | centred, top 14%, 860 × 440 |

## 7. Testing

| Level | How |
|-------|-----|
| Unit | `python tools/runTests.py` runs `tests/runAll.lua` on **Lua 5.3 and LuaJIT** (through the `lupa` package), so shared code is checked on both. Covers `/shared`, the server race rules and coordinator (with fakes), and the pure client modules. `lua tests/runAll.lua` works with any installed Lua. |
| Server smoke | `python tools/smokeTestServer.py` loads the **built** plugin with a mock BeamMP API and plays a race against a fake racer, ending with the results chat message. |
| Local server | BeamMP-Server on this PC + one BeamMP client: registration, start, a full race alone (with `/vracer fake`), results in chat; commands from the server console (`vracer help`). |
| Multiplayer | Second client (second PC or a friend). |

The client's game-facing files (adapters, UI, controller) can only be tested in the game.

## 8. Open questions

None open. A-1 to A-7 were all accepted on 2026-11-08:

| ID | Question | Decision |
|----|----------|----------|
| A-1 | Reuse BeamNG's race engine and markers on the client (ARC-3)? | Yes, through adapters. Fallback: our own detection if it doesn't work in BeamMP. |
| A-2 | Lap 1 from GO all the way around to the start pathnode? | Yes; TIME-2 updated. |
| A-3 | Project name `VRacerMP` everywhere? | Yes: folders `VRacerMP`/`vracerMP`, extension `vracerMP_main`, event prefix `vracerMP_`. |
| A-4 | imgui for the MVP, CEF later? | Yes. |
| A-5 | Shared code copied into both packages by the build script? | Yes. |
| A-6 | Clean slate? | Remove the old RaceMP code, trigger prefabs and copied level folders. (Later: history and licence notice dropped, see decision log.) |
| A-7 | Second client or fake racer? | MVP includes a server-side fake racer. |

## 9. Decision log

| Date | Decision |
|------|----------|
| 2026-11-08 | First draft. Found that BeamNG's race class, two-pillar markers, countdown UI hook and vehicle freeze can be reused; proposed adapters around them. |
| 2026-11-08 | A-1 to A-7 accepted; all `Proposed` items in this document are now `Agreed`. Step 1 (architecture) complete. |
| 2026-11-08 | MVP built. Added coordinators (`raceCoordinator`, `clientController`), `shared/jsonEncoder`, `GapTracker` as a class, tests on both Lua versions, build script and server smoke test. Folder layout §4.1 updated to match. |
| 2026-11-08 | Results are announced in chat (`resultsAnnouncer`) instead of written to files. Markers: only the next pathnode (orange) and the two after it (grey) are shown. |
| 2026-11-08 | VRacerMP.zip no longer ships the BajaSur tracks: the `Vracer_BajaSur` map mod already contains them, and two copies of the same mission made the winning copy depend on load order. |
| 2026-11-08 | UI moves from imgui to BeamNG-native Vue apps (UI-T3..T7): four apps, added once to each layout and then owned by the player, view models built in Lua. |
| 2026-11-08 | VRacerMP is published as its own project (github.com/eestradalucero/VRacerMP) with a fresh history. No RaceMP code remains, so the RaceMP licence notice is removed; copyright is VracerBCS. Funky7Monkey and AbhiMayadam are thanked in the README. |
| 2026-11-08 | Start areas use BeamNG's own mission marker (`gameplay/markers/missionMarker`). BeamNG only updates those markers in freeroam/career, so `startAreaMarkers` creates them and feeds them each frame the data `markerInteraction` would; if that fails it falls back to a debug-drawn column. Retire uses the existing `unregister` message. The coordinator ends a race when every player is DNF (cancel before GO, results after GO) and broadcasts the lobby whenever racers finish or retire, so clients know who is free to register again. |
| 2026-11-16 | Closing the results is also a BeamNG input action, defined by the mod in `lua/ge/extensions/core/input/actions/vracerMP.json` (BeamNG loads every file there), so players can bind it in Options → Controls. Auto-close is counted in the client controller; the view only shows the seconds left. |
| 2026-11-16 | Controls get their own section: `controlsSection` adds `vracerMP` to BeamNG's `core_input_categories` table at load (a mod cannot ship categories.lua). |
| 2026-11-16 | Missed-checkpoint catch-up (B-3) was built by moving BeamNG's race engine state from outside and dropped after the in-game test: on the first frame after GO the engine's previous wheel positions are still at the origin, so the line to the car crossed every pathnode and races finished at GO. The user chose to keep BeamNG's checkpoint logic untouched. What stays is a generic penalty path: `RaceCoordinator:givePenalty` → `Race:givePenalty` → `Racer:addPenalty`, with raw/total times, final order by total time, and the `penalty` message. |
| 2026-11-16 | Lap records live in a `LapRecords` object injected into the coordinator (memory only). Records are kept per track and per vehicle model from the start. |
| 2026-11-16 | Commands (B-4): one runner and one command list for three entry points (console `onConsoleInput`, chat `onChatMessage`, plugins `vracerMP_command`). Commands call public coordinator methods (`createRace`, `registerPlayer`, `unregisterPlayer`, `configureRace`, `startRace`, `cancelRace`, `addFakeRacer`); the client handlers reuse them, so the UI and commands follow the same rules. The console and plugins act as `Race.SERVER`, which owns the races it creates and passes every owner check. Tracks come from the clients (`requestLobbies.tracks`) into a `TrackDirectory` in memory. `help` and `docs/commands.md` are both built from `commandList`; a test fails when the document is out of date. Plugin events go through an injected `pluginEvents` edge (`MP.TriggerGlobalEvent`, JSON strings). |
| 2026-11-16 | Race UI split into three apps (B-2): race info (top left), deltas (centre) and laps with Retire (top right). Delta timing lives in Lua (`DeltaDisplay`: shown 3.2 s per gap kind); the app only fades on `isShown`, keeping the text while it fades out. The layout installer now remembers each app per layout (`installedLayouts.json`: `{ layout: { app: true } }`; the old `true` counts as the four pre-B-2 apps), so apps added by a new version appear once, and it removes retired apps, taking their positions from the saved layout (BeamNG's `removeApp` works on that copy). Results rows share one fixed column grid in rem, so the smaller header font no longer shrinks its columns. New time format `mm'ss".fff` (`h:` past an hour) on screen and in chat. |
| 2026-11-16 | Plugin interface v2 (B-12, requested by VracerControl): `vracerMP_query` answers with `vracerMP_queryReply` through the same entry points as commands; the payloads live in `pluginPayloads` so the coordinator can publish `vracerMP_tracksUpdated` with the same track entries (only when `TrackDirectory:reportTracks` reports new tracks). `finish` = `Race:stopRemainingRacers` (DNF `stopped`, sharing the DNF-timeout code) + the usual `concludeRacers`, so the race ends exactly like a normal finish. `remove --all` unregisters fake racers first, so the race ends only after the last real player (FIN-9). |
| 2026-11-23 | Shared start areas (B-13): `startAreaWatcher` returns every track around the car, closest first (ties by name, so the order is stable); `StartAreaChoice` keeps the picked track by mission id while it is still around, and starts on a track with a race taking registrations so players join the same race. The lobby's arrows send `chooseTrack {delta}`. Markers are unchanged: tracks at one spot draw their markers in the same place. |
| 2026-11-23 | Mission texts (B-13): `trackCatalog` (edge) translates the mission title and description with `core_locales.translate` (plain text comes back unchanged) and finds the preview like BeamNG's missions module (`preview.jpg/.png/.jpeg` in the mission folder); `TrackInfo` stays pure and takes them as `missionTexts`. The lobby app shows the picture from its game path. |
| 2026-11-23 | Zips renamed (B-14): `VRacerMP-client.zip` (players' mod, server `Resources/Client`) and `VRacerMP-server.zip` (upload for hosts), so they are not mixed up. The server zip still holds a `VRacerMP/` folder: `main.lua` expects `Resources/Server/VRacerMP`. An old `VRacerMP.zip` left in `Resources/Client` would make players load the mod twice. |
| 2026-11-30 | Host upload rules (B-15): `main.lua` appends one literal `";Resources/Server/VRacerMP/?.lua"` to `package.path` (the host refuses any other form; our modules are still found, since no earlier path has a `vracerMP/` folder). `tools/checkHostRules.py` scans the server zip for the known rules, because only the host checks them, not the local server. |
| 2026-12-01 | Vracer look (B-16): the apps follow the Vracer Identity Guidelines (navy HUD panels with a red top rule, red primary / green Go / outline buttons, green for records, fastest lap and GO). One shared `ui/modules/apps/VRacerMP-Theme/vracerTheme.scss` holds the tokens and mixins; each app's style starts with `@use "../VRacerMP-Theme/vracerTheme.scss" as *;`, and `tools/build.ps1` pastes the theme in place of that line (and leaves the theme folder out of the zip). A runtime import cannot work: BeamNG's in-game style compiler only imports .scss files it indexed when the UI started, BeamMP mounts the mod later, and a failed import drops the app's whole style (first in-game test, 2026-12-01). The build stops if an app would still import a stylesheet. Fonts are BeamNG's own: Kanit ExtraBold Italic (declared from `/ui/common`) for display, Noto Sans for text; nothing is downloaded or shipped. Buttons stay `BngButton` with `accent="custom_old"`, coloured through its `--bng-button-custom-*` variables. The Lua views now send pieces (place number and suffix, label / value rows, lap and total, record time and holder, fastest lap) so the apps can style each part. |
| 2026-12-02 | Top 10 lap times (B-17): `TopLapTimes` replaces `LapRecords` (the per-model records were never shown and are dropped; B-10's divisions will be by horsepower). Each track keeps 10 entries, one per player matched by name, so a player pushed out is simply forgotten: their next lap must beat #10 anyway. The race outcome carries `rawLapTimeMs` (lap without its penalties) for it. One `topLapTimes` message carries a track's whole list (10 short rows), sent on every change; protocol version 2. The client marks our row by our BeamMP name (`MPConfig.getNickname`, when the BeamMP client has it). `build.bat` at the repository root runs the build and the host-rules check. |
| 2026-12-16 | Race-only prefabs (B-11): `trackCatalog` finds the mission's `mainPrefab` / `forwardPrefab` (`.prefab.json` first, then `.prefab`) and `TrackInfo` keeps them as `prefabPaths` (its optional argument is now `missionExtras`). The controller asks `RacePrefabs` every frame to show the prefabs of the track of `LobbyStore:findLobbyOfPlayer`, so registering (UI or command), unregistering, retiring, finishing, a removed race and leaving the level all follow from lobby messages the server already sends; only a change of track spawns or removes anything. `prefabAdapter` spawns with BeamNG's `spawnPrefab` and the same arguments as the time-trial flowgraph node, sets `canSave = false`, refuses files whose text names `BeamNGVehicle`, and rebuilds collision after a change. Objects are named `vracerMP_racePrefab_<n>` so a Lua reload's leftovers are deleted on start. Navgraph is not rebuilt (our races do not use it). |
| 2026-12-17 | Saved personal bests (B-18, temporary until a website): `PersonalBests` replaces `TopLapTimes` and keeps every player's best per track, keyed `beammp:<account id>` (prefixed so JSON readers keep keys as text) or `guest:<name>`; guests are left out of `toSaveData()`. The top 10 is sorted on demand (lap time, then a lap counter saved with the file, so ties keep the earlier lap ahead after a restart). `PersonalBestsFile` (edge) reads the file once at start and rewrites it, indented, on each new saved best; a file it cannot decode is never written over. Its methods are `readRanking`/`writeRanking`, not `load`/`save`: upload scanners match `load(`. The host's sandbox makes the plugin's top folder read-only, so `data/` ships in the zip with `README.json`; `checkHostRules.py` now allows `io.open` (the host notes it) but nothing else from `io`. Protocol unchanged. |
| 2026-12-18 | Finish banner (B-19): its own app, `vracermpBanner`, wider than the countdown (BeamNG clips each app to its box) and centred on the same spot. `FinishBanner` keeps it up 4 s, the length of its CSS animation; `ResultsScreen` holds the results back until then. The results key uses the same input action as before (`vracerMP_closeResults`, so binds survive) with `onDown` / `onUp`. |
| 2026-12-24 | Own UI layout (B-20): shipped as a BeamNG "original" layout instead of copied from the player's BeamMP layout, so BeamNG handles edits, resets and new apps. `layoutInstaller` is gone; `oldLayoutCleanup` uses its record (`/settings/vracerMP/installedLayouts.json`) once to undo its changes, then deletes it. |
| 2026-12-26 | Drag duels, two-player test (B-21): BeamNG's own drag code does staging, tree, timers, boards and timeslip; we fill its empty multiplayer slot (`_G.multiplayer_gamemodes_drag_drag`) during a duel only. Every PC answers that it is the host, runs both lanes' tree from the server's one start message and times only its own car; the opponent is a racer without a car, so a real and a fake opponent take the same path. The server (`drag/duel.lua` rules, `drag/duelCoordinator.lua` messages) decides the winner: least reaction + elapsed time among drivers not disqualified. All calls into BeamNG's drag code start behind `pcall`: a game update that breaks it cancels the duel with a reason. |
| 2026-12-27 | Drag queue, solo runs, watching and top 10 (B-21): run messages go to everyone, and each PC decides by its distance whether to show them, so nobody has to register as a spectator. A strip's times use the lap ranking and its file under the id `drag:<level>/<stripId>`; `RankingKeeper` serves both. The strip shows in the lobby app instead of a new app, so players' layouts need no change. While queued we fill BeamNG's slot without a race, so the start line does not start its practice. |
