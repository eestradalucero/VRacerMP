-- VRacerMP server: class DuelCoordinator, runs the drag runs: turns what the drivers' games
-- report into duel changes and messages (B-21). The rules are in duel.lua; who runs and when is
-- up to StripCoordinator, which listens here for the end of each run.
--
-- Everyone gets the messages of a run: players near the strip watch it.
--
-- dependencies = { clock, network, playerDirectory, ranking (RankingKeeper),
--                  pickTreeDelay() -> seconds }
-- listener = { handleDuelChanged(duel), handleDuelFinished(duel),
--              handleDuelCancelled(duel, keptPlayerIds) }: keptPlayerIds did nothing wrong

local protocol = require("vracerMP/shared/protocol")
local Duel = require("vracerMP/drag/duel")
local disqualification = require("vracerMP/drag/disqualification")
local duelMessages = require("vracerMP/drag/duelMessages")
local log = require("vracerMP/util/serverLog").log

local logTag = "vracerMP.drag"
local toClient = protocol.toClient
local MAX_REASON_LENGTH = 100

local DuelCoordinator = {}
DuelCoordinator.__index = DuelCoordinator

function DuelCoordinator.new(dependencies)
  local self = setmetatable({}, DuelCoordinator)
  self.clock = dependencies.clock
  self.network = dependencies.network
  self.playerDirectory = dependencies.playerDirectory
  self.ranking = dependencies.ranking
  self.pickTreeDelay = dependencies.pickTreeDelay
  self.listener = nil
  self.duels = {}
  self.lastDuelNumber = 0
  return self
end

function DuelCoordinator:setListener(listener)
  self.listener = listener
end

-- Finding duels ------------------------------------------------------------------

local function removeDuel(self, duel)
  for index, known in ipairs(self.duels) do
    if known == duel then return table.remove(self.duels, index) end
  end
end

function DuelCoordinator:findDuelOnStrip(stripId)
  for _, duel in ipairs(self.duels) do
    if duel.strip.stripId == stripId then return duel end
  end
  return nil
end

function DuelCoordinator:findDuelOfPlayer(playerId)
  for _, duel in ipairs(self.duels) do
    if duel:getDriver(playerId) then return duel end
  end
  return nil
end

-- The player's duel, but only if the message is about that duel (stale messages are ignored).
local function findReportedDuel(self, playerId, payload)
  local duel = self:findDuelOfPlayer(playerId)
  if duel and duel.duelId == payload.duelId then return duel end
  return nil
end

-- Calling and cancelling ------------------------------------------------------------

-- Calls one or two queue entries (StripQueue) to the strip, in lane order.
function DuelCoordinator:callDuel(strip, entries)
  self.lastDuelNumber = self.lastDuelNumber + 1
  local duel = Duel.new("d-" .. self.lastDuelNumber, strip, entries, self.clock:getNowMs())
  for _, driver in ipairs(duel.drivers) do
    if driver.fakeDriver then duel:setCarName(driver.playerId, driver.fakeDriver.carName) end
  end
  table.insert(self.duels, duel)
  self.network.broadcast(toClient.dragDuelCalled, duelMessages.buildDuelCalled(duel))
  log('I', logTag, "duel", duel.duelId, "called on", strip.stripId)
  return duel
end

local function cancelDuel(self, duel, keptPlayerIds)
  log('I', logTag, "duel", duel.duelId, "cancelled")
  removeDuel(self, duel)
  self.network.broadcast(toClient.dragDuelCancelled, duelMessages.buildCancelled(duel))
  self.listener:handleDuelCancelled(duel, keptPlayerIds)
end

-- Calls off every run, for everybody in it. Returns how many.
function DuelCoordinator:cancelAllDuels()
  local count = #self.duels
  while self.duels[1] do cancelDuel(self, self.duels[1], {}) end
  return count
end

-- A player who joins the server while drivers are staging can still watch the run.
function DuelCoordinator:sendStagingDuels(playerId)
  for _, duel in ipairs(self.duels) do
    if duel:isStaging() then
      self.network.sendToPlayer(playerId, toClient.dragDuelCalled, duelMessages.buildDuelCalled(duel))
    end
  end
end

-- During a run --------------------------------------------------------------------

local function startTreeIfAllStaged(self, duel)
  if not duel:isStaging() or not duel:areAllStaged() then return end
  duel:beginRace(self.clock:getNowMs())
  self.network.broadcast(toClient.dragTreeStart, duelMessages.buildTreeStart(duel, self.pickTreeDelay()))
  log('I', logTag, "duel", duel.duelId, "staged, tree started")
