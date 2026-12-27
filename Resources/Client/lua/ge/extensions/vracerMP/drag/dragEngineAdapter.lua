-- VRacerMP client: runs a duel on BeamNG's drag code (B-21, edge: gameplay/drag of BeamNG 0.41).
-- BeamNG does the staging, the tree, the timers, the disqualification rules, the boards and the
-- timeslip. This file starts it, feeds it what our server says, and reads what our car did.
--
-- Our car is a normal BeamNG racer. The opponent is a racer without a car (as BeamNG makes for
-- network players): their game reports what happens to them. When we only watch, both are.

local multiplayerSlot = require("vracerMP/drag/multiplayerSlot")
local playerVehicle = require("vracerMP/race/playerVehicle")

local M = {}

local NO_VEHICLE = -1
local FIRST_OPPONENT_VEHICLE_ID = -100 -- no real vehicle has a negative ID; -1 means "none"
local FIRST_PHASE = 1 -- staging
local HEADS_UP_RACE = "headsUpRace"
local PRACTICE_CONTEXT = "freeroam"
local CLEAR_EVERYTHING = { hooks = true, transitionLock = true, localRace = true, extensions = true,
  data = true, context = true, ui = true, treeLightStaging = true }

local function getOpponentVehicleId(lane)
  return FIRST_OPPONENT_VEHICLE_ID - lane
end

local function isOwnVehicle(vehicleId)
  return not MPVehicleGE or not MPVehicleGE.isOwn or MPVehicleGE.isOwn(vehicleId) == true
end

