-- RacePrefabs (B-11) with a fake prefab adapter that remembers the scene.

local t = require("tests/testRunner")
local RacePrefabs = require("vracerMP/race/racePrefabs")

local MAIN = "/gameplay/missions/lvl/timeTrial/001-A/mainPrefab.prefab.json"
local FORWARD = "/gameplay/missions/lvl/timeTrial/001-A/forwardPrefab.prefab"
local WITH_VEHICLE = "/gameplay/missions/lvl/timeTrial/002-B/mainPrefab.prefab.json"
local BROKEN = "/gameplay/missions/lvl/timeTrial/003-C/mainPrefab.prefab.json"

local TRACK_A = { missionId = "lvl/timeTrial/001-A", prefabPaths = { MAIN, FORWARD } }
local TRACK_B = { missionId = "lvl/timeTrial/002-B", prefabPaths = { WITH_VEHICLE } }
local TRACK_C = { missionId = "lvl/timeTrial/003-C", prefabPaths = { BROKEN } }
local TRACK_WITHOUT_PREFABS = { missionId = "lvl/timeTrial/004-D", prefabPaths = {} }

local function newFakeAdapter(objectsInScene)
  local adapter = { scene = objectsInScene or {}, spawnCount = 0, collisionReloads = 0 }
  adapter.containsVehicle = function(path) return path == WITH_VEHICLE end
  adapter.spawn = function(name, path)
    if path == BROKEN then return false end
    adapter.scene[name] = path
    adapter.spawnCount = adapter.spawnCount + 1
    return true
  end
  adapter.remove = function(name)
    if not adapter.scene[name] then return false end
    adapter.scene[name] = nil
    return true
  end
  adapter.reloadCollision = function() adapter.collisionReloads = adapter.collisionReloads + 1 end
  return adapter
end

local function countObjects(scene)
  local count = 0
  for _ in pairs(scene) do count = count + 1 end
  return count
end

t.test("registering spawns every prefab of the track once, then rebuilds collision", function()
  local adapter = newFakeAdapter()
  local prefabs = RacePrefabs.new(adapter)
  prefabs:showForTrack(TRACK_A)
  t.assertEquals(adapter.scene.vracerMP_racePrefab_1, MAIN)
  t.assertEquals(adapter.scene.vracerMP_racePrefab_2, FORWARD)
  t.assertEquals(adapter.collisionReloads, 1)
  prefabs:showForTrack(TRACK_A) -- every frame while registered
  t.assertEquals(adapter.spawnCount, 2, "not spawned again")
end)

t.test("leaving the race removes them and rebuilds collision", function()
  local adapter = newFakeAdapter()
  local prefabs = RacePrefabs.new(adapter)
  prefabs:showForTrack(TRACK_A)
  prefabs:showForTrack(nil)
  t.assertEquals(countObjects(adapter.scene), 0)
  t.assertEquals(adapter.collisionReloads, 2)
  prefabs:showForTrack(nil)
  t.assertEquals(adapter.collisionReloads, 2, "nothing to do the next frame")
end)

t.test("registering on another track swaps the prefabs", function()
  local adapter = newFakeAdapter()
  local prefabs = RacePrefabs.new(adapter)
  prefabs:showForTrack(TRACK_A)
  prefabs:showForTrack(TRACK_WITHOUT_PREFABS)
  t.assertEquals(countObjects(adapter.scene), 0)
  t.assertEquals(prefabs.missionId, TRACK_WITHOUT_PREFABS.missionId)
end)

t.test("a prefab with vehicles is refused, and not retried every frame", function()
  local adapter = newFakeAdapter()
  local prefabs = RacePrefabs.new(adapter)
  prefabs:showForTrack(TRACK_B)
  prefabs:showForTrack(TRACK_B)
  t.assertEquals(adapter.spawnCount, 0)
  t.assertEquals(adapter.collisionReloads, 0, "nothing spawned, no collision rebuild")
end)

t.test("a prefab that fails to spawn is skipped", function()
  local adapter = newFakeAdapter()
  local prefabs = RacePrefabs.new(adapter)
  prefabs:showForTrack(TRACK_C)
  t.assertEquals(countObjects(adapter.scene), 0)
  prefabs:showForTrack(nil)
  t.assertEquals(adapter.collisionReloads, 0)
end)

t.test("prefabs left in the world by a Lua reload are removed by name", function()
  local adapter = newFakeAdapter({ vracerMP_racePrefab_1 = MAIN, vracerMP_racePrefab_2 = FORWARD, levelProp = "keep" })
  RacePrefabs.new(adapter):removeLeftovers()
  t.assertNil(adapter.scene.vracerMP_racePrefab_1)
  t.assertNil(adapter.scene.vracerMP_racePrefab_2)
  t.assertEquals(adapter.scene.levelProp, "keep", "the level's own objects stay")
  t.assertEquals(adapter.collisionReloads, 1)
  RacePrefabs.new(adapter):removeLeftovers()
  t.assertEquals(adapter.collisionReloads, 1, "no leftovers: no collision rebuild")
end)

return t.runAll("racePrefabs")
