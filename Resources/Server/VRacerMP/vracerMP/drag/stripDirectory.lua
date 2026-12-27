-- VRacerMP server: class StripDirectory, the drag strips of the current map (B-21).
-- Like the race tracks, strips live in the map's files on the clients: each client reports them
-- when it joins, and the server keeps them in memory.

local dragRanking = require("vracerMP/shared/dragRanking")

local StripDirectory = {}
StripDirectory.__index = StripDirectory

local MAX_STRIPS_PER_REPORT = 50
local MAX_TEXT_LENGTH = 100
local LANES_FOR_A_DUEL = 2

function StripDirectory.new()
  local self = setmetatable({}, StripDirectory)
  self.stripsById = {}
  return self
end

local function isShortText(value)
  return type(value) == "string" and value ~= "" and #value <= MAX_TEXT_LENGTH
end

-- { stripId, name, laneCount, rankingId } from what a client sent, or nil when it cannot hold a duel.
local function readStrip(stripData)
  if type(stripData) ~= "table" or not isShortText(stripData.stripId) then return nil end
  local laneCount = tonumber(stripData.laneCount)
  if not laneCount or laneCount < LANES_FOR_A_DUEL then return nil end
  return {
    stripId = stripData.stripId,
    name = isShortText(stripData.name) and stripData.name or stripData.stripId,
    laneCount = math.floor(laneCount),
    rankingId = dragRanking.getRankingId(isShortText(stripData.level) and stripData.level or nil, stripData.stripId),
  }
end

-- stripDataList: what a client sent; unusable entries are skipped. Older clients send none.
function StripDirectory:reportStrips(stripDataList)
  if type(stripDataList) ~= "table" then return end
  local readCount = 0
  for _, stripData in pairs(stripDataList) do
    readCount = readCount + 1
    if readCount > MAX_STRIPS_PER_REPORT then return end
    local strip = readStrip(stripData)
    if strip then self.stripsById[strip.stripId] = strip end
  end
end

function StripDirectory:getStrip(stripId)
  return self.stripsById[stripId]
end

-- Every known strip, sorted by name.
function StripDirectory:getAllStrips()
  local strips = {}
  for _, strip in pairs(self.stripsById) do table.insert(strips, strip) end
  table.sort(strips, function(a, b) return a.name:lower() < b.name:lower() end)
  return strips
end

local function findStripsMatching(strips, searchText)
  local found = {}
  for _, strip in ipairs(strips) do
    if strip.stripId:lower():find(searchText, 1, true) or strip.name:lower():find(searchText, 1, true) then
      table.insert(found, strip)
    end
  end
  return found
end

local function listStripNames(strips)
  local names = {}
  for index, strip in ipairs(strips) do names[index] = strip.name end
  return table.concat(names, ", ")
end

-- Finds a strip by part of its id or name; no text means the map's only strip.
-- Returns the strip, or nil and a message.
function StripDirectory:findStrip(text)
  local strips = self:getAllStrips()
  if #strips == 0 then return nil, "No drag strips known: this map has none, or nobody has joined yet" end
  local found = text and findStripsMatching(strips, text:lower()) or strips
  if #found == 1 then return found[1] end
  if #found == 0 then return nil, "No drag strip matches \"" .. text .. "\". Strips: " .. listStripNames(strips) end
  return nil, "Name the drag strip: " .. listStripNames(found)
end

return StripDirectory
