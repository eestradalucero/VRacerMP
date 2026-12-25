-- VRacerMP client: undoes what versions before B-20 did to the player's UI layouts.
--
-- They added our apps to every layout that was on screen (BeamMP's, freeroam, radial ...) and
-- remembered which in a settings file. We take our apps out of those layouts and delete that
-- file, so this does nothing the next time. The player's other apps are left as they are.
-- Edge: BeamNG layout API and that settings file.

local layoutSelector = require("vracerMP/ui/layoutSelector")

local M = {}

local logTag = "vracerMP.layout"
local INSTALLED_LAYOUTS_FILE = "/settings/vracerMP/installedLayouts.json"
local OUR_APP_PREFIX = "vracermp" -- every VRacerMP app, those of older versions included
local LAYOUT_EXTENSION = "ui_appLayouts"

local function getLayoutApi()
  if not extensions[LAYOUT_EXTENSION] then extensions.load(LAYOUT_EXTENSION) end
  return extensions[LAYOUT_EXTENSION]
end

local function isOurApp(app)
  return type(app.appName) == "string" and app.appName:sub(1, #OUR_APP_PREFIX) == OUR_APP_PREFIX
end

-- Returns how many apps were removed.
local function removeOurApps(layout)
  local apps = layout.apps or {}
  local removedCount = 0
  for index = #apps, 1, -1 do -- from the end, so earlier indexes stay valid
    if isOurApp(apps[index]) then
      table.remove(apps, index)
      removedCount = removedCount + 1
    end
  end
  return removedCount
end

-- Our own layout, and copies the player made of it, keep their apps.
local function needsCleanup(layout, installedLayouts)
  return installedLayouts[layout.filename] ~= nil and layout.type ~= layoutSelector.VRACER_LAYOUT_TYPE
end

local function removeOurAppsFromOldLayouts()
  if not FS:fileExists(INSTALLED_LAYOUTS_FILE) then return end
  local layoutApi = getLayoutApi()
  if not layoutApi or not layoutApi.getAvailableLayouts or not layoutApi.saveLayout then return end

  local installedLayouts = jsonReadFile(INSTALLED_LAYOUTS_FILE) or {}
  for _, layout in ipairs(layoutApi.getAvailableLayouts()) do
    local removedCount = needsCleanup(layout, installedLayouts) and removeOurApps(layout) or 0
    if removedCount > 0 then
      layoutApi.saveLayout(layout)
      log('I', logTag, "removed " .. removedCount .. " VRacerMP apps from layout " .. layout.filename)
    end
  end
  FS:removeFile(INSTALLED_LAYOUTS_FILE)
end

M.removeOurAppsFromOldLayouts = removeOurAppsFromOldLayouts

return M
