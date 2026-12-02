-- VRacerMP client: what the race info app shows, top left (B-2, Vracer look B-16). Pure.
-- Input is RaceSession:getHudData() and the track's server lap record; every text is built
-- here, not in JavaScript. The app shows the place large, then label / value rows.

local timeFormat = require("vracerMP/shared/timeFormat")

local M = {}

local HIDDEN = { visible = false }

-- "st", "nd", "rd" or "th": 1st, 2nd, 3rd, 4th ... 11th, 12th, 13th ... 21st, 22nd, 23rd.
local function getOrdinalSuffix(place)
  local lastTwoDigits = place % 100
  local lastDigit = place % 10
  if lastTwoDigits >= 11 and lastTwoDigits <= 13 then return "th" end
  if lastDigit == 1 then return "st" end
  if lastDigit == 2 then return "nd" end
  if lastDigit == 3 then return "rd" end
  return "th"
end

local function getOrdinalPlace(place)
  if type(place) ~= "number" then return "-" end
  return place .. getOrdinalSuffix(place)
end

-- { number = "2", suffix = "nd" }; the app sets the suffix small and raised.
local function buildPlace(place)
  if type(place) ~= "number" then return { number = "-", suffix = "" } end
  return { number = tostring(place), suffix = getOrdinalSuffix(place) }
end

local function buildRow(label, ms)
  return { label = label, value = timeFormat.formatDisplayTime(ms) }
end

-- The record row shows the time in green and who set it; none when the track has no record.
local function buildServerRecordRow(lapRecord)
  if not lapRecord then return nil end
  local row = buildRow("Server record", lapRecord.lapTimeMs)
  row.isRecord = true
  row.detail = tostring(lapRecord.name)
  return row
end

-- Only once the server gave us penalties.
local function buildPenaltyRow(penaltyMs)
  if not penaltyMs or penaltyMs <= 0 then return nil end
  return { label = "Penalty", value = timeFormat.formatSignedDifference(penaltyMs, "+"), isPenalty = true }
end

local function appendIfPresent(rows, row)
  if row then table.insert(rows, row) end
end

local function buildRows(hud, lapRecord)
  local rows = {
    buildRow("Total time", hud.raceTimeMs),
    buildRow("Current lap", hud.currentLapMs),
    buildRow("Best lap", hud.bestLapMs),
  }
  appendIfPresent(rows, buildServerRecordRow(lapRecord))
  appendIfPresent(rows, buildPenaltyRow(hud.penaltyMs))
  return rows
end

-- "Finished 2nd" or "DNF (retired)", once we are out of the race.
local function getFinishText(finishInfo)
  if not finishInfo then return nil end
  if finishInfo.status == "dnf" then return "DNF (" .. tostring(finishInfo.dnfReason) .. ")" end
  return "Finished " .. getOrdinalPlace(finishInfo.position)
end

-- hud: RaceSession:getHudData(). lapRecord: { name, lapTimeMs } or nil.
local function build(hud, lapRecord)
  if not hud then return HIDDEN end
  return {
    visible = true,
    place = buildPlace(hud.position),
    rows = buildRows(hud, lapRecord),
    finishText = getFinishText(hud.finishInfo),
  }
end

M.build = build
M.getOrdinalPlace = getOrdinalPlace
M.HIDDEN = HIDDEN

return M
