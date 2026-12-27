-- VRacerMP client: builds what the panel shows at a drag strip (B-21). Pure.
-- Situations, first that fits: our turn, waiting in the queue, just ran, only here.

local StripStore = require("vracerMP/drag/stripStore")
local dragText = require("vracerMP/ui/dragText")
local placeText = require("vracerMP/ui/placeText")

local M = {}

local HIDDEN = { visible = false }

local button = {
  raceSomeone = { action = "dragRaceSomeone", text = "Race someone", kind = "primary" },
  raceAgain = { action = "dragRaceSomeone", text = "Race again", kind = "primary" },
  runAlone = { action = "dragRunAlone", text = "Run alone", kind = "secondary" },
  startAlone = { action = "dragStartAlone", text = "Start race", kind = "go" },
  leave = { action = "dragLeave", text = "Leave", kind = "secondary" },
  close = { action = "dragCloseLastRun", text = "Close", kind = "secondary" },
}

-- Rows -----------------------------------------------------------------------------------

local function hasPlayer(players, playerId)
  for _, player in ipairs(players) do
    if player.playerId == playerId then return true end
  end
  return false
end

-- { first, link, second }: "Ana vs Bob", "Ana alone", "Ana needs an opponent".
local function describeRun(players, needsOpponent)
  local first, second = players[1], players[2]
  if second then return { first = first.name, link = "vs", second = second.name } end
  return { first = first.name, link = needsOpponent and "needs an opponent" or "alone" }
end

local function buildQueueRows(queue, myPlayerId)
  local rows = {}
  for index, run in ipairs(queue) do
    local row = describeRun(run.players, run.needsOpponent)
    row.number = index
    row.isMe = hasPlayer(run.players, myPlayerId)
    rows[index] = row
  end
  return rows
end

local function buildTopTimeRows(entries, myName)
  local rows = {}
  for index, entry in ipairs(entries or {}) do
    rows[index] = {
      place = index,
      name = tostring(entry.name),
      model = tostring(entry.model),
      time = dragText.formatTime(entry.lapTimeMs),
      isRecord = index == 1,
      isMe = myName ~= nil and entry.name == myName,
    }
  end
  return rows
end

-- Situations ------------------------------------------------------------------------------
-- Each returns { headline = { text, clock?, isGreen? }?, statusText?, buttons, isCompact? }.

local function findOpponent(drivers, myPlayerId)
  for _, driver in ipairs(drivers) do
    if driver.playerId ~= myPlayerId then return driver end
  end
  return nil
end

local function describeOpponent(opponent)
  if not opponent then return "Running alone." end
  local text = "Against " .. opponent.name .. "."
  if opponent.isStaged then text = text .. " " .. opponent.name .. " is ready." end
  return text
end

local function getLaneText(strip, lane)
  return (strip.laneNames[lane] or ("lane " .. tostring(lane))):lower()
end

local function buildMyTurn(input, driver)
  return {
    headline = {
      text = "Stage in the " .. getLaneText(input.strip, driver.lane),
      clock = dragText.formatClock(input.state.secondsToStage),
      isGreen = true,
    },
    statusText = describeOpponent(findOpponent(input.state.runNow.drivers, driver.playerId)),
    buttons = { button.leave },
    isCompact = true,
  }
end

local function buildWaitingForOpponent(input)
  local isAloneInQueue = #input.state.queue == 1
  local secondsToRunAlone = input.state.secondsToRunAlone
  return {
    headline = { text = "Waiting for an opponent", clock = secondsToRunAlone and dragText.formatClock(secondsToRunAlone) },
    statusText = secondsToRunAlone and "You run alone when the time is up." or nil,
    buttons = isAloneInQueue and { button.leave, button.startAlone } or { button.leave },
  }
end

-- The first player of a run gets lane 1.
local function buildNext(input, run)
  local myLane = run.players[1].playerId == input.me.playerId and 1 or 2
  local opponent = findOpponent(run.players, input.me.playerId)
  return {
    headline = { text = "You are next", isGreen = true },
    statusText = "In the " .. getLaneText(input.strip, myLane) .. ", "
      .. (opponent and ("against " .. opponent.name) or "alone") .. ".",
    buttons = { button.leave },
    isCompact = true,
  }
end

local function buildQueued(input, place, run)
  if run.needsOpponent and place == 1 then return buildWaitingForOpponent(input) end
  if place == 1 then return buildNext(input, run) end
  local ordinal = placeText.buildPlace(place)
  return {
    headline = { text = ordinal.number .. ordinal.suffix .. " in line" },
    buttons = { button.leave },
  }
end

local function describeBest(driver)
  if driver.bestTimeMs <= 0 then return "You have no time here yet." end
  local ordinal = placeText.buildPlace(driver.bestPlace)
  return string.format("Your best here: %s (%s%s).", dragText.formatTime(driver.bestTimeMs), ordinal.number, ordinal.suffix)
end

local function buildAfterRun(input)
  local driver = input.lastRun.driver
  local isDisqualified = driver.disqualifiedReason ~= ""
  local time = driver.timeMs > 0 and dragText.formatTime(driver.timeMs) or nil
  return {
    headline = { text = isDisqualified and dragText.getDisqualifiedText(driver.disqualifiedReason) or "Your time", clock = time },
    statusText = (isDisqualified and "This run does not count. " or "") .. describeBest(driver),
    buttons = { button.close, button.runAlone, button.raceAgain },
    isCompact = true,
  }
end

local function buildArrived(input)
  local buttons = { button.runAlone, button.raceSomeone }
  if input.isPractising then
    return {
      headline = { text = "Practice run" },
      statusText = "This time is not saved for the rankings. Join to set one that counts.",
      buttons = buttons,
    }
  end
  local isFree = not (input.state and (input.state.runNow or #input.state.queue > 0))
  return { statusText = isFree and "The strip is free." or nil, buttons = buttons }
end

local function buildSituation(input)
  local myPlayerId = input.me.playerId
  local driver = StripStore.findDriver(input.state, myPlayerId)
  if driver then return input.state.runNow.isStaging and buildMyTurn(input, driver) or nil end
  local place, run = StripStore.findQueuedRun(input.state, myPlayerId)
  if place then return buildQueued(input, place, run) end
  if input.lastRun then return buildAfterRun(input) end
  return buildArrived(input)
end

-- The panel -------------------------------------------------------------------------------

-- input = { strip (stripCatalog), state (StripStore) or nil, me = { playerId, name },
--           topTimes (fastest first) or nil, lastRun (DragController) or nil, isPractising }
-- Hidden while we are running. Empty lists reach the app as {}, so each has its has* flag.
local function build(input)
  local situation = buildSituation(input)
  if not situation then return HIDDEN end
  local state = input.state or { queue = {} }
  local isMyTurn = StripStore.findDriver(input.state, input.me.playerId) ~= nil
  local isBusy = not isMyTurn and not input.lastRun
  local queueRows = isBusy and buildQueueRows(state.queue, input.me.playerId) or {}
  local topTimes = not situation.isCompact and buildTopTimeRows(input.topTimes, input.me.name) or {}
  return {
    visible = true,
    stripName = input.strip.name,
    headline = situation.headline,
    statusText = situation.statusText,
    buttons = situation.buttons,
    runNow = isBusy and state.runNow and describeRun(state.runNow.drivers, false) or nil,
    hasQueue = #queueRows > 0,
    queue = queueRows,
    showsTopTimes = not situation.isCompact,
    hasTopTimes = #topTimes > 0,
    topTimes = topTimes,
  }
end

M.build = build
M.HIDDEN = HIDDEN

return M