end

local function setStaged(self, duel, playerId, isStaged)
  duel:setStaged(playerId, isStaged)
  startTreeIfAllStaged(self, duel)
  self.listener:handleDuelChanged(duel)
end

local function reportStageLights(self, duel, driver, prestageLight, stageLight)
  self.network.broadcast(toClient.dragStageLights,
    duelMessages.buildStageLights(duel, driver, prestageLight, stageLight))
end

local function disqualify(self, duel, playerId, reason)
  if not duel:disqualify(playerId, reason) then return end
  local driver = duel:getDriver(playerId)
  self.network.broadcast(toClient.dragDisqualified, duelMessages.buildDisqualified(duel, driver))
  log('I', logTag, "duel", duel.duelId, driver.name, "disqualified:", driver.disqualifiedReason)
end

local function describeStripRecord(stripName, record)
  return string.format("New drag record on %s: %.3f s by %s (%s)",
    stripName, record.lapTimeMs / 1000, record.name, record.model)
end

local function recordCleanRun(self, duel, driver, player)
  return self.ranking:recordTime({
    missionId = duel.strip.rankingId,
    trackName = duel.strip.name,
    lapTimeMs = math.floor(driver.run.elapsedTime * 1000 + 0.5),
    name = player.name,
    model = player.vehicle.model,
    beammpId = player.beammpId,
    setAt = self.clock:getUtcIso(),
  }, describeStripRecord)
end

-- Quarter-mile times without the reaction time; a disqualified run does not count, and fake
-- drivers never do. Leaves what the driver's screen shows about it in driver.ranking.
local function rankRun(self, duel, driver)
  if driver.fakeDriver then return end
  local player = self.playerDirectory.buildPlayer(driver.playerId, driver.vehicle)
  local isPersonalBest = false
  if driver.run and not driver.disqualifiedReason then
    isPersonalBest = recordCleanRun(self, duel, driver, player)
  end
  local bestTimeMs, bestPlace = self.ranking:findStanding(duel.strip.rankingId, player)
  driver.ranking = { isPersonalBest = isPersonalBest, bestTimeMs = bestTimeMs, bestPlace = bestPlace }
end

-- Fastest first, so only the faster one of the two can set the strip record.
local function rankRuns(self, duel)
  for _, driver in ipairs(duel:getDriversFastestFirst()) do rankRun(self, duel, driver) end
end

local function finishDuel(self, duel)
  duel:finish(self.clock:getNowMs())
  removeDuel(self, duel)
  rankRuns(self, duel)
  self.network.broadcast(toClient.dragResult, duelMessages.buildResult(duel))
  log('I', logTag, "duel", duel.duelId, "on", duelMessages.describeResult(duel))
  self.listener:handleDuelFinished(duel)
end

-- Drivers who drop out ---------------------------------------------------------------

local function sendNotice(self, playerId, message)
  self.network.sendToPlayer(playerId, toClient.notice, { message = message })
end

local function listOtherPlayerIds(duel, playerId)
  local others = {}
  for _, otherId in ipairs(duel:getPlayerIds()) do
    if otherId ~= playerId then table.insert(others, otherId) end
  end
  return others
end

-- A driver cannot race (any more). While staging, the run is called off and the other driver
-- keeps their turn; once the tree started, the driver loses.
local function withdraw(self, playerId, reason, textForOthers)
  local duel = self:findDuelOfPlayer(playerId)
  if not duel then return end
  if not duel:isStaging() then return disqualify(self, duel, playerId, reason) end
  local others = listOtherPlayerIds(duel, playerId)
  for _, otherId in ipairs(others) do
    sendNotice(self, otherId, duel:getDriver(playerId).name .. " " .. textForOthers .. ". You keep your turn")
  end
  cancelDuel(self, duel, others)
end

-- The Leave button. Returns whether the player was in a run they could leave.
function DuelCoordinator:leaveDuel(playerId)
  local duel = self:findDuelOfPlayer(playerId)
  if not duel or not duel:isStaging() then return false end
  withdraw(self, playerId, disqualification.reason.playerLeft, "left the drag strip")
  return true
end

function DuelCoordinator:handlePlayerDisconnect(playerId)
  withdraw(self, playerId, disqualification.reason.playerLeft, "left the server")
