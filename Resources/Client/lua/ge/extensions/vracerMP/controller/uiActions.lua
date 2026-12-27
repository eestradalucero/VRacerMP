-- VRacerMP client: what each UI button does (UI -> Lua, architecture §6.1).
-- The apps call vracerMP_main.handleUiAction({ action = "...", ... }).

local protocol = require("vracerMP/shared/protocol")
local clientNetwork = require("vracerMP/network/clientNetwork")
local playerVehicle = require("vracerMP/race/playerVehicle")

local M = {}

local logTag = "vracerMP.ui"
local toServer = protocol.toServer

local function register(controller)
  local track = controller.panelTrack
  if not track then return end
  clientNetwork.send(toServer.register, { track = track:serializeForServer(), vehicle = playerVehicle.getDescription() })
end

local function unregister(controller)
  local lobby = controller.panelLobby
  if lobby then clientNetwork.send(toServer.unregister, { raceId = lobby.raceId }) end
end

-- Retire from the race we are in: the server makes us DNF (FIN-8).
local function retire(controller)
  local session = controller.session
  if session then clientNetwork.send(toServer.unregister, { raceId = session.raceId }) end
end

local function startRace(controller)
  local lobby = controller.panelLobby
  if lobby then clientNetwork.send(toServer.startRace, { raceId = lobby.raceId }) end
end

-- Steps a race setting, never below `lowest`; nothing is sent when it would not change.
-- The server validates the new value and broadcasts the updated lobby.
local function sendSettingChange(controller, settingName, delta, lowest)
  local lobby = controller.panelLobby
  if not lobby or type(delta) ~= "number" then return end
  local current = lobby[settingName]
  if type(current) ~= "number" then return end
  local newValue = math.max(current + delta, lowest)
  if newValue == current then return end
  clientNetwork.send(toServer.configure, { raceId = lobby.raceId, [settingName] = newValue })
end

local LOWEST_LAPS = 1
local NO_DNF_LIMIT = 0 -- B-5

local function changeLaps(controller, action)
  sendSettingChange(controller, "laps", action.delta, LOWEST_LAPS)
end

-- Stepping below the lowest time reaches 0 = no limit (B-5).
local function changeDnfTimeout(controller, action)
  sendSettingChange(controller, "dnfTimeoutSeconds", action.delta, NO_DNF_LIMIT)
end

-- The lobby's arrows at a start area shared by several tracks (B-13).
local function chooseTrack(controller, action)
  controller:chooseTrack(action.delta)
end

local function closeResults(controller)
  controller:closeResults()
end

-- The bindable results key (B-19), from core/input/actions/vracerMP.json.
local function resultsKeyDown(controller)
  controller:pressResultsKey()
end

local function resultsKeyUp(controller)
  controller:releaseResultsKey()
end

-- The panel at a drag strip (B-21).
local function dragRaceSomeone(controller)
  controller.dragController:joinQueue(true)
end

local function dragRunAlone(controller)
  controller.dragController:joinQueue(false)
end

local function dragStartAlone(controller)
  controller.dragController:startAlone()
end

local function dragLeave(controller)
  controller.dragController:leaveQueue()
end

local function dragCloseLastRun(controller)
  controller.dragController:closeLastRun()
end

-- An app appeared and wants the current state.
local function refresh(controller)
  controller:resendUi()
end

local handlers = {
  register = register,
  unregister = unregister,
  startRace = startRace,
  retire = retire,
  changeLaps = changeLaps,
  changeDnfTimeout = changeDnfTimeout,
  chooseTrack = chooseTrack,
  closeResults = closeResults,
  resultsKeyDown = resultsKeyDown,
  resultsKeyUp = resultsKeyUp,
  dragRaceSomeone = dragRaceSomeone,
  dragRunAlone = dragRunAlone,
  dragStartAlone = dragStartAlone,
  dragLeave = dragLeave,
  dragCloseLastRun = dragCloseLastRun,
  refresh = refresh,
}

local function handle(controller, action)
  local handler = type(action) == "table" and handlers[action.action] or nil
  if not handler then
    log('W', logTag, "unknown UI action " .. tostring(type(action) == "table" and action.action or action))
    return
  end
  handler(controller, action)
end

M.handle = handle

return M
