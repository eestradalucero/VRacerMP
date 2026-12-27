-- VRacerMP client: class DragController, drag racing on this PC (B-21): the queue at the strips,
-- the run we drive or watch, and what the panel shows. ClientController owns it.

local protocol = require("vracerMP/shared/protocol")
local clientNetwork = require("vracerMP/network/clientNetwork")
local playerVehicle = require("vracerMP/race/playerVehicle")
local stripCatalog = require("vracerMP/drag/stripCatalog")
local stripArea = require("vracerMP/drag/stripArea")
local StripStore = require("vracerMP/drag/stripStore")
local RunTracker = require("vracerMP/drag/runTracker")
local PracticeWatcher = require("vracerMP/drag/practiceWatcher")
local dragEngineAdapter = require("vracerMP/drag/dragEngineAdapter")
local DuelSession = require("vracerMP/drag/duelSession")
local SpectatorSession = require("vracerMP/drag/spectatorSession")
local dragStripView = require("vracerMP/ui/dragStripView")
local dragBanner = require("vracerMP/ui/dragBanner")

local DragController = {}
DragController.__index = DragController

local logTag = "vracerMP.drag"
local toClient = protocol.toClient
local toServer = protocol.toServer
local POSITION_CHECK_SECONDS = 0.25
local AFTER_RUN_SECONDS = 60 -- how long the panel offers another run

-- showNotice(text): a message on the player's screen. showBanner(view): the finish banner.
function DragController.new(showNotice, showBanner)
  local self = setmetatable({}, DragController)
  self.showNotice = showNotice
  self.showBanner = showBanner
  self.strips = {}
  self.stripStore = StripStore.new()
  self.runTracker = RunTracker.new()
  self.practiceWatcher = PracticeWatcher.new(dragEngineAdapter, showNotice)
  self.session = nil -- DuelSession or SpectatorSession
  self.stripHere = nil -- the strip whose join area we are in
  self.lastRun = nil -- { stripId, driver, isAlone, isWinner, secondsLeft }
  self.secondsUntilPositionCheck = 0
  return self
end

local function closeSession(self)
  if self.session then self.session:close() end
  self.session = nil
end

-- The level unloads, or we leave the server.
function DragController:clear()
  closeSession(self)
  dragEngineAdapter.allowPractice()
  self.strips = {}
  self.stripStore:clear()
  self.runTracker:clear()
  self.stripHere, self.lastRun = nil, nil
end

local function findStrip(self, stripId)
  for _, strip in ipairs(self.strips) do
    if strip.stripId == stripId then return strip end
  end
  return nil
end

-- The map's strips, for the server; read again each time we ask to join it.
function DragController:loadStripsForServer()
  self.strips = stripCatalog.loadStrips()
  return stripCatalog.serializeForServer(self.strips)
end

-- Runs: driving and watching ------------------------------------------------------------

-- BeamNG's drag code is internal and can change with a game update: an error in it must end
-- the run, not leave the strip half started. Returns the session, or nil and why not.
local function openSafely(openSession)
  local opened, session, openError = pcall(openSession)
  if opened then return session, openError end
  log('E', logTag, "BeamNG's drag code failed: " .. tostring(session))
  pcall(dragEngineAdapter.close)
  return nil, "the drag strip did not start"
end

local function isDriver(duel, playerId)
  for _, driver in ipairs(duel.drivers) do
    if driver.playerId == playerId then return true end
  end
  return false
end

local function refuseDuel(duel, reason)
  log('W', logTag, "cannot race duel " .. tostring(duel.duelId) .. ": " .. reason)
  clientNetwork.send(toServer.dragCannotRace, { duelId = duel.duelId, reason = reason })
end

local function startDriving(self, duel)
  closeSession(self)
  self.lastRun = nil
  local stripData = stripCatalog.findStripData(duel.stripId)
  if not stripData then return refuseDuel(duel, "this map has no such drag strip") end
  local session, openError = openSafely(function()
    return DuelSession.open(duel, stripData, clientNetwork.getMyPlayerId(), dragEngineAdapter, clientNetwork.send)
  end)
  if not session then return refuseDuel(duel, openError) end
  self.session = session
  self.showNotice("VRacerMP: your turn at the drag strip")
