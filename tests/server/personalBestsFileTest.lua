-- PersonalBestsFile (B-18) writes a real file in a temporary folder. The JSON reader is
-- faked: it gives back the table whose JSON was written last.

local t = require("tests/testRunner")
local PersonalBestsFile = require("vracerMP/records/personalBestsFile")
local jsonEncoder = require("vracerMP/shared/jsonEncoder")

local PATH = os.tmpname()

local function writeText(text)
  local file = assert(io.open(PATH, "w"))
  file:write(text)
  file:close()
end

local function readText()
  local file = io.open(PATH, "r")
  if not file then return nil end
  local text = file:read("*a")
  file:close()
  return text
end

local savedTables = {}
local function fakeDecode(text)
  local decoded = savedTables[text]
  if not decoded then error("not JSON") end
  return decoded
end

local SAVE_DATA = { version = 1, nextLapNumber = 3, tracks = { a = { trackName = "A",
  bests = { ["beammp:1"] = { name = "Ana", model = "etk800", lapTimeMs = 60000, lapNumber = 1 } } } } }

t.test("no file yet: nothing to load", function()
  os.remove(PATH)
  t.assertNil(PersonalBestsFile.new(PATH, fakeDecode):readRanking())
end)

t.test("saves readable JSON and loads it back", function()
  local file = PersonalBestsFile.new(PATH, fakeDecode)
  t.assertTrue(file:writeRanking(SAVE_DATA))
  local text = readText()
  t.assertEquals(text, jsonEncoder.encodePretty(SAVE_DATA))
  t.assertContains(text, '"beammp:1"')
  savedTables[text] = SAVE_DATA
  t.assertEquals(PersonalBestsFile.new(PATH, fakeDecode):readRanking().tracks.a.trackName, "A")
end)

t.test("a damaged file is never saved over", function()
  writeText("{ broken")
  local file = PersonalBestsFile.new(PATH, fakeDecode)
  t.assertNil(file:readRanking())
  t.assertEquals(file:writeRanking(SAVE_DATA), false)
  t.assertEquals(readText(), "{ broken", "the file stays as it was")
end)

os.remove(PATH)
return t.runAll("personalBestsFile")
