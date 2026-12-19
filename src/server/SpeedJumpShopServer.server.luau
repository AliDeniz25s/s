-- ServerScriptService.SpeedJumpShopServer
local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")
local Config = require(ReplicatedStorage:WaitForChild("ShopConfig"))

for _, k in ipairs({ "SPEED", "JUMP", "MONEY", "PASSES", "POTIONS", "SHIELDS", "BUNDLES", "KITS", "SERVER" }) do
	if typeof(Config[k]) ~= "table" then
		warn("[Shop] ReplicatedStorage > ShopConfig is missing " .. k .. ". Re-run install_shop.lua in EDIT mode (not while playing).")
		Config[k] = {}
	end
end
if typeof(Config.gain) ~= "function" then
	error("[Shop] ShopConfig is an old version. Re-run install_shop.lua in EDIT mode, then press Play again.")
end
Config.PotionBonus = Config.PotionBonus or 1
Config.VIP = Config.VIP or { MultBonus = 0.5 }
Config.KEEPER = Config.KEEPER or { Every = 600, Max = 5 }

local MAX_WALK_SPEED = 9999
local MAX_JUMP_POWER = 9999
local MAX_JUMP_HEIGHT = 9999
local SCALE_AT = 500000
local SCALE_EXPONENT = 0.45

---------------------------------------------------------------- product table
local PRODUCTS = {}
for _, t in ipairs(Config.SPEED) do
	if t.ProductId > 0 then PRODUCTS[t.ProductId] = { Kind = "Speed", Tier = t } end
end
for _, t in ipairs(Config.JUMP) do
	if t.ProductId > 0 then PRODUCTS[t.ProductId] = { Kind = "Jump", Tier = t } end
end
for _, t in ipairs(Config.MONEY) do
	if t.ProductId > 0 then PRODUCTS[t.ProductId] = { Kind = "Money", Tier = t } end
end
for _, b in ipairs(Config.BUNDLES) do
	if b.ProductId > 0 then PRODUCTS[b.ProductId] = { Kind = "Bundle", Bundle = b } end
end
for _, p in ipairs(Config.POTIONS) do
	if p.ProductId > 0 then PRODUCTS[p.ProductId] = { Kind = "Potion", Tier = p } end
end
for _, p in ipairs(Config.SHIELDS) do
	if p.ProductId > 0 then PRODUCTS[p.ProductId] = { Kind = "Shield", Tier = p } end
end

for _, p in ipairs(Config.KITS) do
	if p.ProductId > 0 then PRODUCTS[p.ProductId] = { Kind = "Kit", Tier = p } end
end
for _, p in ipairs(Config.SERVER) do
	if p.ProductId > 0 then PRODUCTS[p.ProductId] = { Kind = "Server", Tier = p } end
end

---------------------------------------------------------------- passes (generic: every pass in ShopConfig works)
local LEGACY_ATTR = { DoubleSpeed = "Has2xSpeed", DoubleJump = "Has2xJump" }
local function attrOf(p)
	return LEGACY_ATTR[p.Key] or ("Has" .. p.Key)
end
local PASS_BY_ID, PASS_BY_KEY = {}, {}
for _, p in ipairs(Config.PASSES) do
	PASS_BY_KEY[p.Key] = p
	if (p.PassId or 0) > 0 then
		PASS_BY_ID[p.PassId] = p
	end
end
local function has(player, key)
	local p = PASS_BY_KEY[key]
	return p ~= nil and player:GetAttribute(attrOf(p)) == true
end
local function sumField(player, field)
	local total = 0
	for _, p in ipairs(Config.PASSES) do
		local v = p[field]
		if v and v ~= 0 and player:GetAttribute(attrOf(p)) == true then
			total += v
		end
	end
	return total
end
local function ownsPass(player, passId)
	if typeof(passId) ~= "number" or passId <= 0 then
		return false
	end
	local ok, result = pcall(function()
		return MarketplaceService:UserOwnsGamePassAsync(player.UserId, passId)
	end)
	return ok and result == true
end

---------------------------------------------------------------- stats
local function computeScaledGain(baseValue, currentStat, multiplier)
	local safeStat = math.max(0, currentStat)
	local scaleFactor = 1 + ((safeStat / SCALE_AT) ^ SCALE_EXPONENT)
	return math.max(1, math.floor((baseValue * scaleFactor * multiplier) + 0.5))
end

