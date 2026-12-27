-- Drag racing on the server (B-21): the rules of a run, the queues, the ranking, the command.
local t = require("tests/testRunner")
local fakes = require("tests/server/fakes")
local protocol = require("vracerMP/shared/protocol")
local jsonEncoder = require("vracerMP/shared/jsonEncoder")
local Duel = require("vracerMP/drag/duel")
local DuelCoordinator = require("vracerMP/drag/duelCoordinator")
local StripCoordinator = require("vracerMP/drag/stripCoordinator")
local StripDirectory = require("vracerMP/drag/stripDirectory")
local StripQueue = require("vracerMP/drag/stripQueue")
local PersonalBests = require("vracerMP/records/personalBests")
local RankingKeeper = require("vracerMP/records/rankingKeeper")
local disqualification = require("vracerMP/drag/disqualification")
local CommandEntryPoints = require("vracerMP/commands/commandEntryPoints")

local toClient = protocol.toClient
local ANA, BOB, CARL = 1, 2, 3
local STRIP = { stripId = "arranconesStrip", level = "Vracer_BajaSur", name = "Pista de Arrancones", laneCount = 2 }
local RANKING_ID = "drag:vracer_bajasur/arranconesStrip"
local JUMPING = disqualification.reason.jumping

local function buildRun(reactionTime, elapsedTime)
  return { reactionTime = reactionTime, elapsedTime = elapsedTime,
    timers = { reactionTime = reactionTime, time_1_4 = elapsedTime, velAt_1_4 = 50 } }
end

-- Rules -------------------------------------------------------------------------

local function newRacingDuel()
  local duel = Duel.new("d-1", STRIP, { { playerId = ANA, name = "Ana" }, { playerId = BOB, name = "Bob" } }, 0)
  duel:beginRace(0)
  return duel
end

local function getWinnerName(duel)
  local winner = duel:getWinner()
  return winner and winner.name or nil
end

t.test("first to the line wins, even with the slower elapsed time", function()
  local duel = newRacingDuel()
  duel:recordRun(ANA, buildRun(0.4, 12.2))
  t.assertTrue(not duel:isDecided(13000))
  duel:recordRun(BOB, buildRun(0.9, 12.0))
  t.assertTrue(duel:isDecided(13000))
  t.assertEquals(getWinnerName(duel), "Ana")
end)

t.test("a red light loses, whatever the times", function()
  local duel = newRacingDuel()
  t.assertTrue(duel:disqualify(ANA, JUMPING))
  t.assertTrue(not duel:disqualify(ANA, JUMPING), "only once")
  duel:recordRun(ANA, buildRun(-1, 9))
  duel:recordRun(BOB, buildRun(0.5, 15))
  t.assertEquals(getWinnerName(duel), "Bob")
end)

t.test("a finished driver cannot be disqualified any more", function()
  local duel = newRacingDuel()
  duel:recordRun(ANA, buildRun(0.5, 12))
  t.assertTrue(not duel:disqualify(ANA, disqualification.reason.vehicleReset))
end)

t.test("waits a little for the times of a disqualified driver", function()
  local duel = newRacingDuel()
  duel:disqualify(ANA, JUMPING)
  duel:recordRun(BOB, buildRun(0.5, 12))
  t.assertTrue(not duel:isDecided(12500))
  t.assertTrue(not duel:isDecided(17000))
  t.assertTrue(duel:isDecided(17500))
end)

t.test("a driver who never arrives did not finish; both out means no winner", function()
  local duel = newRacingDuel()
  duel:disqualify(BOB, JUMPING)
  t.assertTrue(duel:isDecided(60000))
  duel:finish(60000)
  t.assertEquals(duel:getDriver(ANA).disqualifiedReason, disqualification.reason.stationaryTooLong)
  t.assertNil(duel:getWinner())
end)

t.test("unusable times are refused", function()
  local duel = newRacingDuel()
  for _, run in ipairs({ {}, buildRun("fast", 12), buildRun(0.5, 0), buildRun(0.5, 0 / 0), buildRun(0.5, 1e9) }) do
    t.assertTrue(not duel:recordRun(ANA, run))
  end
  t.assertTrue(duel:recordRun(ANA, { reactionTime = 0.5, elapsedTime = 12, timers = { time_60 = "x", [3] = 1, time_330 = 5 } }))
  t.assertNil(duel:getDriver(ANA).run.timers.time_60)
  t.assertEquals(duel:getDriver(ANA).run.timers.time_330, 5)
end)

