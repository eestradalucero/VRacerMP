-- Drag duels on the client (B-21): the session with a fake engine, and BeamNG's slot.
local t = require("tests/testRunner")
local protocol = require("vracerMP/shared/protocol")
local DuelSession = require("vracerMP/drag/duelSession")
local multiplayerSlot = require("vracerMP/drag/multiplayerSlot")
local SpectatorSession = require("vracerMP/drag/spectatorSession")
local PracticeWatcher = require("vracerMP/drag/practiceWatcher")
local RunTracker = require("vracerMP/drag/runTracker")
local StripStore = require("vracerMP/drag/stripStore")
local stripArea = require("vracerMP/drag/stripArea")
local dragStripView = require("vracerMP/ui/dragStripView")
local dragBanner = require("vracerMP/ui/dragBanner")

local toServer = protocol.toServer
local ME, RIVAL = 4, 7
local DUEL = { duelId = "d-1", stripId = "strip",
  drivers = { { playerId = ME, name = "Me", lane = 1 }, { playerId = RIVAL, name = "Rival", lane = 2 } } }

-- An engine whose car the test drives by setting fields.
local function newEngine()
  local engine = { car = {}, calls = {} }
  local function record(name) return function(_, ...) engine.calls[name] = { ... } end end
  function engine.open(_, _, localPlayerId, onLocalStageLights)
    engine.switchLights = onLocalStageLights
    if engine.openError then return nil, engine.openError end
    return { localPlayerId = localPlayerId }
  end
  function engine.close() engine.isClosed = true end
  function engine.hasLostVehicle() return engine.car.isLost == true end
  function engine.getCarName() return "Bruckell Moonhawk" end
  function engine.getVehicle() return { model = "moonhawk" } end
  function engine.isStaged() return engine.car.isStaged == true end
  function engine.startTree(_, delay) engine.treeDelay = delay return not engine.car.isOutOfLane end
  function engine.getDisqualification() return engine.car.disqualification end
  function engine.getFinishedRun() return engine.car.finishedRun end
  engine.showStageLights = record("showStageLights")
  engine.disqualify = record("disqualify")
  engine.showResult = record("showResult")
  return engine
end

local function openSession(engine)
  local sent = {}
  local session, openError = DuelSession.open(DUEL, {}, ME, engine, function(eventName, payload)
    table.insert(sent, { eventName = eventName, payload = payload })
  end)
  return session, sent, openError
end

