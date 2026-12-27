-- VRacerMP client: fills BeamNG's multiplayer drag slot (B-21, edge: BeamNG 0.41 drag code).
--
-- gameplay/drag/core.lua looks for a global table, `multiplayer_gamemodes_drag_drag`, and asks
-- it how a multiplayer drag race is going; the game ships none. We put ours there only during a
-- run, or while we wait in a queue (then without a race, so the start line does not start
-- BeamNG's practice). The rest of the time the strips work exactly as BeamNG made them.
--
-- Every PC answers that it is the host: it then runs the tree for both lanes by itself, with
-- the random delay our server sent to both. The staging, the start and the result come from
-- our server.

local M = {}

local SLOT_NAME = "multiplayer_gamemodes_drag_drag"

local function doNothing() end

-- duel = { raceId, localPlayerId, localLane, treeDelaySeconds (once known) }: localPlayerId and
-- localLane are nil when we watch; an empty table means no race.
-- onLocalStageLights(lights): BeamNG switched our lane's lights: { prestageLight, stageLight }.
local function buildGamemode(duel, onLocalStageLights)
  local gamemode = {}

  local function getRaceState()
    return duel.raceId and gameplay_drag_core.getRaceState(duel.raceId) or nil
  end

  function gamemode.isMultiplayer() return true end
  function gamemode.shouldSyncState() return true end
  function gamemode.isServerHost() return true end
  function gamemode.getLocalMPPlayerId() return duel.localPlayerId end
  function gamemode.getLocalClientActiveRace() return duel.raceId and { id = duel.raceId } or nil end
  function gamemode.getSynchronizedRandValue() return duel.treeDelaySeconds end
  gamemode.getRaceState = getRaceState
  gamemode.getActiveDragRace = getRaceState

  -- No shared clock: each PC times its own car from its own green light.
  function gamemode.getCountdownStartTime() return nil end
  function gamemode.getRaceStartTime() return nil end

  -- Only our own staging lights matter to others: every PC runs the countdown lights itself.
  function gamemode.syncTreeLightState(_, lane, lightState)
    if lane == duel.localLane and lightState.stageLights then onLocalStageLights(lightState.stageLights) end
  end

  -- "Open" keeps BeamNG from opening its own multiplayer menu at the stage line.
  function gamemode.isMenuOpen() return true end

  for _, unusedMethod in ipairs({ "clearLocalClientActiveRace", "checkTimerDrift", "notifyRaceStart",
    "updateTimerValue", "syncStageLightState", "broadcastRulesUpdate", "openMenu", "setMenuState",
    "setContext", "onDragRaceListChanged", "getMPPlayerIdByMPClientId" }) do
    gamemode[unusedMethod] = doNothing
  end
  return gamemode
end

-- Returns false when another mod (or a later BeamNG) already fills the slot.
local function isFree()
  return _G[SLOT_NAME] == nil or _G[SLOT_NAME] == M.installed
end

local function install(duel, onLocalStageLights)
  M.installed = buildGamemode(duel, onLocalStageLights)
  _G[SLOT_NAME] = M.installed
end

local function isInstalled()
  return M.installed ~= nil and _G[SLOT_NAME] == M.installed
end

local function remove()
  if M.installed and _G[SLOT_NAME] == M.installed then _G[SLOT_NAME] = nil end
  M.installed = nil
end

M.SLOT_NAME = SLOT_NAME
M.isFree = isFree
M.install = install
M.isInstalled = isInstalled
M.remove = remove

return M
