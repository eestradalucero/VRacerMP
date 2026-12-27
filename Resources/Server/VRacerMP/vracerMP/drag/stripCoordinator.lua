-- VRacerMP server: class StripCoordinator, the queues at the drag strips (B-21): who joins and
-- leaves, whose turn it is, and what everybody sees about it. DuelCoordinator runs the runs.
--
-- A player waiting for an opponent with nobody else around runs alone after a while.
--
-- dependencies = { clock, network, playerDirectory, stripDirectory, duelCoordinator,
--                  registry (races) }

local protocol = require("vracerMP/shared/protocol")
local StripQueue = require("vracerMP/drag/stripQueue")
local FakeDragDriver = require("vracerMP/testing/fakeDragDriver")
local duelMessages = require("vracerMP/drag/duelMessages")
local log = require("vracerMP/util/serverLog").log

local logTag = "vracerMP.drag"
local toClient = protocol.toClient
local WAIT_FOR_OPPONENT_MS = 90 * 1000
local FIRST_FAKE_DRIVER_ID = -1000 -- apart from the fake racers of circuit races (-1, -2, ...)

local StripCoordinator = {}
StripCoordinator.__index = StripCoordinator

function StripCoordinator.new(dependencies)
  local self = setmetatable({}, StripCoordinator)
  self.clock = dependencies.clock
  self.network = dependencies.network
  self.playerDirectory = dependencies.playerDirectory
  self.stripDirectory = dependencies.stripDirectory
  self.duels = dependencies.duelCoordinator
  self.registry = dependencies.registry
  self.linesByStripId = {} -- { strip, queue, waitingAloneSinceMs? }
  self.lastFakeDriverNumber = 0
  self.duels:setListener(self)
  return self
end

-- Small helpers ----------------------------------------------------------------

local function getOrCreateLine(self, strip)
  local line = self.linesByStripId[strip.stripId]
  if not line then
    line = { queue = StripQueue.new() }
    self.linesByStripId[strip.stripId] = line
  end
  line.strip = strip
  return line
end

local function findLineOfPlayer(self, playerId)
  for _, line in pairs(self.linesByStripId) do
    if line.queue:findEntry(playerId) then return line end
  end
  return nil
end

local function sendNotice(self, playerId, message)
  self.network.sendToPlayer(playerId, toClient.notice, { message = message })
end

local function buildUpdate(self, line)
  local nowMs = self.clock:getNowMs()
  local waitMsLeft = line.waitingAloneSinceMs
    and math.max(WAIT_FOR_OPPONENT_MS - (nowMs - line.waitingAloneSinceMs), 0) or nil
  return duelMessages.buildStripUpdated(line.strip, self.duels:findDuelOnStrip(line.strip.stripId), line.queue,
    waitMsLeft, nowMs)
end

local function broadcastLine(self, line)
  self.network.broadcast(toClient.dragStripUpdated, buildUpdate(self, line))
end

-- Whose turn it is -------------------------------------------------------------------

local function callNextRun(self, line)
  if self.duels:findDuelOnStrip(line.strip.stripId) then return end
  local run = line.queue:takeNextRun()
  if run then self.duels:callDuel(line.strip, run) end
end

-- The wait counts only while the strip is free and nobody else is in the queue.
local function refreshWaitingAlone(self, line)
  local isStripFree = self.duels:findDuelOnStrip(line.strip.stripId) == nil
  if isStripFree and line.queue:findLoneWaiter() then
    line.waitingAloneSinceMs = line.waitingAloneSinceMs or self.clock:getNowMs()
  else
    line.waitingAloneSinceMs = nil
  end
end

-- After every change at a strip: the next run starts if it can, and everyone sees the strip.
local function updateLine(self, line)
  callNextRun(self, line)
  refreshWaitingAlone(self, line)
  broadcastLine(self, line)
end

local function runAloneIfWaitedEnough(self, line)
  if not line.waitingAloneSinceMs then return end
  if self.clock:getNowMs() - line.waitingAloneSinceMs < WAIT_FOR_OPPONENT_MS then return end
  line.queue:findLoneWaiter().wantsOpponent = false
  updateLine(self, line)
end

-- Joining and leaving ------------------------------------------------------------------

-- What the player is doing here, to fit after "You are" / "Already"; nil when nothing.
function StripCoordinator:findActivityOf(playerId)
  if self.duels:findDuelOfPlayer(playerId) then return "in a drag race" end
  if findLineOfPlayer(self, playerId) then return "in the queue of a drag strip" end
  return nil
