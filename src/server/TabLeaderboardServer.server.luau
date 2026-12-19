--!nonstrict
-- ServerScriptService.TabLeaderboardServer: Syncs Money/Speed/Jump & exposes _G.Add + _G.AddLeaderboardStat

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local STATS = {
	{ Name = "Money", Default = 250, Prefix = "$", Suffix = "", FormatCompact = true, AttributeSync = nil },
	{ Name = "Speed", Default = 0, Prefix = "", Suffix = "", FormatCompact = true, AttributeSync = "SpeedBoost" },
	{ Name = "Jump", Default = 0, Prefix = "", Suffix = "", FormatCompact = true, AttributeSync = "JumpBoost" },
}

local configValue = ReplicatedStorage:FindFirstChild("LeaderboardConfigJson")
if not configValue then
	configValue = Instance.new("StringValue")
	configValue.Name = "LeaderboardConfigJson"
	configValue.Parent = ReplicatedStorage
end

local parts = {}
for _, s in ipairs(STATS) do
	table.insert(parts, string.format(
		'{"Name":%q,"Prefix":%q,"Suffix":%q,"FormatCompact":%s}',
		s.Name,
		s.Prefix or "",
		s.Suffix or "",
		tostring(s.FormatCompact ~= false)
	))
end
configValue.Value = "[" .. table.concat(parts, ",") .. "]"

local function getOrCreateLeaderstats(player: Player): Folder
	local ls = player:FindFirstChild("leaderstats")
	if ls and ls:IsA("Folder") then
		return ls
	end
	ls = Instance.new("Folder")
	ls.Name = "leaderstats"
	ls.Parent = player
	return ls
end

local function getOrCreateStat(player: Player, statName: string, defaultVal: number?): NumberValue
	local ls = getOrCreateLeaderstats(player)
	local val = ls:FindFirstChild(statName)
	if val and val:IsA("NumberValue") then
		return val
	end
	local nv = Instance.new("NumberValue")
	nv.Name = statName
	nv.Value = tonumber(defaultVal) or 0
	nv.Parent = ls
	return nv
end

local function setupPlayer(player: Player)
	for _, statDef in ipairs(STATS) do
		local val = getOrCreateStat(player, statDef.Name, statDef.Default)

		if typeof(statDef.AttributeSync) == "string" and statDef.AttributeSync ~= "" then
			local attrVal = player:GetAttribute(statDef.AttributeSync)
			if typeof(attrVal) == "number" then
				val.Value = attrVal
			end
			player:GetAttributeChangedSignal(statDef.AttributeSync):Connect(function()
				local updated = player:GetAttribute(statDef.AttributeSync)
				if typeof(updated) == "number" then
					val.Value = updated
				end
			end)
		end
	end
end

local function addStat(player: Player, statName: string, delta: number): number
	if not player or not player.Parent then
		return 0
	end
	local stat = getOrCreateStat(player, statName, 0)
	local amt = tonumber(delta) or 0
	stat.Value += amt
	if statName == "Money" then
		player:SetAttribute("Money", stat.Value)
	end
	return stat.Value
end

_G.AddLeaderboardStat = addStat
_G.Add = function(playerOrName: any, statNameOrDelta: any, maybeDelta: any)
	local plr: Player? = nil
	if typeof(playerOrName) == "Instance" and playerOrName:IsA("Player") then
		plr = playerOrName
	elseif typeof(playerOrName) == "string" then
		plr = Players:FindFirstChild(playerOrName) :: Player?
	end
	if not plr then return 0 end

	if typeof(statNameOrDelta) == "string" then
		return addStat(plr, statNameOrDelta, tonumber(maybeDelta) or 0)
	elseif typeof(statNameOrDelta) == "number" then
		return addStat(plr, "Money", statNameOrDelta)
	end
	return 0
end

Players.PlayerAdded:Connect(setupPlayer)
for _, plr in ipairs(Players:GetPlayers()) do
	setupPlayer(plr)
end
