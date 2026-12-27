-- VRacerMP client: where the car is around the drag strips (B-21). Pure: plain positions.

local M = {}

local WATCH_DISTANCE = 100 -- from the strip, start to finish: close enough to see the lights

local function getSquaredDistance(a, b)
  local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
  return dx * dx + dy * dy + dz * dz
end

-- The strip whose join area contains the position, or nil.
local function findStripToJoin(position, strips)
  for _, strip in ipairs(strips) do
    local area = strip.startArea
    if getSquaredDistance(position, area) <= area.radius * area.radius then return strip end
  end
  return nil
end

local function findClosestPointOnStrip(position, strip)
  local from, to = strip.startLine, strip.finishLine
  local dx, dy, dz = to.x - from.x, to.y - from.y, to.z - from.z
  local squaredLength = dx * dx + dy * dy + dz * dz
  if squaredLength == 0 then return from end
  local along = ((position.x - from.x) * dx + (position.y - from.y) * dy + (position.z - from.z) * dz) / squaredLength
  along = math.max(0, math.min(1, along))
  return { x = from.x + dx * along, y = from.y + dy * along, z = from.z + dz * along }
end

-- Whether a race on the strip can be watched from the position.
local function isNearStrip(position, strip)
  return getSquaredDistance(position, findClosestPointOnStrip(position, strip)) <= WATCH_DISTANCE * WATCH_DISTANCE
end

M.findStripToJoin = findStripToJoin
M.isNearStrip = isNearStrip

return M
