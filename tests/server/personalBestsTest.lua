local t = require("tests/testRunner")
local PersonalBests = require("vracerMP/records/personalBests")

local TRACK_A = "level/timeTrial/a"

-- Players have a BeamMP account id unless `beammpId` is false (a guest).
local function newLap(lapTimeMs, name, model, missionId, beammpId)
  if beammpId == nil then beammpId = "id-" .. name end
  return { missionId = missionId or TRACK_A, trackName = "A", lapTimeMs = lapTimeMs, name = name,
    model = model or "etk800", beammpId = beammpId or nil, setAt = "2026-12-17T20:00:00Z" }
end

local function newGuestLap(lapTimeMs, name)
  return newLap(lapTimeMs, name, nil, nil, false)
end

local function getNames(bests, missionId)
  local names = {}
  for index, entry in ipairs(bests:getTrack(missionId or TRACK_A).entries) do names[index] = entry.name end
  return table.concat(names, ",")
end

local function getPlace(bests, lap)
  local _, place = bests:recordLap(lap)
  return place
end

t.test("laps are ranked fastest first and the place is returned", function()
  local bests = PersonalBests.new()
  t.assertEquals(getPlace(bests, newLap(60000, "Ana")), 1)
  t.assertEquals(getPlace(bests, newLap(61000, "Bo")), 2)
  t.assertEquals(getPlace(bests, newLap(59000, "Cy", "pickup")), 1)
  t.assertEquals(getNames(bests), "Cy,Ana,Bo")
  t.assertEquals(bests:getTrackRecord(TRACK_A).model, "pickup")
end)

t.test("one entry per player: only their personal best", function()
  local bests = PersonalBests.new()
  bests:recordLap(newLap(60000, "Ana"))
  bests:recordLap(newLap(62000, "Bo"))
  local isPersonalBest, place = bests:recordLap(newLap(61000, "Ana"))
  t.assertEquals(isPersonalBest, false, "slower than her own best")
  t.assertNil(place)
  t.assertEquals(getPlace(bests, newLap(58000, "Bo", "pickup")), 1)
  t.assertEquals(getNames(bests), "Bo,Ana")
  t.assertEquals(bests:getTrackRecord(TRACK_A).model, "pickup", "the car of the better lap")
end)

t.test("an equal time keeps the earlier lap ahead", function()
  local bests = PersonalBests.new()
  bests:recordLap(newLap(60000, "Ana"))
  t.assertEquals(getPlace(bests, newLap(60000, "Bo")), 2)
  t.assertEquals((bests:recordLap(newLap(60000, "Ana"))), false, "an equal own time changes nothing")
  t.assertEquals(getNames(bests), "Ana,Bo")
end)

t.test("everyone's best is kept, but only the top ten is shown", function()
  local bests = PersonalBests.new(3)
  bests:recordLap(newLap(60000, "Ana"))
  bests:recordLap(newLap(61000, "Bo"))
  bests:recordLap(newLap(62000, "Cy"))
  local isPersonalBest, place = bests:recordLap(newLap(63000, "Dee"))
  t.assertTrue(isPersonalBest, "Dee's first lap is her personal best")
  t.assertNil(place, "but it is outside the top three")
  t.assertEquals(getNames(bests), "Ana,Bo,Cy")
  t.assertEquals(getPlace(bests, newLap(60500, "Dee")), 2)
  t.assertEquals(getNames(bests), "Ana,Dee,Bo")
end)

t.test("each track has its own ranking", function()
  local bests = PersonalBests.new()
  bests:recordLap(newLap(59000, "Bo"))
  bests:recordLap(newLap(90000, "Ana", "etk800", "level/timeTrial/b"))
  t.assertEquals(#bests:getAllTracks(), 2)
  t.assertNil(bests:getTrack("level/timeTrial/c"))
end)

t.test("account holders are matched by account id, so a rename keeps their best", function()
  local bests = PersonalBests.new()
  bests:recordLap(newLap(60000, "Ana", nil, nil, "acc-1"))
  t.assertEquals((bests:recordLap(newLap(61000, "Ana2", nil, nil, "acc-1"))), false, "same account, slower")
  bests:recordLap(newLap(59000, "Ana2", nil, nil, "acc-1"))
  t.assertEquals(getNames(bests), "Ana2", "one entry, under the latest name")
end)

t.test("guests are ranked by name but never saved", function()
  local bests = PersonalBests.new()
  local _, _, isSaved = bests:recordLap(newGuestLap(58000, "Guest123"))
  t.assertEquals(isSaved, false)
  local _, _, accountIsSaved = bests:recordLap(newLap(60000, "Ana"))
  t.assertTrue(accountIsSaved)
  t.assertEquals(getNames(bests), "Guest123,Ana")
  local reloaded = PersonalBests.fromSaveData(bests:toSaveData())
  t.assertEquals(getNames(reloaded), "Ana", "the guest is gone after a restart")
end)

t.test("the saved data brings back every best, with the tie order", function()
  local bests = PersonalBests.new()
  bests:recordLap(newLap(60000, "Ana"))
  bests:recordLap(newLap(60000, "Bo"))
  bests:recordLap(newLap(90000, "Cy", "pickup", "level/timeTrial/b"))
  local reloaded = PersonalBests.fromSaveData(bests:toSaveData())
  t.assertEquals(getNames(reloaded), "Ana,Bo")
  t.assertEquals(reloaded:getTrackRecord("level/timeTrial/b").model, "pickup")
  t.assertEquals(getPlace(reloaded, newLap(60000, "Dee")), 3, "a later equal time still goes behind")
  t.assertEquals(reloaded:getTrack(TRACK_A).trackName, "A")
end)

t.test("damaged saved data is skipped, never fatal", function()
  t.assertEquals(#PersonalBests.fromSaveData(nil):getAllTracks(), 0)
  t.assertEquals(#PersonalBests.fromSaveData("text"):getAllTracks(), 0)
  local reloaded = PersonalBests.fromSaveData({ tracks = {
    [TRACK_A] = { trackName = "A", bests = { ["beammp:1"] = { name = "Ana", lapTimeMs = 60000 },
      ["beammp:2"] = { name = "Bo" }, ["beammp:3"] = "broken" } },
    ["level/timeTrial/b"] = "broken",
  } })
  t.assertEquals(getNames(reloaded), "Ana")
  t.assertEquals(reloaded:getTrackRecord(TRACK_A).model, "unknown")
end)

return t.runAll("personalBests")
