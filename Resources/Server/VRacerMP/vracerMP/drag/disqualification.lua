-- VRacerMP server: why a driver lost a drag duel (B-21).
-- The reasons are BeamNG's own text keys: the game translates them in its messages and
-- compares them (only `jumping` turns on the red light), so they travel unchanged.

local M = {}

local KEY_PREFIX = "missions.dragRace.gameplay.disqualified."
local MAX_REASON_LENGTH = 100

M.reason = {
  jumping = KEY_PREFIX .. "jumping",
  outOfLane = KEY_PREFIX .. "outOfLane",
  stationaryTooLong = KEY_PREFIX .. "stationaryTooLong",
  crashed = KEY_PREFIX .. "crashed",
  vehicleReset = KEY_PREFIX .. "vehicleReset",
  vehicleRemoved = KEY_PREFIX .. "vehicleRemoved",
  playerLeft = KEY_PREFIX .. "playerLeft",
}

local chatTexts = {
  [M.reason.jumping] = "false start",
  [M.reason.outOfLane] = "left the lane",
  [M.reason.stationaryTooLong] = "did not finish",
  [M.reason.crashed] = "crashed",
  [M.reason.vehicleReset] = "reset the car",
  [M.reason.vehicleRemoved] = "removed the car",
  [M.reason.playerLeft] = "left the server",
}

-- The reason a client sent, or a general one when it is not usable text.
local function readReason(reason)
  if type(reason) ~= "string" or reason == "" or #reason > MAX_REASON_LENGTH then
    return M.reason.stationaryTooLong
  end
  return reason
end

local function getChatText(reason)
  return chatTexts[reason] or "disqualified"
end

M.readReason = readReason
M.getChatText = getChatText

return M
