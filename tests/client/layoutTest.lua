-- The VracerMP UI layout (B-20): its file, selecting it on join, and cleaning older layouts.
local t = require("tests/testRunner")
local layoutSelector = require("vracerMP/ui/layoutSelector")
local oldLayoutCleanup = require("vracerMP/ui/oldLayoutCleanup")

local LAYOUT_SOURCE = "Resources/Client/settings/ui_apps/originalLayouts/default/vracermp.uilayout.json"
local INSTALLED_LAYOUTS_FILE = "/settings/vracerMP/installedLayouts.json"
local LAYOUTS = "/settings/ui_apps/layouts/"

local function readText(path)
  local file = assert(io.open(path, "r"))
  local text = file:read("*a")
  file:close()
  return text
end

-- Like BeamNG's core_gamestate: nil keeps the current value.
local function installGameState(state)
  core_gamestate = { state = state, setCount = 0 }
  core_gamestate.setGameState = function(newState, appLayout, menuItems)
    local old = core_gamestate.state
    core_gamestate.setCount = core_gamestate.setCount + 1
    core_gamestate.state = { state = newState or old.state, appLayout = appLayout or old.appLayout,
      menuItems = menuItems or old.menuItems }
  end
end

local function installLayouts(layouts, installedLayouts)
  local world = { saved = {}, files = { [INSTALLED_LAYOUTS_FILE] = installedLayouts } }
  FS = {
    fileExists = function(_, path) return world.files[path] ~= nil end,
    removeFile = function(_, path) world.files[path] = nil end,
  }
  jsonReadFile = function(path) return world.files[path] end
  extensions = { load = function() end, ui_appLayouts = {
    getAvailableLayouts = function() return layouts end,
    saveLayout = function(layout) world.saved[#world.saved + 1] = layout.filename end,
  } }
  return world
end

local function listApps(layout)
  local names = {}
  for index, app in ipairs(layout.apps) do names[index] = app.appName end
  return table.concat(names, " ")
end

local function buildApps(...)
  local apps = {}
  for index, appName in ipairs({ ... }) do apps[index] = { appName = appName } end
  return apps
end

t.test("the shipped layout has BeamMP's apps and ours", function()
  local text = readText(LAYOUT_SOURCE)
  t.assertContains(text, '"type": "' .. layoutSelector.VRACER_LAYOUT_TYPE .. '"')
  for _, appName in ipairs({ "beammpchat", "beammpsession", "beammpPlayerListVue", "vracermpRaceInfo",
    "vracermpDeltas", "vracermpLaps", "vracermpLobby", "vracermpCountdown", "vracermpBanner",
    "vracermpResults", "topCenterApps", "dragRace" }) do
    t.assertContains(text, '"appName": "' .. appName .. '"')
  end
end)

t.test("our apps let clicks through while they show nothing (B-22)", function()
  for _, app in ipairs({ "RaceInfo", "Deltas", "Laps", "Lobby", "Countdown", "Banner", "Results" }) do
    local folder = "Resources/Client/ui/modules/apps/VRacerMP-" .. app
    t.assertContains(readText(folder .. "/app.json"), '"interactive": "no"')
    local source = readText(folder .. "/app.vue")
    if source:find("<BngButton", 1, true) then t.assertContains(source, "@include clickable-panel;") end
  end
end)

t.test("BeamMP's layout is replaced by ours once per join, keeping the state and menu", function()
  installGameState({ state = "multiplayer", appLayout = "beammp", menuItems = "multiplayer" })
  layoutSelector.replaceBeamMpLayout()
  layoutSelector.replaceBeamMpLayout()
  t.assertEquals(core_gamestate.setCount, 1)
  t.assertEquals(core_gamestate.state.appLayout, "vracermp")
  t.assertEquals(core_gamestate.state.state, "multiplayer")
  t.assertEquals(core_gamestate.state.menuItems, "multiplayer")
end)

t.test("other game states are left alone", function()
  installGameState({ state = "freeroam", appLayout = "freeroam" })
  layoutSelector.replaceBeamMpLayout()
  core_gamestate.state = {} -- main menu
  layoutSelector.replaceBeamMpLayout()
  t.assertEquals(core_gamestate.setCount, 0)
end)

t.test("our apps leave the layouts older versions touched; everything else stays", function()
  local beamMp = { filename = LAYOUTS .. "default/beammp.uilayout.json", type = "beammp",
    apps = buildApps("beammpchat", "vracermpLobby", "vracermpRacePanel", "vracercontrolTurnView", "vracermpBanner") }
  local copy = { filename = LAYOUTS .. "beammp_copy.uilayout.json", type = "beammp", apps = buildApps("vracermpLaps", "tacho2") }
  local ours = { filename = LAYOUTS .. "default/vracermp.uilayout.json", type = "vracermp", apps = buildApps("vracermpLobby") }
  local untouched = { filename = LAYOUTS .. "mine.uilayout.json", type = "custom", apps = buildApps("vracermpLobby") }
  local world = installLayouts({ beamMp, copy, ours, untouched },
    { [beamMp.filename] = true, [copy.filename] = { vracermpLaps = true }, [ours.filename] = {} })
  oldLayoutCleanup.removeOurAppsFromOldLayouts()
  t.assertEquals(listApps(beamMp), "beammpchat vracercontrolTurnView")
  t.assertEquals(listApps(copy), "tacho2")
  t.assertEquals(listApps(ours), "vracermpLobby", "our own layout keeps its apps")
  t.assertEquals(listApps(untouched), "vracermpLobby", "added by the player, not by us")
  t.assertEquals(#world.saved, 2)
  t.assertNil(world.files[INSTALLED_LAYOUTS_FILE])
  oldLayoutCleanup.removeOurAppsFromOldLayouts()
  t.assertEquals(#world.saved, 2, "nothing to do the next time")
end)

return t.runAll("layout")
