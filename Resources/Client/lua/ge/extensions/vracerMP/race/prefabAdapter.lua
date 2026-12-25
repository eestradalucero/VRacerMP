-- VRacerMP client: the only file that touches BeamNG's scene for race-only prefabs (B-11).
-- Spawns them the way BeamNG's own time trials do (flowgraph "Spawn Prefab" node, bCDDL:
-- called, never copied). Everything here lives in the running game only: nothing is written
-- to the level files.

local M = {}

local VEHICLE_CLASS = "BeamNGVehicle"
local ORIGIN = "0 0 0"
local NO_ROTATION = "0 0 1 0"
local UNIT_SCALE = "1 1 1"
local USE_GLOBAL_TRANSLATION = true

-- A plain text search works for both prefab formats (.prefab.json and the older .prefab).
local function containsVehicle(path)
  local text = readFile(path)
  return text ~= nil and text:find(VEHICLE_CLASS, 1, true) ~= nil
end

-- Returns true when the prefab was spawned.
local function spawn(name, path)
  local spawned, prefab = pcall(spawnPrefab, name, path, ORIGIN, NO_ROTATION, UNIT_SCALE, USE_GLOBAL_TRANSLATION)
  if not spawned or not prefab then return false end
  prefab.canSave = false -- skipped even if someone saves the level in the World Editor
  return true
end

local function tellWorldEditor(prefab)
  if editor and editor.onRemoveSceneTreeObjects then editor.onRemoveSceneTreeObjects({ prefab:getId() }) end
end

-- Returns true when a prefab with that name existed and was deleted.
local function remove(name)
  local prefab = scenetree.findObject(name)
  if not prefab then return false end
  tellWorldEditor(prefab)
  prefab:delete()
  return true
end

-- Cars only hit (or stop hitting) spawned objects once collision is rebuilt.
local function reloadCollision()
  be:reloadCollision()
end

M.containsVehicle = containsVehicle
M.spawn = spawn
M.remove = remove
M.reloadCollision = reloadCollision

return M
