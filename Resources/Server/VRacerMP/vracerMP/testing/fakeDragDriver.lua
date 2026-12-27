-- VRacerMP server: class FakeDragDriver, a pretend opponent for testing drag duels alone (B-21).
-- It stages shortly after the duel is called, then runs the quarter mile in a fixed time, or
-- jumps the start (red light) when it is told to.

local disqualification = require("vracerMP/drag/disqualification")

local FakeDragDriver = {}
FakeDragDriver.__index = FakeDragDriver

local STAGE_AFTER_MS = 3000
local REACTION_TIME = 0.5
local RED_LIGHT_REACTION_TIME = -1 -- left a second before the green light
local RED_LIGHT_AFTER_MS = 1000
-- The green light comes 2.4 to 3.5 s after the tree starts, depending on the tree.
local GREEN_LIGHT_AFTER_MS = 3000
local TOP_SPEED_FACTOR = 1.5 -- trap speed over average speed, like a typical street car
local QUARTER_MILE_METERS = 402.336
-- Share of the quarter-mile time at each of BeamNG's timers.
local TIME_SHARES = { time_60 = 0.17, time_330 = 0.44, time_1_8 = 0.66, time_1000 = 0.84, time_1_4 = 1 }

-- elapsedTime: quarter mile in seconds.
function FakeDragDriver.new(playerId, elapsedTime, jumpsTheStart, name)
  local self = setmetatable({}, FakeDragDriver)
  self.playerId = playerId
  self.name = name or "Fake driver"
  self.carName = "Fake car"
  self.elapsedTime = elapsedTime
  self.jumpsTheStart = jumpsTheStart == true
  return self
end

function FakeDragDriver:buildQueueEntry(wantsOpponent)
  return { playerId = self.playerId, name = self.name, wantsOpponent = wantsOpponent, fakeDriver = self }
end

function FakeDragDriver:isStagedAfter(elapsedMs)
  return elapsedMs >= STAGE_AFTER_MS
end

-- The reason it is disqualified for `elapsedMs` after the tree started, or nil.
function FakeDragDriver:getDisqualificationAfter(elapsedMs)
  if self.jumpsTheStart and elapsedMs >= RED_LIGHT_AFTER_MS then return disqualification.reason.jumping end
  return nil
end

function FakeDragDriver:getReactionTime()
  return self.jumpsTheStart and RED_LIGHT_REACTION_TIME or REACTION_TIME
end

-- `elapsedMs` after the tree started: its car is off the staging beams.
function FakeDragDriver:hasLeftLineAfter(elapsedMs)
  return elapsedMs >= GREEN_LIGHT_AFTER_MS + self:getReactionTime() * 1000
end

local function buildTimers(reactionTime, elapsedTime)
  local trapSpeed = QUARTER_MILE_METERS / elapsedTime * TOP_SPEED_FACTOR
  local timers = { reactionTime = reactionTime, velAt_1_8 = trapSpeed * 0.8, velAt_1_4 = trapSpeed }
  for name, share in pairs(TIME_SHARES) do timers[name] = elapsedTime * share end
  return timers
end

-- Its run once it has crossed the line, `elapsedMs` after the tree started; nil before.
function FakeDragDriver:getRunAfter(elapsedMs)
  local reactionTime = self:getReactionTime()
  local finishMs = GREEN_LIGHT_AFTER_MS + (reactionTime + self.elapsedTime) * 1000
  if elapsedMs < finishMs then return nil end
  return { reactionTime = reactionTime, elapsedTime = self.elapsedTime, timers = buildTimers(reactionTime, self.elapsedTime) }
end

return FakeDragDriver
