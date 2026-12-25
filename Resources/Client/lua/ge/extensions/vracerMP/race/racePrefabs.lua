-- VRacerMP client: class RacePrefabs, the race-only prefabs of the track we are in (B-11).
--
-- Only this client sees them: they appear when we register for a race on a track that has
-- them, and go away when we unregister, retire, finish, or the race ends or is cancelled.
-- Prefabs with vehicles are refused: BeamMP would sync those vehicles as ours.
-- Pure: BeamNG's scene is reached through the prefab adapter.

local RacePrefabs = {}
RacePrefabs.__index = RacePrefabs

local logTag = "vracerMP.prefabs"
local NAME_PREFIX = "vracerMP_racePrefab_"

-- prefabAdapter: { containsVehicle(path), spawn(name, path), remove(name), reloadCollision() }
function RacePrefabs.new(prefabAdapter)
  local self = setmetatable({}, RacePrefabs)
  self.adapter = prefabAdapter
  self.missionId = nil -- the track whose prefabs are handled, even if it has none
  self.spawnedNames = {}
  return self
end

local function spawnPrefab(self, path)
  if self.adapter.containsVehicle(path) then
    log('W', logTag, "refused " .. path .. ": race prefabs cannot contain vehicles")
    return
  end
  local name = NAME_PREFIX .. (#self.spawnedNames + 1)
  if self.adapter.spawn(name, path) then
    table.insert(self.spawnedNames, name)
    log('I', logTag, "spawned " .. path)
  else
    log('E', logTag, "could not spawn " .. path)
  end
end

local function spawnForTrack(self, track)
  self.missionId = track.missionId
  for _, path in ipairs(track.prefabPaths or {}) do
    spawnPrefab(self, path)
  end
  if #self.spawnedNames > 0 then self.adapter.reloadCollision() end
end

function RacePrefabs:removeAll()
  self.missionId = nil
  if #self.spawnedNames == 0 then return end
  for _, name in ipairs(self.spawnedNames) do
    self.adapter.remove(name)
  end
  self.spawnedNames = {}
  self.adapter.reloadCollision()
  log('I', logTag, "removed the race prefabs")
end

-- track: the TrackInfo of the race we are in, or nil when we are in none. Safe to call every
-- frame: only a change of track spawns or removes anything.
function RacePrefabs:showForTrack(track)
  local missionId = track and track.missionId
  if missionId == self.missionId then return end
  self:removeAll()
  if track then spawnForTrack(self, track) end
end

-- A Lua reload (Ctrl+L) forgets what we spawned but leaves it in the world: delete it by name.
function RacePrefabs:removeLeftovers()
  local removedCount = 0
  while self.adapter.remove(NAME_PREFIX .. (removedCount + 1)) do
    removedCount = removedCount + 1
  end
  if removedCount > 0 then
    self.adapter.reloadCollision()
    log('I', logTag, "removed " .. removedCount .. " race prefabs left from before a reload")
  end
end

return RacePrefabs
