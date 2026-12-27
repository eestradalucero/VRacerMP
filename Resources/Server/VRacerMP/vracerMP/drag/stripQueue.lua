-- VRacerMP server: class StripQueue, who waits at a drag strip, first come first served (B-21).
-- Pure. An entry runs alone, or wants an opponent and is paired with the next one who does.
--
-- entry = { playerId, name, wantsOpponent, fakeDriver? }

local StripQueue = {}
StripQueue.__index = StripQueue

function StripQueue.new()
  local self = setmetatable({}, StripQueue)
  self.entries = {}
  return self
end

local function findIndex(self, playerId)
  for index, entry in ipairs(self.entries) do
    if entry.playerId == playerId then return index end
  end
  return nil
end

function StripQueue:findEntry(playerId)
  local index = findIndex(self, playerId)
  return index and self.entries[index] or nil
end

function StripQueue:isEmpty()
  return #self.entries == 0
end

function StripQueue:join(entry)
  table.insert(self.entries, entry)
end

-- Whoever lost their opponent goes back to the front, in the same order.
function StripQueue:rejoinFirst(entries)
  for index, entry in ipairs(entries) do table.insert(self.entries, index, entry) end
end

-- Returns whether the player was in the queue.
function StripQueue:leave(playerId)
  local index = findIndex(self, playerId)
  if index then table.remove(self.entries, index) end
  return index ~= nil
end

function StripQueue:clear()
  self.entries = {}
end

-- The runs the queue makes, in order: { { entry } or { entry, entry } }. At most one run still
-- lacks its opponent: the last player who wants one.
function StripQueue:getRuns()
  local runs, runWithoutOpponent = {}, nil
  for _, entry in ipairs(self.entries) do
    if entry.wantsOpponent and runWithoutOpponent then
      table.insert(runWithoutOpponent, entry)
      runWithoutOpponent = nil
    else
      local run = { entry }
      table.insert(runs, run)
      if entry.wantsOpponent then runWithoutOpponent = run end
    end
  end
  return runs
end

function StripQueue.isRunReady(run)
  return #run == 2 or not run[1].wantsOpponent
end

-- Takes the first run that can start out of the queue, or returns nil. Somebody still waiting
-- for an opponent does not hold up the runs behind them.
function StripQueue:takeNextRun()
  for _, run in ipairs(self:getRuns()) do
    if StripQueue.isRunReady(run) then
      for _, entry in ipairs(run) do self:leave(entry.playerId) end
      return run
    end
  end
  return nil
end

-- The only player in the queue, when they want an opponent; else nil.
function StripQueue:findLoneWaiter()
  local entry = self.entries[1]
  if #self.entries == 1 and entry.wantsOpponent then return entry end
  return nil
end

return StripQueue
