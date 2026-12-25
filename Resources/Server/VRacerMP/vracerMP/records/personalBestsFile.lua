-- VRacerMP server: class PersonalBestsFile, saves the personal bests in one JSON file (B-18).
-- Edge: the only file that reads or writes files.
--
-- Hosts run plugins in a sandbox (AssettoHosting, 2026-12-17): the plugin's top folder and
-- .lua files are read-only, so saves go in data/, a folder with no code that ships in the zip
-- with README.json in it (a running plugin may not be able to create it). Uploading a new
-- plugin version replaces that folder, so an update starts the ranking again.

local jsonEncoder = require("vracerMP/shared/jsonEncoder")
local log = require("vracerMP/util/serverLog").log

local PersonalBestsFile = {}
PersonalBestsFile.__index = PersonalBestsFile

local logTag = "vracerMP.ranking"
local DEFAULT_PATH = "Resources/Server/VRacerMP/data/personalBests.json"

-- path: tests use their own; decodeJson: BeamMP's Util.JsonDecode unless a test passes one.
function PersonalBestsFile.new(path, decodeJson)
  local self = setmetatable({}, PersonalBestsFile)
  self.path = path or DEFAULT_PATH
  self.decodeJson = decodeJson or Util.JsonDecode
  self.canSave = true
  return self
end

local function readText(path)
  local file = io.open(path, "r")
  if not file then return nil end
  local text = file:read("*a")
  file:close()
  return text
end

-- A file we cannot read is kept as it is: saving would replace the ranking it holds.
local function stopSavingOverDamagedFile(self, reason)
  self.canSave = false
  log('E', logTag, "cannot read " .. self.path .. " (" .. reason .. "); the ranking starts empty"
    .. " and will NOT be saved, so the file stays as it is. Fix or remove it, then restart.")
end

-- The saved data, or nil when there is no file yet (or it cannot be read).
function PersonalBestsFile:readRanking()
  local text = readText(self.path)
  if not text then
    log('I', logTag, "no saved ranking yet (" .. self.path .. ")")
    return nil
  end
  local decoded, data = pcall(self.decodeJson, text)
  if not decoded or type(data) ~= "table" then
    stopSavingOverDamagedFile(self, "not valid JSON")
    return nil
  end
  log('I', logTag, "loaded the saved ranking from " .. self.path)
  return data
end

-- saveData: PersonalBests:toSaveData(). Returns true when written.
function PersonalBestsFile:writeRanking(saveData)
  if not self.canSave then return false end
  local file, openError = io.open(self.path, "w")
  if not file then
    log('E', logTag, "cannot save the ranking: " .. tostring(openError))
    return false
  end
  file:write(jsonEncoder.encodePretty(saveData))
  file:close()
  return true
end

return PersonalBestsFile
