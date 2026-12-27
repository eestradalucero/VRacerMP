-- VRacerMP client: class RunTracker, the run on each strip as the server tells it (B-21). Pure.
-- A player who drives up to a strip while the drivers are staging can then still watch: the run
-- opens with the lights that are already on.

local RunTracker = {}
RunTracker.__index = RunTracker

function RunTracker.new()
  local self = setmetatable({}, RunTracker)
  self.runsByDuelId = {}
  return self
end

function RunTracker:clear()
  self.runsByDuelId = {}
end

-- duel: the dragDuelCalled payload. One run per strip: an older one is over.
function RunTracker:addRun(duel)
  for duelId, run in pairs(self.runsByDuelId) do
    if run.duel.stripId == duel.stripId then self.runsByDuelId[duelId] = nil end
  end
  self.runsByDuelId[duel.duelId] = { duel = duel, lightsByPlayerId = {}, isStaging = true }
end

function RunTracker:saveStageLights(payload)
  local run = self.runsByDuelId[payload.duelId]
  if run then run.lightsByPlayerId[payload.playerId] = payload end
end

-- The tree started: too late to begin watching.
function RunTracker:markStarted(duelId)
  local run = self.runsByDuelId[duelId]
  if run then run.isStaging = false end
end

function RunTracker:removeRun(duelId)
  self.runsByDuelId[duelId] = nil
end

-- Every run whose drivers are still staging: { { duel, lightsByPlayerId } }.
function RunTracker:getStagingRuns()
  local runs = {}
  for _, run in pairs(self.runsByDuelId) do
    if run.isStaging then table.insert(runs, run) end
  end
  return runs
end

return RunTracker
