-- VRacerMP client: class SpectatorSession, a drag run watched from beside the strip (B-21):
-- the lights, the tree, false starts and the time boards. Same methods as DuelSession, so
-- DragController treats both alike; it reports nothing to the server.

local SpectatorSession = {}
SpectatorSession.__index = SpectatorSession

local RESULT_SECONDS = 10

-- run: from RunTracker. engine: drag/dragEngineAdapter.lua. Returns the session, or nil and why not.
function SpectatorSession.open(run, stripData, engine)
  local self = setmetatable({}, SpectatorSession)
  self.duelId = run.duel.duelId
  self.stripId = run.duel.stripId
  self.engine = engine
  self.isSpectating = true
  self.resultSecondsLeft = nil
  local openError
  self.run, openError = engine.open(run.duel, stripData, nil, nil)
  if not self.run then return nil, openError end
  for _, lights in pairs(run.lightsByPlayerId) do self:showStageLights(lights) end
  return self
end

function SpectatorSession:close()
  self.engine.close()
end

function SpectatorSession:update(dtReal)
  if self.resultSecondsLeft then self.resultSecondsLeft = self.resultSecondsLeft - dtReal end
end

function SpectatorSession:isOver()
  return self.resultSecondsLeft ~= nil and self.resultSecondsLeft <= 0
end

function SpectatorSession:showStageLights(payload)
  self.engine.showStageLights(self.run, payload.playerId, payload)
end

function SpectatorSession:startTree(payload)
  self.engine.startTree(self.run, payload.treeDelaySeconds)
end

function SpectatorSession:applyDisqualification(payload)
  self.engine.disqualify(self.run, payload.playerId, payload.reason)
end

function SpectatorSession:showResult(payload)
  self.resultSecondsLeft = RESULT_SECONDS
  self.engine.showResult(self.run, payload)
end

return SpectatorSession
