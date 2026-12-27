-- VRacerMP shared: how a drag strip is named in the saved ranking (B-21).
-- Strip times share the ranking (and its messages) with the lap times: a strip is one more
-- "track", with an id no mission has. Shared by server (Lua 5.3) and client (LuaJIT).

local M = {}

local PREFIX = "drag:"

-- Strip ids are only unique within their level.
local function getRankingId(level, stripId)
  return PREFIX .. tostring(level or "unknown"):lower() .. "/" .. tostring(stripId)
end

M.getRankingId = getRankingId

return M
