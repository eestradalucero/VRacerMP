-- VRacerMP client: class FinishBanner, the "FINISHED 1st" or "DNF" banner shown when our race
-- ends (B-19). Pure. The banner app animates it (pop in, stay, fade out); this class only
-- decides what shows and for how long, so the results can wait until it is gone.

local placeText = require("vracerMP/ui/placeText")

local FinishBanner = {}
FinishBanner.__index = FinishBanner

-- Must match the app's animation: 0.2 s pop in, 3 s stay, 0.8 s fade out.
FinishBanner.DISPLAY_SECONDS = 4.0

local HIDDEN = { visible = false }

function FinishBanner.new()
  local self = setmetatable({}, FinishBanner)
  self.view = nil
  self.secondsLeft = nil
  self.showCount = 0 -- the app restarts its animation when this changes
  return self
end

-- view = { title, place?, isDnf?, isTitleGreen?, subtitle = { text, isGreen }? }
function FinishBanner:show(view)
  self.showCount = self.showCount + 1
  view.visible = true
  view.animationKey = self.showCount
  self.view = view
  self.secondsLeft = FinishBanner.DISPLAY_SECONDS
end

-- "FINISHED" and the place, e.g. 2 -> { number = "2", suffix = "nd" }.
function FinishBanner:showFinish(place)
  self:show({ isDnf = false, title = "Finished", place = placeText.buildPlace(place) })
end

function FinishBanner:showDnf()
  self:show({ isDnf = true, title = "DNF" })
end

-- racerFinished payload: { status = "finished" | "dnf", position }.
function FinishBanner:showForFinish(finishInfo)
  if finishInfo.status == "finished" then
    self:showFinish(finishInfo.position)
  else
    self:showDnf()
  end
end

function FinishBanner:clear()
  self.view = nil
  self.secondsLeft = nil
end

function FinishBanner:isShowing()
  return self.view ~= nil
end

function FinishBanner:update(dt)
  if not self.secondsLeft then return end
  self.secondsLeft = self.secondsLeft - dt
  if self.secondsLeft <= 0 then self:clear() end
end

-- What the banner app shows.
function FinishBanner:getView()
  return self.view or HIDDEN
end

return FinishBanner
