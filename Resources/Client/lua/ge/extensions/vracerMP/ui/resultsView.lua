-- VRacerMP client: builds what the results app shows (FIN-5, B-6, B-7). Pure.
-- Input is the raceResults payload, the same shape as the results JSON (requirements §6).

local timeFormat = require("vracerMP/shared/timeFormat")

local M = {}

local HIDDEN = { visible = false }

local function getStatusText(racer)
  if racer.status == "dnf" then return "DNF " .. tostring(racer.dnfReason or "") end
  if racer.status == "finished" then return "Finished" end
  return tostring(racer.status)
end

-- "+2:28.000", or "" without penalties.
local function getPenaltyText(penaltyMs)
  if not penaltyMs or penaltyMs <= 0 then return "" end
  return timeFormat.formatSignedDifference(penaltyMs, "+")
end

-- The quickest best lap among all racers, or nil when nobody completed a lap.
local function findFastestLapMs(racers)
  local fastest = nil
  for _, racer in ipairs(racers) do
    local bestLapMs = (racer.raceStats or {}).bestLapTime
    if type(bestLapMs) == "number" and (not fastest or bestLapMs < fastest) then fastest = bestLapMs end
  end
  return fastest
end

local function buildRow(racer, myPlayerId, fastestLapMs)
  local stats = racer.raceStats or {}
  local isFinished = racer.status == "finished"
  return {
    position = tostring(racer.position or "-"),
    name = racer.name,
    rawTime = isFinished and timeFormat.formatDisplayTime(stats.rawTime or stats.totalTime) or "-",
    penaltyTime = getPenaltyText(stats.penaltyTime),
    totalTime = isFinished and timeFormat.formatDisplayTime(stats.totalTime) or "-",
    gapToWinner = (isFinished and stats.gapToWinner and stats.gapToWinner > 0)
      and timeFormat.formatSignedDifference(stats.gapToWinner, "+") or "",
    bestLap = timeFormat.formatDisplayTime(stats.bestLapTime),
    hasFastestLap = fastestLapMs ~= nil and stats.bestLapTime == fastestLapMs, -- shown green (B-16)
    status = getStatusText(racer),
    isFinished = isFinished,
    isMe = racer.id == myPlayerId,
  }
end

local function getTitle(results)
  local track = results.raceTrack or {}
  local laps = results.laps or 0
  return string.format("%s · %d %s", track.name or "", laps, laps == 1 and "lap" or "laps")
end

local function getCloseText(secondsUntilClose)
  if not secondsUntilClose then return nil end
  return string.format("Closes in %d s", math.ceil(secondsUntilClose))
end

-- myPlayerId: our row is highlighted. secondsUntilClose: shown while the results auto-close.
local function build(results, myPlayerId, secondsUntilClose)
  if not results then return HIDDEN end
  local racers = results.racers or {}
  local fastestLapMs = findFastestLapMs(racers)
  local rows = {}
  for index, racer in ipairs(racers) do
    rows[index] = buildRow(racer, myPlayerId, fastestLapMs)
  end
  return { visible = true, title = getTitle(results), rows = rows, closeText = getCloseText(secondsUntilClose) }
end

M.build = build
M.HIDDEN = HIDDEN

return M
