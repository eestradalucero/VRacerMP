-- VRacerMP client: what the laps-and-retire app shows, top right (B-2, Vracer look B-16). Pure.
-- The lap count is large ("2/3", the total smaller); on the last lap the label says
-- "Final lap". The Retire button asks for confirmation in the app itself (FIN-8).

local M = {}

local HIDDEN = { visible = false }
local FINISHED_STATE = "finished" -- RaceSession.state.finished

local function isStillRacing(hud)
  return hud.finishInfo == nil and hud.state ~= FINISHED_STATE
end

local function isOnFinalLap(hud)
  return hud.laps > 1 and hud.currentLap == hud.laps and isStillRacing(hud)
end

-- hud: RaceSession:getHudData().
local function build(hud)
  if not hud then return HIDDEN end
  local isFinalLap = isOnFinalLap(hud)
  return {
    visible = true,
    lapLabel = isFinalLap and "Final lap" or "Lap",
    currentLapText = tostring(hud.currentLap),
    totalLapsText = "/" .. tostring(hud.laps),
    isFinalLap = isFinalLap,
    canRetire = isStillRacing(hud),
  }
end

M.build = build
M.HIDDEN = HIDDEN

return M