end

function StripCoordinator:handleJoinQueue(playerId, payload)
  local strip = self.stripDirectory:getStrip(payload.stripId)
  if not strip then return sendNotice(self, playerId, "The server does not know this drag strip") end
  if self.registry:findRaceOfPlayer(playerId) then
    return sendNotice(self, playerId, "You are registered in a race. Leave it first")
  end
  local activity = self:findActivityOf(playerId)
  if activity then return sendNotice(self, playerId, "You are already " .. activity) end

  local line = getOrCreateLine(self, strip)
  line.queue:join({
    playerId = playerId,
    name = self.playerDirectory.getPlayerName(playerId),
    wantsOpponent = payload.wantsOpponent == true,
  })
  updateLine(self, line)
end

local function leaveQueue(self, playerId)
  local line = findLineOfPlayer(self, playerId)
  if not line then return end
  line.queue:leave(playerId)
  updateLine(self, line)
end

function StripCoordinator:handleLeaveQueue(playerId)
  if not self.duels:leaveDuel(playerId) then leaveQueue(self, playerId) end
end

function StripCoordinator:handlePlayerDisconnect(playerId)
  self.duels:handlePlayerDisconnect(playerId)
  leaveQueue(self, playerId)
end

-- The Start race button: only while nobody else is in the queue.
function StripCoordinator:handleStartAlone(playerId)
  local line = findLineOfPlayer(self, playerId)
  local waiter = line and line.queue:findLoneWaiter()
  if not waiter then return end
  waiter.wantsOpponent = false
  updateLine(self, line)
end

-- For testing alone. fakeRun = { elapsedTime, jumpsTheStart }.
function StripCoordinator:addFakeDriver(strip, fakeRun, wantsOpponent)
  self.lastFakeDriverNumber = self.lastFakeDriverNumber + 1
  local fakeDriver = FakeDragDriver.new(FIRST_FAKE_DRIVER_ID - self.lastFakeDriverNumber, fakeRun.elapsedTime,
    fakeRun.jumpsTheStart, "Fake " .. self.lastFakeDriverNumber)
  local line = getOrCreateLine(self, strip)
  line.queue:join(fakeDriver:buildQueueEntry(wantsOpponent))
  updateLine(self, line)
end

-- Empties every queue and calls off every run. Returns how many runs were called off.
function StripCoordinator:clearAll()
  for _, line in pairs(self.linesByStripId) do line.queue:clear() end
  local cancelledCount = self.duels:cancelAllDuels()
  for _, line in pairs(self.linesByStripId) do updateLine(self, line) end
  return cancelledCount
end

-- A player loaded the level: the strips of their map come with their track report.
function StripCoordinator:handleStripsReported(playerId, payload)
  self.stripDirectory:reportStrips(payload.strips)
  self.duels:sendStagingDuels(playerId)
  for _, line in pairs(self.linesByStripId) do
    self.network.sendToPlayer(playerId, toClient.dragStripUpdated, buildUpdate(self, line))
  end
end

-- What DuelCoordinator tells us ----------------------------------------------------------

function StripCoordinator:handleDuelChanged(duel)
  broadcastLine(self, getOrCreateLine(self, duel.strip))
end

function StripCoordinator:handleDuelFinished(duel)
  updateLine(self, getOrCreateLine(self, duel.strip))
end

-- Those who did nothing wrong go back to the front and get the next opponent.
function StripCoordinator:handleDuelCancelled(duel, keptPlayerIds)
  local entries = {}
  for _, playerId in ipairs(keptPlayerIds) do
    local driver = duel:getDriver(playerId)
    table.insert(entries, { playerId = playerId, name = driver.name, wantsOpponent = not duel:isAlone(),
      fakeDriver = driver.fakeDriver })
  end
  local line = getOrCreateLine(self, duel.strip)
  line.queue:rejoinFirst(entries)
  log('I', logTag, #entries, "of", #duel.drivers, "drivers of", duel.duelId, "went back to the queue")
  updateLine(self, line)
end

-- Called every 100 ms by the server timer.
function StripCoordinator:handleTick()
  self.duels:handleTick()
  for _, line in pairs(self.linesByStripId) do runAloneIfWaitedEnough(self, line) end
end

return StripCoordinator