-- The car we drive, or nil (none, or we are watching somebody else's).
local function getOwnVehicleId()
  local vehicleId = be:getPlayerVehicleID(0)
  if not vehicleId or vehicleId == NO_VEHICLE or not isOwnVehicle(vehicleId) then return nil end
  return vehicleId
end

local function getRacer(vehicleId)
  local dragData = gameplay_drag_core.getData()
  return dragData and dragData.racers and dragData.racers[vehicleId]
end

local function getPhase(racer, phaseName)
  for _, phase in ipairs(racer.phases or {}) do
    if phase.name == phaseName then return phase end
  end
  return nil
end

-- Starting and ending ------------------------------------------------------------

-- driver = { playerId, name, lane, isLocal, vehicleId }, kept in run.drivers.
local function buildRaceState(duel, stripData, drivers)
  local players, lanes = {}, {}
  for _, driver in ipairs(drivers) do
    players[driver.playerId] = { vehicleId = driver.vehicleId, lane = driver.lane, persona = driver.name }
    lanes[driver.lane] = driver.playerId
  end
  local tree = stripData.prefabs and stripData.prefabs.christmasTree
  return {
    players = players, queue = { lanes }, currentPairIndex = 1, isStarted = true,
    treeType = tree and tree.treeType, poiData = stripData, finishTimes = {}, timerValues = {},
    playersRacedThisCycle = {}, creatorId = duel.drivers[1].playerId,
  }
end

local function buildDrivers(duel, localPlayerId, ownVehicleId)
  local drivers = {}
  for index, driver in ipairs(duel.drivers) do
    local isLocal = driver.playerId == localPlayerId
    drivers[index] = {
      playerId = driver.playerId, name = driver.name, lane = driver.lane, isLocal = isLocal,
      vehicleId = isLocal and ownVehicleId or getOpponentVehicleId(driver.lane),
    }
  end
  return drivers
end

local function findLocalDriver(drivers)
  for _, driver in ipairs(drivers) do
    if driver.isLocal then return driver end
  end
  return nil
end

-- Not "playable": BeamNG would show us the opponent's messages ("Go!", "Disqualified").
local function setUpOpponents(drivers)
  for _, driver in ipairs(drivers) do
    local racer = not driver.isLocal and getRacer(driver.vehicleId)
    if racer then racer.isPlayable = false end
  end
end

-- A copy of the map's strip data for one duel. Duels are always heads-up: on a strip set up for
-- handicap (bracket) racing BeamNG would ask for a dial-in time.
local function copyStripForDuel(stripData)
  local copy = deepcopy(stripData)
  copy.dragType = HEADS_UP_RACE
  return copy
end

-- Leaves BeamNG's own practice run, if the player was in one.
local function clearDragRace()
  if gameplay_drag_core.getData() then gameplay_drag_core.clear(CLEAR_EVERYTHING) end
end

local function close()
  clearDragRace()
  multiplayerSlot.remove()
end

local function areAllRacersLoaded(drivers)
  for _, driver in ipairs(drivers) do
    if not getRacer(driver.vehicleId) then return false end
  end
  return true
end

-- Prepares the strip for a run: our car can stage from now on. Without localPlayerId we watch.
-- Returns the run (passed to the other functions), or nil and why not.
local function open(duel, stripData, localPlayerId, onLocalStageLights)
  if not multiplayerSlot.isFree() then return nil, "another mod runs the drag strips" end
  local ownVehicleId = localPlayerId and getOwnVehicleId() or nil
  if localPlayerId and not ownVehicleId then return nil, "you are not driving your own car" end

  local drivers = buildDrivers(duel, localPlayerId, ownVehicleId)
  local localDriver = findLocalDriver(drivers)
  local run = { raceId = duel.duelId, localPlayerId = localPlayerId, localLane = localDriver and localDriver.lane,
    vehicleId = ownVehicleId, drivers = drivers }

  clearDragRace()
  multiplayerSlot.install(run, onLocalStageLights)
  gameplay_drag_core.onDragRaceReset(run.raceId) -- the same ID may come again after a server restart
  gameplay_drag_core.setRaceState(run.raceId, buildRaceState(duel, copyStripForDuel(stripData), drivers))
  extensions.hook("onDragRaceStarted", run.raceId)

  if not areAllRacersLoaded(drivers) then
    close()
    return nil, "the drag strip did not load"
  end
  setUpOpponents(drivers)
  return run
end

-- BeamNG's practice --------------------------------------------------------------------

-- The practice run BeamNG started for our car at the line (a new table for each run), or nil.
local function findPracticeRun()
  if not gameplay_drag_core or multiplayerSlot.isInstalled() then return nil end
  if not gameplay_drag_core.getDragIsStarted() then return nil end
  if gameplay_drag_core.getGameplayContext() ~= PRACTICE_CONTEXT then return nil end
  local ownVehicleId = getOwnVehicleId()
  return ownVehicleId and getRacer(ownVehicleId) or nil
end

-- While we wait in a queue. Ends a practice run under way.
local function blockPractice()
  if not gameplay_drag_core or multiplayerSlot.isInstalled() or not multiplayerSlot.isFree() then return end
  clearDragRace()
  multiplayerSlot.install({}, nil)
end

local function allowPractice()
  multiplayerSlot.remove()
end

-- Our car ---------------------------------------------------------------------------

local function hasLostVehicle(run)
  return getRacer(run.vehicleId) == nil or scenetree.findObjectById(run.vehicleId) == nil
end

local function getCarName(run)
  local racer = getRacer(run.vehicleId)
  return racer and racer.niceName or nil
end

local function isInStageBeam(racer)
  local wheelLights = racer.beamState and racer.frontWheelId and racer.beamState[racer.frontWheelId]
  return racer.inLane == true and wheelLights ~= nil and wheelLights.stage == true
end

-- { model }, for the ranking.
local function getVehicle()
  return playerVehicle.getDescription()
end

-- Whether our car is ready at the line. BeamNG marks the stage phase complete after a second in
-- the beam and never takes it back, so a car that rolled out has to stage again.
local function isStaged(run)
  local racer = getRacer(run.vehicleId)
  local stagePhase = racer and getPhase(racer, "stage")
  if not stagePhase or not stagePhase.completed then return false end
  if isInStageBeam(racer) then return true end
  stagePhase.completed = false
  stagePhase.completeTimer = 0
  return false
end

-- Both drivers are staged: starts the tree of both lanes. treeDelaySeconds: the random wait
-- before the amber lights (pro trees). Returns false when our car was not in its lane any more:
-- BeamNG then keeps it out of the race.
local function startTree(run, treeDelaySeconds)
  run.treeDelaySeconds = treeDelaySeconds
  for _, driver in ipairs(run.drivers) do
    local racer = getRacer(driver.vehicleId)
    local stagePhase = racer and getPhase(racer, "stage")
    if stagePhase then stagePhase.completed = true end
  end
  gameplay_drag_phaseHandlers.changeAllPhases()
  gameplay_drag_core.onDragRaceCountdownStart(nil, treeDelaySeconds)
  local racer = run.vehicleId and getRacer(run.vehicleId)
  return racer ~= nil and racer.currentPhase > FIRST_PHASE
end

-- BeamNG's reason why our car is disqualified, or nil.
local function getDisqualification(run)
  local racer = getRacer(run.vehicleId)
  if racer and racer.isDisqualified then return racer.disqualifiedReason end
  return nil
end

local function readTimers(racer)
  local values = {}
  for name, timer in pairs(racer.timers or {}) do
    if timer.isSet and (timer.type == "distanceTimer" or timer.type == "velocity") then values[name] = timer.value end
  end
  return values
end

-- Our times once the car crossed the finish line: { reactionTime, elapsedTime, timers }.
-- nil before that. BeamNG sets every time of a frame together, so the finish time comes with all
-- the others, also for a car that left its lane on the way.
local function getFinishedRun(run)
  local racer = getRacer(run.vehicleId)
  if not racer or not racer.timers then return nil end
  local finishTimer = racer.timers[gameplay_drag_core.getData().importantTimerId or "time_1_4"]
  if not finishTimer or not finishTimer.isSet then return nil end
  return {
    reactionTime = gameplay_drag_times.getReactionTimerValue(racer),
    elapsedTime = finishTimer.value,
    timers = readTimers(racer),
  }
end

-- What the server says about the drivers ----------------------------------------------

local function findDriver(run, playerId)
  for _, driver in ipairs(run.drivers) do
    if driver.playerId == playerId then return driver end
  end
  return nil
end

local function showStageLights(run, playerId, lights)
  local driver = findDriver(run, playerId)
  if not driver or driver.isLocal then return end
  extensions.hook("onDragRaceTreeLights", driver.lane,
    { stageLights = { prestageLight = lights.prestageLight, stageLight = lights.stageLight } })
end

local function markDisqualified(racer, reason)
  racer.isDisqualified, racer.disqualifiedReason = true, reason
  racer.isDesqualified, racer.desqualifiedReason = true, reason -- BeamNG still reads its old spelling
end

-- A driver was disqualified by their own game or by the server: their lane shows it here too.
local function disqualify(run, playerId, reason)
  local driver = findDriver(run, playerId)
  local racer = driver and getRacer(driver.vehicleId)
  if not racer or racer.isDisqualified then return end
  markDisqualified(racer, reason)
  extensions.hook("setDisqualifiedLights", driver.vehicleId)
end

local function applyDriverResult(run, driverResult, timerValues)
  local driver = findDriver(run, driverResult.playerId)
  if not driver then return end
  timerValues[driver.playerId] = driverResult.timers
  local racer = getRacer(driver.vehicleId)
  if not racer then return end
  if not driver.isLocal then racer.niceName = driverResult.carName end
  if driverResult.disqualifiedReason ~= "" and not racer.isDisqualified then
    markDisqualified(racer, driverResult.disqualifiedReason)
  end
end

local function showWinnerLight(run, winnerPlayerId)
  local winner = winnerPlayerId and findDriver(run, winnerPlayerId)
  if winner then extensions.hook("onWinnerLightOn", winner.lane) end
end

-- Shows the drivers' times on the boards, the winner's light and, to a driver, the timeslip.
local function showResult(run, result)
  local timerValues = {}
  for _, driverResult in ipairs(result.drivers) do applyDriverResult(run, driverResult, timerValues) end
  gameplay_drag_core.setRaceState(run.raceId, { timerValues = timerValues })
  for _, driver in ipairs(run.drivers) do gameplay_drag_display.dragRaceEndLineReached(driver.vehicleId) end
  showWinnerLight(run, result.winnerPlayerId)
  if run.vehicleId then guihooks.trigger("onDragRaceTimeslipData", gameplay_drag_core.createTimeslipData()) end
end

M.open = open
M.close = close
M.hasLostVehicle = hasLostVehicle
M.getCarName = getCarName
M.getVehicle = getVehicle
M.findPracticeRun = findPracticeRun
M.blockPractice = blockPractice
M.allowPractice = allowPractice
M.isStaged = isStaged
M.startTree = startTree
M.getDisqualification = getDisqualification
M.getFinishedRun = getFinishedRun
M.showStageLights = showStageLights
M.disqualify = disqualify
M.showResult = showResult

return M