end

local function startWatching(self, run)
  local stripData = stripCatalog.findStripData(run.duel.stripId)
  local session, openError = nil, "this map has no such drag strip"
  if stripData then
    session, openError = openSafely(function() return SpectatorSession.open(run, stripData, dragEngineAdapter) end)
  end
  if session then
    self.session = session
  else
    self.runTracker:removeRun(run.duel.duelId) -- one try per run
    log('W', logTag, "cannot watch duel " .. tostring(run.duel.duelId) .. ": " .. tostring(openError))
  end
end

local function findRunToWatch(self, position)
  local myPlayerId = clientNetwork.getMyPlayerId()
  for _, run in ipairs(self.runTracker:getStagingRuns()) do
    local strip = findStrip(self, run.duel.stripId)
    if strip and not isDriver(run.duel, myPlayerId) and stripArea.isNearStrip(position, strip) then return run end
  end
  return nil
end

-- Not while racing on a track that passes by the strip.
local function refreshWatching(self, position, isRacing)
  if self.session and self.session.isSpectating then
    local strip = findStrip(self, self.session.stripId)
    if isRacing or not position or not strip or not stripArea.isNearStrip(position, strip) then closeSession(self) end
  elseif not self.session and position and not isRacing then
    local run = findRunToWatch(self, position)
    if run then startWatching(self, run) end
  end
end

-- Server messages -------------------------------------------------------------------------

local function isAboutMySession(self, payload)
  return self.session ~= nil and payload.duelId == self.session.duelId
end

local function handleStripUpdated(self, payload)
  self.stripStore:saveUpdate(payload)
end

local function handleDuelCalled(self, duel)
  self.runTracker:addRun(duel)
  if isDriver(duel, clientNetwork.getMyPlayerId()) then startDriving(self, duel) end
end

local function handleStageLights(self, payload)
  self.runTracker:saveStageLights(payload)
  if isAboutMySession(self, payload) then self.session:showStageLights(payload) end
end

local function handleTreeStart(self, payload)
  self.runTracker:markStarted(payload.duelId)
  if isAboutMySession(self, payload) then self.session:startTree(payload) end
end

local function handleDisqualified(self, payload)
  if isAboutMySession(self, payload) then self.session:applyDisqualification(payload) end
end

local function rememberMyRun(self, result)
  local myPlayerId = clientNetwork.getMyPlayerId()
  for _, driver in ipairs(result.drivers) do
    if driver.playerId == myPlayerId then
      self.lastRun = {
        stripId = self.session.stripId,
        driver = driver,
        isAlone = #result.drivers == 1,
        isWinner = result.winnerPlayerId == myPlayerId,
        secondsLeft = AFTER_RUN_SECONDS,
      }
      self.showBanner(dragBanner.build(self.lastRun))
    end
  end
end

local function handleResult(self, payload)
  self.runTracker:removeRun(payload.duelId)
  if not isAboutMySession(self, payload) then return end
  self.session:showResult(payload)
  if not self.session.isSpectating then rememberMyRun(self, payload) end
end

local function handleDuelCancelled(self, payload)
  self.runTracker:removeRun(payload.duelId)
  if isAboutMySession(self, payload) then closeSession(self) end
end

local messageHandlers = {
  [toClient.dragStripUpdated] = handleStripUpdated,
  [toClient.dragDuelCalled] = handleDuelCalled,
  [toClient.dragStageLights] = handleStageLights,
  [toClient.dragTreeStart] = handleTreeStart,
  [toClient.dragDisqualified] = handleDisqualified,
  [toClient.dragResult] = handleResult,
  [toClient.dragDuelCancelled] = handleDuelCancelled,
}

