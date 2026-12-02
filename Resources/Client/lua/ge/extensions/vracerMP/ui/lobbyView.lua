-- VRacerMP client: builds what the lobby app shows (REG-1 .. REG-6). Pure.

local LobbyStore = require("vracerMP/lobby/lobbyStore")
local timeFormat = require("vracerMP/shared/timeFormat")

local M = {}

local HIDDEN = { visible = false }

local function buildRacerRows(lobby, myPlayerId)
  local rows = {}
  for index, racer in ipairs(lobby.racers or {}) do
    rows[index] = {
      position = index,
      name = racer.name,
      isOwner = racer.id == lobby.ownerId,
      isMe = racer.id == myPlayerId,
    }
  end
  return rows
end

local function getStatusText(lobby)
  if not lobby then return "No race yet. Register to create one." end
  if lobby.state ~= "registering" then return "Race in progress" end
  return "Waiting for the owner to start"
end

-- 0 means no limit (B-5).
local function getDnfTimeoutText(seconds)
  if seconds == nil then return nil end
  if seconds == 0 then return "No limit" end
  return tostring(seconds) .. " s"
end

-- The track's server lap record (B-8): { time = "01'24\".120", holder = "Ana · etk800" }, or nil
-- when the track has none yet. The app shows the time in green on a plate (B-16).
local function buildServerRecord(record)
  if not record then return nil end
  return {
    time = timeFormat.formatDisplayTime(record.lapTimeMs),
    holder = tostring(record.name) .. " · " .. tostring(record.model),
  }
end

-- "Track 2 of 4 here" when several tracks share the start area (B-13), else nil.
local function getTrackChoiceText(trackChoice)
  if not trackChoice or trackChoice.count < 2 then return nil end
  return string.format("Track %d of %d here", trackChoice.index, trackChoice.count)
end

-- track: TrackInfo of the start area (or of our race). lobby: its lobby, or nil.
-- lapRecord: the track's server lap record, or nil.
-- trackChoice: { index, count } at a start area (B-13), nil once we are in a race.
local function build(track, lobby, myPlayerId, lapRecord, trackChoice)
  if not track then return HIDDEN end
  local isRegistrationOpen = lobby == nil or lobby.state == "registering"
  local isRegistered = LobbyStore.isPlayerRegistered(lobby, myPlayerId)
  local isOwner = LobbyStore.isPlayerOwner(lobby, myPlayerId)
  return {
    visible = true,
    trackName = track.name,
    trackDescription = track.description, -- B-13: from the mission, nil when it has none
    trackPreviewPath = track.previewPath,
    trackChoiceText = getTrackChoiceText(trackChoice),
    canChooseTrack = getTrackChoiceText(trackChoice) ~= nil,
    statusText = getStatusText(lobby),
    hasRace = lobby ~= nil,
    isRegistrationOpen = isRegistrationOpen,
    isRegistered = isRegistered,
    isOwner = isOwner,
    canRegister = isRegistrationOpen and not isRegistered,
    canEditSettings = isRegistrationOpen and isOwner,
    isClosedTrack = track.closed,
    laps = lobby and lobby.laps or track.defaultLaps,
    dnfTimeoutText = getDnfTimeoutText(lobby and lobby.dnfTimeoutSeconds),
    serverRecord = buildServerRecord(lapRecord),
    ownerText = lobby and lobby.serverOwned and "Run by the server" or nil, -- created by command (B-4)
    racers = buildRacerRows(lobby or {}, myPlayerId),
  }
end

M.build = build
M.HIDDEN = HIDDEN

return M
