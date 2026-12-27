local t = require("tests/testRunner")
local fakes = require("tests/server/fakes")
local protocol = require("vracerMP/shared/protocol")
local RaceRegistry = require("vracerMP/races/raceRegistry")
local RaceCoordinator = require("vracerMP/coordinator/raceCoordinator")
local ResultsAnnouncer = require("vracerMP/results/resultsAnnouncer")
local PersonalBests = require("vracerMP/records/personalBests")
local TrackDirectory = require("vracerMP/tracks/trackDirectory")

local toClient = protocol.toClient

-- Fake ranking file (B-18): remembers what was saved.
local savedRanking = {}
function savedRanking:writeRanking(saveData) table.insert(self.saves, saveData) return true end

local function newSetup()
  local clock = fakes.newClock(0)
  local network = fakes.newNetwork()
  local registry = RaceRegistry.new(clock)
  local coordinator = RaceCoordinator.new({
    registry = registry,
    network = network,
    playerDirectory = fakes.newPlayerDirectory(),
    resultsAnnouncer = ResultsAnnouncer.new(network),
    personalBests = PersonalBests.new(),
    personalBestsFile = savedRanking,
    trackDirectory = TrackDirectory.new(),
  })
  savedRanking.saves = {}
  return { clock = clock, network = network, coordinator = coordinator, registry = registry, savedRanking = savedRanking }
end

local function addFakeRacer(setup, playerId, lapSeconds)
  local _, message = setup.coordinator:addFakeRacer(setup.registry:findRaceOfPlayer(playerId), lapSeconds)
  return message
end

local function register(setup, playerId)
  setup.coordinator:handleRegister(playerId, { track = fakes.newTrackData(), vehicle = { model = "etk800", config = string.rep("x", 5000) } })
end

local function getRaceId(setup)
  return setup.network:getLastPayload(toClient.lobbyUpdated).raceId
end

-- Moves the clock forward in 100 ms ticks, like the server timer.
local function runTicks(setup, totalMs)
  for _ = 1, math.floor(totalMs / 100) do
    setup.clock:advance(100)
    setup.coordinator:handleTick()
  end
end

local function reportCrossing(setup, playerId, raceId, crossingNumber, raceTimeMs, lapCompleted)
  setup.coordinator:handlePathnodeReached(playerId, {
    raceId = raceId, crossingNumber = crossingNumber, raceTimeMs = raceTimeMs, lapCompleted = lapCompleted,
  })
end

