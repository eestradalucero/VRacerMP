-- VRacerMP client: how drag times, clocks and disqualifications are written (B-21). Pure.

local M = {}

local MS_PER_SECOND = 1000
local SECONDS_PER_MINUTE = 60

-- BeamNG's reasons are its text keys; the ending tells which one.
local disqualifiedTexts = {
  { ending = "jumping", text = "False start" },
  { ending = "outOfLane", text = "Out of lane" },
}

-- 11324 -> "11.324".
local function formatTime(timeMs)
  return string.format("%.3f", timeMs / MS_PER_SECOND)
end

-- 72.4 -> "1:13": whole seconds left, so the clock reaches 0:00 only when the time is up.
local function formatClock(seconds)
  local wholeSeconds = math.ceil(seconds or 0)
  local minutes = math.floor(wholeSeconds / SECONDS_PER_MINUTE)
  return string.format("%d:%02d", minutes, wholeSeconds - minutes * SECONDS_PER_MINUTE)
end

-- Any other reason (no finish, reset, crash) is a DNF, as in races.
local function getDisqualifiedText(reason)
  for _, known in ipairs(disqualifiedTexts) do
    if reason:sub(-#known.ending) == known.ending then return known.text end
  end
  return "DNF"
end

M.formatTime = formatTime
M.formatClock = formatClock
M.getDisqualifiedText = getDisqualifiedText

return M