-- LobbyStageSpeedGuard turns the Speed / Jump leaderstats into the real walk speed and jump height,
-- so the permanent bonuses (Starter, Titan Stats) are added to the stat the guard reads.
local function applySpeedOnly(player, character)
	local speedBoost = player:GetAttribute("SpeedBoost") or 0
	local flatSpeed = (has(player, "SuperStarter") and Config.STARTER.FlatSpeed or 0) + sumField(player, "FlatSpeed")
	local leaderstats = player:FindFirstChild("leaderstats")
	local speedStat = leaderstats and leaderstats:FindFirstChild("Speed")
	if speedStat and speedStat:IsA("NumberValue") then
		speedStat.Value = speedBoost + flatSpeed
	end
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.WalkSpeed = math.clamp(16 + speedBoost + flatSpeed, 16, MAX_WALK_SPEED)
	end
end

local function applyJumpOnly(player, character)
	local jumpBoost = player:GetAttribute("JumpBoost") or 0
	local flatJump = (has(player, "SuperStarter") and Config.STARTER.FlatJump or 0) + sumField(player, "FlatJump")
	local lowGrav = has(player, "GravityFeather")
	local leaderstats = player:FindFirstChild("leaderstats")
	local jumpStat = leaderstats and leaderstats:FindFirstChild("Jump")
	if jumpStat and jumpStat:IsA("NumberValue") then
		jumpStat.Value = jumpBoost + flatJump
	end
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		if humanoid.UseJumpPower then
			local baseJump = lowGrav and 58 or 50
			humanoid.JumpPower = math.clamp(baseJump + jumpBoost + flatJump, 50, MAX_JUMP_POWER)
		else
			local baseHeight = lowGrav and 9 or 7.2
			humanoid.JumpHeight = math.clamp(baseHeight + jumpBoost + flatJump, 7.2, MAX_JUMP_HEIGHT)
		end
	end
end

-- used by the treadmill, trampoline, pets and everything else that gives speed / jump
_G.AddScaledSpeed = function(player, baseAmount)
	if not player or not player.Parent then
		return 0
	end
	local currentSpeed = player:GetAttribute("SpeedBoost") or 0
	local speedMult = player:GetAttribute("SpeedMultiplier") or 1
	local gain = computeScaledGain(baseAmount, currentSpeed, speedMult)
	player:SetAttribute("SpeedBoost", currentSpeed + gain)
	applySpeedOnly(player, player.Character)
	return gain
end

_G.AddScaledJump = function(player, baseAmount)
	if not player or not player.Parent then
		return 0
	end
	local currentJump = player:GetAttribute("JumpBoost") or 0
	local jumpMult = player:GetAttribute("JumpMultiplier") or 1
	local gain = computeScaledGain(baseAmount, currentJump, jumpMult)
	player:SetAttribute("JumpBoost", currentJump + gain)
	applyJumpOnly(player, player.Character)
	return gain
end

---------------------------------------------------------------- multipliers (passes + VIP + potion)
local function recalcMultipliers(player)
	local bonus = 0
	if has(player, "SuperStarter") then bonus += Config.STARTER.MultBonus end
	if has(player, "VIP") then bonus += Config.VIP.MultBonus end
	if (player:GetAttribute("BoostUntil") or 0) > os.time() then bonus += Config.PotionBonus end
	local speedBonus = bonus + sumField(player, "AddSpeed")
	local jumpBonus = bonus + sumField(player, "AddJump")
	player:SetAttribute("SpeedMultiplier", 1 + (has(player, "DoubleSpeed") and 1 or 0) + speedBonus)
	player:SetAttribute("JumpMultiplier", 1 + (has(player, "DoubleJump") and 1 or 0) + jumpBonus)
end

---------------------------------------------------------------- saved extras: potion time + egg shields
local flags = nil
pcall(function()
	flags = DataStoreService:GetDataStore("ShopFlags_v1")
end)
local flagsLoaded = {} -- only write after a successful load so a failed load can never wipe a player's shields
local passesLoaded = {}
local giving = {}
local announce

local function updateFlags(player, fn)
	if not flags or not flagsLoaded[player] then
		return false
	end
	local ok = pcall(function()
		flags:UpdateAsync("F_" .. player.UserId, function(old)
			old = old or {}
			fn(old)
			return old
		end)
	end)
	if not ok then
		warn("[Shop] could not save extras for " .. player.Name)
	end
	return ok
end

local function loadFlags(player)
	player:SetAttribute("BoostUntil", player:GetAttribute("BoostUntil") or 0)
	player:SetAttribute("EggShields", player:GetAttribute("EggShields") or 0)
	if not flags then
		return
	end
	local ok, data = pcall(function()
		return flags:GetAsync("F_" .. player.UserId)
	end)
	if not ok or not player.Parent then
		return
	end
	flagsLoaded[player] = true
	data = data or {}
	player:SetAttribute("BoostUntil", data.BoostUntil or 0)
	player:SetAttribute("EggShields", data.Shields or 0)
	recalcMultipliers(player)
