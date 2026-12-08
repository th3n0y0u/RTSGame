local ProfileService = require(script.ProfileService)
local Players = game:GetService("Players")
local Profiles = {}
local DataManager = {}
local ProfileStore = ProfileService.GetProfileStore(
	"Player",
	{
		Wins = 0;
		Kills = 0;
		Deaths = 0;
	}
)

local function onPlayerAdded(player)
	local profile = ProfileStore:LoadProfileAsync(
		"Player_" .. player.UserId,
		"ForceLoad"
	)
	
	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats"
	leaderstats.Parent = player
	
	local Slots = Instance.new("Folder")
	Slots.Name = "Slots"
	Slots.Parent = player
	
	local Wins = Instance.new("IntValue")
	Wins.Name = "Wins"
	Wins.Value = 0
	Wins.Parent = leaderstats
	
	local Kills = Instance.new("IntValue")
	Kills.Name = "Kills"
	Kills.Value = 0
	Kills.Parent = leaderstats
	
	local Deaths = Instance.new("IntValue")
	Deaths.Name = "Deaths"
	Deaths.Value = 0
	Deaths.Parent = leaderstats
	
	if profile then
		profile:ListenToRelease(function()
			Profiles[player] = nil
			player:Kick()
		end)
		
		if player:IsDescendantOf(Players) then
			Profiles[player] = profile
			
			Wins.Value = profile.Data.Wins
			Kills.Value = profile.Data.Kills
			Deaths.Value = profile.Data.Deaths
		else
			profile:Release()
		end
	else
		player:Kick()
	end
end

local function onPlayerRemoving(player)
	local profile = Profiles[player]
	if profile then
		profile.Data.Wins = player.leaderstats.Wins.Value
		profile.Data.Kills = player.leaderstats.Kills.Value
		profile.Data.Deaths = player.leaderstats.Deaths.Value
		profile:Release()
	end
end

Players.PlayerRemoving:Connect(onPlayerRemoving)
Players.PlayerAdded:Connect(onPlayerAdded)

function DataManager:Get(player)
	local profile = Profiles[player]
	
	if profile then
		return profile.Data
	end
end

return DataManager
