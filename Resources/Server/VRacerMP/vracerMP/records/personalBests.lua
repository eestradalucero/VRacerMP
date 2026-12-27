-- VRacerMP server: class PersonalBests, every player's best lap on every track (B-18,
-- replaces B-17's TopLapTimes). Pure.
--
-- One entry per player and track, all cars mixed. Players with a BeamMP account are matched by
-- their account id, so a rename keeps their best; their bests are saved (personalBestsFile).
-- Guests have no account id: they are matched by name, ranked until the server restarts,
-- and never saved. Lap times are as driven: a penalty counts for the race total, not here.
-- Only the top ten of each track is shown; equal times keep the earlier lap ahead.

local PersonalBests = {}
PersonalBests.__index = PersonalBests

local SAVE_VERSION = 1
local DEFAULT_TOP_SIZE = 10
local ACCOUNT_KEY_PREFIX = "beammp:"
local GUEST_KEY_PREFIX = "guest:"

-- topSize: how many entries each track shows (tests use fewer).
function PersonalBests.new(topSize)
  local self = setmetatable({}, PersonalBests)
  self.topSize = topSize or DEFAULT_TOP_SIZE
  self.tracks = {} -- missionId -> { trackName, bests = { [playerKey] = best } }
  self.nextLapNumber = 1 -- orders equal times: the earlier lap keeps its place
  return self
end

-- Loading ---------------------------------------------------------------------------

local function isValidBest(best)
  return type(best) == "table" and type(best.lapTimeMs) == "number" and type(best.name) == "string"
end

local function readSavedBest(best)
  return {
    name = best.name,
    model = type(best.model) == "string" and best.model or "unknown",
    lapTimeMs = best.lapTimeMs,
    lapNumber = type(best.lapNumber) == "number" and best.lapNumber or 0,
    setAt = type(best.setAt) == "string" and best.setAt or nil,
  }
end

local function readSavedTrack(savedTrack)
  local bests = {}
  for playerKey, best in pairs(type(savedTrack.bests) == "table" and savedTrack.bests or {}) do
    if isValidBest(best) then bests[tostring(playerKey)] = readSavedBest(best) end
  end
  return { trackName = savedTrack.trackName, bests = bests }
end

-- saveData: what toSaveData() returned, read back from the file; nil starts empty.
-- Anything malformed is skipped, so a damaged entry never stops the server.
function PersonalBests.fromSaveData(saveData, topSize)
  local self = PersonalBests.new(topSize)
  if type(saveData) ~= "table" or type(saveData.tracks) ~= "table" then return self end
  for missionId, savedTrack in pairs(saveData.tracks) do
    if type(savedTrack) == "table" then self.tracks[tostring(missionId)] = readSavedTrack(savedTrack) end
  end
  if type(saveData.nextLapNumber) == "number" then self.nextLapNumber = saveData.nextLapNumber end
  return self
end

-- Saving ----------------------------------------------------------------------------

local function isGuestKey(playerKey)
  return playerKey:sub(1, #GUEST_KEY_PREFIX) == GUEST_KEY_PREFIX
end

local function buildSavedTrack(track)
  local bests = {}
  local hasBests = false
  for playerKey, best in pairs(track.bests) do
    if not isGuestKey(playerKey) then
      bests[playerKey] = best
      hasBests = true
    end
  end
  return hasBests and { trackName = track.trackName, bests = bests } or nil
end

-- What the file keeps: every account holder's best, never guests.
function PersonalBests:toSaveData()
  local tracks = {}
  for missionId, track in pairs(self.tracks) do
    tracks[missionId] = buildSavedTrack(track)
  end
  return { version = SAVE_VERSION, nextLapNumber = self.nextLapNumber, tracks = tracks }
end

-- Recording -------------------------------------------------------------------------

-- "beammp:<account id>", or "guest:<name>" for guests. The prefix keeps keys text, so JSON
-- readers never take an id for an array index.
local function getPlayerKey(lap)
  if lap.beammpId ~= nil and tostring(lap.beammpId) ~= "" then return ACCOUNT_KEY_PREFIX .. tostring(lap.beammpId) end
  return GUEST_KEY_PREFIX .. tostring(lap.name)
end

local function getOrCreateTrack(self, lap)
  local track = self.tracks[lap.missionId]
  if not track then
    track = { bests = {} }
    self.tracks[lap.missionId] = track
  end
  track.trackName = lap.trackName
  return track
end

local function isFasterThan(a, b)
  if a.lapTimeMs ~= b.lapTimeMs then return a.lapTimeMs < b.lapTimeMs end
  return a.lapNumber < b.lapNumber
end

local function getSortedBests(track)
  local sorted = {}
  for _, best in pairs(track.bests) do table.insert(sorted, best) end
  table.sort(sorted, isFasterThan)
  return sorted
end

local function findPlace(sortedBests, wantedBest)
  for index, best in ipairs(sortedBests) do
    if best == wantedBest then return index end
  end
  return nil
end

-- lap = { missionId, trackName, lapTimeMs, name, model, beammpId?, setAt? }.
-- Returns isPersonalBest, then the lap's place (1 = new track record) when it is in the top
-- ten, else nil. isSaved tells whether the best belongs in the file (account holders only).
function PersonalBests:recordLap(lap)
  local track = getOrCreateTrack(self, lap)
  local playerKey = getPlayerKey(lap)
  local ownBest = track.bests[playerKey]
  if ownBest and lap.lapTimeMs >= ownBest.lapTimeMs then return false, nil, false end
  local best = { name = lap.name, model = lap.model or "unknown", lapTimeMs = lap.lapTimeMs,
    lapNumber = self.nextLapNumber, setAt = lap.setAt }
  self.nextLapNumber = self.nextLapNumber + 1
  track.bests[playerKey] = best
  local place = findPlace(getSortedBests(track), best)
  return true, place <= self.topSize and place or nil, not isGuestKey(playerKey)
end

-- Reading ---------------------------------------------------------------------------

-- The player's best on the track and its place among all players: lapTimeMs, place; nil without
-- one. player = { name, beammpId? }.
function PersonalBests:findStanding(missionId, player)
  local track = self.tracks[missionId]
  local best = track and track.bests[getPlayerKey(player)]
  if not best then return nil end
  return best.lapTimeMs, findPlace(getSortedBests(track), best)
end

local function buildTopEntries(self, track)
  local entries = {}
  for index, best in ipairs(getSortedBests(track)) do
    if index > self.topSize then break end
    entries[index] = { name = best.name, model = best.model, lapTimeMs = best.lapTimeMs }
  end
  return entries
end

-- { missionId, trackName, entries = the top ten, fastest first }, or nil without laps.
function PersonalBests:getTrack(missionId)
  local track = self.tracks[missionId]
  if not track or next(track.bests) == nil then return nil end
  return { missionId = missionId, trackName = track.trackName, entries = buildTopEntries(self, track) }
end

-- The fastest entry of the track, or nil.
function PersonalBests:getTrackRecord(missionId)
  local track = self:getTrack(missionId)
  return track and track.entries[1] or nil
end

-- Every track with laps (top ten each), for a player who just joined.
function PersonalBests:getAllTracks()
  local tracks = {}
  for missionId in pairs(self.tracks) do
    local track = self:getTrack(missionId)
    if track then table.insert(tracks, track) end
  end
  return tracks
end

return PersonalBests