t.test("reports staging when it changes, not every frame", function()
  local engine = newEngine()
  local session, sent = openSession(engine)
  for _ = 1, 3 do session:update(0.1) end
  t.assertEquals(#sent, 0)
  engine.car.isStaged = true
  for _ = 1, 3 do session:update(0.1) end
  t.assertEquals(#sent, 1)
  t.assertEquals(sent[1].eventName, toServer.dragStaged)
  t.assertEquals(sent[1].payload.duelId, "d-1")
  t.assertEquals(sent[1].payload.carName, "Bruckell Moonhawk")
  engine.car.isStaged = false
  session:update(0.1)
  t.assertEquals(sent[2].payload.isStaged, false)
end)

t.test("reports both staging lights whenever one changes", function()
  local engine = newEngine()
  local _, sent = openSession(engine)
  engine.switchLights({ prestageLight = true })
  engine.switchLights({ prestageLight = true, stageLight = true })
  engine.switchLights({ prestageLight = true, stageLight = true })
  t.assertEquals(#sent, 2)
  t.assertEquals(sent[1].payload.stageLight, false)
  t.assertEquals(sent[2].payload.prestageLight, true)
  t.assertEquals(sent[2].payload.stageLight, true)
end)

t.test("red light, then the times once across the line", function()
  local engine = newEngine()
  local session, sent = openSession(engine)
  session:startTree({ treeDelaySeconds = 2.5 })
  t.assertEquals(engine.treeDelay, 2.5)
  engine.car.disqualification = "jumping"
  for _ = 1, 3 do session:update(0.1) end
  t.assertEquals(#sent, 1)
  t.assertEquals(sent[1].payload.reason, "jumping")
  engine.car.finishedRun = { reactionTime = -1, elapsedTime = 12, timers = {} }
  for _ = 1, 3 do session:update(0.1) end
  t.assertEquals(#sent, 2)
  t.assertEquals(sent[2].eventName, toServer.dragRunFinished)
  t.assertEquals(sent[2].payload.elapsedTime, 12)
end)

t.test("out of the lane when the tree starts loses", function()
  local engine = newEngine()
  local session, sent = openSession(engine)
  engine.car.isOutOfLane = true
  session:startTree({ treeDelaySeconds = 2 })
  t.assertContains(sent[1].payload.reason, "outOfLane")
end)

t.test("a disqualification by the server is not reported back", function()
  local engine = newEngine()
  local session, sent = openSession(engine)
  session:startTree({ treeDelaySeconds = 2 })
  session:applyDisqualification({ playerId = ME, reason = "vehicleReset" })
  engine.car.disqualification = "vehicleReset"
  session:update(0.1)
  t.assertEquals(#sent, 0)
  t.assertEquals(engine.calls.disqualify[1], ME)
end)

t.test("losing the car is reported once", function()
  local engine = newEngine()
  local session, sent = openSession(engine)
  engine.car.isLost = true
  for _ = 1, 3 do session:update(0.1) end
  t.assertEquals(#sent, 1)
  t.assertEquals(sent[1].eventName, toServer.dragCannotRace)
end)

t.test("the strip goes back to BeamNG after the timeslip", function()
  local session = openSession(newEngine())
  session:showResult({ drivers = {} })
  session:update(19)
  t.assertTrue(not session:isOver())
  session:update(1.5)
  t.assertTrue(session:isOver())
end)

t.test("says why it cannot race", function()
  local engine = newEngine()
  engine.openError = "not driving their own car"
  local session, _, openError = openSession(engine)
  t.assertNil(session)
  t.assertEquals(openError, "not driving their own car")
end)

t.test("the slot is ours only during a duel, and never taken from another mod", function()
  local lights = nil
  multiplayerSlot.install({ raceId = "d-1", localPlayerId = ME, localLane = 1 }, function(shown) lights = shown end)
  local gamemode = _G[multiplayerSlot.SLOT_NAME]
  t.assertTrue(gamemode.isMultiplayer() and gamemode.isServerHost())
  gamemode.syncTreeLightState("d-1", 2, { stageLights = { stageLight = true } })
  gamemode.syncTreeLightState("d-1", 1, { countDownLights = { greenLight = true } })
  t.assertNil(lights, "not our lane, or not staging lights")
  gamemode.syncTreeLightState("d-1", 1, { stageLights = { stageLight = true } })
  t.assertEquals(lights.stageLight, true)
  multiplayerSlot.remove()
  t.assertNil(_G[multiplayerSlot.SLOT_NAME])

  local otherMod = {}
  _G[multiplayerSlot.SLOT_NAME] = otherMod
  t.assertTrue(not multiplayerSlot.isFree())
  multiplayerSlot.remove()
  t.assertEquals(_G[multiplayerSlot.SLOT_NAME], otherMod)
  _G[multiplayerSlot.SLOT_NAME] = nil
end)

-- Watching ----------------------------------------------------------------------------

t.test("who arrives while the drivers stage sees the lights already on; later is too late", function()
  local tracker = RunTracker.new()
  tracker:addRun(DUEL)
  tracker:saveStageLights({ duelId = "d-1", playerId = RIVAL, prestageLight = true, stageLight = true })
  local engine = newEngine()
  local session = SpectatorSession.open(tracker:getStagingRuns()[1], {}, engine)
  t.assertEquals(engine.calls.showStageLights[1], RIVAL)
  session:startTree({ treeDelaySeconds = 2 })
  t.assertEquals(engine.treeDelay, 2)
  session:showResult({ drivers = {} })
  session:update(9)
  t.assertTrue(not session:isOver())
  session:update(1.5)
  t.assertTrue(session:isOver())
  tracker:markStarted("d-1")
  t.assertEquals(#tracker:getStagingRuns(), 0)
end)

local STRIP = { stripId = "strip", name = "Pista", laneNames = { "Right Lane", "Left Lane" },
  startLine = { x = 0, y = 0, z = 0 }, finishLine = { x = 400, y = 0, z = 0 },
  startArea = { x = -15, y = 0, z = 0, radius = 18 } }

t.test("the join area is behind the line; the whole strip can be watched", function()
  t.assertEquals(stripArea.findStripToJoin({ x = -20, y = 5, z = 0 }, { STRIP }), STRIP)
  t.assertNil(stripArea.findStripToJoin({ x = 30, y = 0, z = 0 }, { STRIP }))
  t.assertTrue(stripArea.isNearStrip({ x = 400, y = 90, z = 0 }, STRIP))
  t.assertTrue(not stripArea.isNearStrip({ x = 200, y = 120, z = 0 }, STRIP))
end)

t.test("each practice run gets one notice that it is not saved", function()
  local notices, practiceRun = {}, nil
  local watcher = PracticeWatcher.new({ findPracticeRun = function() return practiceRun end },
    function(text) table.insert(notices, text) end)
  watcher:update()
  practiceRun = {}
  for _ = 1, 3 do watcher:update() end
  t.assertEquals(#notices, 1)
  t.assertContains(notices[1], "not saved for the rankings")
  t.assertTrue(watcher:isPractising())
  practiceRun = {}
  watcher:update()
  t.assertEquals(#notices, 2)
  practiceRun = nil
  watcher:update()
  t.assertTrue(not watcher:isPractising())
end)

-- Panel -------------------------------------------------------------------------------

local function buildPanel(update, extra)
  local store = StripStore.new()
  if update then
    update.stripId, update.queue = "strip", update.queue or {}
    store:saveUpdate(update)
  end
  local input = { strip = STRIP, state = store:findState("strip"), me = { playerId = ME, name = "Me" },
    topTimes = { { name = "Rival", model = "x", lapTimeMs = 10214 }, { name = "Me", model = "y", lapTimeMs = 11324 } } }
  for key, value in pairs(extra or {}) do input[key] = value end
  return dragStripView.build(input)
end

local function listButtons(view)
  local texts = {}
  for index, button in ipairs(view.buttons) do texts[index] = button.text end
  return table.concat(texts, ",")
end

local ME_PLAYER, RIVAL_PLAYER, ANA_PLAYER = { playerId = ME, name = "Me" }, { playerId = RIVAL, name = "Rival" }, { playerId = 9, name = "Ana" }

t.test("panel: arriving, free or busy, and practising", function()
  local view = buildPanel(nil)
  t.assertEquals(view.statusText, "The strip is free.")
  t.assertEquals(listButtons(view), "Run alone,Race someone")
  t.assertEquals(view.topTimes[2].time, "11.324")
  t.assertTrue(view.topTimes[2].isMe and view.topTimes[1].isRecord)
  view = buildPanel({ runNow = { isStaging = true, drivers = { ANA_PLAYER, RIVAL_PLAYER } } })
  t.assertEquals(view.runNow.first .. view.runNow.link .. view.runNow.second, "AnavsRival")
  t.assertNil(view.statusText)
  view = buildPanel(nil, { isPractising = true })
  t.assertEquals(view.headline.text, "Practice run")
  t.assertContains(view.statusText, "not saved")
end)

t.test("panel: waiting for an opponent, with Start race only when alone in the queue", function()
  local waiting = { players = { ME_PLAYER }, needsOpponent = true }
  local view = buildPanel({ queue = { waiting }, waitMsLeft = 71500 })
  t.assertEquals(view.headline.text, "Waiting for an opponent")
  t.assertEquals(view.headline.clock, "1:12")
  t.assertEquals(listButtons(view), "Leave,Start race")
  view = buildPanel({ queue = { waiting, { players = { ANA_PLAYER }, needsOpponent = false } } })
  t.assertNil(view.headline.clock)
  t.assertEquals(listButtons(view), "Leave")
end)

t.test("panel: place in line, next, my turn, hidden while running", function()
  local ana = { players = { ANA_PLAYER }, needsOpponent = false }
  local mine = { players = { RIVAL_PLAYER, ME_PLAYER }, needsOpponent = false }
  t.assertEquals(buildPanel({ queue = { ana, mine } }).headline.text, "2nd in line")
  local view = buildPanel({ queue = { mine } })
  t.assertEquals(view.headline.text, "You are next")
  t.assertEquals(view.statusText, "In the left lane, against Rival.")
  local drivers = { { playerId = ME, name = "Me", lane = 1 }, { playerId = RIVAL, name = "Rival", lane = 2, isStaged = true } }
  view = buildPanel({ runNow = { isStaging = true, stagingMsLeft = 84000, drivers = drivers } })
  t.assertEquals(view.headline.text, "Stage in the right lane")
  t.assertEquals(view.headline.clock, "1:24")
  t.assertEquals(view.statusText, "Against Rival. Rival is ready.")
  t.assertEquals(view.showsTopTimes, false)
  t.assertEquals(buildPanel({ runNow = { isStaging = false, drivers = drivers } }).visible, false)
end)

local function newLastRun(overrides)
  local driver = { timeMs = 11324, disqualifiedReason = "", bestTimeMs = 11324, bestPlace = 3, isPersonalBest = true }
  for key, value in pairs(overrides or {}) do driver[key] = value end
  return { driver = driver, isAlone = false, isWinner = false }
end

t.test("panel and banner after a run", function()
  local view = buildPanel(nil, { lastRun = newLastRun() })
  t.assertEquals(view.headline.clock, "11.324")
  t.assertEquals(view.statusText, "Your best here: 11.324 (3rd).")
  t.assertEquals(listButtons(view), "Close,Run alone,Race again")
  local falseStart = newLastRun({ disqualifiedReason = "missions.dragRace.gameplay.disqualified.jumping", isPersonalBest = false })
  t.assertEquals(buildPanel(nil, { lastRun = falseStart }).headline.text, "False start")
  t.assertEquals(dragBanner.build(falseStart).title, "False start")

  local banner = dragBanner.build(newLastRun())
  t.assertEquals(banner.title .. banner.place.number, "Finished2")
  t.assertEquals(banner.subtitle.text, "11.324 - Your best")
  local alone = newLastRun({ bestPlace = 1 })
  alone.isAlone = true
  banner = dragBanner.build(alone)
  t.assertEquals(banner.title, "11.324")
  t.assertEquals(banner.subtitle.text, "Strip record")
  local winner = newLastRun({ isPersonalBest = false })
  winner.isWinner = true
  banner = dragBanner.build(winner)
  t.assertEquals(banner.title, "Winner")
  t.assertEquals(banner.subtitle.isGreen, false)
end)

return t.runAll("drag duel")