-- Queue -----------------------------------------------------------------------------

local function newQueue(...)
  local queue = StripQueue.new()
  for _, entry in ipairs({ ... }) do
    queue:join({ playerId = entry[1], name = "P" .. entry[1], wantsOpponent = entry[2] == "opponent" })
  end
  return queue
end

local function describeRun(run)
  if not run then return "none" end
  return run[2] and (run[1].playerId .. "-" .. run[2].playerId) or tostring(run[1].playerId)
end

t.test("pairs players in the order they came", function()
  local queue = newQueue({ 1, "opponent" }, { 2, "opponent" }, { 3, "opponent" }, { 4, "opponent" })
  t.assertEquals(describeRun(queue:takeNextRun()), "1-2")
  t.assertEquals(describeRun(queue:takeNextRun()), "3-4")
  t.assertEquals(describeRun(queue:takeNextRun()), "none")
end)

t.test("somebody waiting for an opponent does not hold up a solo run, and keeps their place", function()
  local queue = newQueue({ 1, "opponent" }, { 2, "alone" }, { 3, "opponent" })
  t.assertEquals(describeRun(queue:getRuns()[1]), "1-3")
  queue = newQueue({ 1, "opponent" }, { 2, "alone" })
  t.assertEquals(describeRun(queue:takeNextRun()), "2")
  t.assertEquals(queue:findLoneWaiter().playerId, 1)
end)

-- Coordinators ---------------------------------------------------------------------

local function newSetup(testingCommands)
  local setup = { clock = fakes.newClock(0), network = fakes.newNetwork(), racingPlayerId = nil, chatReplies = {},
    saveCount = 0 }
  local playerDirectory = fakes.newPlayerDirectory({ [ANA] = "Ana", [BOB] = "Bob", [CARL] = "Carl" })
  local stripDirectory = StripDirectory.new()
  setup.bests = PersonalBests.new()
  setup.duels = DuelCoordinator.new({
    clock = setup.clock, network = setup.network, playerDirectory = playerDirectory,
    ranking = RankingKeeper.new({ network = setup.network, personalBests = setup.bests,
      personalBestsFile = { writeRanking = function() setup.saveCount = setup.saveCount + 1 end } }),
    pickTreeDelay = function() return 2.5 end,
  })
  setup.strips = StripCoordinator.new({
    clock = setup.clock, network = setup.network, playerDirectory = playerDirectory, stripDirectory = stripDirectory,
    duelCoordinator = setup.duels,
    registry = { findRaceOfPlayer = function(_, playerId) return playerId == setup.racingPlayerId and {} or nil end },
  })
  setup.entryPoints = CommandEntryPoints.new({
    stripCoordinator = setup.strips, stripDirectory = stripDirectory, playerDirectory = playerDirectory,
    testingCommands = testingCommands ~= false,
    sendChat = function(_, text) table.insert(setup.chatReplies, text) end,
  })
  setup.strips:handleStripsReported(ANA, { strips = { STRIP } })
  return setup
end

local function console(setup, text) return setup.entryPoints:runConsoleInput("vracer " .. text) end

local function advance(setup, ms)
  for _ = 1, ms / 100 do
    setup.clock:advance(100)
    setup.strips:handleTick()
  end
end

local function join(setup, playerId, wantsOpponent)
  setup.strips:handleJoinQueue(playerId, { stripId = STRIP.stripId, wantsOpponent = wantsOpponent ~= false })
end

local function getDuelId(setup, playerId)
  local duel = setup.duels:findDuelOfPlayer(playerId)
  return duel and duel.duelId or nil
end

local function stage(setup, playerId, isStaged)
  setup.duels:handleStaged(playerId, { duelId = getDuelId(setup, playerId), isStaged = isStaged ~= false,
    carName = "Car " .. playerId, vehicle = { model = "model" .. playerId } })
end

local function finish(setup, playerId, run)
  run.duelId = getDuelId(setup, playerId)
  setup.duels:handleRunFinished(playerId, run)
end

local function getStrip(setup) return setup.network:getLastPayload(toClient.dragStripUpdated) end
local function getNotice(setup, playerId)
  local notice = setup.network:getLastPayload(toClient.notice, playerId)
  return notice and notice.message or "none"
