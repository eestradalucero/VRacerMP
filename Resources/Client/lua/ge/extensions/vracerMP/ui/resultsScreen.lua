-- VRacerMP client: class ResultsScreen, when the results app shows the last race's results
-- (FIN-5, B-6, B-19). Pure.
--   open:  shown by itself at the end of a race; closes with the Close button, the results
--          key, or after 30 s. While held back (the finish banner is still up) it waits, and
--          its 30 s have not started.
--   peek:  while the results key is held down with the results closed; hides on release.

local resultsView = require("vracerMP/ui/resultsView")

local ResultsScreen = {}
ResultsScreen.__index = ResultsScreen

ResultsScreen.AUTO_CLOSE_SECONDS = 30 -- B-6

local mode = { open = "open", peek = "peek" }

function ResultsScreen.new()
  local self = setmetatable({}, ResultsScreen)
  self.lastResults = nil
  self.mode = nil
  self.secondsUntilClose = nil
  return self
end

-- The results of a race that just ended: kept for peeking, and opened.
function ResultsScreen:open(results)
  self.lastResults = results
  self.mode = mode.open
  self.secondsUntilClose = ResultsScreen.AUTO_CLOSE_SECONDS
end

function ResultsScreen:close()
  self.mode = nil
  self.secondsUntilClose = nil
end

-- Forgets the last results too (the map was left).
function ResultsScreen:clear()
  self:close()
  self.lastResults = nil
end

function ResultsScreen:isOpen()
  return self.mode == mode.open
end

-- The results key went down: closes the results when they are up, else shows the last ones
-- until the key is released.
function ResultsScreen:pressKey()
  if self.mode then
    self:close()
  elseif self.lastResults then
    self.mode = mode.peek
  end
end

function ResultsScreen:releaseKey()
  if self.mode == mode.peek then self:close() end
end

local function isShown(self, isHeldBack)
  return self.mode == mode.peek or (self.mode == mode.open and not isHeldBack)
end

-- isHeldBack: the opened results wait (the finish banner is up, B-19).
function ResultsScreen:update(dt, isHeldBack)
  if self.mode ~= mode.open or isHeldBack then return end
  self.secondsUntilClose = self.secondsUntilClose - dt
  if self.secondsUntilClose <= 0 then self:close() end
end

-- What the results app shows; a peek has no "Closes in" text.
function ResultsScreen:getView(myPlayerId, isHeldBack)
  if not isShown(self, isHeldBack) then return resultsView.HIDDEN end
  local secondsUntilClose = self.mode == mode.open and self.secondsUntilClose or nil
  return resultsView.build(self.lastResults, myPlayerId, secondsUntilClose)
end

return ResultsScreen