end

---------------------------------------------------------------- name tag + cosmetics
local function nameTag(player, character)
	if not character then
		return
	end
	local old = character:FindFirstChild("VipTag", true)
	if old then
		old:Destroy()
	end
	local text, color
	if has(player, "KingCrown") then
		text, color = "[KING]", Color3.fromRGB(255, 120, 60)
	elseif has(player, "DiamondVIP") then
		text, color = "[DIAMOND]", Color3.fromRGB(90, 225, 255)
	elseif has(player, "VIP") then
		text, color = "[VIP]", Color3.fromRGB(255, 205, 60)
	end
	if not text then
		return
	end
	local head = character:FindFirstChild("Head")
	if not head then
		return
	end
	local bb = Instance.new("BillboardGui")
	bb.Name = "VipTag"
	bb.Size = UDim2.fromOffset(#text > 6 and 100 or 70, 24)
	bb.StudsOffset = Vector3.new(0, 3.2, 0)
	bb.AlwaysOnTop = false
	bb.MaxDistance = 80
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBlack
	l.TextScaled = true
	l.Text = text
	l.TextColor3 = color
	l.TextStrokeTransparency = 0.3
	l.Parent = bb
	bb.Adornee = head
	bb.Parent = head
end

local function cosmetics(player, character)
	if not character then
		return
	end
	local hrp = character:FindFirstChild("HumanoidRootPart")
	if not hrp then
		return
	end
	local glow = character:FindFirstChild("ShopGlow")
	if glow then
		glow:Destroy()
	end
	for _, n in ipairs({ "ShopTrail", "ShopAura", "ShopTrailA0", "ShopTrailA1", "ShopFlame", "ShopFrost", "ShopFrostA0", "ShopFrostA1" }) do
		local o = hrp:FindFirstChild(n)
		if o then
			o:Destroy()
		end
	end
	if has(player, "GoldenTrail") then
		local a0 = Instance.new("Attachment")
		a0.Name = "ShopTrailA0"
		a0.Position = Vector3.new(0, 0.9, 0)
		a0.Parent = hrp
		local a1 = Instance.new("Attachment")
		a1.Name = "ShopTrailA1"
		a1.Position = Vector3.new(0, -0.9, 0)
		a1.Parent = hrp
		local tr = Instance.new("Trail")
		tr.Name = "ShopTrail"
		tr.Attachment0 = a0
		tr.Attachment1 = a1
		tr.Lifetime = 0.7
		tr.LightEmission = 1
		tr.FaceCamera = true
		tr.Color = ColorSequence.new(Color3.fromRGB(255, 225, 90), Color3.fromRGB(255, 140, 30))
		tr.Transparency = NumberSequence.new(0.1, 1)
		tr.Parent = hrp
	end
	if has(player, "FrostTrail") then
		local a0 = Instance.new("Attachment")
		a0.Name = "ShopFrostA0"
		a0.Position = Vector3.new(0.8, 0.6, 0)
		a0.Parent = hrp
		local a1 = Instance.new("Attachment")
		a1.Name = "ShopFrostA1"
		a1.Position = Vector3.new(-0.8, -0.6, 0)
		a1.Parent = hrp
		local tr = Instance.new("Trail")
		tr.Name = "ShopFrost"
		tr.Attachment0 = a0
		tr.Attachment1 = a1
		tr.Lifetime = 0.9
		tr.LightEmission = 1
		tr.FaceCamera = true
		tr.Color = ColorSequence.new(Color3.fromRGB(210, 245, 255), Color3.fromRGB(60, 140, 255))
		tr.Transparency = NumberSequence.new(0.2, 1)
		tr.Parent = hrp
	end
	if has(player, "RainbowAura") then
		local pe = Instance.new("ParticleEmitter")
		pe.Name = "ShopAura"
		pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		pe.Rate = 30
		pe.Lifetime = NumberRange.new(0.8, 1.4)
		pe.Speed = NumberRange.new(1, 3)
		pe.SpreadAngle = Vector2.new(180, 180)
		pe.LightEmission = 1
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0) })
		pe.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 80, 80)),
			ColorSequenceKeypoint.new(0.2, Color3.fromRGB(255, 200, 60)),
			ColorSequenceKeypoint.new(0.4, Color3.fromRGB(90, 255, 120)),
			ColorSequenceKeypoint.new(0.6, Color3.fromRGB(60, 210, 255)),
			ColorSequenceKeypoint.new(0.8, Color3.fromRGB(170, 100, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 90, 190)),
		})
		pe.Parent = hrp
	end
	if has(player, "FlameSteps") then
		local fire = Instance.new("Fire")
		fire.Name = "ShopFlame"
		fire.Size = 3
		fire.Heat = 2
		fire.Parent = hrp
	end
	if has(player, "NeonGlow") then
		local h = Instance.new("Highlight")
		h.Name = "ShopGlow"
		h.FillTransparency = 1
		h.OutlineColor = Color3.fromRGB(80, 255, 220)
		h.DepthMode = Enum.HighlightDepthMode.Occluded
		h.Parent = character
	end
