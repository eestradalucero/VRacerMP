local t = require("tests/testRunner")
local TopLapTimes = require("vracerMP/records/topLapTimes")

local TRACK_A = "level/timeTrial/a"

local function newLap(lapTimeMs, name, model, missionId)
  return { missionId = missionId or TRACK_A, trackName = "A", lapTimeMs = lapTimeMs, name = name, model = model or "etk800" }
end

local function getNames(topLapTimes, missionId)
  local names = {}
  for index, entry in ipairs(topLapTimes:getTrack(missionId or TRACK_A).entries) do names[index] = entry.name end
  return table.concat(names, ",")
end

t.test("laps are kept fastest first and the place is returned", function()
  local top = TopLapTimes.new()
  t.assertEquals(top:recordLap(newLap(60000, "Ana")), 1)
  t.assertEquals(top:recordLap(newLap(61000, "Bo")), 2)
  t.assertEquals(top:recordLap(newLap(59000, "Cy", "pickup")), 1)
  t.assertEquals(getNames(top), "Cy,Ana,Bo")
  t.assertEquals(top:getTrackRecord(TRACK_A).model, "pickup")
end)

t.test("one entry per player: only their best lap", function()
  local top = TopLapTimes.new()
  top:recordLap(newLap(60000, "Ana"))
  top:recordLap(newLap(62000, "Bo"))
  t.assertNil(top:recordLap(newLap(61000, "Ana")), "slower than her own best")
  t.assertEquals(top:recordLap(newLap(58000, "Bo", "pickup")), 1)
  t.assertEquals(getNames(top), "Bo,Ana")
  t.assertEquals(top:getTrackRecord(TRACK_A).model, "pickup", "the car of the better lap")
end)

t.test("an equal time keeps the earlier lap ahead", function()
  local top = TopLapTimes.new()
  top:recordLap(newLap(60000, "Ana"))
  t.assertEquals(top:recordLap(newLap(60000, "Bo")), 2)
  t.assertNil(top:recordLap(newLap(60000, "Ana")), "an equal own time changes nothing")
  t.assertEquals(getNames(top), "Ana,Bo")
end)

t.test("only the best laps are kept; a slower one does not enter", function()
  local top = TopLapTimes.new(3)
  top:recordLap(newLap(60000, "Ana"))
  top:recordLap(newLap(61000, "Bo"))
  top:recordLap(newLap(62000, "Cy"))
  t.assertNil(top:recordLap(newLap(63000, "Dee")))
  t.assertEquals(top:recordLap(newLap(60500, "Dee")), 2)
  t.assertEquals(getNames(top), "Ana,Dee,Bo")
end)

t.test("each track has its own top ten", function()
  local top = TopLapTimes.new()
  top:recordLap(newLap(59000, "Bo"))
  top:recordLap(newLap(90000, "Ana", "etk800", "level/timeTrial/b"))
  t.assertEquals(#top:getAllTracks(), 2)
  t.assertNil(top:getTrack("level/timeTrial/c"))
end)

return t.runAll("topLapTimes")
