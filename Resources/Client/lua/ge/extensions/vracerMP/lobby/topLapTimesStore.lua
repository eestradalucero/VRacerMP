-- VRacerMP client: class TopLapTimesStore, each track's 10 best lap times on the server (B-17).
-- Pure: fed by the server's topLapTimes messages, read by the lobby and race info views.

local TopLapTimesStore = {}
TopLapTimesStore.__index = TopLapTimesStore

function TopLapTimesStore.new()
  local self = setmetatable({}, TopLapTimesStore)
  self.entriesByMissionId = {}
  return self
end

-- topLapTimes = { missionId, trackName, entries = { { name, model, lapTimeMs } } }, fastest first.
function TopLapTimesStore:saveTopLapTimes(topLapTimes)
  self.entriesByMissionId[topLapTimes.missionId] = topLapTimes.entries or {}
end

-- The track's entries, fastest first, or nil when the track has no laps yet.
function TopLapTimesStore:findEntries(missionId)
  return self.entriesByMissionId[missionId]
end

-- The track's server lap record (its fastest entry), or nil.
function TopLapTimesStore:findRecord(missionId)
  local entries = self.entriesByMissionId[missionId]
  return entries and entries[1] or nil
end

function TopLapTimesStore:clear()
  self.entriesByMissionId = {}
end

return TopLapTimesStore