end

local function callAnaAgainstBob()
  local setup = newSetup()
  join(setup, ANA)
  join(setup, BOB)
  return setup
end

local function startAnaAgainstBob()
  local setup = callAnaAgainstBob()
  stage(setup, ANA)
  stage(setup, BOB)
  return setup
end

t.test("two who want an opponent are called at once, in lane order", function()
  local setup = callAnaAgainstBob()
  local call = setup.network:getLastPayload(toClient.dragDuelCalled)
  t.assertEquals(call.drivers[1].name .. call.drivers[1].lane, "Ana1")
  t.assertEquals(call.drivers[2].name .. call.drivers[2].lane, "Bob2")
  local strip = getStrip(setup)
  t.assertTrue(strip.runNow.isStaging)
  t.assertEquals(strip.runNow.stagingMsLeft, 90000)
  t.assertEquals(#strip.queue, 0)
end)

t.test("a third player waits, and is called when the strip is free", function()
  local setup = startAnaAgainstBob()
  join(setup, CARL, false)
  t.assertEquals(getStrip(setup).queue[1].players[1].name, "Carl")
  t.assertEquals(getStrip(setup).queue[1].needsOpponent, false)
  finish(setup, ANA, buildRun(0.5, 12))
  finish(setup, BOB, buildRun(0.5, 13))
  advance(setup, 100)
  t.assertEquals(getStrip(setup).runNow.drivers[1].name, "Carl")
end)

t.test("the tree starts only once both are staged", function()
  local setup = callAnaAgainstBob()
  stage(setup, ANA)
  t.assertTrue(getStrip(setup).runNow.drivers[1].isStaged, "the opponent sees who is ready")
  stage(setup, ANA, false) -- rolled out of the beam
  stage(setup, BOB)
  t.assertNil(setup.network:getLastPayload(toClient.dragTreeStart))
  stage(setup, ANA)
  t.assertEquals(setup.network:getLastPayload(toClient.dragTreeStart).treeDelaySeconds, 2.5)
  t.assertEquals(getStrip(setup).runNow.isStaging, false)
end)

t.test("the result names the winner; chat hears only of strip records", function()
  local setup = startAnaAgainstBob()
  finish(setup, BOB, buildRun(0.6, 13))
  finish(setup, ANA, buildRun(0.512, 12.345))
  advance(setup, 100)
  local result = setup.network:getLastPayload(toClient.dragResult)
  t.assertEquals(result.winnerPlayerId, ANA)
  t.assertEquals(result.drivers[1].timeMs, 12345)
  t.assertEquals(result.drivers[1].bestPlace, 1)
  t.assertEquals(result.drivers[2].bestPlace, 2)
  t.assertEquals(#setup.network.chats, 1)
  t.assertEquals(setup.network.chats[1], "New drag record on Pista de Arrancones: 12.345 s by Ana (model1)")
  t.assertEquals(setup.saveCount, 2)
  setup = startAnaAgainstBob() -- the second lane is the faster one: still only one record
  finish(setup, ANA, buildRun(0.5, 13))
  finish(setup, BOB, buildRun(0.5, 12))
  advance(setup, 100)
  t.assertEquals(#setup.network.chats, 1)
end)

t.test("a run alone: a time, no winner, and a slower one changes nothing", function()
  local setup = newSetup()
  for _, elapsedTime in ipairs({ 12, 12.5 }) do
    join(setup, ANA, false)
    stage(setup, ANA)
    finish(setup, ANA, buildRun(0.5, elapsedTime))
    advance(setup, 100)
  end
  local result = setup.network:getLastPayload(toClient.dragResult)
  t.assertContains(jsonEncoder.encode(result), '"winnerPlayerId":null')
  t.assertEquals(result.drivers[1].timeMs, 12500)
  t.assertEquals(result.drivers[1].isPersonalBest, false)
  t.assertEquals(result.drivers[1].bestTimeMs, 12000)
  t.assertEquals(#setup.network.chats, 1)
  local top = setup.network:getLastPayload(toClient.topLapTimes)
  t.assertEquals(top.missionId, RANKING_ID)
  t.assertEquals(top.entries[1].lapTimeMs, 12000)
end)

t.test("a false start does not count for the ranking", function()
  local setup = newSetup()
  join(setup, ANA, false)
  stage(setup, ANA)
  setup.duels:handleDisqualified(ANA, { duelId = "d-1", reason = JUMPING })
  t.assertEquals(setup.network:getLastPayload(toClient.dragDisqualified).reason, JUMPING)
  finish(setup, ANA, buildRun(-0.2, 9))
  advance(setup, 100)
  t.assertEquals(setup.network:getLastPayload(toClient.dragResult).drivers[1].bestTimeMs, 0)
  t.assertNil(setup.bests:getTrack(RANKING_ID))
end)

-- Waiting for an opponent --------------------------------------------------------------

t.test("nobody else comes: runs alone after 90 seconds", function()
  local setup = newSetup()
  join(setup, ANA)
  t.assertEquals(getStrip(setup).waitMsLeft, 90000)
  advance(setup, 89900)
  t.assertNil(getDuelId(setup, ANA))
  advance(setup, 100)
  t.assertEquals(#getStrip(setup).runNow.drivers, 1)
end)

t.test("Start race runs alone at once, but only with nobody else in the queue", function()
  local setup = newSetup()
  join(setup, ANA)
  setup.strips:handleStartAlone(BOB)
  t.assertNil(getDuelId(setup, ANA))
  setup.strips:handleStartAlone(ANA)
  t.assertEquals(#getStrip(setup).runNow.drivers, 1)
end)

t.test("the 90 seconds do not count while others run", function()
  local setup = newSetup()
  join(setup, BOB, false)
  join(setup, ANA)
  advance(setup, 60000)
  t.assertContains(jsonEncoder.encode(getStrip(setup)), '"waitMsLeft":null')
  setup.strips:handleLeaveQueue(BOB)
  t.assertEquals(getStrip(setup).waitMsLeft, 90000)
end)

-- Dropping out ----------------------------------------------------------------------------

t.test("not staged in time loses the turn; a ready opponent goes first with the next player", function()
  local setup = callAnaAgainstBob()
  stage(setup, BOB)
  advance(setup, 89000)
  join(setup, CARL)
  advance(setup, 1000)
  t.assertContains(getNotice(setup, ANA), "lost your turn")
  t.assertContains(getNotice(setup, BOB), "You keep your turn")
  t.assertNil(setup.strips:findActivityOf(ANA))
  local drivers = getStrip(setup).runNow.drivers
  t.assertEquals(drivers[1].name .. " " .. drivers[2].name, "Bob Carl")
end)

t.test("leaving: from the queue, while staging, and not once the tree started", function()
  local setup = callAnaAgainstBob()
  join(setup, CARL)
  setup.strips:handleLeaveQueue(CARL)
  t.assertEquals(#getStrip(setup).queue, 0)
  setup.strips:handleLeaveQueue(ANA)
  t.assertEquals(#setup.network:getMessages(toClient.dragDuelCancelled), 1)
  t.assertEquals(getStrip(setup).queue[1].players[1].name, "Bob", "Bob waits for the next opponent")
  local racing = startAnaAgainstBob()
  racing.strips:handleLeaveQueue(ANA)
  t.assertNil(racing.network:getLastPayload(toClient.dragDisqualified))
end)

t.test("leaving the server while racing loses the race", function()
  local setup = startAnaAgainstBob()
  setup.strips:handlePlayerDisconnect(BOB)
  finish(setup, ANA, buildRun(0.5, 12))
  advance(setup, 6000)
  t.assertEquals(setup.network:getLastPayload(toClient.dragResult).winnerPlayerId, ANA)
end)

t.test("a reset is fine while staging and loses the race afterwards", function()
  local setup = callAnaAgainstBob()
  setup.duels:handleVehicleReset(ANA)
  t.assertNil(setup.network:getLastPayload(toClient.dragDisqualified))
  stage(setup, ANA)
  stage(setup, BOB)
  setup.duels:handleVehicleReset(ANA)
  t.assertEquals(setup.network:getLastPayload(toClient.dragDisqualified).reason, disqualification.reason.vehicleReset)
end)

t.test("one thing at a time: not twice in a queue, nor while registered in a race", function()
  local setup = newSetup()
  setup.racingPlayerId = BOB
  join(setup, BOB)
  t.assertContains(getNotice(setup, BOB), "registered in a race")
  join(setup, ANA)
  join(setup, ANA)
  t.assertContains(getNotice(setup, ANA), "already in the queue")
  t.assertEquals(setup.strips:findActivityOf(ANA), "in the queue of a drag strip")
  t.assertNil(setup.strips:findActivityOf(BOB))
  setup.strips:handleJoinQueue(CARL, { stripId = "nowhere" })
  t.assertContains(getNotice(setup, CARL), "does not know")
end)

t.test("messages about another run and from other players are ignored", function()
  local setup = callAnaAgainstBob()
  setup.duels:handleStaged(ANA, { duelId = "d-9", isStaged = true })
  setup.duels:handleStaged(CARL, { duelId = "d-1", isStaged = true })
  setup.duels:handleRunFinished(CARL, { duelId = "d-1" })
  t.assertTrue(not setup.duels:findDuelOfPlayer(ANA):getDriver(ANA).isStaged)
end)

t.test("who joins the server later sees the strip and the run being staged", function()
  local setup = callAnaAgainstBob()
  setup.strips:handleStripsReported(CARL, { strips = { STRIP } })
  t.assertEquals(setup.network:getLastPayload(toClient.dragDuelCalled, CARL).duelId, "d-1")
  t.assertEquals(#setup.network:getLastPayload(toClient.dragStripUpdated, CARL).runNow.drivers, 2)
end)

-- Command and fake drivers -------------------------------------------------------------------

t.test("a fake driver waits for you, stages, runs and is beaten; never ranked", function()
  local setup = newSetup()
  t.assertTrue(setup.entryPoints:runChatMessage(ANA, "/vracer drag fake --time 14"))
  t.assertContains(setup.chatReplies[1], "1 more")
  join(setup, ANA)
  stage(setup, ANA)
  advance(setup, 3000)
  t.assertTrue(setup.network:getLastPayload(toClient.dragStageLights).stageLight)
  finish(setup, ANA, buildRun(0.5, 12))
  advance(setup, 10000)
  t.assertEquals(setup.network:getLastPayload(toClient.dragStageLights).stageLight, false, "it left the line")
  t.assertNil(setup.network:getLastPayload(toClient.dragResult), "the fake is still running")
  advance(setup, 8000)
  local result = setup.network:getLastPayload(toClient.dragResult)
  t.assertEquals(result.winnerPlayerId, ANA)
  t.assertEquals(result.drivers[1].timers.time_1_4, 14)
  t.assertEquals(#setup.bests:getTrack(RANKING_ID).entries, 1)
end)

t.test("fake drivers race each other to be watched, one after the other", function()
  local setup = newSetup()
  console(setup, "drag fake 4 --time red")
  advance(setup, 60000)
  t.assertEquals(#setup.network:getMessages(toClient.dragResult), 2)
  t.assertEquals(#setup.network:getMessages(toClient.dragDisqualified), 4)
end)

t.test("the command refuses what cannot work, and cancel empties everything", function()
  local setup = newSetup()
  t.assertContains(console(setup, "drag"), "drag fake or drag cancel")
  t.assertContains(console(setup, "drag fake --strip hirochi"), "No drag strip matches")
  t.assertContains(console(setup, "drag fake 99"), "How many")
  t.assertContains(console(setup, "drag fake --time slow"), "--time needs")
  console(setup, "drag fake 3")
  join(setup, ANA)
  t.assertContains(console(setup, "drag cancel"), "cancelled: 1")
  t.assertEquals(#getStrip(setup).queue, 0)
  t.assertNil(setup.strips:findActivityOf(ANA))
  t.assertContains(console(newSetup(false), "drag fake"), "Unknown command")
end)

t.test("strips: unusable reports are skipped, one is the default, several must be named", function()
  local directory = StripDirectory.new()
  directory:reportStrips(nil)
  local _, noneError = directory:findStrip(nil)
  t.assertContains(noneError, "No drag strips known")
  directory:reportStrips({ STRIP, { stripId = "solo", laneCount = 1 }, { name = "no id", laneCount = 2 }, "x" })
  t.assertEquals(directory:findStrip(nil).stripId, "arranconesStrip")
  directory:reportStrips({ { stripId = "hirochiStrip", name = "Hirochi", laneCount = 2 } })
  local _, severalError = directory:findStrip(nil)
  t.assertContains(severalError, "Hirochi, Pista de Arrancones")
end)

return t.runAll("duel")
