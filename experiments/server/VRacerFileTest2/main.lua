-- VRacerFileTest2: a throwaway BeamMP server plugin (B-18 experiment), separate from VRacerMP.
--
-- VRacerFileTest was accepted by the host, but there it could not create its data folder
-- ("No such file or directory"). This version says why: it reports where the server runs
-- from, what FS.CreateDirectory answers, and it ships with data/README.txt so the data
-- folder exists without having to be created.
-- When loaded it reports what the previous run left (a restart test), then writes a new
-- file and reads it back. Console: `filetest2` runs the checks again.
-- Throwaway code: delete the plugin (and its data folder) once the test is done.

local logTag = "VRacerFileTest2"
local PLUGIN_FOLDER = "Resources/Server/VRacerFileTest2"
local DATA_FOLDER = PLUGIN_FOLDER .. "/data"
local DATA_FILE = DATA_FOLDER .. "/fileTest.json"

local function log(level, tag, ...)
  local parts = {}
  for index, value in ipairs({ ... }) do parts[index] = tostring(value) end
  print("[" .. tag .. "] [" .. level .. "] " .. table.concat(parts, " "))
end

local function describeList(list)
  if type(list) ~= "table" then return tostring(list) end
  local names = {}
  for _, name in pairs(list) do table.insert(names, tostring(name)) end
  table.sort(names)
  return "[" .. table.concat(names, ", ") .. "]"
end

-- Where the server runs from, and whether our own folders are where we expect them.
local function reportWhereWeAre()
  log('I', logTag, "folders here:", describeList(FS.ListDirectories(".")))
  for _, path in ipairs({ "Resources", "Resources/Server", PLUGIN_FOLDER, PLUGIN_FOLDER .. "/main.lua", DATA_FOLDER }) do
    log('I', logTag, "exists " .. path .. ":", FS.Exists(path))
  end
  log('I', logTag, "plugin folder has folders", describeList(FS.ListDirectories(PLUGIN_FOLDER)),
    "and files", describeList(FS.ListFiles(PLUGIN_FOLDER)))
  log('I', logTag, "data folder has files", describeList(FS.ListFiles(DATA_FOLDER)))
end

local function ensureDataFolder()
  if FS.Exists(DATA_FOLDER) then return end
  local created, createError = FS.CreateDirectory(DATA_FOLDER)
  log('I', logTag, "FS.CreateDirectory(" .. DATA_FOLDER .. ") answered:", created, createError)
end

-- The file's text, or nil when there is none.
local function readDataFile()
  local file = io.open(DATA_FILE, "r")
  if not file then return nil end
  local text = file:read("*a")
  file:close()
  return text
end

-- Returns true, or nil and why it failed.
local function writeDataFile(text)
  ensureDataFolder()
  local file, openError = io.open(DATA_FILE, "w")
  if not file then return nil, "cannot open for writing: " .. tostring(openError) end
  file:write(text)
  file:close()
  return true
end

local function buildRecord()
  return Util.JsonEncode({ plugin = logTag, token = "vr" .. os.time() .. math.random(100000, 999999), writtenAt = os.date("!%Y-%m-%dT%H:%M:%SZ") })
end

local function reportPreviousRun()
  local previous = readDataFile()
  if previous then
    log('I', logTag, "restart test: OK, the file from the previous run is still here:", previous)
  else
    log('I', logTag, "restart test: no file from a previous run (first run, or it was removed)")
  end
end

local function runFileTest()
  local record = buildRecord()
  local written, writeError = writeDataFile(record)
  local outcome
  if not written then
    outcome = "FAILED (" .. writeError .. ")"
  elseif readDataFile() == record then
    outcome = "OK, wrote and read back " .. record
  else
    outcome = "WRITTEN, but reading it back gave: " .. tostring(readDataFile())
  end
  local line = "file test (" .. DATA_FILE .. "): " .. outcome
  log('I', logTag, line)
  return line
end

function handleFileTest2ConsoleInput(input)
  if tostring(input):match("^%s*(%S+)") ~= "filetest2" then return nil end
  reportWhereWeAre()
  return runFileTest()
end

MP.RegisterEvent("onConsoleInput", "handleFileTest2ConsoleInput")
log('I', logTag, "loaded")
reportWhereWeAre()
reportPreviousRun()
runFileTest()
