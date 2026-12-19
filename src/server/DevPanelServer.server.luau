-- ServerScriptService.DevPanelServer
-- Dev-only stat tools. Works directly on the REAL stats (SpeedBoost / JumpBoost / Money),
-- so earned progress is never overwritten. The speed/jump curve lives in LobbyStageSpeedGuard.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

---------------------------------------------------------------- SETTINGS
local DEV_IDS = { 751282777, 1808310976 }   -- the ONLY accounts that can use the panel
local ALLOW_IN_STUDIO = false                 -- true = anyone testing in Studio can use it too
local MAX_AMOUNT = 1e12          -- biggest single add / subtract
local RESET_MONEY_TO = 0         -- what "Reset All" sets Money to
local COOLDOWN = 0.08            -- seconds between actions per player (anti-spam)

-- "Amp" button: same scaling the shop uses
local AMP_BASE = 2000
local SCALE_AT = 500000
local SCALE_EXPONENT = 0.45
------------------------------------------------------------------------

local remote = ReplicatedStorage:WaitForChild("GrantDevStatEvent") :: RemoteEvent
local lastUse = {}

local function isDev(player: Player): boolean
	if ALLOW_IN_STUDIO and RunService:IsStudio() then
		return true
	end
	return table.find(DEV_IDS, player.UserId) ~= nil
end

local function toast(player: Player, text: string, ok: boolean)
	remote:FireClient(player, "toast", text, ok)
end

local function fmt(n: number): string
	local s = string.format("%.0f", math.abs(n))
	local r = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	r = r:gsub("^,", "")
	return (n < 0 and "-" or "") .. r
end

---------------------------------------------------------------- stats
local ATTR = { Speed = "SpeedBoost", Jump = "JumpBoost" }

local function getStat(player: Player, stat: string): number
	return math.max(0, tonumber(player:GetAttribute(ATTR[stat])) or 0)
end

local function setStat(player: Player, stat: string, value: number)
	value = math.max(0, math.floor(value))
	player:SetAttribute(ATTR[stat], value)           -- the shop script reacts to this and updates the leaderboard
	local ls = player:FindFirstChild("leaderstats")
	local v = ls and ls:FindFirstChild(stat)
	if v and v:IsA("NumberValue") then
		v.Value = value
	end
	if typeof(_G.SyncPlayerStatsAndCharacter) == "function" then
		pcall(_G.SyncPlayerStatsAndCharacter, player, player.Character)
	end
end

---------------------------------------------------------------- money (same stores the other scripts use)
local function moneyObject(player: Player)
	local ls = player:FindFirstChild("leaderstats")
	local mv = ls and ls:FindFirstChild("Money")
	if mv and (mv:IsA("NumberValue") or mv:IsA("IntValue")) then
		return mv
	end
	return nil
end

local function getMoney(player: Player): number
	local mv = moneyObject(player)
	if mv then
		return mv.Value
	end
	return tonumber(player:GetAttribute("Money")) or 250
end

local function setMoney(player: Player, value: number)
	value = math.max(0, math.floor(value))
	local mv = moneyObject(player)
	if mv then
		mv.Value = value
	end
	player:SetAttribute("Money", value)
end

local function addMoney(player: Player, amount: number)
	if amount > 0 and not moneyObject(player) and typeof(_G.AddPlayerMoney) == "function" then
		local ok = pcall(_G.AddPlayerMoney, player, amount)
		if ok then
			return
		end
	end
	setMoney(player, getMoney(player) + amount)
end

---------------------------------------------------------------- amplified add
local function amplifiedGain(player: Player, stat: string): number
	local mult = tonumber(player:GetAttribute(stat == "Speed" and "SpeedMultiplier" or "JumpMultiplier")) or 1
	local scale = 1 + ((getStat(player, stat) / SCALE_AT) ^ SCALE_EXPONENT)
	return math.max(1, math.floor(AMP_BASE * scale * math.max(1, mult) + 0.5))
end

---------------------------------------------------------------- remote
-- FireServer(action, stat, amount)
--   "Add"   stat = Speed | Jump | Money, amount = any number (negative subtracts)
--   "Amp"   stat = Speed | Jump          (amplified +2000, like the shop scaling)
--   "Reset" stat = anything              (speed, jump AND money back to zero)
remote.OnServerEvent:Connect(function(player: Player, action: any, stat: any, amount: any)
	if not isDev(player) then
		return
	end
	if typeof(action) ~= "string" then
		return
	end
	local now = os.clock()
	if now - (lastUse[player] or 0) < COOLDOWN then
		return
	end
	lastUse[player] = now

	if action == "Reset" then
		for _, s in ipairs({ "Speed", "Jump" }) do
			setStat(player, s, 0)
		end
		for _, a in ipairs({ "SavedSpeed", "SavedJump", "KohlsSpeed", "KohlsJump" }) do
			if player:GetAttribute(a) ~= nil then
				player:SetAttribute(a, 0)
			end
		end
		setMoney(player, RESET_MONEY_TO)
		toast(player, "Reset speed, jump and money", true)
		return
	end

	if stat ~= "Speed" and stat ~= "Jump" and stat ~= "Money" then
		return
	end

	if action == "Amp" then
		if stat == "Money" then
			return
		end
		local gain = amplifiedGain(player, stat)
		setStat(player, stat, getStat(player, stat) + gain)
		toast(player, ("+%s %s (amplified)"):format(fmt(gain), stat), true)
		return
	end

	if action == "Add" then
		if typeof(amount) ~= "number" or amount ~= amount or math.abs(amount) == math.huge then
			toast(player, "That is not a valid number", false)
			return
		end
		amount = amount >= 0 and math.floor(amount) or -math.floor(-amount)
		if amount == 0 or math.abs(amount) > MAX_AMOUNT then
			toast(player, "Amount must be between 1 and " .. fmt(MAX_AMOUNT), false)
			return
		end
		if stat == "Money" then
			addMoney(player, amount)
		else
			setStat(player, stat, getStat(player, stat) + amount)
		end
		toast(player, ("%s%s %s"):format(amount > 0 and "+" or "", fmt(amount), stat), true)
	end
end)

Players.PlayerRemoving:Connect(function(p)
	lastUse[p] = nil
end)
