-- VRacerMP client: the drag strips of the loaded map (B-21, edge: BeamNG 0.41 drag code).
-- A strip is levels/<level>/dragstrips/<strip>.dragSettings.json, read by BeamNG itself.

local dragRanking = require("vracerMP/shared/dragRanking")

local M = {}

local logTag = "vracerMP.drag"
-- Where players join: a circle behind the start line that just reaches it.
local JOIN_AREA_BEHIND_LINE = 15
local JOIN_AREA_RADIUS = 18

local function translate(text)
  if type(text) ~= "string" or text == "" then return nil end
  if core_locales and core_locales.translate then return core_locales.translate(text, text) end
  return text
end

local function getStripId(stripData)
  return stripData._fnWithoutExt or stripData.id
end

local function isUsable(stripData)
  return getStripId(stripData) ~= nil and stripData.strip ~= nil and stripData.strip.lanes ~= nil
end

-- BeamNG's data for every strip of the map. A game update may change this code, and a problem
-- here must not stop the rest of VRacerMP: then there are simply no strips.
local function loadStripDataList()
  if not gameplay_drag_core or not gameplay_drag_core.getDragDataForLevel then return {} end
  local loaded, stripDataList = pcall(gameplay_drag_core.getDragDataForLevel, getCurrentLevelIdentifier())
  if loaded then return stripDataList or {} end
  log('W', logTag, "could not read the map's drag strips: " .. tostring(stripDataList))
  return {}
end

-- BeamNG's own data of one strip, to run a race on it.
local function findStripData(stripId)
  for _, stripData in ipairs(loadStripDataList()) do
    if isUsable(stripData) and getStripId(stripData) == stripId then return stripData end
  end
  return nil
end

-- The middle of all lanes at their "stage" or "endLine" waypoint, as { x, y, z }; nil without any.
local function findMiddleOfLanes(lanes, waypointName)
  local sum, count = { x = 0, y = 0, z = 0 }, 0
  for _, lane in ipairs(lanes) do
    local waypoint = lane.waypoints and lane.waypoints[waypointName]
    local position = waypoint and waypoint.transform and waypoint.transform.position
    if position then
      sum.x, sum.y, sum.z = sum.x + position.x, sum.y + position.y, sum.z + position.z
      count = count + 1
    end
  end
  if count == 0 then return nil end
  return { x = sum.x / count, y = sum.y / count, z = sum.z / count }
end

local function buildJoinArea(startLine, finishLine)
  local dx, dy, dz = finishLine.x - startLine.x, finishLine.y - startLine.y, finishLine.z - startLine.z
  local length = math.max(math.sqrt(dx * dx + dy * dy + dz * dz), 1)
  local back = JOIN_AREA_BEHIND_LINE / length
  return { x = startLine.x - dx * back, y = startLine.y - dy * back, z = startLine.z - dz * back,
    radius = JOIN_AREA_RADIUS }
end

local function buildLaneNames(lanes)
  local names = {}
  for index, lane in ipairs(lanes) do names[index] = translate(lane.longName) or ("lane " .. index) end
  return names
end

-- Our view of a strip: { stripId, level, name, rankingId, laneNames, startLine, finishLine,
-- startArea }, or nil when it lacks what a race needs.
local function buildStrip(stripData, level)
  local lanes = stripData.strip.lanes
  local startLine, finishLine = findMiddleOfLanes(lanes, "stage"), findMiddleOfLanes(lanes, "endLine")
  if not startLine or not finishLine then return nil end
  local stripId = getStripId(stripData)
  return {
    stripId = stripId,
    level = level,
    name = translate(stripData.strip.name) or stripId,
    rankingId = dragRanking.getRankingId(level, stripId),
    laneNames = buildLaneNames(lanes),
    startLine = startLine,
    finishLine = finishLine,
    startArea = buildJoinArea(startLine, finishLine),
  }
end

local function loadStrips()
  local level = getCurrentLevelIdentifier()
  local strips = {}
  for _, stripData in ipairs(loadStripDataList()) do
    local strip = isUsable(stripData) and buildStrip(stripData, level) or nil
    if strip then table.insert(strips, strip) end
  end
  return strips
end

-- What the server needs to know about each strip.
local function serializeForServer(strips)
  local serialized = {}
  for index, strip in ipairs(strips) do
    serialized[index] = { stripId = strip.stripId, level = strip.level, name = strip.name, laneCount = #strip.laneNames }
  end
  return serialized
end

M.findStripData = findStripData
M.loadStrips = loadStrips
M.serializeForServer = serializeForServer

return M
