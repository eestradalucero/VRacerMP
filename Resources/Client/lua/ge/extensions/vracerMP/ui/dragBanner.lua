-- VRacerMP client: what the finish banner shows after a drag run (B-21). Pure.
-- "WINNER" or "FINISHED 2nd" over our time; alone, the time itself; "FALSE START" and the like
-- when the run was disqualified. A best time or strip record is named in green.

local dragText = require("vracerMP/ui/dragText")
local placeText = require("vracerMP/ui/placeText")

local M = {}

local STRIP_RECORD_PLACE = 1
local SECOND_PLACE = 2

local function getBestText(driver)
  if not driver.isPersonalBest then return nil end
  return driver.bestPlace == STRIP_RECORD_PLACE and "Strip record" or "Your best"
end

local function buildAlone(time, bestText)
  return { title = time, subtitle = bestText and { text = bestText, isGreen = true } or nil }
end

local function buildAgainstSomeone(time, bestText, isWinner)
  local subtitle = { text = bestText and (time .. " - " .. bestText) or time, isGreen = bestText ~= nil }
  if isWinner then return { title = "Winner", isTitleGreen = true, subtitle = subtitle } end
  return { title = "Finished", place = placeText.buildPlace(SECOND_PLACE), subtitle = subtitle }
end

-- run: DragController's lastRun, { driver (from dragResult), isAlone, isWinner }.
local function build(run)
  local driver = run.driver
  if driver.disqualifiedReason ~= "" then
    return { isDnf = true, title = dragText.getDisqualifiedText(driver.disqualifiedReason) }
  end
  local time, bestText = dragText.formatTime(driver.timeMs), getBestText(driver)
  if run.isAlone then return buildAlone(time, bestText) end
  return buildAgainstSomeone(time, bestText, run.isWinner)
end

M.build = build

return M
