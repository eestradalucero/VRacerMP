-- VRacerMP server: class RankingKeeper, what happens with a time that counts for the ranking:
-- laps (B-17, B-18) and drag runs (B-21) alike. Keeps personal bests, saves them, sends
-- everyone the new top ten and announces records.

local protocol = require("vracerMP/shared/protocol")
local messageBuilder = require("vracerMP/coordinator/messageBuilder")

local RankingKeeper = {}
RankingKeeper.__index = RankingKeeper

local noPersonalBestsFile = { writeRanking = function() return false end }

-- dependencies = { network, personalBests, personalBestsFile? }
function RankingKeeper.new(dependencies)
  local self = setmetatable({}, RankingKeeper)
  self.network = dependencies.network
  self.personalBests = dependencies.personalBests
  self.personalBestsFile = dependencies.personalBestsFile or noPersonalBestsFile
  return self
end

-- lap: see PersonalBests:recordLap. describeRecord(trackName, record) -> the chat text for a new
-- record. A personal best of a player with a BeamMP account is saved at once; guests' never are.
-- Returns whether it is a personal best, and its place when it is in the top ten.
function RankingKeeper:recordTime(lap, describeRecord)
  local isPersonalBest, place, isSaved = self.personalBests:recordLap(lap)
  if isPersonalBest and isSaved then self.personalBestsFile:writeRanking(self.personalBests:toSaveData()) end
  if not place then return isPersonalBest, nil end
  local track = self.personalBests:getTrack(lap.missionId)
  self.network.broadcast(protocol.toClient.topLapTimes, messageBuilder.buildTopLapTimes(track))
  if place == 1 then self.network.broadcastChat(describeRecord(track.trackName, track.entries[1])) end
  return isPersonalBest, place
end

-- The player's best on the track and its place among all players: lapTimeMs, place; nil without
-- one. player = { name, beammpId? }.
function RankingKeeper:findStanding(missionId, player)
  return self.personalBests:findStanding(missionId, player)
end

return RankingKeeper
