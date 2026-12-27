-- VRacerMP server: class Duel, the rules of one drag run: two drivers, or one alone (B-21).
-- Pure: no messages and no BeamMP. Times are in seconds, as BeamNG's drag timers measure them;
-- each driver's game times its own car from its own green light, so ping does not matter.
--
-- staging -> (both staged) -> racing -> (decided) -> finished

local disqualification = require("vracerMP/drag/disqualification")

local Duel = {}
Duel.__index = Duel

Duel.state = { staging = "staging", racing = "racing", finished = "finished" }

local STAGING_TIMEOUT_MS = 90 * 1000
local RACE_TIMEOUT_MS = 60 * 1000
-- A disqualified driver may still be on their way: their times are wanted for the timeslip.
local LATE_TIMES_GRACE_MS = 5 * 1000
local MAX_TIMERS = 20
local MAX_TIMER_NAME_LENGTH = 40
local MAX_SECONDS = 600

-- strip = { stripId, name }; players = { { playerId, name, fakeDriver? } }, in lane order.
function Duel.new(duelId, strip, players, nowMs)
  local self = setmetatable({}, Duel)
  self.duelId = duelId
  self.strip = strip
  self.state = Duel.state.staging
  self.stateSinceMs = nowMs
  self.drivers = {}
  for lane, player in ipairs(players) do
    self.drivers[lane] = {
      playerId = player.playerId, name = player.name, fakeDriver = player.fakeDriver, lane = lane,
      isStaged = false, carName = nil, vehicle = nil, run = nil, disqualifiedReason = nil,
    }
  end
  return self
end

function Duel:getDriver(playerId)
  for _, driver in ipairs(self.drivers) do
    if driver.playerId == playerId then return driver end
  end
  return nil
end

function Duel:getPlayerIds()
  local playerIds = {}
  for index, driver in ipairs(self.drivers) do playerIds[index] = driver.playerId end
  return playerIds
end

local function changeState(self, state, nowMs)
  self.state = state
  self.stateSinceMs = nowMs
end

-- Staging ----------------------------------------------------------------------

function Duel:isStaging()
  return self.state == Duel.state.staging
end

function Duel:setStaged(playerId, isStaged)
  local driver = self:getDriver(playerId)
  if driver and self:isStaging() then driver.isStaged = isStaged end
end

function Duel:setCarName(playerId, carName)
  local driver = self:getDriver(playerId)
  if driver and type(carName) == "string" then driver.carName = carName:sub(1, 64) end
end

-- vehicle = { model }, for the ranking.
function Duel:setVehicle(playerId, vehicle)
  local driver = self:getDriver(playerId)
  if driver and vehicle then driver.vehicle = vehicle end
end

function Duel:areAllStaged()
  for _, driver in ipairs(self.drivers) do
    if not driver.isStaged then return false end
  end
  return true
end

function Duel:getStagingMsLeft(nowMs)
  if not self:isStaging() then return 0 end
  return math.max(STAGING_TIMEOUT_MS - (nowMs - self.stateSinceMs), 0)
end

function Duel:hasStagingTimedOut(nowMs)
  return self:isStaging() and self:getStagingMsLeft(nowMs) == 0
end

function Duel:isAlone()
  return #self.drivers == 1
end

-- Racing -----------------------------------------------------------------------

function Duel:isRacing()
  return self.state == Duel.state.racing
end

-- The tree starts now.
function Duel:beginRace(nowMs)
  changeState(self, Duel.state.racing, nowMs)
end

local function isUsableNumber(value)
  return type(value) == "number" and value == value and math.abs(value) <= MAX_SECONDS
end

local function readTimers(timers)
  local readable, count = {}, 0
  for name, value in pairs(type(timers) == "table" and timers or {}) do
    if count >= MAX_TIMERS then break end
    if type(name) == "string" and #name <= MAX_TIMER_NAME_LENGTH and isUsableNumber(value) then
      readable[name] = value
      count = count + 1
    end
  end
  return readable
end

-- run = { reactionTime, elapsedTime, timers = { [BeamNG timer id] = value } }: a driver crossed
-- the finish line. Returns whether it was stored.
function Duel:recordRun(playerId, run)
  local driver = self:getDriver(playerId)
  if not driver or not self:isRacing() or driver.run then return false end
  if not isUsableNumber(run.reactionTime) or not isUsableNumber(run.elapsedTime) or run.elapsedTime <= 0 then
    return false
  end
  driver.run = { reactionTime = run.reactionTime, elapsedTime = run.elapsedTime, timers = readTimers(run.timers) }
  return true
end

-- Only while racing, and not once the driver has finished clean.
-- Returns whether the driver was disqualified by this call.
function Duel:disqualify(playerId, reason)
  local driver = self:getDriver(playerId)
  if not driver or not self:isRacing() or driver.run or driver.disqualifiedReason then return false end
  driver.disqualifiedReason = disqualification.readReason(reason)
  return true
end

local function haveAllRun(self)
  for _, driver in ipairs(self.drivers) do
    if not driver.run then return false end
  end
  return true
end

local function haveAllRunOrLost(self)
  for _, driver in ipairs(self.drivers) do
    if not driver.run and not driver.disqualifiedReason then return false end
  end
  return true
end

-- Whether the result is known. A driver still out after the time limit counts as out.
function Duel:isDecided(nowMs)
  if not self:isRacing() then return false end
  if haveAllRun(self) then return true end
  if nowMs - self.stateSinceMs >= RACE_TIMEOUT_MS then return true end
  if not haveAllRunOrLost(self) then
    self.waitingForLateTimesSinceMs = nil
    return false
  end
  self.waitingForLateTimesSinceMs = self.waitingForLateTimesSinceMs or nowMs
  return nowMs - self.waitingForLateTimesSinceMs >= LATE_TIMES_GRACE_MS
end

-- Ends the duel: whoever has neither times nor a reason did not finish.
function Duel:finish(nowMs)
  for _, driver in ipairs(self.drivers) do
    if not driver.run and not driver.disqualifiedReason then
      driver.disqualifiedReason = disqualification.reason.stationaryTooLong
    end
  end
  changeState(self, Duel.state.finished, nowMs)
end

-- By elapsed time; whoever has no times comes last.
function Duel:getDriversFastestFirst()
  local drivers = {}
  for index, driver in ipairs(self.drivers) do drivers[index] = driver end
  table.sort(drivers, function(a, b)
    return (a.run and a.run.elapsedTime or math.huge) < (b.run and b.run.elapsedTime or math.huge)
  end)
  return drivers
end

-- From the green light to the finish line: what decides who got there first.
local function getTimeToFinish(driver)
  return driver.run.reactionTime + driver.run.elapsedTime
end

-- First to the line wins; a disqualified driver cannot. nil when everybody lost, and for a
-- driver who ran alone.
function Duel:getWinner()
  if self:isAlone() then return nil end
  local winner = nil
  for _, driver in ipairs(self.drivers) do
    if driver.run and not driver.disqualifiedReason
      and (not winner or getTimeToFinish(driver) < getTimeToFinish(winner)) then
      winner = driver
    end
  end
  return winner
end

return Duel
