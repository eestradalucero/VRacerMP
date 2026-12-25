-- VRacerMP client: finds the race tracks of the loaded level (edge: game file system).
-- Tracks are time-trial missions: /gameplay/missions/<level>/timeTrial/<mission>/ (TRK-1, TRK-4).

local TrackInfo = require("vracerMP/tracks/trackInfo")

local M = {}

local logTag = "vracerMP.tracks"
local MISSIONS_ROOT = "/gameplay/missions/"
local TIME_TRIAL_FOLDER = "/timeTrial/"
local PREVIEW_FILE_NAMES = { "/preview.jpg", "/preview.png", "/preview.jpeg" } -- as BeamNG looks for them
-- Race-only prefabs (B-11), as BeamNG's time trials load them. Our races always run forward,
-- so the reverse prefab is never used.
local PREFAB_FILE_NAMES = {
  { "/mainPrefab.prefab.json", "/mainPrefab.prefab" },
  { "/forwardPrefab.prefab.json", "/forwardPrefab.prefab" },
}

local function findTimeTrialInfoFiles()
  local infoFiles = {}
  for _, path in ipairs(FS:findFiles(MISSIONS_ROOT, "info.json", -1, true, false) or {}) do
    if path:lower():find(TIME_TRIAL_FOLDER:lower(), 1, true) then
      table.insert(infoFiles, path)
    end
  end
  return infoFiles
end

local function isForLevel(info, levelName)
  local trigger = info.startTrigger or {}
  return type(trigger.level) == "string" and trigger.level:lower() == levelName:lower()
end

-- Mission titles and descriptions are often translation keys ("missions.<level>...title");
-- plain text comes back unchanged.
local function translate(text)
  if type(text) ~= "string" or text == "" then return nil end
  if core_locales and core_locales.translate then return core_locales.translate(text, text) end
  return text
end

local function findFirstExistingFile(missionFolder, fileNames)
  for _, fileName in ipairs(fileNames) do
    if FS:fileExists(missionFolder .. fileName) then return missionFolder .. fileName end
  end
  return nil
end

local function findPrefabPaths(missionFolder)
  local paths = {}
  for _, fileNames in ipairs(PREFAB_FILE_NAMES) do
    local path = findFirstExistingFile(missionFolder, fileNames)
    if path then table.insert(paths, path) end
  end
  return paths
end

local function readMissionExtras(missionFolder, info)
  return {
    title = translate(info.name),
    description = translate(info.description),
    previewPath = findFirstExistingFile(missionFolder, PREVIEW_FILE_NAMES),
    prefabPaths = findPrefabPaths(missionFolder),
  }
end

local function loadTrack(infoPath, levelName)
  local info = jsonReadFile(infoPath)
  if not info or info.missionType ~= "timeTrial" or not isForLevel(info, levelName) then return nil end
  local missionFolder = infoPath:match("^(.*)/info%.json$")
  local raceData = jsonReadFile(missionFolder .. "/race.race.json")
  if not raceData then return nil end
  local track = TrackInfo.fromMissionFiles(missionFolder, info, raceData, readMissionExtras(missionFolder, info))
  if not track:isRaceable() then
    log('W', logTag, "skipping " .. track.missionId .. ": branching, no pathnodes or no start position")
    return nil
  end
  return track
end

-- Returns the list of TrackInfo for `levelName`, sorted by name.
local function loadTracksForLevel(levelName)
  local tracks = {}
  if not levelName then return tracks end
  for _, infoPath in ipairs(findTimeTrialInfoFiles()) do
    local track = loadTrack(infoPath, levelName)
    if track then table.insert(tracks, track) end
  end
  table.sort(tracks, function(a, b) return a.name < b.name end)
  log('I', logTag, "found " .. #tracks .. " race tracks for " .. levelName)
  return tracks
end

local function findTrackById(tracks, missionId)
  for _, track in ipairs(tracks) do
    if track.missionId == missionId then return track end
  end
  return nil
end

M.loadTracksForLevel = loadTracksForLevel
M.findTrackById = findTrackById

return M
