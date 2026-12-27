-- VRacerMP client: class PracticeWatcher, notices BeamNG's own practice runs (B-21): driving up
-- to the line without joining starts the tree for us alone. The player is told that such a
-- time does not count for the rankings. Pure: the engine is passed in.

local PracticeWatcher = {}
PracticeWatcher.__index = PracticeWatcher

local NOTICE = "Practice run: this time is not saved for the rankings"

function PracticeWatcher.new(engine, showNotice)
  local self = setmetatable({}, PracticeWatcher)
  self.engine = engine
  self.showNotice = showNotice
  self.practiceRun = nil
  return self
end

-- BeamNG makes a new racer for each practice run, so every run gets its notice once.
function PracticeWatcher:update()
  local practiceRun = self.engine.findPracticeRun()
  if practiceRun and practiceRun ~= self.practiceRun then self.showNotice(NOTICE) end
  self.practiceRun = practiceRun
end

function PracticeWatcher:isPractising()
  return self.practiceRun ~= nil
end

return PracticeWatcher
