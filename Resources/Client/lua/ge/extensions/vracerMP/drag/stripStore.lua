-- VRacerMP client: class StripStore, who races and who waits at each strip (B-21). Pure: the
-- latest dragStripUpdated message of every strip, with its clocks running on.

local StripStore = {}
StripStore.__index = StripStore

local MS_PER_SECOND = 1000

function StripStore.new()
  local self = setmetatable({}, StripStore)
  self.statesByStripId = {}
  return self
end

function StripStore:clear()
  self.statesByStripId = {}
end

local function toSeconds(ms)
  return type(ms) == "number" and ms / MS_PER_SECOND or nil
end

function StripStore:saveUpdate(payload)
  local runNow = type(payload.runNow) == "table" and payload.runNow or nil
  self.statesByStripId[payload.stripId] = {
    runNow = runNow,
    queue = payload.queue or {},
    secondsToStage = runNow and toSeconds(runNow.stagingMsLeft) or nil,
    secondsToRunAlone = toSeconds(payload.waitMsLeft),
  }
end

local function countDown(seconds, dt)
  return seconds and math.max(seconds - dt, 0) or nil
end

function StripStore:update(dt)
  for _, state in pairs(self.statesByStripId) do
    state.secondsToStage = countDown(state.secondsToStage, dt)
    state.secondsToRunAlone = countDown(state.secondsToRunAlone, dt)
  end
end

-- { runNow, queue, secondsToStage, secondsToRunAlone }, or nil when nothing happened there yet.
function StripStore:findState(stripId)
  return self.statesByStripId[stripId]
end

local function findPlayer(players, playerId)
  for _, player in ipairs(players or {}) do
    if player.playerId == playerId then return player end
  end
  return nil
end

-- The driver entry of the player in the run on the strip, or nil.
function StripStore.findDriver(state, playerId)
  return state and state.runNow and findPlayer(state.runNow.drivers, playerId) or nil
end

-- The place in the queue of the player's run and that run, or nil.
function StripStore.findQueuedRun(state, playerId)
  for index, run in ipairs(state and state.queue or {}) do
    if findPlayer(run.players, playerId) then return index, run end
  end
  return nil
end

-- The strip where the player races or waits, or nil.
function StripStore:findStripIdOfPlayer(playerId)
  for stripId, state in pairs(self.statesByStripId) do
    if StripStore.findDriver(state, playerId) or StripStore.findQueuedRun(state, playerId) then return stripId end
  end
  return nil
end

function StripStore:isQueued(playerId)
  for _, state in pairs(self.statesByStripId) do
    if StripStore.findQueuedRun(state, playerId) then return true end
  end
  return false
end

return StripStore
