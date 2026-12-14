-- VRacerMP server: class TopLapTimes, each track's 10 best lap times since the server started
-- (B-17, replaces B-8's single record). Pure.
--
-- All cars mixed, one entry per player (their best lap, matched by name). Equal times keep the
-- earlier lap ahead. Lap times are as driven: a penalty counts for the race total, not here.
-- Kept in memory only: a restart clears them, and no files are written (backlog: B-18).

local TopLapTimes = {}
TopLapTimes.__index = TopLapTimes

local DEFAULT_SIZE = 10

-- size: how many entries each track keeps (tests use fewer).
function TopLapTimes.new(size)
  local self = setmetatable({}, TopLapTimes)
  self.size = size or DEFAULT_SIZE
  self.tracks = {} -- missionId -> { missionId, trackName, entries = { { name, model, lapTimeMs } } }
  return self
end

local function getOrCreateTrack(self, lap)
  local track = self.tracks[lap.missionId]
  if not track then
    track = { missionId = lap.missionId, entries = {} }
    self.tracks[lap.missionId] = track
  end
  track.trackName = lap.trackName
  return track
end

local function findPlayerIndex(entries, name)
  for index, entry in ipairs(entries) do
    if entry.name == name then return index end
  end
  return nil
end

-- After every equal time, so the earlier lap stays ahead.
local function findPlaceForTime(entries, lapTimeMs)
  for index, entry in ipairs(entries) do
    if lapTimeMs < entry.lapTimeMs then return index end
  end
  return #entries + 1
end

local function isSlowerThanOwnBest(entries, playerIndex, lapTimeMs)
  return playerIndex ~= nil and lapTimeMs >= entries[playerIndex].lapTimeMs
end

local function dropEntriesPastSize(entries, size)
  for index = #entries, size + 1, -1 do table.remove(entries, index) end
end

-- lap = { missionId, trackName, lapTimeMs, name, model }.
-- Returns the lap's place (1 = new track record) when it entered the top ten, else nil.
function TopLapTimes:recordLap(lap)
  local track = getOrCreateTrack(self, lap)
  local entries = track.entries
  local playerIndex = findPlayerIndex(entries, lap.name)
  if isSlowerThanOwnBest(entries, playerIndex, lap.lapTimeMs) then return nil end
  local place = findPlaceForTime(entries, lap.lapTimeMs)
  if place > self.size then return nil end
  -- The player's old entry is slower, so it sits at or after the new place.
  if playerIndex then table.remove(entries, playerIndex) end
  table.insert(entries, place, { name = lap.name, model = lap.model or "unknown", lapTimeMs = lap.lapTimeMs })
  dropEntriesPastSize(entries, self.size)
  return place
end

-- { missionId, trackName, entries }, or nil when the track has no laps yet.
function TopLapTimes:getTrack(missionId)
  return self.tracks[missionId]
end

-- The fastest entry of the track, or nil.
function TopLapTimes:getTrackRecord(missionId)
  local track = self.tracks[missionId]
  return track and track.entries[1] or nil
end

-- Every track with laps, for a player who just joined.
function TopLapTimes:getAllTracks()
  local tracks = {}
  for _, track in pairs(self.tracks) do table.insert(tracks, track) end
  return tracks
end

return TopLapTimes