function DragController:listenToServer()
  for eventName, handler in pairs(messageHandlers) do
    clientNetwork.listen(eventName, function(payload) handler(self, payload) end)
  end
end

-- Buttons -------------------------------------------------------------------------------

-- After a run the panel joins the same strip again from anywhere.
function DragController:joinQueue(wantsOpponent)
  local stripId = self.lastRun and self.lastRun.stripId or self.stripHere and self.stripHere.stripId
  if not stripId then return end
  clientNetwork.send(toServer.dragJoinQueue, { stripId = stripId, wantsOpponent = wantsOpponent == true })
  self.lastRun = nil
end

function DragController:leaveQueue()
  clientNetwork.send(toServer.dragLeaveQueue, {})
end

function DragController:startAlone()
  clientNetwork.send(toServer.dragStartAlone, {})
end

function DragController:closeLastRun()
  self.lastRun = nil
end

-- Every frame ---------------------------------------------------------------------------

local function updateSession(self, dtReal)
  if not self.session then return end
  self.session:update(dtReal)
  if self.session:isOver() then closeSession(self) end
end

local function updateLastRun(self, dtReal)
  if not self.lastRun then return end
  self.lastRun.secondsLeft = self.lastRun.secondsLeft - dtReal
  if self.lastRun.secondsLeft <= 0 then self.lastRun = nil end
end

-- While we wait in a queue, the start line must not start BeamNG's practice.
local function refreshPracticeBlock(self)
  if self.session then return end -- a run fills the slot itself
  if self.stripStore:isQueued(clientNetwork.getMyPlayerId()) then
    dragEngineAdapter.blockPractice()
  else
    dragEngineAdapter.allowPractice()
  end
end

local function checkPosition(self, dtReal, isRacing)
  self.secondsUntilPositionCheck = self.secondsUntilPositionCheck - dtReal
  if self.secondsUntilPositionCheck > 0 then return end
  self.secondsUntilPositionCheck = POSITION_CHECK_SECONDS
  local position = #self.strips > 0 and playerVehicle.getPosition() or nil
  self.stripHere = position and not isRacing and stripArea.findStripToJoin(position, self.strips) or nil
  refreshWatching(self, position, isRacing)
  self.practiceWatcher:update()
end

-- isRacing: whether we are in a race on a track.
function DragController:update(dtReal, isRacing)
  self.stripStore:update(dtReal)
  updateSession(self, dtReal)
  updateLastRun(self, dtReal)
  checkPosition(self, dtReal, isRacing)
  refreshPracticeBlock(self)
end

-- What shows ------------------------------------------------------------------------------

-- Whether we race or wait at a strip, or just ran: our panel then goes before the lobby's.
function DragController:isTakingPart()
  return self.lastRun ~= nil or self.stripStore:findStripIdOfPlayer(clientNetwork.getMyPlayerId()) ~= nil
end

local function findStripToShow(self, myPlayerId)
  local myStripId = self.stripStore:findStripIdOfPlayer(myPlayerId) or (self.lastRun and self.lastRun.stripId)
  if myStripId then return findStrip(self, myStripId) end
  return self.stripHere
end

-- findTopTimes(rankingId): the strip's ten best times (TopLapTimesStore). me = { playerId, name }.
function DragController:buildPanelView(me, findTopTimes)
  local strip = findStripToShow(self, me.playerId)
  if not strip then return dragStripView.HIDDEN end
  return dragStripView.build({
    strip = strip,
    state = self.stripStore:findState(strip.stripId),
    me = me,
    topTimes = findTopTimes(strip.rankingId),
    lastRun = self.lastRun,
    isPractising = self.practiceWatcher:isPractising(),
  })
end

-- The join areas to mark, as StartAreaMarkers wants its tracks.
function DragController:getAreasToMark(isRacing)
  local areas = {}
  if isRacing or self:isTakingPart() then return areas end
  for index, strip in ipairs(self.strips) do
    areas[index] = { missionId = strip.rankingId, name = strip.name, startArea = strip.startArea }
  end
  return areas
end

return DragController