t.test("register broadcasts the lobby with the owner", function()
  local setup = newSetup()
  register(setup, 4)
  local lobby = setup.network:getLastPayload(toClient.lobbyUpdated)
  t.assertEquals(lobby.ownerId, 4)
  t.assertEquals(lobby.laps, 2)
  t.assertEquals(#lobby.racers, 1)
end)

t.test("a player cannot register twice", function()
  local setup = newSetup()
  register(setup, 4)
  register(setup, 4)
  t.assertContains(setup.network:getLastPayload(toClient.notice, 4).message, "already registered")
end)

t.test("non-owner start is rejected with a notice", function()
  local setup = newSetup()
  register(setup, 1)
  register(setup, 2)
  setup.coordinator:handleStartRace(2, { raceId = getRaceId(setup) })
  t.assertContains(setup.network:getLastPayload(toClient.notice, 2).message, "owner")
end)

t.test("full race: grid, countdown, go, gaps, finish, results", function()
  local setup = newSetup()
  register(setup, 1)
  register(setup, 2)
  local raceId = getRaceId(setup)
  setup.coordinator:handleConfigure(1, { raceId = raceId, laps = 1 })
  setup.coordinator:handleStartRace(1, { raceId = raceId })
  t.assertEquals(setup.network:getLastPayload(toClient.raceStarting, 2).gridSlot, 2)

  setup.coordinator:handleGridReady(1, { raceId = raceId })
  setup.coordinator:handleGridReady(2, { raceId = raceId })
  t.assertEquals(setup.network:getLastPayload(toClient.countdown, 1).goInMs, 3000)
  runTicks(setup, 3000)
  t.assertEquals(#setup.network:getMessages(toClient.go, 1), 1)

  for crossing = 1, 4 do
    local lapCompleted = crossing == 4
    setup.clock:advance(10000)
    reportCrossing(setup, 1, raceId, crossing, crossing * 10000, lapCompleted)
    reportCrossing(setup, 2, raceId, crossing, crossing * 10000 + 250, lapCompleted)
  end

  t.assertEquals(setup.network:getLastPayload(toClient.gap, 2).kind, "ahead")
  t.assertEquals(setup.network:getLastPayload(toClient.gap, 2).gapMs, 250)
  t.assertEquals(setup.network:getLastPayload(toClient.gap, 1).kind, "behind")
  t.assertEquals(setup.network:getLastPayload(toClient.racerFinished, 1).position, 1)
  t.assertEquals(setup.network:getLastPayload(toClient.racerFinished, 2).position, 2)

  local results = setup.network:getLastPayload(toClient.raceResults, 1)
  t.assertEquals(results.status, "finished")
  t.assertEquals(results.racers[2].raceStats.gapToWinner, 250)
  t.assertEquals(#setup.network.chats, 2, "the first lap record, then the results at the end")
  t.assertContains(setup.network.chats[1], "New server lap record on Circuito Bronco Short Course: 00'40\".000 by Player1")
  local resultsChat = setup.network.chats[2]
  t.assertContains(resultsChat, '"status":"finished"')
  t.assertContains(resultsChat, '"lapTimesReadable":["00:40.000"]')
  t.assertNil(resultsChat:find("config", 1, true), "vehicle configs never reach the results")
  t.assertTrue(#resultsChat < 2000, "results stay small")
  t.assertEquals(#setup.network:getMessages(toClient.raceRemoved), 1)
end)

t.test("disconnect during the race is DNF and can end the race", function()
  local setup = newSetup()
  register(setup, 1)
  register(setup, 2)
  local raceId = getRaceId(setup)
  setup.coordinator:handleStartRace(1, { raceId = raceId })
  setup.coordinator:handleGridReady(1, { raceId = raceId })
  setup.coordinator:handleGridReady(2, { raceId = raceId })
  runTicks(setup, 3000)
  setup.coordinator:handlePlayerDisconnect(2)
  t.assertEquals(setup.network:getLastPayload(toClient.standings, 1).entries[2].status, "dnf")
  t.assertEquals(#setup.network.chats, 0, "nothing is announced while the race runs")
  setup.coordinator:handleUnregister(1, { raceId = raceId })
  t.assertContains(setup.network.chats[1], '"dnfReason":"disconnected"')
  t.assertContains(setup.network.chats[1], '"status":"finished"')
end)

t.test("grid timeout starts the countdown without missing racers", function()
  local setup = newSetup()
  register(setup, 1)
  register(setup, 2)
  local raceId = getRaceId(setup)
  setup.coordinator:handleStartRace(1, { raceId = raceId })
  setup.coordinator:handleGridReady(1, { raceId = raceId })
  runTicks(setup, 10000)
  t.assertEquals(#setup.network:getMessages(toClient.countdown, 1), 1)
  runTicks(setup, 3000)
  t.assertEquals(setup.network:getLastPayload(toClient.racerFinished, 2).dnfReason, "notOnGrid")
end)

t.test("last player leaving the lobby removes the race", function()
  local setup = newSetup()
  register(setup, 1)
  setup.coordinator:handleUnregister(1, { raceId = getRaceId(setup) })
  t.assertEquals(#setup.network:getMessages(toClient.raceRemoved), 1)
end)

t.test("fake racers race alone and the real player gets positions and gaps", function()
  local setup = newSetup()
  register(setup, 1)
  t.assertContains(addFakeRacer(setup, 1, 40), "Fake racer 1 joined")
  local raceId = getRaceId(setup)
  setup.coordinator:handleConfigure(1, { raceId = raceId, laps = 1 })
  setup.coordinator:handleStartRace(1, { raceId = raceId })
  setup.coordinator:handleGridReady(1, { raceId = raceId })
  runTicks(setup, 3000 + 11000) -- fake racer has crossed its first pathnode (10 s pace)
  reportCrossing(setup, 1, raceId, 1, 12000, false)
  t.assertEquals(setup.network:getLastPayload(toClient.gap, 1).kind, "ahead")
  t.assertEquals(setup.network:getLastPayload(toClient.standings, 1).entries[1].id, -1)
  runTicks(setup, 40000)
  t.assertEquals(setup.network:getLastPayload(toClient.standings, 1).entries[1].status, "finished")
  runTicks(setup, 120000) -- the real player never finishes: DNF timer ends the race
  t.assertEquals(setup.network:getLastPayload(toClient.raceResults, 1).racers[2].dnfReason, "timeout")
  t.assertContains(setup.network.chats[1], '"name":"Fake racer 1"')
end)

-- Two players registered, on the grid and counting down.
local function startTwoPlayerRace(setup)
  register(setup, 1)
  register(setup, 2)
  local raceId = getRaceId(setup)
  setup.coordinator:handleStartRace(1, { raceId = raceId })
  setup.coordinator:handleGridReady(1, { raceId = raceId })
  setup.coordinator:handleGridReady(2, { raceId = raceId })
  return raceId
end

t.test("everyone retiring after GO finishes the race with everyone DNF", function()
  local setup = newSetup()
  local raceId = startTwoPlayerRace(setup)
  runTicks(setup, 3000)
  setup.coordinator:handleUnregister(1, { raceId = raceId })
  t.assertEquals(#setup.network.chats, 0, "one player is still racing")
  setup.coordinator:handleUnregister(2, { raceId = raceId })
  t.assertEquals(#setup.network.chats, 1)
  t.assertContains(setup.network.chats[1], '"dnfReason":"retired"')
  t.assertEquals(setup.network:getLastPayload(toClient.raceResults, 1).racers[1].status, "dnf")
  t.assertEquals(#setup.network:getMessages(toClient.raceRemoved), 1, "the track is free again")
end)

t.test("everyone retiring before GO cancels the race quietly", function()
  local setup = newSetup()
  local raceId = startTwoPlayerRace(setup)
  setup.coordinator:handleUnregister(1, { raceId = raceId })
  setup.coordinator:handleUnregister(2, { raceId = raceId })
  t.assertEquals(#setup.network.chats, 0, "no results for a race nobody drove")
  t.assertNil(setup.network:getLastPayload(toClient.raceResults, 1))
  t.assertEquals(#setup.network:getMessages(toClient.raceRemoved), 1)
  register(setup, 3)
  t.assertEquals(setup.network:getLastPayload(toClient.lobbyUpdated).racers[1].id, 3, "a new race can start on the track")
end)

t.test("a racer who retires during the countdown stays DNF at GO", function()
  local setup = newSetup()
  local raceId = startTwoPlayerRace(setup)
  setup.coordinator:handleUnregister(2, { raceId = raceId })
  runTicks(setup, 3000)
  local standings = setup.network:getLastPayload(toClient.standings, 1)
  t.assertEquals(standings.entries[2].id, 2)
  t.assertEquals(standings.entries[2].status, "dnf")
end)

t.test("a player who retired can register for another race while it goes on", function()
  local setup = newSetup()
  local raceId = startTwoPlayerRace(setup)
  runTicks(setup, 3000)
  setup.coordinator:handleUnregister(2, { raceId = raceId })
  setup.coordinator:handleRegister(2, { track = fakes.newTrackData({ missionId = "vracer_bajasur/timeTrial/002-Rancho" }) })
  local lobby = setup.network:getLastPayload(toClient.lobbyUpdated)
  t.assertEquals(lobby.missionId, "vracer_bajasur/timeTrial/002-Rancho")
  t.assertEquals(lobby.racers[1].id, 2)
end)

t.test("fake racers stop when every real player drops out", function()
  local setup = newSetup()
  register(setup, 1)
  addFakeRacer(setup, 1, 40)
  local raceId = getRaceId(setup)
  setup.coordinator:handleStartRace(1, { raceId = raceId })
  setup.coordinator:handleGridReady(1, { raceId = raceId })
  runTicks(setup, 3000 + 5000)
  setup.coordinator:handleUnregister(1, { raceId = raceId })
  t.assertEquals(#setup.network.chats, 1)
  t.assertContains(setup.network.chats[1], '"name":"Fake racer 1"')
  t.assertEquals(setup.network:getLastPayload(toClient.raceResults, 1).racers[2].dnfReason, "retired")
end)

t.test("a penalty is sent to the racer and shows in the standings", function()
  local setup = newSetup()
  register(setup, 1)
  local raceId = getRaceId(setup)
  setup.coordinator:handleStartRace(1, { raceId = raceId })
  setup.coordinator:handleGridReady(1, { raceId = raceId })
  t.assertNil(setup.coordinator:givePenalty(1, { reason = "testPenalty", penaltyMs = 5000 }), "not before GO")
  runTicks(setup, 3000 + 10000)
  setup.coordinator:givePenalty(1, { reason = "testPenalty", penaltyMs = 5000 })
  local penalty = setup.network:getLastPayload(toClient.penalty, 1)
  t.assertEquals(penalty.reason, "testPenalty")
  t.assertEquals(penalty.totalPenaltyMs, 5000)
  t.assertEquals(setup.network:getLastPayload(toClient.standings, 1).entries[1].penaltyTime, 5000)
end)

t.test("players who join get the top lap times; fake racers enter none", function()
  local setup = newSetup()
  register(setup, 1)
  addFakeRacer(setup, 1, 20)
  local raceId = getRaceId(setup)
  setup.coordinator:handleConfigure(1, { raceId = raceId, laps = 1 })
  setup.coordinator:handleStartRace(1, { raceId = raceId })
  setup.coordinator:handleGridReady(1, { raceId = raceId })
  runTicks(setup, 3000 + 25000)
  t.assertNil(setup.network:getLastPayload(toClient.topLapTimes), "the fake racer's lap does not count")
  for crossing = 1, 4 do
    reportCrossing(setup, 1, raceId, crossing, 25000 + crossing * 1000, crossing == 4)
  end
  t.assertEquals(setup.network:getLastPayload(toClient.topLapTimes).entries[1].lapTimeMs, 29000)
  t.assertContains(table.concat(setup.network.chats, " | "), "New server lap record on Circuito")
  setup.coordinator:handleRequestLobbies(9)
  t.assertEquals(setup.network:getLastPayload(toClient.topLapTimes, 9).entries[1].name, "Player1")
  t.assertEquals(setup.network:getLastPayload(toClient.welcome, 9).protocolVersion, protocol.version)
end)

t.test("a new personal best is saved at once, with its time and account (B-18)", function()
  local setup = newSetup()
  register(setup, 1)
  local raceId = getRaceId(setup)
  setup.coordinator:handleConfigure(1, { raceId = raceId, laps = 2 })
  setup.coordinator:handleStartRace(1, { raceId = raceId })
  setup.coordinator:handleGridReady(1, { raceId = raceId })
  runTicks(setup, 3000)
  for crossing = 1, 8 do
    reportCrossing(setup, 1, raceId, crossing, crossing * 8000 - (crossing > 4 and 2000 or 0), crossing % 4 == 0)
  end
  t.assertEquals(#setup.savedRanking.saves, 2, "both laps were personal bests")
  local best = setup.savedRanking.saves[2].tracks[fakes.newTrackData().missionId].bests["beammp:id1"]
  t.assertEquals(best.lapTimeMs, 30000)
  t.assertEquals(best.setAt, "2026-11-08T12:00:00Z")
end)

t.test("the top lap times take the lap as driven: the penalty counts for the total only", function()
  local setup = newSetup()
  register(setup, 1)
  local raceId = getRaceId(setup)
  setup.coordinator:handleConfigure(1, { raceId = raceId, laps = 1 })
  setup.coordinator:handleStartRace(1, { raceId = raceId })
  setup.coordinator:handleGridReady(1, { raceId = raceId })
  runTicks(setup, 3000 + 10000)
  setup.coordinator:givePenalty(1, { reason = "testPenalty", penaltyMs = 5000 })
  for crossing = 1, 4 do
    reportCrossing(setup, 1, raceId, crossing, 25000 + crossing * 1000, crossing == 4)
  end
  t.assertEquals(setup.network:getLastPayload(toClient.topLapTimes).entries[1].lapTimeMs, 29000)
  t.assertEquals(setup.network:getLastPayload(toClient.raceResults, 1).racers[1].raceStats.totalTime, 34000)
end)

t.test("the grid message updates the racer's car", function()
  local setup = newSetup()
  setup.coordinator:handleRegister(1, { track = fakes.newTrackData() })
  local raceId = getRaceId(setup)
  setup.coordinator:handleStartRace(1, { raceId = raceId })
  setup.coordinator:handleGridReady(1, { raceId = raceId, vehicle = { model = "sunburst2", config = "x" } })
  t.assertEquals(setup.registry:findRaceById(raceId):getRacer(1).vehicle.model, "sunburst2")
end)

return t.runAll("raceCoordinator")
