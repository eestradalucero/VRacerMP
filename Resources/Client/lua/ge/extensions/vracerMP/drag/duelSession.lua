-- VRacerMP client: class DuelSession, one drag run from the call to the timeslip (B-21).
-- Watches our car through the engine adapter, reports what it does to the server, and passes
-- the server's messages on to BeamNG's drag code.
--
-- staging -> racing -> reported (our run is over) -> result

local protocol = require("vracerMP/shared/protocol")

local DuelSession = {}
DuelSession.__index = DuelSession

DuelSession.state = { staging = "staging", racing = "racing", reported = "reported", result = "result" }

local toServer = protocol.toServer
local RESULT_SECONDS = 20
local OUT_OF_LANE = "missions.dragRace.gameplay.disqualified.outOfLane" -- BeamNG's text key

-- duel: the dragDuelCalled payload. engine: drag/dragEngineAdapter.lua (tests pass a fake).
-- send(eventName, payload). Returns the session, or nil and why we cannot race.
function DuelSession.open(duel, stripData, localPlayerId, engine, send)
  local self = setmetatable({}, DuelSession)
  self.duelId = duel.duelId
  self.stripId = duel.stripId
  self.engine = engine
  self.sendToServer = send
  self.state = DuelSession.state.staging
  self.isStaged = false
  self.stageLights = { prestageLight = false, stageLight = false }
  self.isDisqualified = false
  self.resultSecondsLeft = nil
  local openError
  self.run, openError = engine.open(duel, stripData, localPlayerId, function(lights) self:reportStageLights(lights) end)
  if not self.run then return nil, openError end
  return self
end

local function report(self, eventName, payload)
  payload.duelId = self.duelId
  self.sendToServer(eventName, payload)
end

function DuelSession:close()
  self.engine.close()
end

-- Reports about our car -------------------------------------------------------------

-- lights holds only what BeamNG just switched. Also once the tree started: the lights go off
-- as the car leaves the line.
function DuelSession:reportStageLights(lights)
  local hasChanged = false
  for name, isOn in pairs(self.stageLights) do
    if lights[name] ~= nil and lights[name] ~= isOn then
      self.stageLights[name] = lights[name]
      hasChanged = true
    end
  end
  if not hasChanged then return end
  report(self, toServer.dragStageLights,
    { prestageLight = self.stageLights.prestageLight, stageLight = self.stageLights.stageLight })
end

local function watchStaging(self)
  local isStaged = self.engine.isStaged(self.run)
  if isStaged == self.isStaged then return end
  self.isStaged = isStaged
  report(self, toServer.dragStaged,
    { isStaged = isStaged, carName = self.engine.getCarName(self.run), vehicle = self.engine.getVehicle() })
end

local function reportDisqualification(self, reason)
  if self.isDisqualified then return end
  self.isDisqualified = true
  report(self, toServer.dragDisqualified, { reason = reason })
end

-- A disqualified driver keeps going: their times still show on the timeslip.
local function watchRun(self)
  local reason = self.engine.getDisqualification(self.run)
  if reason then reportDisqualification(self, reason) end
  local finishedRun = self.engine.getFinishedRun(self.run)
  if not finishedRun then return end
  self.state = DuelSession.state.reported
  report(self, toServer.dragRunFinished, finishedRun)
end

-- The car is gone, or something else took over the strip (a mission, for example).
local function watchVehicle(self)
  if not self.engine.hasLostVehicle(self.run) then return false end
  self.state = DuelSession.state.reported
  report(self, toServer.dragCannotRace, { reason = "the car is gone" })
  return true
end

function DuelSession:update(dtReal)
  if self.state == DuelSession.state.staging then
    if not watchVehicle(self) then watchStaging(self) end
  elseif self.state == DuelSession.state.racing then
    if not watchVehicle(self) then watchRun(self) end
  elseif self.state == DuelSession.state.result then
    self.resultSecondsLeft = self.resultSecondsLeft - dtReal
  end
end

-- Whether the timeslip was up long enough: the strip can go back to BeamNG.
function DuelSession:isOver()
  return self.state == DuelSession.state.result and self.resultSecondsLeft <= 0
end

-- Server messages -------------------------------------------------------------------

function DuelSession:showStageLights(payload)
  self.engine.showStageLights(self.run, payload.playerId, payload)
end

function DuelSession:startTree(payload)
  if self.state ~= DuelSession.state.staging then return end
  self.state = DuelSession.state.racing
  local isInRace = self.engine.startTree(self.run, payload.treeDelaySeconds)
  if not isInRace then reportDisqualification(self, OUT_OF_LANE) end
end

function DuelSession:applyDisqualification(payload)
  if payload.playerId == self.run.localPlayerId then self.isDisqualified = true end
  self.engine.disqualify(self.run, payload.playerId, payload.reason)
end

function DuelSession:showResult(payload)
  self.state = DuelSession.state.result
  self.resultSecondsLeft = RESULT_SECONDS
  self.engine.showResult(self.run, payload)
end

return DuelSession