end

-- called by EggMonsterSpawner when a monster catches a player: true = the shield saved the egg
_G.UseEggShield = function(player)
	local n = player:GetAttribute("EggShields") or 0
	if n <= 0 then
		return false
	end
	player:SetAttribute("EggShields", n - 1)
	updateFlags(player, function(d)
		d.Shields = math.max(0, (d.Shields or 0) - 1)
	end)
	announce(player, "Saved", n - 1)
	return true
end

---------------------------------------------------------------- Hyper Starter one-time gift
local function giveStarterInstant(player)
	if not flags or not flagsLoaded[player] or giving[player] then
		return
	end
	giving[player] = true
	local already = false
	local ok = pcall(function()
		flags:UpdateAsync("F_" .. player.UserId, function(old)
			old = old or {}
			if old.StarterGiven then
				already = true
				return nil
			end
			old.StarterGiven = true
			return old
		end)
	end)
	if not ok or already or not player.Parent then
		giving[player] = nil
		return
	end
	local S = Config.STARTER
	local spd = player:GetAttribute("SpeedBoost") or 0
	local jmp = player:GetAttribute("JumpBoost") or 0
	local gs = math.max(S.InstantMinSpeed, math.floor(spd * S.InstantPercent + 0.5))
	local gj = math.max(S.InstantMinJump, math.floor(jmp * S.InstantPercent + 0.5))
	player:SetAttribute("SpeedBoost", spd + gs)
	player:SetAttribute("JumpBoost", jmp + gj)
	applySpeedOnly(player, player.Character)
	applyJumpOnly(player, player.Character)
	if typeof(_G.AddPlayerMoney) == "function" then
		local money = tonumber(player:GetAttribute("Money")) or 0
		pcall(_G.AddPlayerMoney, player, math.max(S.InstantMinMoney, math.floor(money * S.InstantPercent + 0.5)))
	end
	announce(player, "Starter", gs)
	giving[player] = nil
end

local function refreshPlayerPasses(player)
	local pending = 0
	for _, p in ipairs(Config.PASSES) do
		pending += 1
		task.spawn(function()
			player:SetAttribute(attrOf(p), ownsPass(player, p.PassId))
			pending -= 1
		end)
	end
	while pending > 0 and player.Parent do
		task.wait()
	end
	if not player.Parent then
		return
	end
	passesLoaded[player] = true
	recalcMultipliers(player)
	nameTag(player, player.Character)
	cosmetics(player, player.Character)
	applySpeedOnly(player, player.Character)
	applyJumpOnly(player, player.Character)
	if has(player, "SuperStarter") then
		task.delay(10, function()
			if player.Parent then
				giveStarterInstant(player)
			end
		end)
	end
end

local function setupPlayer(player)
	local leaderstats = player:FindFirstChild("leaderstats")
	if not leaderstats then
		leaderstats = Instance.new("Folder")
		leaderstats.Name = "leaderstats"
		leaderstats.Parent = player
	end
	for _, name in ipairs({ "Speed", "Jump" }) do
		if not leaderstats:FindFirstChild(name) then
			local v = Instance.new("NumberValue")
			v.Name = name
			v.Value = 0
			v.Parent = leaderstats
		end
	end
	player:SetAttribute("SpeedMultiplier", player:GetAttribute("SpeedMultiplier") or 1)
	player:SetAttribute("JumpMultiplier", player:GetAttribute("JumpMultiplier") or 1)
	player:GetAttributeChangedSignal("SpeedBoost"):Connect(function()
		applySpeedOnly(player, player.Character)
	end)
	player:GetAttributeChangedSignal("JumpBoost"):Connect(function()
		applyJumpOnly(player, player.Character)
	end)
	task.spawn(function()
		loadFlags(player)
		refreshPlayerPasses(player)
	end)
	player.CharacterAdded:Connect(function(character)
		applySpeedOnly(player, character)
		applyJumpOnly(player, character)
		task.wait(0.5)
		nameTag(player, character)
		cosmetics(player, character)
	end)