end

-- A reset is allowed while staging; once the tree runs it loses the race.
function DuelCoordinator:handleVehicleReset(playerId)
  local duel = self:findDuelOfPlayer(playerId)
  if duel then disqualify(self, duel, playerId, disqualification.reason.vehicleReset) end
end

local function cancelForMissingDrivers(self, duel)
  local ready, missingNames = {}, {}
  for _, driver in ipairs(duel.drivers) do
    if driver.isStaged then
      table.insert(ready, driver.playerId)
    else
      table.insert(missingNames, driver.name)
      sendNotice(self, driver.playerId, "You were not staged in time and lost your turn")
    end
  end
  for _, playerId in ipairs(ready) do
    sendNotice(self, playerId, table.concat(missingNames, ", ") .. " was not staged in time. You keep your turn")
  end
  cancelDuel(self, duel, ready)
end

-- Client messages ------------------------------------------------------------------

function DuelCoordinator:handleStageLights(playerId, payload)
  local duel = findReportedDuel(self, playerId, payload)
  if not duel then return end
  reportStageLights(self, duel, duel:getDriver(playerId), payload.prestageLight == true, payload.stageLight == true)
end

function DuelCoordinator:handleStaged(playerId, payload)
  local duel = findReportedDuel(self, playerId, payload)
  if not duel or not duel:isStaging() then return end
  duel:setCarName(playerId, payload.carName)
  duel:setVehicle(playerId, self.playerDirectory.readVehicle(payload.vehicle))
  setStaged(self, duel, playerId, payload.isStaged == true)
end

function DuelCoordinator:handleDisqualified(playerId, payload)
  local duel = findReportedDuel(self, playerId, payload)
  if duel then disqualify(self, duel, playerId, payload.reason) end
end

function DuelCoordinator:handleRunFinished(playerId, payload)
  local duel = findReportedDuel(self, playerId, payload)
  if not duel then return end
  local isStored = duel:recordRun(playerId, payload)
  if not isStored then log('W', logTag, "duel", duel.duelId, "ignored the times of player", playerId) end
end

function DuelCoordinator:handleCannotRace(playerId, payload)
  if not findReportedDuel(self, playerId, payload) then return end
  sendNotice(self, playerId, "You cannot run: " .. tostring(payload.reason):sub(1, MAX_REASON_LENGTH))
  withdraw(self, playerId, disqualification.reason.vehicleRemoved, "cannot run")
end

-- Timer -----------------------------------------------------------------------------

local function advanceFakeStaging(self, duel, driver, elapsedMs)
  if driver.isStaged or not driver.fakeDriver:isStagedAfter(elapsedMs) then return end
  reportStageLights(self, duel, driver, true, true)
  setStaged(self, duel, driver.playerId, true)
end

local function advanceFakeRun(self, duel, driver, elapsedMs)
  local reason = driver.fakeDriver:getDisqualificationAfter(elapsedMs)
  if reason then disqualify(self, duel, driver.playerId, reason) end
  if not driver.hasLeftLine and driver.fakeDriver:hasLeftLineAfter(elapsedMs) then
    driver.hasLeftLine = true
    reportStageLights(self, duel, driver, false, false)
  end
  local run = driver.fakeDriver:getRunAfter(elapsedMs)
  if run then duel:recordRun(driver.playerId, run) end
end

local function advanceFakeDrivers(self, duel, nowMs)
  for _, driver in ipairs(duel.drivers) do
    local elapsedMs = nowMs - duel.stateSinceMs
    if driver.fakeDriver and duel:isStaging() then
      advanceFakeStaging(self, duel, driver, elapsedMs)
    elseif driver.fakeDriver and duel:isRacing() then
      advanceFakeRun(self, duel, driver, elapsedMs)
    end
  end
end

local function copyList(list)
  local copy = {}
  for index, item in ipairs(list) do copy[index] = item end
  return copy
end

-- Called every 100 ms by the server timer.
function DuelCoordinator:handleTick()
  local nowMs = self.clock:getNowMs()
  for _, duel in ipairs(copyList(self.duels)) do -- duels that end leave self.duels
    advanceFakeDrivers(self, duel, nowMs)
    if duel:hasStagingTimedOut(nowMs) then
      cancelForMissingDrivers(self, duel)
    elseif duel:isDecided(nowMs) then
      finishDuel(self, duel)
    end
  end
end

return DuelCoordinator
