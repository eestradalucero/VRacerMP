-- VRacerMP client: puts our own UI layout, "VracerMP", on screen on our server (UI-T5, B-20).
--
-- The layout ships in settings/ui_apps/originalLayouts/default/vracermp.uilayout.json: BeamMP's
-- default apps plus ours. BeamNG loads it, keeps the player's changes in their own copy, and can
-- reset it. We never write to the player's other layouts: on servers without VRacerMP, our apps
-- would show there as "Unknown app".
--
-- BeamMP asks for its layout through the game state once we joined. We answer by asking for
-- ours the same way, so BeamNG also returns to it (e.g. after walking), and BeamMP's own
-- request on the next server brings the BeamMP layout back.
-- Edge: BeamNG game state.

local M = {}

local logTag = "vracerMP.layout"
local BEAMMP_LAYOUT_TYPE = "beammp"
local VRACER_LAYOUT_TYPE = "vracermp"

-- Safe to call every frame: acts only when the game state asks for BeamMP's layout, so once
-- per join. A layout the player picks by hand does not change the game state and stays.
local function replaceBeamMpLayout()
  local gameState = core_gamestate and core_gamestate.state
  if not gameState or gameState.appLayout ~= BEAMMP_LAYOUT_TYPE then return end
  core_gamestate.setGameState(nil, VRACER_LAYOUT_TYPE, nil) -- nil: keep the state and the menu
  log('I', logTag, "using the VracerMP UI layout")
end

M.VRACER_LAYOUT_TYPE = VRACER_LAYOUT_TYPE
M.replaceBeamMpLayout = replaceBeamMpLayout

return M