end
Players.PlayerAdded:Connect(setupPlayer)
for _, p in ipairs(Players:GetPlayers()) do
	task.spawn(setupPlayer, p)
end
Players.PlayerRemoving:Connect(function(p)
	flagsLoaded[p] = nil
	passesLoaded[p] = nil
	giving[p] = nil
end)

---------------------------------------------------------------- gamepasses bought in game
MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, wasPurchased)
	if not wasPurchased then
		return
	end
	local p = PASS_BY_ID[passId]
	if not p then
		return
	end
	player:SetAttribute(attrOf(p), true)
	recalcMultipliers(player)
	nameTag(player, player.Character)
	cosmetics(player, player.Character)
	applySpeedOnly(player, player.Character)
	applyJumpOnly(player, player.Character)
	if p.Key == "SuperStarter" then
		task.spawn(giveStarterInstant, player)
	end
end)

---------------------------------------------------------------- developer product purchases
local doneReceipts = {} -- Roblox can ask again if a save is slow; never give twice
announce = function(player, kind, gain)
	player:SetAttribute("ShopGrant", string.format("%s|%s|%s", kind, tostring(gain), tostring(math.floor(os.clock() * 1000))))
end

local function addPotion(player, minutes)
	local untilT = math.max(os.time(), player:GetAttribute("BoostUntil") or 0) + math.floor(minutes * 60)
	player:SetAttribute("BoostUntil", untilT)
	recalcMultipliers(player)
	updateFlags(player, function(d)
		d.BoostUntil = untilT
	end)
end

local function addShields(player, count)
	local total = (player:GetAttribute("EggShields") or 0) + count
	player:SetAttribute("EggShields", total)
	updateFlags(player, function(d)
		d.Shields = total
	end)
end

local function grant(player, kind, tier)
	if kind == "Speed" then
		local current = player:GetAttribute("SpeedBoost") or 0
		local gain = Config.gain(tier, current, player:GetAttribute("SpeedMultiplier") or 1)
		player:SetAttribute("SpeedBoost", current + gain)
		applySpeedOnly(player, player.Character)
		return gain
	elseif kind == "Jump" then
		local current = player:GetAttribute("JumpBoost") or 0
		local gain = Config.gain(tier, current, player:GetAttribute("JumpMultiplier") or 1)
		player:SetAttribute("JumpBoost", current + gain)
		applyJumpOnly(player, player.Character)
		return gain
	else
		local current = tonumber(player:GetAttribute("Money")) or 0
		local gain = Config.gain(tier, current, 1)
		gain = math.floor(gain * (1 + sumField(player, "CashBonus")))
		pcall(_G.AddPlayerMoney, player, gain)
		return gain
	end
end

-- wait for a player's saved extras first, or the load would overwrite the gift
local function giveServerGift(player, tier, buyer)
	local waited = 0
	while (not passesLoaded[player] or (flags and not flagsLoaded[player])) and player.Parent and waited < 30 do
		waited += task.wait(1)
	end
	if not player.Parent then
		return
	end
	for _, it in ipairs(tier.Items or {}) do
		local t = Config.tierOf(it[1], it[2])
		if t then
			announce(player, it[1], grant(player, it[1], t))
		end
	end
	-- the buyer's own booster passes only apply to the buyer
	local timeMult = player == buyer and (1 + sumField(player, "PotionTime")) or 1
	local shieldMult = player == buyer and (1 + sumField(player, "ShieldBonus")) or 1
	if tier.Minutes > 0 then
		addPotion(player, tier.Minutes * timeMult)
		announce(player, "Party", tier.Minutes * timeMult)
	end
	if tier.Count > 0 then
		addShields(player, tier.Count * shieldMult)
		announce(player, "Rain", tier.Count * shieldMult)
	end
end

MarketplaceService.ProcessReceipt = function(receiptInfo)
	if doneReceipts[receiptInfo.PurchaseId] then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	local player = Players:GetPlayerByUserId(receiptInfo.PlayerId)
	if not player then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local product = PRODUCTS[receiptInfo.ProductId]
	if not product then
		warn("[Shop] Unhandled ProductId in ProcessReceipt:", receiptInfo.ProductId)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	-- wait until saved data and passes are loaded, so nothing is lost or given without its bonus
	-- (Studio without API access never loads saved data, so it is not held back there)
	
-- [SCRIPT TRUNCATED]]]

=== SCRIPT: ServerScriptService/DevPanelServer (Script) ===
[[-- ServerScriptService.DevPanelServer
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
