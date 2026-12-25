-- VRacerMP client: how a race place is written, shared by the apps that show one. Pure.

local M = {}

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

-- { number = "2", suffix = "nd" }; the apps set the suffix small and raised.
local function buildPlace(place)
  if type(place) ~= "number" then return { number = "-", suffix = "" } end
  return { number = tostring(place), suffix = getOrdinalSuffix(place) }
end

M.getOrdinalSuffix = getOrdinalSuffix
M.buildPlace = buildPlace

return M
