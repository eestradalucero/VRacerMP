-- VRacerMP server: the testing command for drag racing alone (B-21): fake drivers that join a
-- strip's queue. One waits for you as an opponent; two race each other while you watch.

local M = {}

local ACTION_FAKE, ACTION_CANCEL = "fake", "cancel"
local RED_LIGHT_WORD = "red"
local DEFAULT_FAKE_SECONDS = 14
local MIN_FAKE_SECONDS, MAX_FAKE_SECONDS = 4, 50
local MAX_FAKE_DRIVERS = 10

local function fail(message)
  return false, { message }
end

-- --time 12.5 or --time red; nothing means the default time. Returns the run, or nil and a message.
local function readFakeRun(text)
  if text == nil then return { elapsedTime = DEFAULT_FAKE_SECONDS } end
  if text:lower() == RED_LIGHT_WORD then return { elapsedTime = DEFAULT_FAKE_SECONDS, jumpsTheStart = true } end
  local seconds = tonumber(text)
  if not seconds or seconds < MIN_FAKE_SECONDS or seconds > MAX_FAKE_SECONDS then
    return nil, string.format("--time needs %d-%d seconds, or red", MIN_FAKE_SECONDS, MAX_FAKE_SECONDS)
  end
  return { elapsedTime = seconds }
end

local function readDriverCount(text)
  local count = tonumber(text or 1)
  if not count or count < 1 or count > MAX_FAKE_DRIVERS then return nil end
  return math.floor(count)
end

local function addFakeDrivers(context, command)
  local count = readDriverCount(command.arguments[2])
  if not count then return fail("How many fake drivers? 1-" .. MAX_FAKE_DRIVERS) end
  local strip, stripError = context.stripDirectory:findStrip(command.options.strip)
  if not strip then return fail(stripError) end
  local fakeRun, timeError = readFakeRun(command.options.time)
  if not fakeRun then return fail(timeError) end
  local wantsOpponent = command.options.alone == nil
  for _ = 1, count do context.stripCoordinator:addFakeDriver(strip, fakeRun, wantsOpponent) end
  return true, { string.format("Fake drivers in the queue of %s: %d more", strip.name, count) }
end

local function cancelEverything(context)
  return true, { "Queues emptied, drag races cancelled: " .. context.stripCoordinator:clearAll() }
end

-- drag fake [count] [--strip S] [--time S | red] [--alone], or drag cancel
local function runDrag(context, command)
  local action = (command.arguments[1] or ""):lower()
  if action == ACTION_FAKE then return addFakeDrivers(context, command) end
  if action == ACTION_CANCEL then return cancelEverything(context) end
  return fail("Use drag fake or drag cancel")
end

M.runDrag = runDrag

return M
