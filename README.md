# VRacerMP
> Multiplayer races for [BeamMP](https://beammp.com/), on tracks made with BeamNG's Race Editor,
> and drag racing on the map's own drag strips.

VRacerMP lets several players race each other on a BeamMP server. Tracks are ordinary
BeamNG **time-trial missions** (`gameplay/missions/<level>/timeTrial/<mission>/`), so any
track made in the Race Editor works without extra setup. On maps with a drag strip, players can
also race each other there, or run alone for a time.

**Status: MVP.** Landrush races (everyone starts together), one race per track, and drag racing
with a queue at each strip. Both can run at the same time on one map.
See [docs/requirements.md](docs/requirements.md) for what is planned.

## Features
- Registration panel at each track's start area; the first player to register is the
  owner and sets laps and the DNF timeout.
- Cars are placed on the track's grid slots; animated 3-2-1-GO countdown decided by the server.
- Time-Trial-style two-pillar markers: orange for the next pathnode, grey for the two after it.
- HUD: position, lap, race time, best lap, pathnodes passed, red gap to the car ahead,
  green gap to the car behind.
- DNF when the timeout after the winner runs out, on disconnect, or when leaving the race.
- Drag racing: join behind the start line to race someone or run alone. BeamNG's own staging
  lights, tree, time boards and timeslip; players near the strip can watch the lights and boards.
- Results panel in game, and the results as JSON in the server chat (no files on the server).
- BeamNG-native UI apps (race info, deltas, laps and retire, lobby, countdown, results). They come in
  their own UI layout, "VracerMP" (BeamMP's default apps plus ours), used only on servers with
  VRacerMP. Move or remove them in BeamNG's UI layout editor, where they show sample content.

## Install on a server
1. Build (see below) or download a release.
2. Copy `Resources/Server/VRacerMP/` into your server's `Resources/Server/`. A host that takes
   plugin uploads gets `Resources/Server/VRacerMP-server.zip` instead; after uploading, the
   plugin must end up in `Resources/Server/VRacerMP/`.
3. Copy `Resources/Client/VRacerMP-client.zip` into your server's `Resources/Client/`.

When a race ends, its results are posted in the server chat as one JSON message and printed
to the server console. The only file the plugin writes is the saved ranking (see Racing).

## Racing
1. Start areas where you can register show BeamNG's mission marker. Drive into one: the
   registration panel opens. Where several tracks start at the same spot, its ‹ › arrows pick
   the track.
2. Press **Register**. The owner can change laps and the DNF timeout (0 = no limit), then press
   **Start race**.
3. Wait for the countdown, race, and see the results at the end. They close after 30 s, with
   their Close button, or with a control you can bind in Options → Controls → VRacerMP
   ("VRacerMP results: close, or hold to show", handy on a wheel button). Hold that control
   later to see the last results again.
4. Each track keeps every player's best lap and shows the top 10 in the lobby panel; a new
   track record is announced in chat. Bests of players with a BeamMP account are saved in
   `Resources/Server/VRacerMP/data/personalBests.json` and survive restarts (guests' are not).
   Uploading a new plugin version to a host may replace that folder, which resets the ranking.
5. To drop out, press **Retire** (top right, next to the laps) and confirm. You are DNF and stay in the
   results, and you can register for another race straight away. If every racer drops out, the
   race ends (before GO it is simply cancelled) and the track is free again.

## Drag racing
On a map with a drag strip of two or more lanes:

1. Drive to the marked area behind the start line. The panel shows the strip, who is racing, the
   queue and the strip's top 10. Press **Race someone** or **Run alone**.
2. "Race someone" pairs you with the next player in the queue who also wants an opponent. With
   nobody else in the queue, press **Start race** to run alone at once; after 90 s that happens by
   itself.
3. On your turn, stage in the lane the panel names within 90 s, or you lose your turn. The tree
   starts by itself once every driver is staged.
4. First to the finish line wins. A false start, leaving the lane or resetting the car during the
   run loses. **Race again** in the panel puts you back in the queue from anywhere.
5. The top 10 ranks quarter-mile times without the reaction time, one per player. It is saved with
   the lap times, and a new strip record is announced in chat. Disqualified runs do not count.

Staging without joining starts BeamNG's own practice run; its times are not saved for the
rankings. A player can be in a race or at the drag strip, not both at once.

## Testing alone
On a local test server (installed with `tools/build.ps1 -ServerPath`),
register, then type `/vracer fake 60` in chat to add a fake opponent that laps in about 60 s.
At a drag strip, `/vracer drag fake` puts a fake driver in the queue, `/vracer drag fake 2` makes
two of them race each other, and `/vracer drag cancel` empties the strip. The release zip for a
hosted server does not have these commands.

## Commands
Races can also be run with commands, from the server console (`vracer help`), from chat
(`/vracer help`) or from another server plugin. For example, in the console:

```
vracer tracks
vracer create --track 001-Circuito --laps 3 --players Ana, Bob
vracer start
```

Players added by command don't need to be at the start area; the start moves them to the
grid. The full list, the rules and the plugin interface are in [docs/commands.md](docs/commands.md).

## Making a track
Make a time trial with BeamNG's Race Editor (World Editor → Race Editor), save it as a
mission and give it **start positions named "Start Position ..."** (one per car; missing
slots are generated behind the last one). Branching tracks are not supported yet.
Tracks normally ship inside the **map mod** (e.g. `Vracer_BajaSur.zip` already contains its
time trials), so updating the map on the server updates the tracks. Only a track that is in
no map needs to go into this mod, under
`Resources/Client/gameplay/missions/<level>/timeTrial/<mission>/`.

Players' own copies in `Documents/BeamNG/current/gameplay/missions/` override the server's,
so remove or update them after changing a track; every racer must use the same race file.

## Development
- **Docs:** [requirements](docs/requirements.md), [architecture](docs/architecture.md),
  [protocol](docs/protocol.md), [backlog](docs/backlog.md) (what's pending and done).
- **Build:** double-click `build.bat` (or run `build.bat "<your BeamMP server folder>"` to also
  install on that server). It runs `tools/build.ps1`, which writes `export/Resources`
  (`VRacerMP-server.zip` and `VRacerMP-client.zip`), then the host-rules check below.
- **Tests:** `python -m pip install --user lupa`, then `python tools/runTests.py`
  (runs on Lua 5.3 like the server and LuaJIT like the game).
- **Server smoke test:** after building, `python tools/smokeTestServer.py`.
- **Host rules:** after building, `python tools/checkHostRules.py` checks the server zip for
  what hosts refuse in uploads (debug library, files, programs, network, loading code,
  `package.path` in any form but `package.path = package.path .. ";Resources/Server/<Plugin>/?.lua"`).
  Run it before every upload.

Code that both sides use lives in `shared/` and is copied into both packages by the build.

## Credits
VRacerMP calls BeamNG's own race engine and markers, which stay under BeamNG's licence and are
not included here.

## Thank you
Thanks to Funky7Monkey and AbhiMayadam for RaceMP, which got us racing on BeamMP and inspired
this project.
