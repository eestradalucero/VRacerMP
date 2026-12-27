-- VRacerMP server: payloads for drag racing (B-21). Documented in docs/protocol.md.

local jsonEncoder = require("vracerMP/shared/jsonEncoder")
local disqualification = require("vracerMP/drag/disqualification")
local StripQueue = require("vracerMP/drag/stripQueue")

local M = {}

local MS_PER_SECOND = 1000

local function convertAll(list, convertOne)
  local converted = {}
  for index, item in ipairs(list) do converted[index] = convertOne(item) end
  return jsonEncoder.markAsArray(converted)
end

-- The run ---------------------------------------------------------------------------

local function buildDriver(driver)
  return { playerId = driver.playerId, name = driver.name, lane = driver.lane }
end

local function buildDuelCalled(duel)
  return { duelId = duel.duelId, stripId = duel.strip.stripId, drivers = convertAll(duel.drivers, buildDriver) }
end

local function buildStageLights(duel, driver, prestageLight, stageLight)
  return { duelId = duel.duelId, playerId = driver.playerId, prestageLight = prestageLight, stageLight = stageLight }
end

local function buildTreeStart(duel, treeDelaySeconds)
  return { duelId = duel.duelId, treeDelaySeconds = treeDelaySeconds }
end

local function buildDisqualified(duel, driver)
  return { duelId = duel.duelId, playerId = driver.playerId, reason = driver.disqualifiedReason }
end

local function toMilliseconds(seconds)
  return math.floor(seconds * MS_PER_SECOND + 0.5)
end

-- driver.ranking = { isPersonalBest, bestTimeMs?, bestPlace? } (DuelCoordinator), 0 = none.
local function buildDriverResult(driver)
  local ranking = driver.ranking or {}
  return {
    playerId = driver.playerId,
    name = driver.name,
    lane = driver.lane,
    carName = driver.carName or "",
    disqualifiedReason = driver.disqualifiedReason or "",
    timers = driver.run and driver.run.timers or {},
    timeMs = driver.run and toMilliseconds(driver.run.elapsedTime) or 0,
    isPersonalBest = ranking.isPersonalBest == true,
    bestTimeMs = ranking.bestTimeMs or 0,
    bestPlace = ranking.bestPlace or 0,
  }
end

local function buildResult(duel)
  local winner = duel:getWinner()
  return {
    duelId = duel.duelId,
    winnerPlayerId = winner and winner.playerId or jsonEncoder.null,
    drivers = convertAll(duel.drivers, buildDriverResult),
  }
end

local function buildCancelled(duel)
  return { duelId = duel.duelId }
end

-- "Ana 12.345 s (reaction 0.512)", or "Ana: false start".
local function describeDriver(driver)
  if driver.disqualifiedReason then
    return driver.name .. ": " .. disqualification.getChatText(driver.disqualifiedReason)
  end
  return string.format("%s %.3f s (reaction %.3f)", driver.name, driver.run.elapsedTime, driver.run.reactionTime)
end

-- For the server log.
local function describeResult(duel)
  local descriptions = {}
  for index, driver in ipairs(duel.drivers) do descriptions[index] = describeDriver(driver) end
  local winner = duel:getWinner()
  return string.format("%s: %s%s", duel.strip.name, table.concat(descriptions, " | "),
    winner and (", " .. winner.name .. " wins") or "")
end

-- The strip -------------------------------------------------------------------------

local function buildRunningDriver(driver)
  return { playerId = driver.playerId, name = driver.name, lane = driver.lane, isStaged = driver.isStaged }
end

local function buildRunNow(duel, nowMs)
  return {
    duelId = duel.duelId,
    isStaging = duel:isStaging(),
    stagingMsLeft = duel:getStagingMsLeft(nowMs),
    drivers = convertAll(duel.drivers, buildRunningDriver),
  }
end

local function buildQueuedPlayer(entry)
  return { playerId = entry.playerId, name = entry.name }
end

local function buildQueuedRun(run)
  return { players = convertAll(run, buildQueuedPlayer), needsOpponent = not StripQueue.isRunReady(run) }
end

-- duel: the run on the strip, or nil. waitMsLeft: until the only player waiting for an opponent
-- runs alone, or nil.
local function buildStripUpdated(strip, duel, queue, waitMsLeft, nowMs)
  return {
    stripId = strip.stripId,
    runNow = duel and buildRunNow(duel, nowMs) or jsonEncoder.null,
    queue = convertAll(queue:getRuns(), buildQueuedRun),
    waitMsLeft = waitMsLeft or jsonEncoder.null,
  }
end

M.buildDuelCalled = buildDuelCalled
M.buildStageLights = buildStageLights
M.buildTreeStart = buildTreeStart
M.buildDisqualified = buildDisqualified
M.buildResult = buildResult
M.buildCancelled = buildCancelled
M.buildStripUpdated = buildStripUpdated
M.describeResult = describeResult

return M
