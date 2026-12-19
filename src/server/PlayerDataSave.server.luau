local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")

local DATASTORE_NAME = "StuddedSpeedJumpSave_v1"
local store

local okStore = pcall(function()
	store = DataStoreService:GetDataStore(DATASTORE_NAME)
end)

local function getKey(player: Player): string
	return "Player_" .. tostring(player.UserId)
end

local function loadPlayerData(player: Player)
	player:SetAttribute("SpeedBoost", player:GetAttribute("SpeedBoost") or 0)
	player:SetAttribute("JumpBoost", player:GetAttribute("JumpBoost") or 0)
	player:SetAttribute("DataLoaded", false)

	if not okStore or not store then
		player:SetAttribute("DataLoaded", true)
		return
	end

	local success, data = pcall(function()
		return store:GetAsync(getKey(player))
	end)

	if success and typeof(data) == "table" then
		local savedSpeed = tonumber(data.SpeedBoost) or 0
		local savedJump = tonumber(data.JumpBoost) or 0
		player:SetAttribute("SpeedBoost", math.max(0, savedSpeed))
		player:SetAttribute("JumpBoost", math.max(0, savedJump))
	end

	player:SetAttribute("DataLoaded", true)
end

local function savePlayerData(player: Player)
	if not okStore or not store then
		return
	end
	if not player:GetAttribute("DataLoaded") then
		return
	end

	local payload = {
		SpeedBoost = player:GetAttribute("SpeedBoost") or 0,
		JumpBoost = player:GetAttribute("JumpBoost") or 0,
	}

	for attempt = 1, 3 do
		local ok = pcall(function()
			store:UpdateAsync(getKey(player), function(oldData)
				local current = typeof(oldData) == "table" and oldData or {}
				current.SpeedBoost = payload.SpeedBoost
				current.JumpBoost = payload.JumpBoost
				return current
			end)
		end)
		if ok then
			break
		end
		task.wait(0.5 * attempt)
	end
end

Players.PlayerAdded:Connect(function(player)
	task.spawn(loadPlayerData, player)
end)

Players.PlayerRemoving:Connect(function(player)
	savePlayerData(player)
end)

game:BindToClose(function()
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(savePlayerData, player)
	end
	task.wait(2)
end)



--[[__FENCE_BASE_ANCHOR_START__]]
do
	local Players = game:GetService("Players")
	local function getFenceForPlayer(plr)
		local fences = workspace:FindFirstChild("fences (player areas)")
		if not fences then return nil end
		for _, child in ipairs(fences:GetChildren()) do
			local owner = child:GetAttribute("OwnerUserId") or child:GetAttribute("OwnerId") or child:GetAttribute("Owner")
			if tostring(owner) == tostring(plr.UserId) or owner == plr.Name then
				return child
			end
		end
		local idx = ((plr.UserId % math.max(1, #fences:GetChildren())) + 1)
		return fences:GetChildren()[idx]
	end

	_G.GetPlayerFenceBase = function(plr)
		local f = getFenceForPlayer(plr)
		if not f then return nil end
		return f:IsA("Model") and f:GetPivot() or (f:IsA("BasePart") and f.CFrame or nil)
	end
end
--[[__FENCE_BASE_ANCHOR_END__]]]=]

=== SCRIPT: ServerScriptService/SpeedJumpShopServer (Script) ===
[[-- ServerScriptService.SpeedJumpShopServer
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
]]

=== SCRIPT: ServerScriptService/eggs (Script) ===
[[local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local configModule = ReplicatedStorage:FindFirstChild("GameConfig", true)
local GameConfig = (configModule and configModule:IsA("ModuleScript")) and require(configModule)
	or {
		Areas = {
			FolderPrefix = "fences (player areas)",
			FenceClearance = 3.5,
			MinDistFromFencePart = 2.5,
			LockDuration = 30,
			LockCooldown = 45,
		},
		Eggs = {
			StarterEgg = { Name = "Common Egg", Color = Color3.fromRGB(250, 240, 215), SpotColor = Color3.fromRGB(196, 150, 100), Pet = "SproutPup" },
			SpeedEgg = { Name = "Velocity Egg", Color = Color3.fromRGB(38, 52, 82), SpotColor = Color3.fromRGB(65, 175, 255), Pet = "BoltFox" },
			JumpEgg = { Name = "Skybound Egg", Color = Color3.fromRGB(36, 74, 54), SpotColor = Color3.fromRGB(82, 225, 135), Pet = "CloudHopper" },
			MegaEgg = { Name = "Golden Mega Egg", Color = Color3.fromRGB(255, 205, 65), SpotColor = Color3.fromRGB(255, 245, 185), Pet = "CrownDragon", Scale = 1.2 },
		},
		Pets = {
			SproutPup = { Name = "Sprout Pup", Color = Color3.fromRGB(255, 220, 130), Shape = "Block", Size = 2.2, HopSpeed = 2.2, Speed = 2, Jump = 2 },
			BoltFox = { Name = "Bolt Fox", Color = Color3.fromRGB(70, 195, 255), Shape = "Block", Size = 2.3, HopSpeed = 3.4, Speed = 6, Jump = 2 },
			CloudHopper = { Name = "Cloud Hopper", Color = Color3.fromRGB(100, 245, 155), Shape = "Ball", Size = 2.4, HopSpeed = 2.8, Speed = 2, Jump = 6 },
			CrownDragon = { Name = "Crown Dragon", Color = Color3.fromRGB(255, 190, 60), Shape = "Tall", Size = 2.8, HopSpeed = 2.5, Speed = 15, Jump = 15 },
		},
		EggDefaults = {
			Unit = 0.85,
			Layers = { 4, 6, 7, 7, 7, 6, 5, 3 },
			SplitAfterLayer = 4,
			Spots = { { X = -1.5, Layer = 4 }, { X = 1, Layer = 5 }, { X = -0.5, Layer = 3 } },
		},
	}

local AREA_CFG = GameConfig.Areas
local EGG_CFG = GameConfig.Eggs
local PET_CFG = GameConfig.Pets
local EGG_DEFAULTS = GameConfig.EggDefaults
local CARRY_SCALE = 0.55

local placeRemote = ReplicatedStorage:FindFirstChild("PlaceCarriedEgg")
if not placeRemote then
	placeRemote = Instance.new("RemoteEvent")
	placeRemote.Name = "PlaceCarriedEgg"
	placeRemote.Parent = ReplicatedStorage
end

-- ============================================================================
-- COLLISION GROUPS: Pets & Placed Eggs NEVER block players or placement
-- ============================================================================
local function setupCollisionGroups()
	pcall(function() PhysicsService:RegisterCollisionGroup("PlacedEggs") end)
	pcall(function() PhysicsService:RegisterCollisionGroup("HatchedPets") end)
	pcall(function()
		PhysicsService:CollisionGroupSetCollidable("HatchedPets", "Default", false)
		PhysicsService:CollisionGroupSetCollidable("HatchedPets", "PlacedEggs", false)
		PhysicsService:CollisionGroupSetCollidable("HatchedPets", "HatchedPets", false)
		PhysicsService:CollisionGroupSetCollidable("PlacedEggs", "PlacedEggs", false)
	end)
end
setupCollisionGroups()

local function markNonBlocking(instance: Instance, groupName: string)
	for _, desc in ipairs(instance:GetDescendants()) do
		if desc:IsA("BasePart") then
			desc.CanCollide = false
			desc.CanQuery = false
			desc.CanTouch = false
			desc.CollisionGroup = groupName
		end
	end
	if instance:IsA("BasePart") then
		instance.CanCollide = false
		instance.CanQuery = false
		instance.CanTouch = false
		instance.CollisionGroup = groupName
	end
end

local function getEggSpec(eggId: string)
	local raw = EGG_CFG[eggId]
	local firstKey, firstRaw = next(EGG_CFG)
	local entry = raw or firstRaw
	local scale = (entry and entry.Scale) or 1
	return {
		Id = raw and eggId or firstKey or "StarterEgg",
		Name = (entry and entry.Name) or "Egg",
		Color = (entry and entry.Color) or Color3.fromRGB(250, 240, 215),
		SpotColor = (entry and entry.SpotColor) or Color3.fromRGB(196, 150, 100),
		PetId = (entry and entry.Pet) or next(PET_CFG) or "SproutPup",
		Unit = (entry and entry.Unit) or (EGG_DEFAULTS.Unit * scale),
		Layers = (entry and entry.Layers) or EGG_DEFAULTS.Layers,
		SplitAfterLayer = (entry and entry.SplitAfterLayer) or EGG_DEFAULTS.SplitAfterLayer,
		Spots = (entry and entry.Spots) or EGG_DEFAULTS.Spots,
		Material = (entry and entry.Material) or Enum.Material.SmoothPlastic,
		StripeColor = entry and entry.StripeColor,
		StripeLayers = (entry and entry.StripeLayers) or {},
	}
end

local function getPetSpec(petId: string)
	local raw = PET_CFG[petId]
	local _, firstRaw = next(PET_CFG)
	local entry = raw or firstRaw
	return {
		Name = (entry and entry.Name) or "Pet",
		Color = (entry and entry.Color) or Color3.fromRGB(255, 220, 130),
		Shape = (entry and entry.Shape) or "Block",
		Size = (entry and entry.Size) or 2.2,
		HopSpeed = (entry and entry.HopSpeed) or 2.2,
		Speed = (entry and entry.Speed) or 0,
		Jump = (entry and entry.Jump) or 0,
	}
end

-- ============================================================================
-- BUILD BLOCKY EGG MODEL
-- ============================================================================
local function buildBlockyEggModel(eggId: string, anchorCFrame: CFrame, unitOverride: number?): Model
	local spec = getEggSpec(eggId)
	local unit = unitOverride or spec.Unit
	local layers = spec.Layers
	local splitAfter = spec.SplitAfterLayer

	local egg = Instance.new("Model")
	egg.Name = "Egg_" .. spec.Id

	local baseModel = Instance.new("Model")
	baseModel.Name = "EggBase"
	baseModel.Parent = egg

	local lidModel = Instance.new("Model")
	lidModel.Name = "EggLid"
	lidModel.Parent = egg

	local lidParts = {}
	for i, width in ipairs(layers) do
		local layer = Instance.new("Part")
		layer.Name = "Layer" .. i
		layer.Size = Vector3.new(width * unit, unit, width * unit)
		layer.CFrame = anchorCFrame * CFrame.new(0, (i - 0.5) * unit, 0)
		layer.Anchored = true
		local stripe = spec.StripeColor and table.find(spec.StripeLayers, i)
		layer.Color = stripe and spec.StripeColor or spec.Color
		layer.Material = stripe and Enum.Material.Neon or spec.Material
		if i <= splitAfter then
			layer.Parent = baseModel
		else
			layer.Parent = lidModel
			table.insert(lidParts, layer)
		end
		if i == splitAfter then
			egg.PrimaryPart = layer
		end
	end

	for idx, spotData in ipairs(spec.Spots) do
		local layerIndex = spotData.Layer
		local layerWidth = layers[layerIndex] or 7
		local frontOffset = (layerWidth * 0.5 * unit) + 0.08
		local spot = Instance.new("Part")
		spot.Name = "Spot" .. idx
		spot.Size = Vector3.new(unit, unit, 0.16)
		spot.CFrame = anchorCFrame * CFrame.new(spotData.X * unit, (layerIndex - 0.5) * unit, frontOffset)
		spot.Anchored = true
		spot.Color = spec.SpotColor
		spot.Material = Enum.Material.SmoothPlastic
		if layerIndex <= splitAfter then
			spot.Parent = baseModel
		else
			spot.Parent = lidModel
			table.insert(lidParts, spot)
		end
	end

	local seamY = splitAfter * unit
	local backZ = -(3.5 * unit)
	local hingePivot = anchorCFrame * CFrame.new(0, seamY, backZ)
	local openTargetPivot = hingePivot * CFrame.new(0, unit * 1.4, -unit * 0.6) * CFrame.Angles(math.rad(-65), 0, 0)

	local lidOffsets = {}
	for _, part in ipairs(lidParts) do
		lidOffsets[part] = hingePivot:ToObjectSpace(part.CFrame)
	end

	local progressVal = Instance.new("NumberValue")
	progressVal.Name = "OpenProgress"
	progressVal.Value = 0
	progressVal.Parent = egg
	progressVal:GetPropertyChangedSignal("Value"):Connect(function()
		local curPivot = hingePivot:Lerp(openTargetPivot, progressVal.Value)
		for part, offset in pairs(lidOffsets) do
			part.CFrame = curPivot:ToWorldSpace(offset)
		end
	end)

	markNonBlocking(egg, "PlacedEggs")
	return egg
end

-- ============================================================================
-- CARRIED EGG VISUAL ABOVE PLAYER
-- ============================================================================
local function refreshCarriedVisual(player: Player)
	do return end -- __CARRY_PATCH__ (the carried egg is now built by EggCarry)
	local char = player.Character
	if not char then return end
	local old = char:FindFirstChild("CarriedEggVisual")
	if old then old:Destroy() end
	if not _G.KeepServerEggVisual then return end -- AnimPack draws the carried egg on every screen

	local eggId = player:GetAttribute("CarriedEgg")
	if typeof(eggId) ~= "string" or eggId == "" or not EGG_CFG[eggId] then return end

	local hrp = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hrp then return end

	local spec = getEggSpec(eggId)
	local visual = buildBlockyEggModel(eggId, hrp.CFrame * CFrame.new(0, 4.2, 0), spec.Unit * CARRY_SCALE)
	visual.Name = "CarriedEggVisual"
	visual.Parent = char

	task.spawn(function()
		while visual.Parent == char and player:GetAttribute("CarriedEgg") == eggId do
			local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if not root then break end
			local bob = math.sin(os.clock() * 6) * 0.25
			local targetCF = root.CFrame * CFrame.new(0, 4.2 + bob, 0)
			local delta = targetCF * visual:GetPivot():Inverse()
			for _, desc in ipairs(visual:GetDescendants()) do
				if desc:IsA("BasePart") then
					desc.CFrame = delta * desc.CFrame
				end
			end
			task.wait(0.03)
		end
		if visual.Parent then visual:Destroy() end
	end)
end

-- ============================================================================
-- FIND FENCE AREAS FOLDER
-- ============================================================================
local prefix = string.lower((AREA_CFG and AREA_CFG.FolderPrefix) or "fences (player area")
local areasFolder: Folder? = nil
for _, child in ipairs(workspace:GetChildren()) do
	if child:IsA("Folder") then
		local lowerName = string.lower(child.Name)
		if string.sub(lowerName, 1, #prefix) == prefix or string.find(lowerName, "fence", 1, true) then
			areasFolder = child
			break
		end
	end
end

if not areasFolder then
	warn("[Eggs/Areas] Could not find fences folder in workspace")
	return
end

type PlacedEggEntry = { EggId: string, CFrame: CFrame, Model: Model }
type AreaState = {
	Id: number,
	Model: Model,
	Owner: Player?,
	IsLocked: boolean,
	LockCooldownUntil: number,
	CenterCFrame: CFrame,
	Size: Vector3,
	FenceParts: { BasePart },
	BarrierWalls: { Part },
	HeaderLabel: TextLabel,
	LockPrompt: ProximityPrompt,
	PlacedEggs: { PlacedEggEntry },
	EggsFolder: Folder,
	PetsFolder: Folder,
}

local areas: { AreaState } = {}
local playerToArea: { [Player]: AreaState } = {}

local function spawnAreaPetBlock(area: AreaState, petId: string, spawnCFrame: CFrame)
	local petSpec = getPetSpec(petId)
	local s = petSpec.Size

	local pet = Instance.new("Model")
	pet.Name = "Pet_" .. petId

	local body = Instance.new("Part")
	body.Name = "Body"
	if petSpec.Shape == "Ball" then
		body.Shape = Enum.PartType.Ball
		body.Size = Vector3.new(s, s, s)
	elseif petSpec.Shape == "Tall" then
		body.Size = Vector3.new(s * 0.85, s * 1.35, s * 0.85)
	else
		body.Size = Vector3.new(s, s, s)
	end
	body.CFrame = spawnCFrame * CFrame.new(0, body.Size.Y * 0.5 + 0.3, 0)
	body.Anchored = true
	body.Color = petSpec.Color
	body.Material = Enum.Material.SmoothPlastic
	body.Parent = pet
	pet.PrimaryPart = body

	local eyeZ = (body.Size.Z * 0.5) + 0.04
	local eyeY = body.Size.Y * 0.12
	local eyeX = body.Size.X * 0.2

	local eyeL = Instance.new("Part")
	eyeL.Size = Vector3.new(0.32, 0.42, 0.16)
	eyeL.Anchored = true
	eyeL.Color = Color3.fromRGB(20, 24, 32)
	eyeL.Material = Enum.Material.SmoothPlastic
	eyeL.Parent = pet

	local eyeR = eyeL:Clone()
	eyeR.Parent = pet

	markNonBlocking(pet, "HatchedPets")
	pet.Parent = area.PetsFolder

	task.spawn(function()
		local phase = math.random() * math.pi * 2
		local clearance = AREA_CFG.FenceClearance or 3.5
		while pet.Parent and area.Owner do
			local t = os.clock() * petSpec.HopSpeed + phase
			local halfX = math.max(2, (area.Size.X * 0.5) - clearance)
			local halfZ = math.max(2, (area.Size.Z * 0.5) - clearance)
			local offsetX = math.sin(t * 0.6) * halfX * 0.75
			local offsetZ = math.cos(t * 0.45) * halfZ * 0.75
			local hopY = math.abs(math.sin(t * 2.4)) * 0.9
			local baseY = (body.Size.Y * 0.5) + 0.15 + hopY
			local nextPos = area.CenterCFrame * CFrame.new(offsetX, baseY, offsetZ)
			local lookTarget = area.CenterCFrame * CFrame.new(
				math.sin((t + 0.1) * 0.6) * halfX * 0.75,
				baseY,
				math.cos((t + 0.1) * 0.45) * halfZ * 0.75
			)
			local cf = CFrame.lookAt(nextPos.Position, lookTarget.Position)
			body.CFrame = cf
			eyeL.CFrame = cf * CFrame.new(-eyeX, eyeY, -eyeZ)
			eyeR.CFrame = cf * CFrame.new(eyeX, eyeY, -eyeZ)
			task.wait(0.03)
		end
		if pet.Parent then pet:Destroy() end
	end)
end

local PET_FACTORY = nil
do
local mod = game:GetService("ServerStorage"):FindFirstChild("PetFactory")
if mod and mod:IsA("ModuleScript") then
local ok, result = pcall(require, mod)
if ok then
PET_FACTORY = result
else
warn("[Pets] PetFactory has an error, using the old block pets: " .. tostring(result))
end
end
end
local PET_INCOME_BASE = 5      -- money per payout for the first egg's pet
local PET_INCOME_GROWTH = 1.12 -- every later egg's pet earns this much more than the one before
local petIncomeCfg = nil
do
local ok, cfg = pcall(function()
return require(game:GetService("ReplicatedStorage"):WaitForChild("GameConfig", 10))
end)
if ok and type(cfg) == "table" then
petIncomeCfg = cfg
end
end
local function petIncomeFor(petId: string): number
if petIncomeCfg and petIncomeCfg.EggOrder then
for i, id in ipairs(petIncomeCfg.EggOrder) do
local e = petIncomeCfg.Eggs[id]
if e and e.Pet == petId then
return math.floor(PET_INCOME_BASE * PET_INCOME_GROWTH ^ (i - 1))
end
end
end
return PET_INCOME_BASE
end
local function spawnAreaPet(area: AreaState, petId: string, spawnCFrame: CFrame)
if not area.Owner then
return
end
if not PET_FACTORY then
return spawnAreaPetBlock(area, petId, spawnCFrame)
end
local okBuild, pet = pcall(PET_FACTORY.spawn, petId, spawnCFrame)
if not okBuild or not pet or not pet.PrimaryPart then
warn("[Pets] could not build themed pet '" .. tostring(petId) .. "', using the block pet: " .. tostring(pet))
return spawnAreaPetBlock(area, petId, spawnCFrame)
end
local petSpec = getPetSpec(petId)
local foot = pet:GetAttribute("FootOffset") or 1
local clearance = AREA_CFG.FenceClearance or 3.5
pet.Name = "Pet_" .. petId
markNonBlocking(pet, "HatchedPets")
pet:SetAttribute("PathCenter", area.CenterCFrame)
pet:SetAttribute("HalfX", math.max(2, (area.Size.X * 0.5) - clearance))
pet:SetAttribute("HalfZ", math.max(2, (area.Size.Z * 0.5) - clearance))
pet:SetAttribute("HopSpeed", petSpec.HopSpeed)
pet:SetAttribute("Phase", math.random() * math.pi * 2)
pet:SetAttribute("Foot", foot)
pet:SetAttribute("EggPos", spawnCFrame.Position)
pet:SetAttribute("SpawnTime", workspace:GetServerTimeNow())
pet:SetAttribute("IsPet", true)
pet:SetAttribute("OwnerUserId", area.Owner.UserId)
pet:SetAttribute("IncomePerTick", petIncomeFor(petId))
pet.Parent = area.PetsFolder
task.spawn(function()
while pet.Parent and area.Owner do
task.wait(1)
end
if pet.Parent then pet:Destroy() end
end)
end
_G.GiveCarriedEgg = function(player: Player, eggId: string): boolean
	if not EGG_CFG[eggId] then return false end
	local current = player:GetAttribute("CarriedEgg")
	if typeof(current) == "string" and current ~= "" then return false end
	player:SetAttribute("CarriedEgg", eggId)
	refreshCarriedVisual(player)
	return true
end
_G.ClearCarriedEgg = function(player: Player)
	player:SetAttribute("CarriedEgg", "")
	refreshCarriedVisual(player)
end
local function isPointInsideArea(area: AreaState, worldPos: Vector3): boolean
	local localPos = area.CenterCFrame:PointToObjectSpace(worldPos)
	local pad = AREA_CFG.FenceClearance or 3.5
	local halfX = math.max(1, (area.Size.X * 0.5) - pad)
	local halfZ = math.max(1, (area.Size.Z * 0.5) - pad)
	return math.abs(localPos.X) <= halfX and math.abs(localPos.Z) <= halfZ
end

local function isClearOfFenceParts(fenceParts: { BasePart }, candidatePos: Vector3): boolean
	local minDist = AREA_CFG.MinDistFromFencePart or 2.5
	for _, part in ipairs(fenceParts) do
		if part.Size.Y < 1.5 or (part.Size.X > 20 and part.Size.Z > 20) then continue end
		local halfX = part.Size.X * 0.5
		local halfZ = part.Size.Z * 0.5
		local closestX = math.clamp(candidatePos.X, part.Position.X - halfX, part.Position.X + halfX)
		local closestZ = math.clamp(candidatePos.Z, part.Position.Z - halfZ, part.Position.Z + halfZ)
		local dx = candidatePos.X - closestX
		local dz = candidatePos.Z - closestZ
		if (dx * dx + dz * dz) < (minDist * minDist) then
			return false
		end
	end
	return true
end

local function hatchPlacedEgg(area: AreaState, player: Player, entry: PlacedEggEntry)
	for i, item in ipairs(area.PlacedEggs) do
		if item == entry then
			table.remove(area.PlacedEggs, i)
			break
		end
	end

	local eggId = entry.EggId
	local eggModel = entry.Model
	local eggCFrame = entry.CFrame

	local HATCH_BURST = 1.7 -- seconds of shaking and cracking before the burst (AnimPack plays it on every screen)
	if eggModel then
		for _, d in ipairs(eggModel:GetDescendants()) do
			if d:IsA("ProximityPrompt") then
				d:Destroy()
			elseif d:IsA("BasePart") then
				d.Transparency = 1
			end
		end
		task.delay(HATCH_BURST + 3, function()
			if eggModel.Parent then eggModel:Destroy() end
		end)
	end

	local spec = getEggSpec(eggId)
	local petSpec = getPetSpec(spec.PetId)
if false then
_G.AddScaledSpeed(player, petSpec.Speed)
	end
if false then
_G.AddScaledJump(player, petSpec.Jump)
	end

	local fxRemote = ReplicatedStorage:FindFirstChild("EggHatchFx")
	if fxRemote then
		local shown = petSpec.Name
		if typeof(PET_FACTORY) == "table" and PET_FACTORY.getName then
			shown = PET_FACTORY.getName(spec.PetId)
		end
		fxRemote:FireAllClients({ EggId = eggId, CFrame = eggCFrame, PetId = spec.PetId, PetName = shown, Owner = player.UserId, Time = workspace:GetServerTimeNow(), Burst = HATCH_BURST })
	end
	task.delay(HATCH_BURST, function()
		spawnAreaPet(area, spec.PetId, eggCFrame)
	end)
end

local function registerPlacedEggPrompts(area: AreaState, entry: PlacedEggEntry)
	local spec = getEggSpec(entry.EggId)
	for _, desc in ipairs(entry.Model:GetDescendants()) do
		if desc:IsA("BasePart") then
			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = "EggInteractPrompt"
			prompt.ObjectText = spec.Name
			prompt.ActionText = "Hatch Egg"
			prompt.HoldDuration = 0.25
			prompt.MaxActivationDistance = 12
			prompt.RequiresLineOfSight = false
			prompt.Parent = desc

			prompt.Triggered:Connect(function(triggerPlayer: Player)
				if not area.Owner or not entry.Model.Parent then return end
				if triggerPlayer == area.Owner then
					hatchPlacedEgg(area, triggerPlayer, entry)
				elseif false then
					local currentCarried = triggerPlayer:GetAttribute("CarriedEgg")
					if typeof(currentCarried) == "string" and currentCarried ~= "" then return end
					for i, item in ipairs(area.PlacedEggs) do
						if item == entry then
							table.remove(area.PlacedEggs, i)
							break
						end
					end
					entry.Model:Destroy()
					triggerPlayer:SetAttribute("CarriedEgg", entry.EggId)
					refreshCarriedVisual(triggerPlayer)
				end
			end)
			break
		end
	end
end

local function placeEggInArea(area: AreaState, player: Player, desiredPos: Vector3): boolean
	if area.Owner ~= player then return false end
	local carried = player:GetAttribute("CarriedEgg")
	if typeof(carried) ~= "string" or carried == "" or not EGG_CFG[carried] then return false end

	local pad = AREA_CFG.FenceClearance or 3.5
	local localPos = area.CenterCFrame:PointToObjectSpace(desiredPos)
	local halfX = math.max(1, (area.Size.X * 0.5) - pad)
	local halfZ = math.max(1, (area.Size.Z * 0.5) - pad)
	local clampedLocal = Vector3.new(
		math.clamp(localPos.X, -halfX, halfX),
		0.15,
		math.clamp(localPos.Z, -halfZ, halfZ)
	)
	local placeCF = area.CenterCFrame * CFrame.new(clampedLocal)

	if not isClearOfFenceParts(area.FenceParts, placeCF.Position) then return false end

	player:SetAttribute(
-- [SCRIPT TRUNCATED]]]

=== SCRIPT: ServerScriptService/TabLeaderboardServer (Script) ===
[[--!nonstrict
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
]]

=== SCRIPT: ServerScriptService/LobbyStageSpeedGuard (Script) ===
[[local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

-- Lobby limits
local LOBBY_SPEED_CAP = 75
local LOBBY_JUMP_MULT = 1.5

-- Base defaults
local DEFAULT_WALK_SPEED = 16
local DEFAULT_JUMP_POWER = 50
local DEFAULT_JUMP_HEIGHT = 7.2

-- ===================================================================================
--  SPEED / JUMP BALANCE  (everything you tune is here)
--  "Stat" = the Speed / Jump numbers on the leaderboard.
-- ===================================================================================
local REF_STAT            = 3000   -- leaderboard value the two targets below are measured at
local SPEED_AT_REF        = 200    -- WalkSpeed when Speed stat = REF_STAT
local JUMP_AT_REF         = 700    -- JumpHeight in studs when Jump stat = REF_STAT

-- Shape of the climb up to REF_STAT:
local SPEED_EARLY_POW     = 0.6    -- below 1 = speed shoots up early, then flattens
local JUMP_EARLY_POW      = 1.25   -- above 1 = jump starts slow and accelerates (jump is what separates the stages)

-- Past REF_STAT both keep growing in a straight line:
local SPEED_PER_STAT_AFTER = 0.02  -- +20 WalkSpeed per +1,000 Speed stat
local JUMP_PER_STAT_AFTER  = 0.5   -- +500 studs per +1,000 Jump stat
local MAX_WALK_SPEED       = 500   -- speed never goes above this

local PRINT_STAGE_TABLE    = true  -- prints the Jump stat needed to clear each stage's obstacle
-- ===================================================================================

local DEFAULTS = {
	WalkSpeed = DEFAULT_WALK_SPEED,
	JumpPower = DEFAULT_JUMP_POWER,
	JumpHeight = DEFAULT_JUMP_HEIGHT,
}

local CAPS = {
	WalkSpeed = LOBBY_SPEED_CAP,
	JumpPower = DEFAULT_JUMP_POWER * LOBBY_JUMP_MULT,
	JumpHeight = DEFAULT_JUMP_HEIGHT * LOBBY_JUMP_MULT,
}

local function getLinePart()
	local stages = workspace:FindFirstChild("stages")
	local seps = stages and stages:FindFirstChild("seperators")
	return seps and (seps:FindFirstChild("SafeLine") or seps:FindFirstChildWhichIsA("BasePart"))
end

local lobbyPoint, lobbyPointAt = nil, 0
local function getLobbyPoint()
	if lobbyPoint and os.clock() - lobbyPointAt < 3 then
		return lobbyPoint
	end
	lobbyPointAt = os.clock()
	lobbyPoint = nil

	local spawn = workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	if spawn then
		lobbyPoint = spawn.Position
		return lobbyPoint
	end

	local fences = workspace:FindFirstChild("fences (player areas)")
	if fences then
		local sum, n = Vector3.zero, 0
		for _, c in ipairs(fences:GetChildren()) do
			if c:IsA("Model") then
				sum += c:GetPivot().Position
				n += 1
			elseif c:IsA("BasePart") then
				sum += c.Position
				n += 1
			end
		end
		if n > 0 then
			lobbyPoint = sum / n
		end
	end
	return lobbyPoint
end

local function sanitizeValue(prop, val)
	if typeof(val) == "number" and val > 0 then
		return val
	end
	return DEFAULTS[prop]
end

local function getLeaderstat(plr, name)
	local ls = plr and plr:FindFirstChild("leaderstats")
	local valObj = ls and (ls:FindFirstChild(name) or ls:FindFirstChild(string.lower(name)))
	if valObj and valObj:IsA("ValueBase") and typeof(valObj.Value) == "number" and valObj.Value > 0 then
		return valObj.Value
	end
	return nil
end

local function speedForStat(stat)
	if stat <= REF_STAT then
		local r = math.clamp(stat / REF_STAT, 0, 1) ^ SPEED_EARLY_POW
		return DEFAULT_WALK_SPEED + (SPEED_AT_REF - DEFAULT_WALK_SPEED) * r
	end
	return math.min(MAX_WALK_SPEED, SPEED_AT_REF + (stat - REF_STAT) * SPEED_PER_STAT_AFTER)
end

local function jumpHeightForStat(stat)
	if stat <= REF_STAT then
		local r = math.clamp(stat / REF_STAT, 0, 1) ^ JUMP_EARLY_POW
		return DEFAULT_JUMP_HEIGHT + (JUMP_AT_REF - DEFAULT_JUMP_HEIGHT) * r
	end
	return JUMP_AT_REF + (stat - REF_STAT) * JUMP_PER_STAT_AFTER
end

-- inverse of jumpHeightForStat (used for the stage table)
local function statForJumpHeight(h)
	if h <= DEFAULT_JUMP_HEIGHT then
		return 0
	end
	if h <= JUMP_AT_REF then
		return REF_STAT * ((h - DEFAULT_JUMP_HEIGHT) / (JUMP_AT_REF - DEFAULT_JUMP_HEIGHT)) ^ (1 / JUMP_EARLY_POW)
	end
	return REF_STAT + (h - JUMP_AT_REF) / JUMP_PER_STAT_AFTER
end

local function studHeightToJumpPower(studHeight)
	local g = workspace.Gravity > 0 and workspace.Gravity or 196.2
	return math.sqrt(math.max(0, 2 * g * studHeight))
end

local function computeStageWalkSpeed(plr, fallbackSpeed)
	local stat = getLeaderstat(plr, "Speed") or (plr and plr:GetAttribute("SpeedBoost"))
	if typeof(stat) ~= "number" or stat <= 0 then
		return sanitizeValue("WalkSpeed", fallbackSpeed)
	end
	return math.max(DEFAULT_WALK_SPEED, speedForStat(stat))
end

local function computeStageJumpHeight(plr, fallbackHeight)
	local stat = getLeaderstat(plr, "Jump") or (plr and plr:GetAttribute("JumpBoost"))
	if typeof(stat) ~= "number" or stat <= 0 then
		return sanitizeValue("JumpHeight", fallbackHeight)
	end
	return math.max(DEFAULT_JUMP_HEIGHT, jumpHeightForStat(stat))
end

local function computeStageJumpPower(plr, fallbackPower)
	local stat = getLeaderstat(plr, "Jump") or (plr and plr:GetAttribute("JumpBoost"))
	if typeof(stat) ~= "number" or stat <= 0 then
		return sanitizeValue("JumpPower", fallbackPower)
	end
	local targetHeight = computeStageJumpHeight(plr, DEFAULT_JUMP_HEIGHT)
	return studHeightToJumpPower(targetHeight)
end

local states = setmetatable({}, { __mode = "k" })

local function track(hum, st, prop)
	st.real[prop] = sanitizeValue(prop, hum[prop])
	hum:GetPropertyChangedSignal(prop):Connect(function()
		local v = hum[prop]
		if st.set[prop] ~= nil and v == st.set[prop] then
			return
		end
		if typeof(v) == "number" and v > 0 then
			st.real[prop] = v
		elseif not st.inLobby and v == 0 then
			st.real[prop] = sanitizeValue(prop, st.real[prop])
		end
	end)
end

local function getState(plr, hum)
	local st = states[hum]
	if st then
		return st
	end
	st = { real = {}, set = {}, inLobby = nil }
	states[hum] = st
	track(hum, st, "WalkSpeed")
	track(hum, st, "JumpPower")
	track(hum, st, "JumpHeight")
	return st
end

local function capInLobby(hum, st, prop, stageVal)
	local target = math.min(stageVal, CAPS[prop])
	st.set[prop] = target
	if hum[prop] ~= target then
		hum[prop] = target
	end
end

local function applyStageStats(plr, hum, st)
	local targetWS = computeStageWalkSpeed(plr, st.real.WalkSpeed)
	st.real.WalkSpeed = targetWS
	st.set.WalkSpeed = targetWS
	if hum.WalkSpeed ~= targetWS then
		hum.WalkSpeed = targetWS
	end

	if hum.UseJumpPower then
		local targetJP = computeStageJumpPower(plr, st.real.JumpPower)
		st.real.JumpPower = targetJP
		st.set.JumpPower = targetJP
		if hum.JumpPower ~= targetJP then
			hum.JumpPower = targetJP
		end
	else
		local targetJH = computeStageJumpHeight(plr, st.real.JumpHeight)
		st.real.JumpHeight = targetJH
		st.set.JumpHeight = targetJH
		if hum.JumpHeight ~= targetJH then
			hum.JumpHeight = targetJH
		end
	end
end

RunService.Heartbeat:Connect(function()
	local line = getLinePart()
	local lp = getLobbyPoint()
	if not line or not lp then
		return
	end

	local across = (line.Size.X <= line.Size.Z) and "X" or "Z"
	local lrel = line.CFrame:PointToObjectSpace(lp)
	local sign = (((across == "X") and lrel.X or lrel.Z) >= 0) and 1 or -1

	for _, plr in ipairs(Players:GetPlayers()) do
		local char = plr.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hrp and hum and hum.Health > 0 then
			local rel = line.CFrame:PointToObjectSpace(hrp.Position)
			local coord = (across == "X") and rel.X or rel.Z
			local inLobby = (coord * sign) >= 0
			local st = getState(plr, hum)

			if inLobby then
				if st.inLobby == false and not hrp.Anchored then
					hrp.AssemblyLinearVelocity = Vector3.zero
					hrp.AssemblyAngularVelocity = Vector3.zero
				end
				st.inLobby = true
				capInLobby(hum, st, "WalkSpeed", computeStageWalkSpeed(plr, st.real.WalkSpeed))
				if hum.UseJumpPower then
					capInLobby(hum, st, "JumpPower", computeStageJumpPower(plr, st.real.JumpPower))
				else
					capInLobby(hum, st, "JumpHeight", computeStageJumpHeight(plr, st.real.JumpHeight))
				end
			else
				applyStageStats(plr, hum, st)
				st.inLobby = false
			end
		end
	end
end)

-- One-time printout: which Jump stat clears which stage (stages ranked by floor height).
if PRINT_STAGE_TABLE then
	task.delay(6, function()
		local stages = workspace:FindFirstChild("stages")
		if not stages then return end
		local list = {}
		for _, f in ipairs(stages:GetChildren()) do
			local fl = f:FindFirstChild("floor")
			if fl and fl:IsA("BasePart") then
				local h = 0
				for _, p in ipairs(f:GetChildren()) do
					if p:IsA("BasePart") and p.Name == "obsticle" then h += p.Size.Y end
				end
				list[#list + 1] = { name = f.Name, y = fl.Position.Y, h = h }
			end
		end
		table.sort(list, function(a, b) return a.y < b.y end)
		local lines = { ("[SpeedGuard] at stat %d: speed %d, jump %d studs. Jump stat needed per stage obstacle:"):format(REF_STAT, SPEED_AT_REF, JUMP_AT_REF) }
		for i, s in ipairs(list) do
			local need = statForJumpHeight(s.h)
			lines[#lines + 1] = ("stage %-3d %-26s obstacle %6.0f studs -> Jump stat ~%d (speed there ~%d)"):format(
				i, s.name, s.h, math.ceil(need), math.floor(speedForStat(need)))
		end
		print(table.concat(lines, "\n"))
	end)
end
]]

=== SCRIPT: ServerScriptService/EconomyFix (Script) ===
[[local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local START_MONEY = 250
local SHOP_PATCHED = false -- set by the command-bar fix
local store
pcall(function()
	store = DataStoreService:GetDataStore("StuddedMoney_v1")
end)
local canSave = {}
local function syncLeaderstat(plr)
	local ls = plr:FindFirstChild("leaderstats")
	local v = ls and ls:FindFirstChild("Money")
	local m = plr:GetAttribute("Money")
	if v and v:IsA("NumberValue") and typeof(m) == "number" then
		v.Value = m
	end
end
_G.AddPlayerMoney = function(plr, amount)
	amount = tonumber(amount) or 0
	if amount == 0 or not plr or not plr.Parent then
		return 0
	end
	local cur = plr:GetAttribute("Money")
	if typeof(cur) ~= "number" then
		cur = START_MONEY
	end
	if SHOP_PATCHED then
		plr:SetAttribute("MoneyPending", (plr:GetAttribute("MoneyPending") or 0) + amount)
	end
	plr:SetAttribute("Money", cur + amount)
	return amount
end
local function key(plr)
	return "Money_" .. plr.UserId
end
local function save(plr)
	if not store or not canSave[plr] then
		return
	end
	local amount = plr:GetAttribute("Money")
	if typeof(amount) ~= "number" then
		return
	end
	for i = 1, 3 do
		local ok = pcall(function()
			store:SetAsync(key(plr), amount)
		end)
		if ok then
			return
		end
		task.wait(i)
	end
end
local function onPlayer(plr)
	plr:GetAttributeChangedSignal("Money"):Connect(function()
		syncLeaderstat(plr)
	end)
	task.spawn(function()
		plr:WaitForChild("leaderstats", 20)
		local loadedOk, saved = false, nil
		if store then
			for i = 1, 3 do
				local ok, data = pcall(function()
					return store:GetAsync(key(plr))
				end)
				if ok then
					loadedOk, saved = true, data
					break
				end
				task.wait(i)
			end
		end
		if typeof(saved) == "number" then
			local cur = plr:GetAttribute("Money")
			if typeof(cur) == "number" and SHOP_PATCHED then
				plr:SetAttribute("MoneyPending", (plr:GetAttribute("MoneyPending") or 0) + (saved - cur))
			end
			plr:SetAttribute("Money", saved)
		elseif typeof(plr:GetAttribute("Money")) ~= "number" then
			plr:SetAttribute("Money", START_MONEY)
		end
		syncLeaderstat(plr)
		canSave[plr] = loadedOk -- never save over real data if the load failed
	end)
end
Players.PlayerAdded:Connect(onPlayer)
for _, p in ipairs(Players:GetPlayers()) do
	onPlayer(p)
end
Players.PlayerRemoving:Connect(function(plr)
	save(plr)
	canSave[plr] = nil
end)
game:BindToClose(function()
	for _, p in ipairs(Players:GetPlayers()) do
		task.spawn(save, p)
	end
	task.wait(2)
end)
task.spawn(function()
	while true do
		task.wait(90)
		for _, p in ipairs(Players:GetPlayers()) do
			task.spawn(save, p)
		end
	end
end)
]]

=== SCRIPT: ServerScriptService/StationSystem (Script) ===
[[-- ServerScriptService.StationSystem
-- Treadmills and trampolines are CLIENT-SIDE: every player's own client builds ONLY the machines of the
-- plot they own (see StationClient), so nobody can see, block or use anyone else's. The server keeps a hidden
-- reference copy in ServerStorage.TrainingStations, validates each request (the player must be next to
-- that machine), then runs the session and pays the rewards, exactly like before.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

---------------------------------------------------------------- SETTINGS
local BOUNCE_PERIOD = 1.0          -- seconds per trampoline bounce (one payout per bounce)
local BOUNCE_HEIGHT = 10           -- studs you rise above the pad
local PAD_TOP = 0.25               -- pad surface above the pad's centre
local MAX_REQUEST_DISTANCE = 30    -- how close you must be to a machine to start it (anti-exploit)
local REQUEST_COOLDOWN = 0.25      -- seconds between requests per player
local REQUIRE_OWNERSHIP = true     -- only the owner of a fenced area can use the machines standing outside it
local MAX_FENCE_DISTANCE = 120     -- a machine set must be within this many studs of a fence's centre to belong to it
----------------------------------------------------------------------

local function getRemote(name)
	local r = RS:FindFirstChild(name)
	if not r then
		r = Instance.new("RemoteEvent")
		r.Name = name
		r.Parent = RS
	end
	return r
end

local exitRemote = getRemote("StationExit")
local requestRemote = getRemote("StationRequest")
local floatRemote = getRemote("StationFloat")

-- tiers: defined in ReplicatedStorage.StationTierConfig (the only thing you edit to add one)
local TierConfig = require(RS:WaitForChild("StationTierConfig"))
local TierModels = RS:FindFirstChild("StationTierModels")
local KIND_ATTR = { Treadmill = "TreadmillTier", Trampoline = "TrampolineTier" }

local registryRoot = ServerStorage:WaitForChild("TrainingStations", 30)
if not registryRoot then
	warn("[Stations] ServerStorage.TrainingStations missing, run install_stations.lua first")
	return
end

-- registry[plotName] = { Treadmill = model, Pad = part }
local registry = {}
for _, plot in ipairs(registryRoot:GetChildren()) do
	local entry = {}
	local tm = plot:FindFirstChild("Treadmill")
	if tm and tm:IsA("Model") and tm:FindFirstChild("Belt") then
		entry.Treadmill = tm
	end
	local tr = plot:FindFirstChild("Trampoline")
	local pad = tr and tr:FindFirstChild("BouncePad")
	if pad and pad:IsA("BasePart") then
		entry.Pad = pad
	end
	registry[plot.Name] = entry
end

local sessions = {} -- [Player] = session

local function maxTier(kind)
	local n = 0
	while TierConfig[kind] and TierConfig[kind][n + 1] do
		n += 1
	end
	return math.max(1, n)
end

local function tierOf(plr, kind)
	local t = tonumber(plr:GetAttribute(KIND_ATTR[kind])) or 1
	return math.clamp(math.floor(t), 1, maxTier(kind))
end

local function tierDef(kind, tier)
	local cfg = TierConfig[kind]
	return (cfg and (cfg[tier] or cfg[1])) or {}
end

-- size of the anchor part of the tier model the player sees (the CFrame is always the plot's own spot)
local function anchorSize(kind, tier, baseAnchor)
	local def = tierDef(kind, tier)
	if tier > 1 and def.model and TierModels then
		local tpl = TierModels:FindFirstChild(def.model)
		local a = tpl and tpl:FindFirstChild(TierConfig[kind].anchor)
		if a then
			return a.Size
		end
	end
	return baseAnchor.Size
end

-- Which fenced area does each machine set belong to? Fences are not numbered like the machines, so
-- we match by POSITION: every machine set stands just outside its own fence. Pairs are matched
-- closest-first and one-to-one. The fence model gets an attribute StationPlot = "Plot_N" so the
-- client can find its machines, and the ownership check below uses the same link.
local fences = nil
local fenceOfPlot = {} -- [plotName] = fence Model

local function buildFenceMap()
	fences = workspace:WaitForChild("fences (player areas)", 30)
	if not fences then
		warn("[Stations] 'fences (player areas)' not found, nobody will be able to use the machines")
		return
	end
	local centers = {}
	for _, f in ipairs(fences:GetChildren()) do
		if f:IsA("Model") then
			local ok, cf = pcall(function()
				return (f:GetBoundingBox())
			end)
			if ok then
				centers[#centers + 1] = { model = f, pos = cf.Position }
			end
		end
	end
	local candidates = {}
	for plotName, entry in pairs(registry) do
		local sx, sz, n = 0, 0, 0
		local parts = {}
		local belt = entry.Treadmill and entry.Treadmill:FindFirstChild("Belt")
		if belt then
			parts[#parts + 1] = belt
		end
		if entry.Pad then
			parts[#parts + 1] = entry.Pad
		end
		for _, part in ipairs(parts) do
			sx += part.Position.X
			sz += part.Position.Z
			n += 1
		end
		if n > 0 then
			sx /= n
			sz /= n
			for _, c in ipairs(centers) do
				local dx, dz = c.pos.X - sx, c.pos.Z - sz
				candidates[#candidates + 1] = { plot = plotName, fence = c.model, d = math.sqrt(dx * dx + dz * dz) }
			end
		end
	end
	table.sort(candidates, function(a, b)
		return a.d < b.d
	end)
	local usedPlot, usedFence, matched = {}, {}, 0
	for _, c in ipairs(candidates) do
		if c.d <= MAX_FENCE_DISTANCE and not usedPlot[c.plot] and not usedFence[c.fence] then
			usedPlot[c.plot] = true
			usedFence[c.fence] = true
			fenceOfPlot[c.plot] = c.fence
			c.fence:SetAttribute("StationPlot", c.plot)
			matched += 1
		end
	end
	print(("[Stations] linked %d machine sets to their fences by position (%d fences, %d machine sets)"):format(matched, #centers, #candidates > 0 and #centers or 0))
	for plotName in pairs(registry) do
		if not fenceOfPlot[plotName] then
			warn("[Stations] no fence found near " .. plotName .. ", it cannot be used")
		end
	end
end
task.spawn(buildFenceMap)

local function ownsPlot(plr, plotName)
	if not REQUIRE_OWNERSHIP then
		return true
	end
	local f = fenceOfPlot[plotName]
	return f ~= nil and f.Parent ~= nil and f:GetAttribute("OwnerUserId") == plr.UserId
end

local function mult(plr, kind)
	local v = plr:GetAttribute(kind == "Speed" and "TrailSpeedMult" or "TrailJumpMult")
	return (typeof(v) == "number" and v >= 1) and v or 1
end

local function addSpeed(plr, n)
	if typeof(_G.AddScaledSpeed) == "function" then
		return _G.AddScaledSpeed(plr, n)
	end
	plr:SetAttribute("SpeedBoost", (plr:GetAttribute("SpeedBoost") or 0) + n)
	return n
end

local function addJump(plr, n)
	if typeof(_G.AddScaledJump) == "function" then
		return _G.AddScaledJump(plr, n)
	end
	plr:SetAttribute("JumpBoost", (plr:GetAttribute("JumpBoost") or 0) + n)
	return n
end

local function addMoney(plr, n)
	if typeof(_G.AddPlayerMoney) == "function" then
		return _G.AddPlayerMoney(plr, n)
	end
	plr:SetAttribute("Money", (plr:GetAttribute("Money") or 250) + n)
	return n
end

local function fmtMult(m)
	return m > 1 and string.format(" (x%s)", tostring(math.floor(m * 100 + 0.5) / 100)) or ""
end

local function notice(plr, text)
	plr:SetAttribute("StationNotice", text .. "|" .. tostring(os.clock()))
end

local function getChar(plr)
	local char = plr.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if hum and hrp and hum.Health > 0 then
		return char, hum, hrp
	end
end

local function feetOffset(char, hrp)
	local cf, size = char:GetBoundingBox()
	return hrp.Position.Y - (cf.Position.Y - size.Y / 2)
end

-- the floating "+8 jump +$30" text is shown only to the player who earned it
local function floatText(plr, pos, text)
	floatRemote:FireClient(plr, pos, text)
end

local function runAnimId(char, hum)
	local animate = char:FindFirstChild("Animate")
	local run = animate and animate:FindFirstChild("run")
	local a = run and run:FindFirstChildWhichIsA("Animation")
	if a and a.AnimationId ~= "" then
		return a.AnimationId
	end
	if hum.RigType == Enum.HumanoidRigType.R15 then
		return "rbxassetid://507767714"
	end
	return "rbxassetid://180426354"
end

local function jumpAnimId(char, hum)
	local animate = char:FindFirstChild("Animate")
	local j = animate and animate:FindFirstChild("jump")
	local a = j and j:FindFirstChildWhichIsA("Animation")
	if a and a.AnimationId ~= "" then
		return a.AnimationId
	end
	if hum.RigType == Enum.HumanoidRigType.R15 then
		return "rbxassetid://507765000"
	end
	return "rbxassetid://125750702"
end

local function stopSession(plr)
	local s = sessions[plr]
	if not s then
		return
	end
	sessions[plr] = nil
	s.alive = false
	if s.cancel then
		pcall(s.cancel)
	end
	if s.track then
		pcall(function() s.track:Stop(0.2) end)
	end
	plr:SetAttribute("StationSession", nil)
	plr:SetAttribute("StationKind", nil)
	plr:SetAttribute("StationId", nil)
	plr:SetAttribute("StationInfo", nil)
	local char = plr.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if hrp then
		hrp.Anchored = false
		if s.exitFn then
			s.exitFn(char, hrp)
		else
			local _, _, h = getChar(plr)
			local drop = char and h and feetOffset(char, h) or 3
			hrp.CFrame = s.belt.CFrame * CFrame.new(0, 0.2 + drop, 5.2) * CFrame.Angles(0, math.pi, 0)
		end
	end
end

---------------------------------------------------------------- treadmill
local function startTreadmill(plr, model, stationId)
	local cur = sessions[plr]
	if cur and cur.model == model then
		stopSession(plr) -- pressing the same machine again stops
		return
	end
	local char, hum, hrp = getChar(plr)
	local belt = model:FindFirstChild("Belt")
	if not char or not belt then
		return
	end
	stopSession(plr)
	local tier = tierOf(plr, "Treadmill")
	local def = tierDef("Treadmill", tier)
	local below = feetOffset(char, hrp)
	local top = belt.Position + belt.CFrame.UpVector * (anchorSize("Treadmill", tier, belt).Y / 2 + below + 0.05)
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.CFrame = CFrame.lookAt(top, top + belt.CFrame.LookVector)
	hrp.Anchored = true
	local animator = hum:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = hum
	end
	local anim = Instance.new("Animation")
	anim.AnimationId = runAnimId(char, hum)
	local track = animator:LoadAnimation(anim)
	track.Priority = Enum.AnimationPriority.Action
	track.Looped = true
	track:Play(0.15)
	track:AdjustSpeed(1.5)
	local sess = { alive = true, kind = "Treadmill", model = model, belt = belt, track = track, spd = 0, mon = 0 }
	sessions[plr] = sess
	local sg = def.speedGain or model:GetAttribute("SpeedGain") or 0
	local mg = def.moneyGain or model:GetAttribute("MoneyGain") or 0
	plr:SetAttribute("StationKind", "Treadmill")
	plr:SetAttribute("StationId", stationId)
	plr:SetAttribute("StationSession", true)
	plr:SetAttribute("StationInfo", "Treadmill  |  running...")
	hum.Died:Connect(function()
		if sessions[plr] == sess then
			stopSession(plr)
		end
	end)
	task.spawn(function()
		while sess.alive and sessions[plr] == sess and plr.Parent do
			task.wait(1)
			if not (sess.alive and sessions[plr] == sess) then
				break
			end
			local c, _, r = getChar(plr)
			if not c or not r.Anchored then
				stopSession(plr)
				break
			end
			local m = mult(plr, "Speed")
			local gs = addSpeed(plr, sg * m)
			local gm = addMoney(plr, mg)
			sess.spd += gs
			sess.mon += gm
			plr:SetAttribute("StationInfo", string.format("Treadmill  |  +%d speed%s   +$%d", sess.spd, fmtMult(m), sess.mon))
		end
	end)
end

---------------------------------------------------------------- trampoline
local function startTrampoline(plr, pad, stationId)
	local cur = sessions[plr]
	if cur and cur.model == pad then
		stopSession(plr)
		return
	end
	local char, hum, hrp = getChar(plr)
	if not char then
		return
	end
	stopSession(plr)
	local tier = tierOf(plr, "Trampoline")
	local def = tierDef("Trampoline", tier)
	local below = feetOffset(char, hrp)
	local baseCF = CFrame.new(pad.Position.X, pad.Position.Y + (def.padTop or PAD_TOP) + below + 0.05, pad.Position.Z) * hrp.CFrame.Rotation
	local peakCF = baseCF + Vector3.new(0, BOUNCE_HEIGHT, 0)
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.CFrame = baseCF
	hrp.Anchored = true
	local animator = hum:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = hum
	end
	local anim = Instance.new("Animation")
	anim.AnimationId = jumpAnimId(char, hum)
	local track = animator:LoadAnimation(anim)
	track.Priority = Enum.AnimationPriority.Action
	track.Looped = true
	track:Play(0.15)
	local half = BOUNCE_PERIOD / 2
	local up = TweenService:Create(hrp, TweenInfo.new(half, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = peakCF })
	local down = TweenService:Create(hrp, TweenInfo.new(half, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = baseCF })
	local sess = { alive = true, kind = "Trampoline", model = pad, belt = pad, track = track, spd = 0, mon = 0 }
	sess.cancel = function()
		up:Cancel()
		down:Cancel()
	end
	sess.exitFn = function(_, h)
		h.CFrame = baseCF
	end
	sessions[plr] = sess
	plr:SetAttribute("StationKind", "Trampoline")
	plr:SetAttribute("StationId", stationId)
	plr:SetAttribute("StationSession", true)
	plr:SetAttribute("StationInfo", "Trampoline  |  bouncing...")
	hum.Died:Connect(function()
		if sessions[plr] == sess then
			stopSession(plr)
		end
	end)
	task.spawn(function()
		while sess.alive and sessions[plr] == sess and plr.Parent do
			up:Play()
			up.Completed:Wait()
			if not (sess.alive and sessions[plr] == sess) then
				break
			end
			down:Play()
			down.Completed:Wait()
			if not (sess.alive and sessions[plr] == sess) then
				break
			end
			local c, _, r = getChar(plr)
			if not c or not r.Anchored then
				stopSession(plr)
				break
			end
			local m = mult(plr, "Jump")
			local gj = addJump(plr, (def.jumpGain or pad:GetAttribute("JumpGain") or 0) * m)
			local gm = addMoney(plr, def.moneyGain or pad:GetAttribute("MoneyGain") or 0)
			plr:SetAttribute("StationBounce", (plr:GetAttribute("StationBounce") or 0) + 1) -- client plays the burst + sound
			sess.spd += gj
			sess.mon += gm
			floatText(plr, pad.Position + Vector3.new(0, 4, 0), string.format("+%d jump  +$%d", gj, gm))
			plr:SetAttribute("StationInfo", string.format("Trampoline  |  +%d jump%s   +$%d", sess.spd, fmtMult(m), sess.mon))
		end
	end)
end

---------------------------------------------------------------- requests from the clients' local machines
local lastRequest = {}
requestRemote.OnServerEvent:Connect(function(plr, kind, plotName)
	if typeof(kind) ~= "string" or typeof(plotName) ~= "string" then
		return
	end
	local now = os.clock()
	if now - (lastRequest[plr] or 0) < REQUEST_COOLDOWN then
		return
	end
	lastRequest[plr] = now

	local entry = registry[plotName]
	local _, _, hrp = getChar(plr)
	if not entry or not hrp then
		return
	end
	if not ownsPlot(plr, plotName) then
		notice(plr, "That is another player's training area")
		return
	end

	if kind == "Treadmill" and entry.Treadmill then
		local belt = entry.Treadmill:FindFirstChild("Belt")
		if belt and (hrp.Position - belt.Position).Magnitude <= MAX_REQUEST_DISTANCE then
			startTreadmill(plr, entry.Treadmill, plotName .. "|Treadmill")
		end
	elseif kind == "Trampoline" and entry.Pad then
		if (hrp.Position - entry.Pad.Position).Magnitude <= MAX_REQUEST_DISTANCE then
			startTrampoline(plr, entry.Pad, plotName .. "|Trampoline")
		end
	end
end)

exitRemote.OnServerEvent:Connect(function(plr)
	stopSession(plr)
end)

local function watch(plr)
	plr.CharacterRemoving:Connect(function()
		stopSession(plr)
	end)
end
Players.PlayerAdded:Connect(watch)
for _, p in ipairs(Players:GetPlayers()) do
	watch(p)
end
Players.PlayerRemoving:Connect(function(plr)
	stopSession(plr)
	lastRequest[plr] = nil
end)

---------------------------------------------------------------- tiers: upgrade API + saving
-- Call from your shop (server side):  _G.SetStationTier(player, "Treadmill", 2)
local DataStoreService = game:GetService("DataStoreService")
local tierStore
pcall(function()
	tierStore = DataStoreService:GetDataStore("StationTiers_v1")
end)
local tiersLoaded = {} -- only write a save after the load worked, so a failed load never wipes it

local function saveTiers(plr)
	if not tierStore or not tiersLoaded[plr] then
		return
	end
	local payload = {}
	for kind in pairs(KIND_ATTR) do
		payload[kind] = tierOf(plr, kind)
	end
	for attempt = 1, 3 do
		local ok = pcall(function()
			tierStore:SetAsync("Player_" .. plr.UserId, payload)
		end)
		if ok then
			return
		end
		task.wait(0.5 * attempt)
	end
end

local function loadTiers(plr)
	for _, attr in pairs(KIND_ATTR) do
		if plr:GetAttribute(attr) == nil then
			plr:SetAttribute(attr, 1)
		end
	end
	if not tierStore then
		return
	end
	local data
	for attempt = 1, 3 do
		local ok, res = pcall(function()
			return tierStore:GetAsync("Player_" .. plr.UserId)
		end)
		if ok then
			data = res
			tiersLoaded[plr] = true
			break
		end
		task.wait(attempt)
	end
	if typeof(data) == "table" then
		for kind, attr in pairs(KIND_ATTR) do
			local t = tonumber(data[kind])
			if t then
				plr:SetAttribute(attr, math.clamp(math.floor(t), 1, maxTier(kind)))
			end
		end
	end
end

_G.SetStationTier = function(plr, kind, tier)
	if not KIND_ATTR[kind] or typeof(tier) ~= "number" or not plr or not plr.Parent then
		return false
	end
	tier = math.floor(tier)
	if tier < 1 or tier > maxTier(kind) then
		return false
	end
	local s = sessions[plr]
	if s and s.kind == kind then
		stopSession(plr) -- the machine is about to be replaced
	end
	plr:SetAttribute(KIND_ATTR[kind], tier)
	task.spawn(saveTiers, plr)
	return true
end
_G.GetStationTier = function(plr, kind)
	return KIND_ATTR[kind] and tierOf(plr, kind) or 1
end

Players.PlayerAdded:Connect(function(plr)
	task.spawn(loadTiers, plr)
end)
for _, p in ipairs(Players:GetPlayers()) do
	task.spawn(loadTiers, p)
end
Players.PlayerRemoving:Connect(function(plr)
	saveTiers(plr)
	tiersLoaded[plr] = nil
end)
game:BindToClose(function()
	for _, p in ipairs(Players:GetPlayers()) do
		task.spawn(saveTiers, p)
	end
	task.wait(2)
end)

print("[Stations] ready - machines are client-side, each player only gets their own plot's")
]]

=== SCRIPT: ServerScriptService/PetIncome (Script) ===
[[--!nonstrict
-- ServerScriptService.PetIncome: Pays ONLY Money on a timer (never Speed or Jump)

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local Workspace = game:GetService("Workspace")

local PAY_INTERVAL = 2
local DEFAULT_MONEY_PER_TICK = 5

local function getPos(inst: Instance): Vector3?
	if inst:IsA("Model") then
		return inst:GetPivot().Position
	elseif inst:IsA("BasePart") then
		return inst.Position
	end
	return nil
end

local function payMoneyOnly(plr: Player, amount: number)
	if amount <= 0 then return end
	local safeAmount = math.floor(amount)

	-- Update leaderstats.Money directly so Speed and Jump are never modified
	local ls = plr:FindFirstChild("leaderstats")
	local moneyVal = ls and ls:FindFirstChild("Money")
	if moneyVal and (moneyVal:IsA("NumberValue") or moneyVal:IsA("IntValue")) then
		moneyVal.Value += safeAmount
		plr:SetAttribute("Money", moneyVal.Value)
		return
	end

	-- Fallback if _G.Add is available and statName is explicitly "Money"
	if typeof(_G.Add) == "function" then
		pcall(function()
			_G.Add(plr, "Money", safeAmount)
		end)
	end
end

local function spawnMoneyPopup(pos: Vector3, amount: number)
	local part = Instance.new("Part")
	part.Name = "PetCashPopup"
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Transparency = 1
	part.Size = Vector3.new(0.5, 0.5, 0.5)
	part.Position = pos + Vector3.new(0, 3, 0)
	part.Parent = Workspace

	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(120, 36)
	bb.StudsOffset = Vector3.new(0, 1.5, 0)
	bb.AlwaysOnTop = true
	bb.Parent = part

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBlack
	lbl.TextScaled = true
	lbl.TextColor3 = Color3.fromRGB(120, 255, 140)
	lbl.TextStrokeTransparency = 0.2
	lbl.Text = "+$" .. tostring(amount)
	lbl.Parent = bb

	TweenService:Create(part, TweenInfo.new(1.1), { Position = part.Position + Vector3.new(0, 3.5, 0) }):Play()
	Debris:AddItem(part, 1.2)
end

task.spawn(function()
	while true do
		task.wait(PAY_INTERVAL)
		for _, plr in ipairs(Players:GetPlayers()) do
			local totalMoney = 0
			local samplePos: Vector3? = nil
			for _, desc in ipairs(Workspace:GetDescendants()) do
				if (desc:IsA("Model") or desc:IsA("BasePart"))
					and desc:GetAttribute("IsPet") == true
					and desc:GetAttribute("OwnerUserId") == plr.UserId then
					local pos = getPos(desc)
					if pos and pos.Y > -50 then
						local petPay = tonumber(desc:GetAttribute("IncomePerTick"))
							or tonumber(desc:GetAttribute("MoneyPerTick"))
							or DEFAULT_MONEY_PER_TICK
						totalMoney += math.max(0, math.floor(petPay))
						samplePos = samplePos or pos
					end
				end
			end
			if totalMoney > 0 then
				payMoneyOnly(plr, totalMoney)
				if samplePos then
					spawnMoneyPopup(samplePos, totalMoney)
				end
			end
		end
	end
end)
]]

=== SCRIPT: ServerScriptService/HatchAnimation (Script) ===
[[local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local SHAKE_TIME = 1.8
local recent = {} -- placed eggs that just disappeared
local handled = setmetatable({}, { __mode = "k" })
local function isPlacedEgg(m)
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") and d.CollisionGroup == "PlacedEggs" then
			return true
		end
	end
	return false
end
workspace.DescendantRemoving:Connect(function(inst)
	if inst:IsA("Model") and #inst:GetChildren() < 80 and isPlacedEgg(inst) then
		local ok, clone = pcall(function() return inst:Clone() end)
		if ok and clone then
			table.insert(recent, { clone = clone, cf = inst:GetPivot(), t = os.clock() })
		end
	end
	for i = #recent, 1, -1 do
		if os.clock() - recent[i].t > 8 then
			recent[i].clone:Destroy()
			table.remove(recent, i)
		end
	end
end)
local function mainColor(model)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then return d.Color end
	end
	return Color3.fromRGB(255, 240, 200)
end
local function burst(pos, color)
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Transparency = 1
	p.Size = Vector3.new(1, 1, 1)
	p.Position = pos
	p.Parent = workspace
	local em = Instance.new("ParticleEmitter")
	em.Rate = 0
	em.Lifetime = NumberRange.new(0.6, 1.1)
	em.Speed = NumberRange.new(12, 24)
	em.SpreadAngle = Vector2.new(180, 180)
	em.LightEmission = 1
	em.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0) })
	em.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
	em.Parent = p
	em:Emit(45)
	local snd = Instance.new("Sound")
	snd.SoundId = "rbxasset://sounds/electronicpingshort.wav"
	snd.Volume = 0.8
	snd.Parent = p
	snd:Play()
	local flash = Instance.new("Part")
	flash.Shape = Enum.PartType.Ball
	flash.Anchored, flash.CanCollide, flash.CanQuery, flash.CanTouch = true, false, false, false
	flash.Material = Enum.Material.Neon
	flash.Color = Color3.new(1, 1, 0.85)
	flash.Transparency = 0.3
	flash.Size = Vector3.new(2, 2, 2)
	flash.Position = pos
	flash.Parent = workspace
	TweenService:Create(flash, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(16, 16, 16), Transparency = 1,
	}):Play()
	Debris:AddItem(flash, 0.6)
	Debris:AddItem(p, 2)
end
local function shards(egg)
	local parts = {}
	for _, d in ipairs(egg:GetDescendants()) do
		if d:IsA("BasePart") then table.insert(parts, d) end
	end
	local center = egg:GetPivot().Position
	for i = 1, math.min(14, #parts * 2) do
		local src = parts[(i - 1) % #parts + 1]
		local s = Instance.new("Part")
		local sz = 0.5 + math.random() * 0.6
		s.Size = Vector3.new(sz, sz * 0.6, sz)
		s.Color = src.Color
		s.Material = src.Material
		s.CanCollide, s.CanQuery, s.CanTouch = false, false, false
		s.CFrame = CFrame.new(src.Position) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
		s.Parent = workspace
		local dir = (src.Position - center)
		dir = (dir.Magnitude > 0.1) and dir.Unit or Vector3.new(math.random() - 0.5, 0, math.random() - 0.5).Unit
		s.AssemblyLinearVelocity = dir * (10 + math.random() * 8) + Vector3.new(0, 18 + math.random() * 10, 0)
		s.AssemblyAngularVelocity = Vector3.new(math.random() * 20, math.random() * 20, math.random() * 20)
		Debris:AddItem(s, 2)
	end
end
local function banner(pet, text)
	local root = pet.PrimaryPart or pet:FindFirstChildWhichIsA("BasePart")
	if not root then return end
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(260, 56)
	bb.StudsOffset = Vector3.new(0, 5, 0)
	bb.AlwaysOnTop = true
	bb.Adornee = root
	bb.Parent = root
	local tl = Instance.new("TextLabel")
	tl.BackgroundTransparency = 1
	tl.Size = UDim2.fromScale(1, 1)
	tl.Font = Enum.Font.GothamBlack
	tl.TextScaled = true
	tl.TextColor3 = Color3.fromRGB(255, 235, 120)
	tl.TextStrokeTransparency = 0.2
	tl.Text = text
	tl.Parent = bb
	task.delay(2.2, function()
		TweenService:Create(tl, TweenInfo.new(0.8), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	end)
	Debris:AddItem(bb, 3.2)
end
local function hidePet(pet)
	local saved = {}
	for _, d in ipairs(pet:GetDescendants()) do
		if d:IsA("BasePart") and d.Transparency < 1 then
			saved[d] = d.Transparency
			d.Transparency = 1
		elseif d:IsA("ParticleEmitter") or d:IsA("Trail") or d:IsA("Beam") or d:IsA("Light") then
			if d.Enabled then
				saved[d] = true
				d.Enabled = false
			end
		end
	end
	return saved
end
local function showPet(saved)
	for d, v in pairs(saved) do
		if d.Parent then
			if v == true then d.Enabled = true else d.Transparency = v end
		end
	end
end
local function wobble(egg)
	local cf, size = egg:GetBoundingBox()
	local bottom = CFrame.new(cf.Position.X, cf.Position.Y - size.Y / 2, cf.Position.Z)
	local base = egg:GetPivot()
	local anchor = egg:FindFirstChildWhichIsA("BasePart", true)
	local light = Instance.new("PointLight")
	light.Range = 14
	light.Brightness = 0
	light.Color = Color3.fromRGB(255, 240, 180)
	light.Parent = anchor
	local t0 = os.clock()
	local cracked = false
	while egg.Parent do
		local t = os.clock() - t0
		if t >= SHAKE_TIME then break end
		local a = t / SHAKE_TIME
		local amp = math.rad(3 + 17 * a * a)
		local rock = math.sin(t * (12 + 26 * a)) * amp
		local twist = math.sin(t * (9 + 22 * a) + 1.3) * amp * 0.6
		egg:PivotTo(bottom * CFrame.Angles(twist, 0, rock) * bottom:Inverse() * base)
		light.Brightness = a * a * 6
		if a > 0.45 and not cracked then
			cracked = true
			local snd = Instance.new("Sound")
			snd.SoundId = "rbxasset://sounds/snap.mp3"
			snd.Volume = 0.7
			snd.Parent = anchor
			snd:Play()
			local em = Instance.new("ParticleEmitter")
			em.Rate = 25
			em.Lifetime = NumberRange.new(0.3, 0.6)
			em.Speed = NumberRange.new(4, 9)
			em.SpreadAngle = Vector2.new(180, 180)
			em.LightEmission = 1
			em.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
			em.Color = ColorSequence.new(Color3.fromRGB(255, 245, 190))
			em.Parent = anchor
		end
		RunService.Heartbeat:Wait()
	end
end
local function play(pet, rec)
	local label = pet:GetAttribute("DisplayName") or pet.Name
	local saved = hidePet(pet)
	local ok, err = pcall(function()
		local pos = pet:GetPivot().Position
		local color = Color3.fromRGB(255, 240, 200)
		if rec then
			local egg = rec.clone
			color = mainColor(egg)
			for _, d in ipairs(egg:GetDescendants()) do
				if d:IsA("BasePart") then
					d.Anchored, d.CanCollide, d.CanTouch, d.CanQuery = true, false, false, false
				end
			end
			egg.Parent = workspace
			wobble(egg)
			pos = egg:GetPivot().Position
			shards(egg)
			egg:Destroy()
		else
			task.wait(0.4)
		end
		burst(pos + Vector3.new(0, 1.5, 0), color)
	end)
	showPet(saved)
	if not ok then warn("[Hatch] animation error: " .. tostring(err)) end
	banner(pet, "HATCHED: " .. tostring(label) .. "!")
end
local function onPet(pet)
	if handled[pet] or not pet:IsA("Model") then return end
	if os.clock() < (_G.PetRestoreUntil or 0) then handled[pet] = true return end
	handled[pet] = true
	task.spawn(function()
		task.wait()
		local preview = workspace:FindFirstChild("PetPreview")
		if not pet:IsDescendantOf(workspace) or (preview and pet:IsDescendantOf(preview)) then return end
		local pos = pet:GetPivot().Position
		for _ = 1, 10 do
			if pos.Y > -200 then break end
			task.wait(0.1)
			pos = pet:GetPivot().Position
		end
		if pos.Y <= -200 then return end
		local rec, bestD, bestI
		for i, r in ipairs(recent) do
			local d = ((r.cf.Position - pos) * Vector3.new(1, 0, 1)).Magnitude
			if os.clock() - r.t < 5 and d < 16 and (not bestD or d < bestD) then
				rec, bestD, bestI = r, d, i
			end
		end
		if rec then table.remove(recent, bestI) end
		print("[Hatch] playing for " .. pet.Name .. (rec and " (with egg)" or " (no egg seen, burst only)"))
		play(pet, rec)
	end)
end
CollectionService:GetInstanceAddedSignal("EggPet"):Connect(onPet)
workspace.DescendantAdded:Connect(function(d)
	if d:IsA("Model") and d:GetAttribute("PetId") ~= nil then onPet(d) end
end)
print("[Hatch] ready")
]]

=== SCRIPT: ServerScriptService/EggMonsterSpawner (Script) ===
[[--!nonstrict
-- Script (not LocalScript) in ServerScriptService.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local DEV_USER_IDS = {
	[751282777] = true,
	[1808310976] = true,
}

local function isDev(player)
	return player ~= nil and DEV_USER_IDS[player.UserId] == true
end

local devVisibilityRemote = ReplicatedStorage:FindFirstChild("EggMonsterDevVisibility")
if not devVisibilityRemote then
	devVisibilityRemote = Instance.new("RemoteEvent")
	devVisibilityRemote.Name = "EggMonsterDevVisibility"
	devVisibilityRemote.Parent = ReplicatedStorage
end

local debugTagContainer = ReplicatedStorage:FindFirstChild("EggMonsterDebugTags")
if not debugTagContainer then
	debugTagContainer = Instance.new("Folder")
	debugTagContainer.Name = "EggMonsterDebugTags"
	debugTagContainer.Parent = ReplicatedStorage
else
	debugTagContainer:ClearAllChildren()
end

local lastText, lastBad = nil, false

local function putStatus(player)
	if not isDev(player) then return end
	if not lastText then return end
	devVisibilityRemote:FireClient(player, lastText, lastBad)
end

-- Sends status messages only to authorized dev UserIds
local function status(text, bad)
	lastText, lastBad = text, bad
	for _, p in ipairs(Players:GetPlayers()) do
		if isDev(p) then
			putStatus(p)
		end
	end
end

Players.PlayerAdded:Connect(function(p)
	if not isDev(p) then return end
	task.wait(1)
	putStatus(p)
end)

local function main()
	local function loadModule(parent, name)
		local mod = parent:WaitForChild(name, 10)
		if not mod then
			warn("[EggMonster] Missing ModuleScript '" .. name .. "' in " .. parent.Name .. ". Run the installer again.")
			status("EggMonster ERROR: missing ModuleScript " .. name .. ". Run the installer again.", true)
			return nil
		end
		local ok, result = pcall(require, mod)
		if not ok then
			warn("[EggMonster] " .. name .. " has an error: " .. tostring(result))
			status("EggMonster ERROR: " .. name .. " has an error: " .. tostring(result), true)
			return nil
		end
		return result
	end

	local Factory = loadModule(ServerStorage, "MonsterFactory")
	local Config = loadModule(ReplicatedStorage, "GameConfig")
	if not Factory or not Config then
		return
	end

	-- ===== Settings =====
	-- Spawn spots are the marker Parts in  Workspace > EggSpawns:
	--   Egg1 ... Egg40         = where each egg stands (blue discs)
	--   Monster1 ... Monster40 = where each monster waits (red discs)
	-- Move or rotate them anywhere. Delete a marker pair to switch that monster off.
	-- The bottom of a marker disc is the ground level.
	local CHASE_DELAY = 2           -- seconds after pickup before the monster chases
	local CHASE_SPEED = 24          -- monster speed (default player speed is 16)
	local SPEED_ADVANTAGE = 3       -- always at least this much faster than the player
	local MAX_SPEED = 80            -- monsters never go faster than this
	local CATCH_DISTANCE = 4        -- added to the monster's body size
	local EGG_RESPAWN = 6           -- seconds until the egg reappears after a chase ends
	local MONSTER_OFFSET = Vector3.new(18, 0, 0) -- used only when a Monster marker is missing
	local RETURN_WALK_DURATION = 10 -- seconds to walk back before teleporting home
	local FENCE_VOID_BUFFER = 20    -- studs below lowest player-base fence before treating idle monster as out of bounds
	local DEBUG_LABELS = true       -- floating name tags shown ONLY to dev UserIds
	local AUTO_ORIGIN = Vector3.new(0, 0, 0)     -- used only when there is no EggSpawns folder

	print("[EggMonster] starting")

	-- Hide the marker discs and their labels first
	local folder = workspace:FindFirstChild("EggSpawns")
	if folder then
		for _, m in ipairs(folder:GetDescendants()) do
			if m:IsA("BasePart") then
				m.Transparency = 1
				m.CanCollide = false
				m.CanQuery = false
				m.CanTouch = false
			elseif m:IsA("BillboardGui") then
				m.Enabled = false
			end
		end
	else
		warn("[EggMonster] No EggSpawns folder found, so monsters use an automatic grid. Run the installer to create movable markers.")
	end

	-- ===== The yellow line: a Part named exactly  SafeLine  =====
	local safeLine = workspace:FindFirstChild("SafeLine", true)
	if safeLine and not safeLine:IsA("BasePart") then
		safeLine = nil
	end

	if safeLine then
		print("[EggMonster] SafeLine found: " .. safeLine:GetFullName())
		local wall = Instance.new("Part")
		wall.Name = "MonsterWall"
		wall.Anchored = true
		wall.CanCollide = true
		wall.CanQuery = false
		wall.CanTouch = false
		wall.Transparency = 1
		wall.Size = Vector3.new(safeLine.Size.X, 80, safeLine.Size.Z)
		wall.CFrame = safeLine.CFrame * CFrame.new(0, 40, 0)
		wall.CollisionGroup = "MonsterWall"
		wall.Parent = workspace
	else
		warn("[EggMonster] No Part named 'SafeLine' found. Rename your yellow line Part to exactly: SafeLine")
	end

	local function lineSide(pos)
		local lp = safeLine.CFrame:PointToObjectSpace(pos)
		local s = safeLine.Size
		local across = (s.X <= s.Z) and lp.X or lp.Z
		return across >= 0 and 1 or -1
	end

	local function groundAt(pos)
		local hit = workspace:Raycast(pos + Vector3.new(0, 100, 0), Vector3.new(0, -300, 0))
		return hit and hit.Position or pos
	end

	local function flatDist(a, b)
		return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
	end

	local cachedLowestFenceY, cachedFenceAt = nil, 0
	local function getLowestFenceY()
		if cachedLowestFenceY ~= nil and (os.clock() - cachedFenceAt) < 5 then
			return cachedLowestFenceY
		end
		cachedFenceAt = os.clock()
		cachedLowestFenceY = nil

		local fencesFolder = workspace:FindFirstChild("fences (player areas)")
		if not fencesFolder then
			return nil
		end

		local minY = math.huge
		for _, desc in ipairs(fencesFolder:GetDescendants()) do
			if desc:IsA("BasePart") then
				local bottomY = desc.Position.Y - (desc.Size.Y * 0.5)
				if bottomY < minY then
					minY = bottomY
				end
			end
		end

		if minY < math.huge then
			cachedLowestFenceY = minY
			return minY
		end
		return nil
	end

	local function giveEgg(player, eggId)
		if typeof(_G.GiveCarriedEgg) ~= "function" then
			warn("[EggMonster] Your base script has not defined _G.GiveCarriedEgg (it may have an error). Check Output for red errors.")
			return false
		end
		return _G.GiveCarriedEgg(player, eggId)
	end

	-- ===== One egg + one monster =====
	local function spawnPair(index, eggCF, monCF, handEgg, handMon)
		local eggId = Config.EggOrder[index]
		assert(eggId, "No egg number " .. tostring(index))

		local egg = handEgg or Factory.spawnEgg(eggId, eggCF)
		if not handEgg then
			egg.Name = "WorldEgg_" .. eggId
			egg.Parent = workspace
		end
		local eggParent = egg.Parent
		if not egg.PrimaryPart or not egg.PrimaryPart:IsDescendantOf(egg) then
			egg.PrimaryPart = egg:FindFirstChildWhichIsA("BasePart", true)
		end
		for _, d in ipairs(egg:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanQuery = true
				if string.sub(d.Name, 1, 5) == "Layer" then
					d.CanCollide = true
				end
			end
		end

		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Take Egg"
		prompt.ObjectText = Config.Eggs[eggId].Name
		prompt.HoldDuration = 0.5
		prompt.MaxActivationDistance = 14
		prompt.RequiresLineOfSight = false
		prompt.Parent = egg.PrimaryPart

		local monster, monsterHum, monsterRoot, info, homePos
		if handMon then
			monster = handMon
			monsterHum = monster:FindFirstChildOfClass("Humanoid")
			monsterRoot = monster.PrimaryPart or monster:FindFirstChild("HumanoidRootPart")
			for _, d in ipairs(monster:GetDescendants()) do
				if d:IsA("BasePart") then
					d.Anchored = false
				end
			end
			pcall(function() monsterRoot:SetNetworkOwner(nil) end)
			info = Factory.infoFromModel(monster)
			homePos = monsterRoot.Position
		else
			monster, monsterHum, monsterRoot, info = Factory.spawn(index, monCF)
			homePos = monCF.Position
		end
		Factory.animate(info, CHASE_SPEED)

		-- Store dev-only billboard templates in ReplicatedStorage so EggMonsterDevClient renders them for devs
		local function tag(part, text, color)
			if not DEBUG_LABELS or not part then return end
			local bb = Instance.new("BillboardGui")
			bb.Name = "EggMonsterTag"
			bb.Size = UDim2.fromOffset(170, 26)
			bb.StudsOffset = Vector3.new(0, 6, 0)
			bb.AlwaysOnTop = true
			bb.MaxDistance = 1500
			bb.Adornee = part
			bb.Enabled = false
			local t = Instance.new("TextLabel")
			t.Size = UDim2.fromScale(1, 1)
			t.BackgroundTransparency = 0.3
			t.BackgroundColor3 = color
			t.TextColor3 = Color3.new(1, 1, 1)
			t.Font = Enum.Font.GothamBold
			t.TextScaled = true
			t.Text = text
			t.Parent = bb
			bb.Parent = debugTagContainer
		end

		tag(egg.PrimaryPart, "EGG " .. index .. ": " .. Config.Eggs[eggId].Name, Color3.fromRGB(40, 120, 200))
		tag(monsterRoot, "MONSTER " .. index .. ": " .. monster.Name, Color3.fromRGB(190, 50, 50))
		local ep, mp = egg:GetPivot().Position, monsterRoot.Position
		print(string.format("[EggMonster] pair %d: egg at %.0f, %.0f, %.0f | monster at %.0f, %.0f, %.0f", index, ep.X, ep.Y, ep.Z, mp.X, mp.Y, mp.Z))
		local catchDist = CATCH_DISTANCE + math.max(monsterRoot.Size.X, monsterRoot.Size.Z) / 2
		local monsterSide = safeLine and lineSide(homePos) or 0

		local target = nil
		local chasing = false
		local attrConn = nil
		local returnElapsed = 0
		local shieldedUntil = 0

		local function showEgg()
			egg.Parent = eggParent
			prompt.Enabled = true
		end

		local function endChase()
			pcall(function() monster:SetAttribute("ChaseTarget", 0) end)
			if not target then return end
			target = nil
			chasing = false
			returnElapsed = 0
			if attrConn then
				attrConn:Disconnect()
				attrConn = nil
			end
			task.delay(EGG_RESPAWN, function()
				if not target then showEgg() end
			end)
		end

		local function startChase(player)
			pcall(function() monster:SetAttribute("ChaseTarget", player.UserId) game:GetService("CollectionService"):AddTag(monster, "EggMonster") end)
			returnElapsed = 0
			target = player
			chasing = false
			attrConn = player:GetAttributeChangedSignal("CarriedEggs"):Connect(function()
				if not string.find("," .. tostring(player:GetAttribute("CarriedEggs") or "") .. ",", "," .. eggId .. ",", 1, true) then
					endChase()
				end
			end)
			task.delay(CHASE_DELAY, function()
				if target == player then chasing = true end
			end)
		end

		prompt.Triggered:Connect(function(player)
			if target then return end
			if not giveEgg(player, eggId) then return end
			prompt.Enabled = false
			egg.Parent = nil
			startChase(player)
		end)

		Players.PlayerRemoving:Connect(function(player)
			if player == target then endChase() end
		end)

		local lastPos = monsterRoot.Position
		task.spawn(function()
			while monster.Parent do
				task.wait(0.15)

				local isActivelyChasing = (target ~= nil) or chasing
				if not isActivelyChasing then
					local minFenceY = getLowestFenceY()
					local outOfBoundsY = minFenceY and (minFenceY - FENCE_VOID_BUFFER) or (homePos.Y - 1500)
					if monsterRoot.Position.Y < outOfBoundsY then
						warn("[EggMonster] monster " .. index .. " is below fence void threshold while idle, putting it back at its home spot")
						monster:PivotTo(CFrame.new(homePos + Vector3.new(0, 12, 0)))
						returnElapsed = 0
					end
				end

				if target then
					returnElapsed = 0
					local char = target.Character
					local hrp = char and char:FindFirstChild("HumanoidRootPart")
					local hum = char and char:FindFirstChildOfClass("Humanoid")

					if not hrp or not hum or hum.Health <= 0 then
						endChase()
					elseif safeLine and lineSide(hrp.Position) ~= monsterSide then
						endChase()
					elseif chasing then
						monsterHum.WalkSpeed = math.min(MAX_SPEED, math.max(CHASE_SPEED, hum.WalkSpeed + SPEED_ADVANTAGE))
						monsterHum:MoveTo(hrp.Position)

						if (monsterRoot.Position - lastPos).Magnitude < 0.5 then
							monsterHum.Jump = true
						end
						lastPos = monsterRoot.Position

						if flatDist(monsterRoot.Position, hrp.Position) <= catchDist and math.abs(hrp.Position.Y - monsterRoot.Position.Y) <= monsterRoot.Size.Y * 0.5 + 4 + 3 and os.clock() >= shieldedUntil then -- __HEIGHT_CHECK__
							local caught = target
							if typeof(_G.UseEggShield) == "function" and _G.UseEggShield(caught) then
								shieldedUntil = os.clock() + 3 -- an Egg Shield blocked this catch: the player keeps the egg
							else
								if typeof(_G.ClearCarriedEgg) == "function" then
									_G.ClearCarriedEgg(caught, eggId)
								else
									hum.Health = 0
								end
								endChase()
							end
						end
					end
				elseif flatDist(monsterRoot.Position, homePos) > 5 then
					returnElapsed += 0.15
					monsterHum.WalkSpeed = math.max(24, CHASE_SPEED)
					monsterHum:MoveTo(homePos)

					if (monsterRoot.Position - lastPos).Magnitude < 0.5 then
						monsterHum.Jump = true
					end
					lastPos = monsterRoot.Position

					if returnElapsed >= RETURN_WALK_DURATION then
						monster:PivotTo(CFrame.new(homePos + Vector3.new(0, 4, 0)))
						returnElapsed = 0
					end
				else
					returnElapsed = 0
				end
			end
		end)
	end

	local function markerCF(m)
		return m.CFrame * CFrame.new(0, -m.Size.Y / 2, 0)
	end

	-- Models dragged out of ServerStorage into Workspace by hand are used instead of the markers
	local handEggs, handMonsters = {}, {}
	local function isRealMonster(m)
		if not m:FindFirstChildOfClass("Humanoid") then return false end
		for _, x in ipairs(m:GetDescendants()) do
			if x:IsA("Motor6D") and x:GetAttribute("Kind") then
				return true
			end
		end
		return false
	end
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("Model") and not d:FindFirstAncestor("MonsterPreview") and not d:FindFirstAncestor("EggPreview") then
			local id = d:GetAttribute("EggId")
			if id then
				local i = table.find(Config.EggOrder, id)
				if i and d:FindFirstChild("Layer1") then
					if not handEggs[i] then
						handEggs[i] = d
					end
				else
					warn("[EggMonster] ignored '" .. d:GetFullName() .. "': it has an EggId attribute but is not one of the egg models")
				end
			elseif d:GetAttribute("Index") and isRealMonster(d) then
				local i = d:GetAttribute("Index")
				if not handMonsters[i] then
					handMonsters[i] = d
				end
			end
		end
	end

	local spawned = 0
	local failed = 0
	local firstError = nil
	for i = 1, Factory.Count do
		local handEgg, handMon = handEggs[i], handMonsters[i]
		local eggCF, monCF = nil, nil
		if folder then
			local eggMarker = folder:FindFirstChild("Egg" .. i)
			local monMarker = folder:FindFirstChild("Monster" .. i)
			if eggMarker and eggMarker:IsA("BasePart") then
				eggCF = markerCF(eggMarker)
			end
			if monMarker and monMarker:IsA("BasePart") then
				monCF = markerCF(monMarker)
			end
		elseif not handEgg and not handMon then
			local p = AUTO_ORIGIN + Vector3.new(((i - 1) % 8) * 80, 0, math.floor((i - 1) / 8) * 80)
			eggCF = CFrame.new(groundAt(p))
			monCF = CFrame.new(groundAt(p + MONSTER_OFFSET))
		end
		if (eggCF or handEgg) and not monCF and not handMon then
			if handEgg then
				monCF = CFrame.new(groundAt(handEgg:GetPivot().Position + MONSTER_OFFSET))
			else
				monCF = eggCF * CFrame.new(MONSTER_OFFSET)
			end
		end
		if eggCF or handEgg then
			local ok, err = pcall(spawnPair, i, eggCF, monCF, handEgg, handMon)
			if ok then
				spawned += 1
				if handEgg then
					print("[EggMonster] using your hand-placed egg " .. i .. " (" .. handEgg.Name .. ")")
				end
			else
				failed += 1
				firstError = firstError or ("pair " .. i .. ": " .. tostring(err))
				warn("[EggMonster] Could not spawn pair " .. i .. ": " .. tostring(err))
			end
			task.wait()
		elseif handMon then
			warn("[EggMonster] Monster " .. i .. " is placed by hand but egg " .. i .. " has no marker or placed model, so it was skipped")
		end
	end
	print("[EggMonster] Spawned " .. spawned .. " egg + monster pairs")
	if failed > 0 then
		status("EggMonster: spawned " .. spawned .. ", FAILED " .. failed .. ". First error - " .. firstError, true)
	elseif spawned == 0 then
		status("EggMonster: nothing to spawn. No EggSpawns markers and no hand-placed egg models were found.", true)
	elseif not safeLine then
		status("EggMonster: spawned " .. spawned .. " pairs, but NO part named SafeLine was found (rename your yellow line).", true)
	else
		status("EggMonster: spawned " .. spawned .. " egg + monster pairs", false)
	end

end

local okMain, errMain = pcall(main)
if not okMain then
	warn("[EggMonster] crashed: " .. tostring(errMain))
	status("EggMonster CRASHED: " .. tostring(errMain), true)
end
]]

=== SCRIPT: ServerScriptService/AnimServer (Script) ===
[[--!nonstrict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local remote = ReplicatedStorage:FindFirstChild("EggHatchFx")
if not remote then
remote = Instance.new("RemoteEvent")
remote.Name = "EggHatchFx"
remote.Parent = ReplicatedStorage
end
local ROLE = {
Head = "head", Snout = "head", Brow = "head", Skull = "head", UpperJaw = "head",
Horn = "head", HornTip = "head", NoseRing = "head", Tusk = "head",
Mouth = "jaw", LowerJaw = "jaw", Eye = "eye", Halo = "halo",
Tail = "tail", TailTip = "tail", TailFin = "tail",
Wing = "wing", WingBone = "wing", Fin = "fin", DorsalFin = "fin", DorsalGlow = "glow",
Spike = "spike", Crystal = "spike", Core = "core", Vein = "core",
Belly = "chest", Hump = "chest", Shoulders = "chest", Chest = "chest",
ChestPlate = "chest", Gut = "chest", Neck = "chest",
}
local function prep(model)
if model:GetAttribute("AnimRig") or not model:GetAttribute("Index") then
return
end
if model:FindFirstAncestor("MonsterPreview") then
return
end
local hum = model:FindFirstChildOfClass("Humanoid")
local root = model:FindFirstChild("HumanoidRootPart")
if not hum or not root then
return
end
model:SetAttribute("AnimRig", true)
local u = model:GetAttribute("Scale") or 1
local hasLowerJaw = model:FindFirstChild("LowerJaw", true) ~= nil
for _, d in ipairs(model:GetDescendants()) do
if d:IsA("Motor6D") and d:GetAttribute("Kind") and d.Part0 and d.Part1 then
local n = Instance.new("Motor6D")
n.Name = d.Name
n.Part0 = d.Part0
n.Part1 = d.Part1
n.C0 = CFrame.new(d.C0.Position) -- the resting pose, whatever angle the old loop left it at
n.C1 = d.C1
n:SetAttribute("AnimKind", d:GetAttribute("Kind"))
n:SetAttribute("AnimPhase", d:GetAttribute("Phase") or 0)
n.Parent = d.Parent
d:Destroy()
end
end
for _, d in ipairs(model:GetDescendants()) do
if d:IsA("WeldConstraint") and d.Part0 == root and d.Part1 and d.Part1 ~= root then
local p = d.Part1
local role = ROLE[p.Name]
if p.Name == "Tooth" then
if hasLowerJaw then
local y = root.CFrame:ToObjectSpace(p.CFrame).Position.Y
role = (y < -0.5 * u) and "jaw" or "head"
else
role = "jaw"
end
end
if role then
local w = Instance.new("Weld")
w.Name = "W"
w.Part0 = root
w.Part1 = p
w.C0 = root.CFrame:ToObjectSpace(p.CFrame)
w.Parent = p
p:SetAttribute("AnimRole", role)
d:Destroy()
end
end
end
CollectionService:AddTag(model, "EggMonster")
end
local function consider(inst)
if not inst:IsA("Model") then
return
end
if inst:GetAttribute("Index") or inst.Parent == workspace then
task.delay(0.15, function()
if inst.Parent then
local ok, err = pcall(prep, inst)
if not ok then
warn("[AnimServer] could not prepare " .. inst.Name .. ": " .. tostring(err))
end
end
end)
end
end
for _, d in ipairs(workspace:GetDescendants()) do
consider(d)
end
workspace.DescendantAdded:Connect(consider)
]]

=== SCRIPT: ServerScriptService/EggCarry (Script) ===
[[local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local okCfg, Config = pcall(function()
	return require(ReplicatedStorage:WaitForChild("GameConfig", 15))
end)
if not okCfg or type(Config) ~= "table" or not Config.Eggs then
	warn("[EggCarry] GameConfig missing: " .. tostring(Config))
	return
end
local EGGS = Config.Eggs
local EGG_HEIGHT = 2.4 -- studs tall while carried
local HOLD_FORWARD = 1.0 -- how far in front of the hand the egg centre sits
local HOLD_UP = 0.8 -- how far above the hand
local function addPart(tool, handle, name, size, offset, color, material)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material
	p.Anchored = false
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Massless = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CFrame = handle.CFrame * offset
	local w = Instance.new("Weld")
	w.Part0 = handle
	w.Part1 = p
	w.C0 = offset
	w.Parent = p
	p.Parent = tool
	return p
end
local function buildEggTool(eggId)
	local spec = EGGS[eggId]
	local layers = spec.Layers or { 4, 6, 7, 7, 7, 6, 5, 3 }
	local unit = EGG_HEIGHT / #layers
	local tool = Instance.new("Tool")
	tool.Name = spec.Name or "Egg"
	tool.ToolTip = spec.Name or "Egg"
	tool.RequiresHandle = true
	tool.CanBeDropped = false
	tool.ManualActivationOnly = true
	tool.Grip = CFrame.new(0, -HOLD_UP, HOLD_FORWARD)
	tool:SetAttribute("CarriedEggTool", true)
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.5, 0.5, 0.5)
	handle.Transparency = 1
	handle.CanCollide = false
	handle.CanTouch = false
	handle.CanQuery = false
	handle.Massless = true
	handle.Parent = tool
	local bottom = -(#layers * unit) / 2
	local stripeSet = {}
	for _, i in ipairs(spec.StripeLayers or {}) do
		stripeSet[i] = true
	end
	for i, w in ipairs(layers) do
		local stripe = spec.StripeColor ~= nil and stripeSet[i]
		addPart(
			tool, handle, "Layer" .. i,
			Vector3.new(w * unit, unit, w * unit),
			CFrame.new(0, bottom + (i - 0.5) * unit, 0),
			stripe and spec.StripeColor or spec.Color,
			stripe and Enum.Material.Neon or (spec.Material or Enum.Material.SmoothPlastic)
		)
	end
	for idx, s in ipairs(spec.Spots or {}) do
		local lw = layers[s.Layer] or 7
		addPart(
			tool, handle, "Spot" .. idx,
			Vector3.new(unit, unit, 0.12),
			CFrame.new(s.X * unit, bottom + (s.Layer - 0.5) * unit, -(lw * unit / 2 + 0.05)),
			spec.SpotColor or Color3.new(1, 1, 1),
			Enum.Material.SmoothPlastic
		)
	end
	local glow = spec.SpotColor or Color3.fromRGB(255, 240, 200)
	local att = Instance.new("Attachment")
	att.Parent = handle
	local em = Instance.new("ParticleEmitter")
	em.Rate = 6
	em.Lifetime = NumberRange.new(0.6, 1.0)
	em.Speed = NumberRange.new(0.5, 1.5)
	em.SpreadAngle = Vector2.new(180, 180)
	em.LightEmission = 0.8
	em.Color = ColorSequence.new(glow)
	em.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 0) })
	em.Parent = att
	local light = Instance.new("PointLight")
	light.Color = glow
	light.Range = 8
	light.Brightness = 0.8
	light.Parent = handle
	return tool
end
local active = {} -- [Player] = tool
local function clear(plr)
	local t = active[plr]
	active[plr] = nil
	if t then
		t:Destroy()
	end
	local holders = { plr.Character, plr:FindFirstChildOfClass("Backpack") }
	for _, h in ipairs(holders) do
		if h then
			for _, c in ipairs(h:GetChildren()) do
				if c:IsA("Tool") and c:GetAttribute("CarriedEggTool") then
					c:Destroy()
				end
			end
		end
	end
end
local function refresh(plr)
	clear(plr)
	local id = plr:GetAttribute("CarriedEgg")
	if typeof(id) ~= "string" or id == "" or not EGGS[id] then
		return
	end
	local char = plr.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return
	end
	local tool = buildEggTool(id)
	active[plr] = tool
	tool.Unequipped:Connect(function()
		task.defer(function()
			if active[plr] == tool and plr.Parent and hum.Parent and hum.Health > 0 and tool.Parent and tool.Parent ~= hum.Parent then
				hum:EquipTool(tool) -- the egg cannot be put away
			end
		end)
	end)
	tool.Parent = char -- parenting a Tool to the character equips it
end
local function onCharacter(plr, char)
	char.ChildAdded:Connect(function(c)
		if c.Name == "CarriedEggVisual" then
			c:Destroy() -- the old floating visual from the eggs script
		end
	end)
	local hum = char:WaitForChild("Humanoid", 10)
	if hum then
		hum.Died:Connect(function()
			clear(plr)
		end)
	end
	task.wait(0.3)
	if plr.Character == char then
		refresh(plr)
	end
end
local function onPlayer(plr)
	plr:GetAttributeChangedSignal("CarriedEgg"):Connect(function()
		refresh(plr)
	end)
	plr.CharacterAdded:Connect(function(char)
		task.spawn(onCharacter, plr, char)
	end)
	if plr.Character then
		task.spawn(onCharacter, plr, plr.Character)
	end
end
Players.PlayerAdded:Connect(onPlayer)
for _, p in ipairs(Players:GetPlayers()) do
	onPlayer(p)
end
Players.PlayerRemoving:Connect(function(plr)
	active[plr] = nil
end)
print("[EggCarry] ready")
]]

=== SCRIPT: ServerScriptService/TrailShopServer (Script) ===
[[local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local DSS = game:GetService("DataStoreService")
local CS = game:GetService("CollectionService")
local Config = require(RS:WaitForChild("TrailConfig"))
local byId = {}
for i, t in ipairs(Config.Trails) do
	t.Index = i
	byId[t.Id] = t
end
local function getObj(class, name)
	local o = RS:FindFirstChild(name)
	if o and not o:IsA(class) then
		o:Destroy()
		o = nil
	end
	if not o then
		o = Instance.new(class)
		o.Name = name
		o.Parent = RS
	end
	return o
end
local fn = getObj("RemoteFunction", "TrailShopFn")
local openRemote = getObj("RemoteEvent", "TrailShopOpen")
local store
pcall(function()
	store = DSS:GetDataStore("TrailShop_v1")
end)
local data = {} -- [Player] = { owned = {[id]=true}, equipped = id or nil }
local loaded = {}
local pending = 0
local lastCall = {}
local warned = false
local function money(plr)
	local m = plr:GetAttribute("Money")
	return typeof(m) == "number" and m or 0
end
local function spend(plr, amount)
	if typeof(_G.AddPlayerMoney) == "function" then
		_G.AddPlayerMoney(plr, -amount)
	else
		plr:SetAttribute("Money", money(plr) - amount)
	end
end
local function buildVisual(plr)
	local char = plr.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then
		return
	end
	for _, n in ipairs({ "ShopTrailA0", "ShopTrailA1", "ShopTrail", "ShopTrailFx" }) do
		local o = hrp:FindFirstChild(n)
		if o then
			o:Destroy()
		end
	end
	local d = data[plr]
	local t = d and d.equipped and byId[d.equipped]
	if not t then
		return
	end
	local a0 = Instance.new("Attachment")
	a0.Name = "ShopTrailA0"
	a0.Position = Vector3.new(0, 0.9, 0)
	a0.Parent = hrp
	local a1 = Instance.new("Attachment")
	a1.Name = "ShopTrailA1"
	a1.Position = Vector3.new(0, -0.9, 0)
	a1.Parent = hrp
	local pts = {}
	local n = #t.Colors
	if n == 1 then
		table.insert(pts, ColorSequenceKeypoint.new(0, t.Colors[1]))
		table.insert(pts, ColorSequenceKeypoint.new(1, t.Colors[1]))
	else
		for i, c in ipairs(t.Colors) do
			table.insert(pts, ColorSequenceKeypoint.new((i - 1) / (n - 1), c))
		end
	end
	local seq = ColorSequence.new(pts)
	local tr = Instance.new("Trail")
	tr.Name = "ShopTrail"
	tr.Attachment0 = a0
	tr.Attachment1 = a1
	tr.Color = seq
	tr.Lifetime = 0.6 + 0.05 * t.Index
	tr.LightEmission = 1
	tr.MinLength = 0.05
	tr.FaceCamera = true
	tr.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.05), NumberSequenceKeypoint.new(1, 1) })
	tr.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.15) })
	tr.Parent = hrp
	if t.Index >= 5 then
		local pe = Instance.new("ParticleEmitter")
		pe.Name = "ShopTrailFx"
		pe.Color = seq
		pe.Rate = 12 + t.Index * 4
		pe.Lifetime = NumberRange.new(0.6, 1.1)
		pe.Speed = NumberRange.new(1, 3)
		pe.SpreadAngle = Vector2.new(180, 180)
		pe.LightEmission = 1
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 0) })
		pe.Parent = hrp
	end
end
local function applyAttrs(plr)
	local d = data[plr]
	local t = d and d.equipped and byId[d.equipped]
	plr:SetAttribute("TrailId", t and t.Id or "")
	plr:SetAttribute("TrailSpeedMult", t and t.Mult or 1)
	plr:SetAttribute("TrailJumpMult", t and t.Mult or 1)
	buildVisual(plr)
end
local function save(plr)
	local d = data[plr]
	if not store or not d or not loaded[plr] then
		return
	end
	local list = {}
	for id in pairs(d.owned) do
		table.insert(list, id)
	end
	local payload = { owned = list, equipped = d.equipped }
	pending += 1
	for attempt = 1, 4 do
		local ok, err = pcall(function()
			store:SetAsync("T_" .. plr.UserId, payload)
		end)
		if ok then
			break
		end
		if not warned then
			warned = true
			warn("[TrailShop] save failed: " .. tostring(err) .. "  (in Studio: publish the place and enable Studio Access to API Services)")
		end
		task.wait(attempt)
	end
	pending -= 1
end
local function load(plr)
	data[plr] = { owned = {}, equipped = nil }
	if store then
		local ok, saved
		for attempt = 1, 4 do
			ok, saved = pcall(function()
				return store:GetAsync("T_" .. plr.UserId)
			end)
			if ok then
				break
			end
			task.wait(attempt)
		end
		if ok then
			if typeof(saved) == "table" then
				for _, id in ipairs(saved.owned or {}) do
					if byId[id] then
						data[plr].owned[id] = true
					end
				end
				if typeof(saved.equipped) == "string" and data[plr].owned[saved.equipped] then
					data[plr].equipped = saved.equipped
				end
			end
			loaded[plr] = true
		else
			warn("[TrailShop] could not read the save for " .. plr.Name .. ", trails will not be saved this session")
		end
	end
	if plr.Parent then
		applyAttrs(plr)
	end
end
local function state(plr)
	local d = data[plr]
	local owned = {}
	if d then
		for id in pairs(d.owned) do
			owned[id] = true
		end
	end
	return { owned = owned, equipped = d and d.equipped or "", money = money(plr) }
end
fn.OnServerInvoke = function(plr, action, id)
	local now = os.clock()
	if now - (lastCall[plr] or 0) < 0.15 then
		return { ok = false, msg = "Slow down", state = state(plr) }
	end
	lastCall[plr] = now
	local d = data[plr]
	if not d then
		return { ok = false, msg = "Loading, try again in a second", state = state(plr) }
	end
	if action == "State" then
		return { ok = true, state = state(plr) }
	end
	if action == "Unequip" then
		d.equipped = nil
		applyAttrs(plr)
		task.spawn(save, plr)
		return { ok = true, msg = "Trail removed", state = state(plr) }
	end
	if typeof(id) ~= "string" or not byId[id] then
		return { ok = false, msg = "Unknown trail", state = state(plr) }
	end
	local t = byId[id]
	if action == "Buy" then
		if d.owned[id] then
			return { ok = false, msg = "You already own this trail", state = state(plr) }
		end
		if money(plr) < t.Price then
			return { ok = false, msg = "Not enough money", state = state(plr) }
		end
		spend(plr, t.Price)
		d.owned[id] = true
		d.equipped = id
		applyAttrs(plr)
		task.spawn(save, plr)
		return { ok = true, msg = t.Name .. " bought and equipped!", state = state(plr) }
	elseif action == "Equip" then
		if not d.owned[id] then
			return { ok = false, msg = "You do not own this trail", state = state(plr) }
		end
		d.equipped = id
		applyAttrs(plr)
		task.spawn(save, plr)
		return { ok = true, msg = t.Name .. " equipped", state = state(plr) }
	end
	return { ok = false, msg = "Unknown request", state = state(plr) }
end
local hooked = {}
local function hookPrompt(p)
	if hooked[p] or not p:IsA("ProximityPrompt") then
		return
	end
	hooked[p] = true
	p.Triggered:Connect(function(plr)
		openRemote:FireClient(plr)
	end)
end
for _, p in ipairs(CS:GetTagged("TrailShopPrompt")) do
	hookPrompt(p)
end
CS:GetInstanceAddedSignal("TrailShopPrompt"):Connect(hookPrompt)
local function watch(plr)
	plr:SetAttribute("TrailId", "")
	plr:SetAttribute("TrailSpeedMult", 1)
	plr:SetAttribute("TrailJumpMult", 1)
	plr.CharacterAdded:Connect(function(char)
		char:WaitForChild("HumanoidRootPart", 10)
		task.wait(0.3)
		buildVisual(plr)
	end)
	task.spawn(load, plr)
end
Players.PlayerAdded:Connect(watch)
for _, p in ipairs(Players:GetPlayers()) do
	watch(p)
end
Players.PlayerRemoving:Connect(function(plr)
	task.spawn(save, plr)
	task.delay(5, function()
		data[plr] = nil
		loaded[plr] = nil
		lastCall[plr] = nil
	end)
end)
game:BindToClose(function()
	for _, p in ipairs(Players:GetPlayers()) do
		task.spawn(save, p)
	end
	task.wait(0.5)
	local t = 0
	while pending > 0 and t < 25 do
		task.wait(0.25)
		t += 0.25
	end
end)
print("[TrailShop] ready")
]]

=== SCRIPT: ServerScriptService/StageBoundary (Script) ===
[[local Players = game:GetService("Players")
local MARGIN = 8              -- studs outside the inner walls that still count as inside (walls are ~6 thick)
local DROP = 40               -- studs below a stage floor before it counts as out (only matters outside every stage)
local CEILING_EXTRA = 2500    -- how far above the top of the walls you may jump (jump power can be huge, so this is generous)
local CHECK_EVERY = 0.25      -- seconds between checks
local GRACE = 3               -- seconds after spawning / teleporting when nothing is checked
local LOBBY_ABOVE = 400       -- the lobby counts as everything in front of the first stage up to this high
local PRINT_TELEPORTS = true
local stagesFolder = workspace:WaitForChild("stages", 30)
if not stagesFolder then
	warn("[Boundary] no Workspace.stages folder")
	return
end
local function aabb(p)
	local cf, s = p.CFrame, p.Size * 0.5
	local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
	local hx = math.abs(r.X) * s.X + math.abs(u.X) * s.Y + math.abs(l.X) * s.Z
	local hy = math.abs(r.Y) * s.X + math.abs(u.Y) * s.Y + math.abs(l.Y) * s.Z
	local hz = math.abs(r.Z) * s.X + math.abs(u.Z) * s.Y + math.abs(l.Z) * s.Z
	local c = cf.Position
	return c.X - hx, c.X + hx, c.Y - hy, c.Y + hy, c.Z - hz, c.Z + hz
end
local regions = {}
for _, st in ipairs(stagesFolder:GetChildren()) do
	if st:IsA("Folder") or st:IsA("Model") then
		local floor, walls, obst = nil, {}, {}
		for _, d in ipairs(st:GetDescendants()) do
			if d:IsA("BasePart") and not d:FindFirstAncestor("Props") then
				local n = string.lower(d.Name)
				if string.find(n, "floor", 1, true) then
					if not floor or d.Size.X * d.Size.Z > floor.Size.X * floor.Size.Z then floor = d end
				elseif string.find(n, "wall", 1, true) then
					table.insert(walls, d)
				elseif string.find(n, "obst", 1, true) then
					table.insert(obst, d)
				end
			end
		end
		if floor then
			local fx0, fx1, _, fy1, fz0, fz1 = aabb(floor)
			local cx = (fx0 + fx1) / 2
			local innerL, innerR
			local topY = fy1 + 200
			for _, w in ipairs(walls) do
				local x0, x1, _, y1 = aabb(w)
				topY = math.max(topY, y1)
				if (x0 + x1) / 2 > cx then innerR = math.min(innerR or 1e9, x0) else innerL = math.max(innerL or -1e9, x1) end
			end
			for _, o in ipairs(obst) do
				local _, _, _, y1 = aabb(o)
				topY = math.max(topY, y1)
			end
			innerL = innerL or (fx0 + 6)
			innerR = innerR or (fx1 - 6)
			table.insert(regions, {
				name = st.Name,
				x0 = innerL - MARGIN, x1 = innerR + MARGIN,
				z0 = fz0 - 4, z1 = fz1 + 4,
				y0 = fy1 - DROP, y1 = topY + CEILING_EXTRA,
				start = Vector3.new((innerL + innerR) / 2, fy1 + 6, fz1 - 20),
				top = fy1,
			})
		end
	end
end
if #regions == 0 then
	warn("[Boundary] no stages with a floor were found")
	return
end
table.sort(regions, function(a, b) return a.top < b.top end)
local first = regions[1]
print(("[Boundary] watching %d stages"):format(#regions))
local function regionAt(p)
	for _, r in ipairs(regions) do
		if p.X >= r.x0 and p.X <= r.x1 and p.Z >= r.z0 and p.Z <= r.z1 and p.Y >= r.y0 and p.Y <= r.y1 then
			return r
		end
	end
	return nil
end
local function inLobby(p)
	return p.Z > first.z1 - 9 and p.Y < first.top + LOBBY_ABOVE
end
local state = {}
local function reset(plr)
	state[plr] = { onStages = false, safe = nil, region = nil, grace = os.clock() + GRACE }
end
Players.PlayerAdded:Connect(function(plr)
	reset(plr)
	plr.CharacterAdded:Connect(function() reset(plr) end)
end)
Players.PlayerRemoving:Connect(function(plr) state[plr] = nil end)
for _, plr in ipairs(Players:GetPlayers()) do
	reset(plr)
	plr.CharacterAdded:Connect(function() reset(plr) end)
end
local function sendBack(plr, st, reason)
	local char = plr.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	local dest = st.safe or (st.region and st.region.start) or nil
	if not dest then return end
	char:PivotTo(CFrame.new(dest + Vector3.new(0, 4, 0)))
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.AssemblyAngularVelocity = Vector3.zero
	st.grace = os.clock() + GRACE
	if PRINT_TELEPORTS then
		print(("[Boundary] %s was out of bounds (%s) and was sent back"):format(plr.Name, reason))
	end
end
while true do
	task.wait(CHECK_EVERY)
	local now = os.clock()
	for plr, st in pairs(state) do
		local char = plr.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hrp and hum and hum.Health > 0 and now >= st.grace and not plr:GetAttribute("NoBoundary") then
			local p = hrp.Position
			local r = regionAt(p)
			if r then
				st.onStages = true
				st.region = r
				if hum.FloorMaterial ~= Enum.Material.Air then
					st.safe = p
				end
			elseif inLobby(p) then
				st.onStages = false
				st.safe = nil
			elseif st.onStages then
				sendBack(plr, st, "outside every stage")
			end
		end
	end
end
]]

=== SCRIPT: ServerScriptService/EggInventory (Script) ===
[[local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local MAX = 10
local cfgOk, Config = pcall(function() return require(RS:WaitForChild("GameConfig", 15)) end)
local EGGS = (cfgOk and type(Config) == "table" and Config.Eggs) or {}
local function remote(name)
	local r = RS:FindFirstChild(name)
	if not r then
		r = Instance.new("RemoteEvent")
		r.Name = name
		r.Parent = RS
	end
	return r
end
local selectRemote = remote("SelectCarriedEgg")
local noticeRemote = remote("EggInventoryNotice")
local inv = {}
local function sync(plr, st)
	st.sel = math.clamp(st.sel, 1, math.max(1, #st.list))
	plr:SetAttribute("CarriedEggs", table.concat(st.list, ","))
	plr:SetAttribute("CarriedEggCount", #st.list)
	plr:SetAttribute("CarriedEggSel", (#st.list > 0) and st.sel or 0)
	plr:SetAttribute("CarriedEgg", st.list[st.sel] or "")
end
local function state(plr)
	local st = inv[plr]
	if not st then
		st = { list = {}, sel = 1 }
		inv[plr] = st
		sync(plr, st)
	end
	return st
end
local function onPlayer(plr)
	local st = state(plr)
	plr:GetAttributeChangedSignal("CarriedEgg"):Connect(function()
		local s = inv[plr]
		if not s then return end
		local v = plr:GetAttribute("CarriedEgg")
		local exp = s.list[s.sel] or ""
		if v == exp then return end
		if v == "" then
			table.remove(s.list, s.sel)
			s.sel = math.min(s.sel, #s.list)
		elseif EGGS[v] and #s.list < MAX then
			table.insert(s.list, v)
			s.sel = #s.list
		end
		sync(plr, s)
	end)
	plr.CharacterAdded:Connect(function()
		local s = inv[plr]
		if s then
			s.list = {}
			s.sel = 1
			sync(plr, s)
		end
	end)
end
Players.PlayerAdded:Connect(onPlayer)
for _, p in ipairs(Players:GetPlayers()) do onPlayer(p) end
Players.PlayerRemoving:Connect(function(plr) inv[plr] = nil end)
selectRemote.OnServerEvent:Connect(function(plr, idx)
	local st = inv[plr]
	if not st or typeof(idx) ~= "number" then return end
	idx = math.floor(idx)
	if idx >= 1 and idx <= #st.list and idx ~= st.sel then
		st.sel = idx
		sync(plr, st)
	end
end)
local function give(plr, eggId)
	if typeof(eggId) ~= "string" or not EGGS[eggId] then return false end
	local st = state(plr)
	if #st.list >= MAX then
		noticeRemote:FireClient(plr, "Inventory full (" .. MAX .. "/" .. MAX .. ") - place an egg in your base first")
		return false
	end
	table.insert(st.list, eggId)
	st.sel = #st.list
	sync(plr, st)
	return true
end
local function clear(plr, eggId)
	local st = inv[plr]
	if not st or #st.list == 0 then return end
	local at = st.sel
	if typeof(eggId) == "string" and eggId ~= "" then
		at = table.find(st.list, eggId) or at
	end
	table.remove(st.list, at)
	st.sel = math.min(st.sel, #st.list)
	sync(plr, st)
end
task.spawn(function()
	local waited = 0
	while typeof(_G.GiveCarriedEgg) ~= "function" and waited < 60 do
		task.wait(0.25)
		waited += 0.25
	end
	_G.GiveCarriedEgg = give
	_G.ClearCarriedEgg = clear
	_G.GetCarriedEggs = function(plr)
		local st = inv[plr]
		return st and table.clone(st.list) or {}
	end
	print("[EggInventory] ready (max " .. MAX .. " eggs per player)")
end)
]]

=== SCRIPT: ServerScriptService/JumpMinigameServer (Script) ===
[[--!nonstrict
-- Script (not LocalScript) in ServerScriptService, named JumpMinigameServer.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

-- ===== Settings =====
local CHARGE_TIME = 10            -- seconds the player has to click
local MIN_CHARGE_TIME = 0.8       -- earliest moment the jump can be released
local COOLDOWN = 3                -- seconds before you can start another jump after coming back
local START_DISTANCE = 8          -- how close to the SafeLine you must stand
local MIN_POWER_FACTOR = 0.6      -- a weak charge gives 60% of the jump, PERFECT gives 100%
local DISTANCE_SCALE = 1          -- multiplies the whole jump distance (0.8 = 20% shorter, 1.2 = 20% longer)
local MAX_DISTANCE = 130          -- the farthest any jump can ever go (studs)
local SYNERGY = 1                 -- bonus studs because jump power AND speed both count
local HOVER_HEIGHT = 3            -- how far the player floats up while powering up
local WINDUP = 0.3                -- crouch time between pressing SPACE and the launch
local MAX_POWER_PER_SECOND = 0.9  -- anti-cheat: power can never grow faster than this

-- aiming and landing
local AIM_ASSIST_DEGREES = 25     -- an egg this close to where you aim is aimed at for you (0 = off)
local LAND_ASSIST_STUDS = 12      -- if the egg is this close to your max range you land right by it (0 = off)
local EGG_STAND_OFFSET = 5        -- with landing assist you land this far in front of the egg
local EGG_REACH = 14              -- after landing, an egg this close can still be grabbed
local PICKUP_WAIT = 12            -- (only used while the map has no EggZone parts) seconds you wait for the egg
local ZONE_TIMEOUT = 90           -- seconds you may stay in the egg zone run before it ends on its own (0 = never)
local TELEPORT_BACK_AFTER_EGG = true -- true: grabbing an egg in the zone sends you back to the line
local MISS_DELAY = 1.8            -- seconds before you are sent back after a miss
local SUCCESS_DELAY = 1.2         -- seconds before you are sent back after grabbing the egg

-- ===== How many studs high you jump =====
-- {stat, studs} points. In between the game blends smoothly, past the last point it grows slowly.
-- Jump power:  20 -> 10,  30 -> 12,  60 -> 14
-- Speed:       50 -> 12
local JUMP_CURVE = { { 0, 6 }, { 20, 10 }, { 30, 12 }, { 60, 14 } }
local SPEED_CURVE = { { 0, 5 }, { 16, 9 }, { 50, 12 }, { 100, 14 } }

local function curve(points, x, tail)
	if x <= points[1][1] then
		return points[1][2]
	end
	for i = 2, #points do
		local a, b = points[i - 1], points[i]
		if x <= b[1] then
			local t = (x - a[1]) / (b[1] - a[1])
			return a[2] + (b[2] - a[2]) * t
		end
	end
	local last = points[#points]
	return last[2] + (tail or 2.5) * math.log(x / last[1], 2)
end

-- jump curve and speed curve averaged, plus a 1 stud bonus.
-- Example: jump power 30 (12 studs) + speed 50 (12 studs) = 13 studs.
local function computeHeight(jumpPower, speed)
	local h = (curve(JUMP_CURVE, jumpPower) + curve(SPEED_CURVE, speed)) / 2 + SYNERGY
	return math.clamp(h, 4, 80)
end
-- How far FORWARD you fly (studs). Speed is the main driver, jump power adds a little.
-- Tuned so that 4000 speed + 4000 jump gives about 89 studs at AWESOME and about 100 at PERFECT.
-- Speed is about two thirds of the distance, jump power about one third.
local SPEED_DIST_CURVE = { { 0, 8 }, { 16, 25 }, { 50, 36 }, { 100, 43 }, { 200, 48 } }
local JUMP_DIST_CURVE = { { 0, 0 }, { 50, 10 }, { 100, 16 }, { 200, 20 } }

local function computeDistance(jumpPower, speed)
	local d = curve(SPEED_DIST_CURVE, speed, 4) + curve(JUMP_DIST_CURVE, jumpPower, 3.5)
	return math.clamp(d * DISTANCE_SCALE, 6, MAX_DISTANCE)
end
-- ===== end of curves =====

for _, t in ipairs({ { 20, 16 }, { 30, 50 }, { 50, 16 }, { 100, 100 }, { 1000, 1000 }, { 4000, 4000 }, { 9999, 9999 } }) do
	print(string.format("[JumpMinigame] jump power %d + speed %d = %.1f studs high, %.1f studs far", t[1], t[2], computeHeight(t[1], t[2]), computeDistance(t[1], t[2])))
end

local remote = ReplicatedStorage:FindFirstChild("JumpMinigame")
if not remote then
	remote = Instance.new("RemoteEvent")
	remote.Name = "JumpMinigame"
	remote.Parent = ReplicatedStorage
end

local GOLD = Color3.fromRGB(255, 210, 60)
local ORANGE = Color3.fromRGB(255, 130, 20)
local ICE = Color3.fromRGB(150, 235, 255)
local WHITE = Color3.new(1, 1, 1)
local RANK_AT = { 0.15, 0.40, 0.70, 0.999 }

local sessions = {}
local cooldownUntil = {}

local function rankOf(p)
	local r = 0
	for i, t in ipairs(RANK_AT) do
		if p >= t then
			r = i
		end
	end
	return r
end

local function safe(fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok then
		warn("[JumpMinigame] effect error: " .. tostring(err))
	end
end

local function fire(player, ...)
	pcall(function(...)
		remote:FireClient(player, ...)
	end, ...)
end

-- ===== SafeLine =====
local function findLine()
	local l = workspace:FindFirstChild("SafeLine", true)
	if l and l:IsA("BasePart") then
		return l
	end
	return nil
end

local function nearLine(line, pos)
	local lp = line.CFrame:PointToObjectSpace(pos)
	local dx = math.max(math.abs(lp.X) - line.Size.X / 2, 0)
	local dz = math.max(math.abs(lp.Z) - line.Size.Z / 2, 0)
	return math.sqrt(dx * dx + dz * dz) <= START_DISTANCE and math.abs(lp.Y) <= 14
end

local function readStats(hum)
	local jp = hum.UseJumpPower and hum.JumpPower or hum.JumpHeight * (50 / 7.2)
	return jp, hum.WalkSpeed
end

-- eggs that can still be grabbed (spawned by the egg spawner, or placed by hand)
local function findEggs()
	local list = {}
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("Model") and d.PrimaryPart then
			local isEgg = string.sub(d.Name, 1, 9) == "WorldEgg_" or (d:GetAttribute("EggId") and d:FindFirstChild("Layer1"))
			if isEgg then
				local prompt = d.PrimaryPart:FindFirstChildOfClass("ProximityPrompt")
				if prompt and prompt.Enabled then
					table.insert(list, d)
				end
			end
		end
	end
	return list
end

-- EGG ZONES: any Part named  EggZone  (or any Part inside a Folder/Model named  EggZones )
local function zoneParts()
	local list = {}
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("BasePart") and (d.Name == "EggZone" or (d.Parent and d.Parent.Name == "EggZones")) then
			table.insert(list, d)
		end
	end
	return list
end

local function inZone(part, pos)
	local lp = part.CFrame:PointToObjectSpace(pos)
	return math.abs(lp.X) <= part.Size.X / 2
		and math.abs(lp.Z) <= part.Size.Z / 2
		and lp.Y >= -part.Size.Y / 2 - 8
		and lp.Y <= part.Size.Y / 2 + 25
end

local function flatten(v)
	local f = Vector3.new(v.X, 0, v.Z)
	if f.Magnitude < 0.01 then
		return nil
	end
	return f.Unit
end

local function pickTarget(origin, aim, eggs)
	local best, bestAng = nil, math.rad(AIM_ASSIST_DEGREES)
	for _, e in ipairs(eggs) do
		local d = flatten(e.PrimaryPart.Position - origin)
		if d then
			local ang = math.acos(math.clamp(d:Dot(aim), -1, 1))
			if ang < bestAng then
				best, bestAng = e, ang
			end
		end
	end
	return best
end

-- ===== effects =====
local function ring(pos, color, from, to, time, thick)
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Cylinder
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Transparency = 0.1
	p.Size = Vector3.new(thick or 0.4, from, from)
	p.CFrame = CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(90))
	p.Parent = workspace
	TweenService:Create(p, TweenInfo.new(time, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(thick or 0.4, to, to),
		Transparency = 1,
	}):Play()
	Debris:AddItem(p, time + 0.2)
end

local function burst(pos, color, to, time)
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Ball
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Transparency = 0.2
	p.Size = Vector3.new(2, 2, 2)
	p.CFrame = CFrame.new(pos)
	p.Parent = workspace
	TweenService:Create(p, TweenInfo.new(time, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(to, to, to),
		Transparency = 1,
	}):Play()
	Debris:AddItem(p, time + 0.2)
end

local function rocks(center, count)
	for _ = 1, count do
		local a = math.random() * math.pi * 2
		local r = 5 + math.random() * 5
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Material = Enum.Material.Slate
		p.Color = Color3.fromRGB(115, 105, 100)
		local s = 0.6 + math.random() * 1.1
		p.Size = Vector3.new(s, s * 0.8, s * 1.1)
		local start = center + Vector3.new(math.cos(a) * r, 0.3, math.sin(a) * r)
		p.CFrame = CFrame.new(start) * CFrame.Angles(math.random() * 3, math.random() * 3, 0)
		p.Parent = workspace
		local up = start + Vector3.new(0, 3 + math.random() * 4, 0)
		TweenService:Create(p, TweenInfo.new(1.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			CFrame = CFrame.new(up) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6),
		}):Play()
		task.delay(1.9, function()
			if p.Parent then
				TweenService:Create(p, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
					CFrame = CFrame.new(start) * CFrame.Angles(math.random() * 6, math.random() * 6, 0),
					Transparency = 1,
				}):Play()
			end
		end)
		Debris:AddItem(p, 3)
	end
end

local function buildAura(s)
	local hl = Instance.new("Highlight")
	hl.FillColor = GOLD
	hl.OutlineColor = ORANGE
	hl.FillTransparency = 0.9
	hl.OutlineTransparency = 0.5
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Parent = s.char
	s.hl = hl

	local f = Instance.new("Fire")
	f.Color = GOLD
	f.SecondaryColor = ORANGE
	f.Size = 3
	f.Heat = 8
	f.Parent = s.hrp
	s.fire = f

	local sp = Instance.new("Sparkles")
	sp.SparkleColor = GOLD
	sp.Enabled = false
	sp.Parent = s.hrp
	s.sparkles = sp

	local l = Instance.new("PointLight")
	l.Color = GOLD
	l.Brightness = 1
	l.Range = 12
	l.Parent = s.hrp
	s.light = l

	local em = Instance.new("ParticleEmitter")
	em.Color = ColorSequence.new(GOLD, ORANGE)
	em.Size = NumberSequence.new(0.9, 0)
	em.Lifetime = NumberRange.new(0.6, 1.2)
	em.Rate = 8
	em.Speed = NumberRange.new(8, 18)
	em.SpreadAngle = Vector2.new(30, 30)
	em.EmissionDirection = Enum.NormalId.Top
	em.Acceleration = Vector3.new(0, 12, 0)
	em.LightEmission = 1
	em.Transparency = NumberSequence.new(0.1, 1)
	em.Parent = s.hrp
	s.em = em

	s.fx = { hl, f, sp, l, em }
end

local function applyPower(s)
	if not s.hl then
		return
	end
	local p = s.power
	local top = rankOf(p) >= 4
	local c1 = top and ICE or GOLD
	local c2 = top and WHITE or ORANGE
	s.hl.FillColor = c1
	s.hl.OutlineColor = c2
	s.hl.FillTransparency = 0.9 - 0.6 * p
	s.hl.OutlineTransparency = 0.5 - 0.5 * p
	s.fire.Color = c1
	s.fire.SecondaryColor = c2
	s.fire.Size = math.clamp(3 + 22 * p, 2, 30)
	s.fire.Heat = 8 + 14 * p
	s.sparkles.SparkleColor = c1
	s.sparkles.Enabled = p > 0.25
	s.light.Color = c1
	s.light.Brightness = 1 + 6 * p
	s.light.Range = 12 + 18 * p
	s.em.Color = ColorSequence.new(c1, c2)
	s.em.Rate = 8 + 110 * p
	s.hoverTarget = HOVER_HEIGHT * p
	s.shakeAmp = 0.04 + 0.28 * p
end

local function startLightning(s)
	if s.beams or not s.fx then
		return
	end
	s.beams = {}
	for _ = 1, 4 do
		local a0 = Instance.new("Attachment")
		a0.Parent = s.hrp
		local a1 = Instance.new("Attachment")
		a1.Parent = s.hrp
		local b = Instance.new("Beam")
		b.Attachment0 = a0
		b.Attachment1 = a1
		b.Color = ColorSequence.new(WHITE, ICE)
		b.LightEmission = 1
		b.LightInfluence = 0
		b.Width0 = 0.28
		b.Width1 = 0.08
		b.Segments = 10
		b.FaceCamera = true
		b.Parent = s.hrp
		table.insert(s.beams, { a0, a1, b })
		table.insert(s.fx, a0)
		table.insert(s.fx, a1)
		table.insert(s.fx, b)
	end
end

local function flickerLightning(s)
	if not s.beams then
		return
	end
	for _, t in ipairs(s.beams) do
		local a = math.random() * math.pi * 2
		t[1].Position = Vector3.new(math.cos(a) * 1.2, math.random() * 4 - 2, math.sin(a) * 1.2)
		local a2 = a + (math.random() - 0.5) * 1.4
		local d = 3 + math.random() * 5
		t[2].Position = Vector3.new(math.cos(a2) * d, math.random() * 8 - 3, math.sin(a2) * d)
		t[3].CurveSize0 = (math.random() - 0.5) * 6
		t[3].CurveSize1 = (math.random() - 0.5) * 6
	end
end

local function onRankUp(s, newRank)
	local ground = s.baseCF.Position - Vector3.new(0, s.hip, 0)
	ring(ground + Vector3.new(0, 0.2, 0), newRank >= 4 and ICE or GOLD, 4, 14 + newRank * 8, 0.7, 0.35)
	if newRank >= 2 then
		rocks(ground, 2 + newRank)
	end
	if newRank >= 3 then
		startLightning(s)
	end
	if newRank >= 4 then
		burst(s.hrp.Position, ICE, 14, 0.6)
	end
end

local function addTrail(s)
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 1.5, 0)
	a0.Parent = s.hrp
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -1.5, 0)
	a1.Parent = s.hrp
	local tr = Instance.new("Trail")
	tr.Attachment0 = a0
	tr.Attachment1 = a1
	tr.Lifetime = 0.7
	tr.Color = ColorSequence.new(WHITE, GOLD)
	tr.Transparency = NumberSequence.new(0.1, 1)
	tr.LightEmission = 1
	tr.WidthScale = NumberSequence.new(2.5, 0)
	tr.Parent = s.hrp
	table.insert(s.fx, a0)
	table.insert(s.fx, a1)
	table.insert(s.fx, tr)
end

-- ===== session handling =====
local function restoreStats(s)
	if s.statsRestored or not s.saved then
		return
	end
	s.statsRestored = true
	if s.hum and s.hum.Parent and s.hum.Health > 0 then
		s.hum.WalkSpeed = s.saved.WalkSpeed
		s.hum.JumpPower = s.saved.JumpPower
		s.hum.JumpHeight = s.saved.JumpHeight
		s.hum.AutoRotate = s.saved.AutoRotate
	end
end

local function cleanup(s)
	if s.cleaned then
		return
	end
	s.cleaned = true
	s.state = "done"
	if sessions[s.player] == s then
		sessions[s.player] = nil
	end
	if s.diedConn then
		s.diedConn:Disconnect()
	end
	if s.hrp and s.hrp.Parent and s.hrp.Anchored then
		s.hrp.Anchored = false
	end
	restoreStats(s)
	if s.hl and s.hl.Parent then
		TweenService:Create(s.hl, TweenInfo.new(0.5), { FillTransparency = 1, OutlineTransparency = 1 }):Play()
		Debris:AddItem(s.hl, 0.6)
	end
	for _, inst in ipairs(s.fx or {}) do
		if inst ~= s.hl then
			pcall(function()
				inst:Destroy()
			end)
		end
	end
	fire(s.player, "End")
end

local function startShake(s)
	task.spawn(function()
		local last = os.clock()
		local nextFlicker = 0
		while (s.state == "charging" or s.state == "winding") and s.hrp.Parent do
			task.wait(1 / 30)
			local now = os.clock()
			local dt = now - last
			last = now
			s.hover += (s.hoverTarget - s.hover) * math.min(1, dt * (s.state == "winding" and 16 or 4))
			if s.aim then
				local pos = s.baseCF.Position
				s.baseCF = s.baseCF:Lerp(CFrame.lookAt(pos, pos + s.aim), math.min(1, dt * 8))
			end
			local a = s.shakeAmp
			s.hrp.CFrame = s.baseCF + Vector3.new((math.random() - 0.5) * a, s.hover + (math.random() - 0.5) * a * 0.4, (math.random() - 0.5) * a)
			if now >= nextFlicker then
				nextFlicker = now + 0.1
				safe(flickerLightning, s)
			end
		end
	end)
end

local function finish(s, success)
	if s.cleaned then
		return
	end
	print("[JumpMinigame] " .. s.player.Name .. " run finished, grabbed egg: " .. tostring(success))
	s.state = "finishing"
	if success then
		safe(burst, s.hrp.Position, GOLD, 18, 0.6)
		task.wait(SUCCESS_DELAY)
	end
	if s.hrp.Parent and s.hum.Health > 0 then
		safe(burst, s.hrp.Position, WHITE, 12, 0.4)
		s.hrp.Anchored = true
		s.char:PivotTo(s.startCF)
		s.hrp.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
		s.hrp.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
		safe(burst, s.startCF.Position, WHITE, 12, 0.4)
		safe(ring, s.startCF.Position - Vector3.new(0, s.hip - 0.2, 0), GOLD, 3, 20, 0.5, 0.3)
		s.hrp.Anchored = false
	end
	cooldownUntil[s.player] = os.clock() + COOLDOWN
	fire(s.player, "Unlock", { Success = success })
	cleanup(s)
end

local function land(s)
	if s.cleaned then
		return
	end
	if not s.hrp.Parent or s.hum.Health <= 0 then
		cleanup(s)
		return
	end
	local ground = s.hrp.Position - Vector3.new(0, s.hip, 0)
	safe(ring, ground + Vector3.new(0, 0.2, 0), GOLD, 4, 26, 0.6, 0.35)
	safe(ring, ground + Vector3.new(0, 0.2, 0), WHITE, 2, 16, 0.4, 0.3)
	safe(burst, ground + Vector3.new(0, 1.5, 0), GOLD, 10, 0.4)

	print("[JumpMinigame] " .. s.player.Name .. " landed")
	s.state = "landed"
	s.hrp.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
	s.hrp.Anchored = true -- frozen: nobody walks after a jump unless they reached an egg zone

	local zones = zoneParts()
	local useZones = #zones > 0
	local inside = false
	for _, z in ipairs(zones) do
		if inZone(z, s.hrp.Position) then
			inside = true
			break
		end
	end
	if not useZones and not s.warnedNoZones then
		s.warnedNoZones = true
		print("[JumpMinigame] no part named EggZone found, so landing next to an egg counts instead. Add EggZone parts to use zones.")
	end

	-- landed inside an egg zone: you are free to move and can grab an egg
	if useZones and inside then
		print("[JumpMinigame] " .. s.player.Name .. " reached an egg zone")
		fire(s.player, "Landed", { Zone = true })
		s.hrp.Anchored = false
		restoreStats(s)
		s.state = "zone"
		fire(s.player, "Unlock", { Zone = true, Success = false })
		local t0 = os.clock()
		local success = false
		while not s.cleaned do
			local carried = s.player:GetAttribute("CarriedEgg")
			if typeof(carried) == "string" and carried ~= "" then
				success = true
				break
			end
			if not s.hrp.Parent or s.hum.Health <= 0 then
				break
			end
			if ZONE_TIMEOUT > 0 and os.clock() - t0 > ZONE_TIMEOUT then
				break
			end
			task.wait(0.2)
		end
		if success and TELEPORT_BACK_AFTER_EGG then
			finish(s, true)
		else
			cooldownUntil[s.player] = os.clock() + COOLDOWN
			cleanup(s)
		end
		return
	end

	-- outside every zone: stay frozen, then go back to the line
	local near = false
	if not useZones then
		for _, e in ipairs(findEggs()) do
			if (e.PrimaryPart.Position - s.hrp.Position).Magnitude <= EGG_REACH then
				near = true
			end
		end
	end
	fire(s.player, "Landed", { Reach = near, Zone = false, Wait = PICKUP_WAIT, Failed = s.launchFailed == true })

	local success = false
	local limit = near and PICKUP_WAIT or MISS_DELAY
	local t0 = os.clock()
	while os.clock() - t0 < limit do
		local carried = s.player:GetAttribute("CarriedEgg")
		if typeof(carried) == "string" and carried ~= "" then
			success = true
			break
		end
		if not s.hrp.Parent or s.hum.Health <= 0 then
			cleanup(s)
			return
		end
		task.wait(0.1)
	end
	finish(s, success)
end

local function release(player, power, aim)
	local s = sessions[player]
	if not s or s.state ~= "charging" then
		return
	end
	local elapsed = os.clock() - s.startedAt
	if elapsed < MIN_CHARGE_TIME then
		return
	end
	if typeof(power) ~= "number" or power ~= power then
		power = s.power
	end
	power = math.clamp(power, 0, 1)
	power = math.min(power, elapsed * MAX_POWER_PER_SECOND)
	if typeof(aim) == "Vector3" then
		s.aim = flatten(aim) or s.aim
	end

	local hum, hrp = s.hum, s.hrp
	if not hrp.Parent or hum.Health <= 0 then
		cleanup(s)
		return
	end

	print("[JumpMinigame] " .. player.Name .. " pressed jump at power " .. string.format("%.2f", power))
	-- crouch before the jump
	s.state = "winding"
	s.hoverTarget = -1.3
	s.shakeAmp = 0.5
	local groundNow = s.baseCF.Position - Vector3.new(0, s.hip - 0.2, 0)
	safe(ring, groundNow, GOLD, 34, 5, WINDUP, 0.3)
	task.wait(WINDUP)
	if s.state ~= "winding" or not hrp.Parent or hum.Health <= 0 then
		return
	end

	local factor = MIN_POWER_FACTOR + (1 - MIN_POWER_FACTOR) * power
	local height = s.maxHeight * factor
	local dist = s.maxDistance * factor
	local g = workspace.Gravity
	local v0 = math.sqrt(2 * g * height)
	local origin = s.baseCF.Position
	local dir = s.aim or flatten(hrp.CFrame.LookVector) or Vector3.new(0, 0, -1)

	-- aim assist: turn toward an egg that is roughly where you are aiming
	local hasTarget = false
	if AIM_ASSIST_DEGREES > 0 then
		local target = pickTarget(origin, dir, f
-- [SCRIPT TRUNCATED]]]

=== SCRIPT: ServerScriptService/StationUpgradeServer (Script) ===
[[-- ServerScriptService.StationUpgradeServer
-- Handles "upgrade my station" requests from the workshop GUI. Stations are upgraded ONE tier at a time, each kind on its own:
-- the client only says which kind (Treadmill / Trampoline); the tier, the price and the cash check are all decided here.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local Config = require(RS:WaitForChild("StationTierConfig"))

---------------------------------------------------------------- SETTINGS
local MAX_DISTANCE = 45        -- how close you must be to a workshop (tag "StationUpgradeShop") to buy
local LOAD_GRACE = 6           -- seconds after joining before purchases are accepted (lets saved tiers load first)
----------------------------------------------------------------------

local remote = RS:FindFirstChild("StationUpgradeRequest")
if not remote then
	remote = Instance.new("RemoteFunction")
	remote.Name = "StationUpgradeRequest"
	remote.Parent = RS
end

local busy, joined = {}, {}
Players.PlayerAdded:Connect(function(p) joined[p] = os.clock() end)
for _, p in ipairs(Players:GetPlayers()) do joined[p] = os.clock() - 60 end
Players.PlayerRemoving:Connect(function(p) busy[p] = nil; joined[p] = nil end)

local function maxTier(kind)
	local n = 0
	while Config[kind] and Config[kind][n + 1] do n += 1 end
	return math.max(n, 1)
end

local function balance(plr)
	local ls = plr:FindFirstChild("leaderstats")
	local v = ls and ls:FindFirstChild("Money")
	if v then return v.Value end
	return tonumber(plr:GetAttribute("Money")) or 0
end

local function addMoney(plr, delta)
	if typeof(_G.AddLeaderboardStat) == "function" then
		_G.AddLeaderboardStat(plr, "Money", delta)        -- same call the leaderboard uses, keeps leaderstats + attribute in sync
		return
	end
	local ls = plr:FindFirstChild("leaderstats")
	local v = ls and ls:FindFirstChild("Money")
	if v then v.Value += delta end
	plr:SetAttribute("Money", balance(plr))
end

local function nearWorkshop(plr)
	local char = plr.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then return false end
	for _, shop in ipairs(CollectionService:GetTagged("StationUpgradeShop")) do
		local pos
		if shop:IsA("Model") then pos = shop:GetPivot().Position elseif shop:IsA("BasePart") then pos = shop.Position end
		if pos and (hrp.Position - pos).Magnitude <= MAX_DISTANCE then return true end
	end
	return false
end

remote.OnServerInvoke = function(plr, kind)
	if kind ~= "Treadmill" and kind ~= "Trampoline" then return { ok = false, msg = "Unknown station" } end
	if busy[plr] then return { ok = false, msg = "One moment..." } end
	if os.clock() - (joined[plr] or 0) < LOAD_GRACE then return { ok = false, msg = "Still loading your data, try again in a second" } end
	if not nearWorkshop(plr) then return { ok = false, msg = "Walk up to the workshop first" } end
	if typeof(_G.GetStationTier) ~= "function" or typeof(_G.SetStationTier) ~= "function" then
		return { ok = false, msg = "Station system is not ready yet" }
	end

	busy[plr] = true
	local result = { ok = false, msg = "Something went wrong" }
	local ok, err = pcall(function()
		local cur = _G.GetStationTier(plr, kind)
		if cur >= maxTier(kind) then result = { ok = false, msg = "Already at the highest tier" }; return end
		local nextTier = cur + 1                                   -- always exactly one step up
		local def = Config[kind][nextTier]
		local cost = tonumber(def.cost) or 0
		if balance(plr) < cost then result = { ok = false, msg = "Not enough cash" }; return end
		addMoney(plr, -cost)
		if _G.SetStationTier(plr, kind, nextTier) then
			result = { ok = true, tier = nextTier, msg = "Upgraded to " .. tostring(def.name) }
		else
			addMoney(plr, cost)                                    -- refund if the upgrade itself failed
			result = { ok = false, msg = "Upgrade failed, you were not charged" }
		end
	end)
	busy[plr] = nil
	if not ok then
		warn("[StationUpgrade] " .. tostring(err))
		return { ok = false, msg = "Something went wrong" }
	end
	return result
end

print("[StationUpgrade] server ready")
]]

=== SCRIPT: ServerScriptService/Kohl's Admin/Loader (Script) ===
[=[local InsertService = game:GetService("InsertService")

local Package = script.Parent

local DEMO_PLACE = 2569622788
local MAIN_MODULE_ID = 1868400649
local MAIN_MODULE_NAME = "MainModule"

local AUTO_UPDATE = true
local LEGACY = false

local CONFIG = Package:FindFirstChild("Config")
local ADDONS = Package:FindFirstChild("Addons")
if CONFIG then
	local autoUpdate = CONFIG:GetAttribute("AutoUpdate")
	if autoUpdate ~= nil then
		AUTO_UPDATE = autoUpdate
	else
		local autoUpdateValue = CONFIG:FindFirstChild("AutoUpdate")
		if autoUpdateValue and autoUpdateValue:IsA("ValueBase") then
			AUTO_UPDATE = (autoUpdateValue :: any).Value == true
		end
	end
	local legacy = CONFIG:GetAttribute("Legacy")
	if legacy ~= nil then
		LEGACY = legacy
	else
		local legacyValue = CONFIG:FindFirstChild("Legacy")
		if legacyValue and legacyValue:IsA("ValueBase") then
			LEGACY = (legacyValue :: any).Value == true
		end
	end
end

do
	local ok, err = pcall(function()
		return script.Sandboxed
	end)
	if not ok and type(err) == "string" and string.find(err, "lacking capability") then
		error([[


[KOHL'S ADMIN PERMISSIONS FIX]

Select the Kohl's Admin folder in the Explorer and run this script in the command bar:

local obj = game.Selection:Get()[1]
for _, v in obj:GetDescendants() do v.Sandboxed = false end
while obj and obj ~= game do obj.Sandboxed = false obj = obj.Parent end

]])
	end
end

if not _G.KAU and not shared._K_LOADER_LOADED then
	_G.KAU = true
	shared._K_LOADER_LOADED = true
	shared._K_MODERN_LOADER = not LEGACY

	local legacyConfig = CONFIG and CONFIG:FindFirstChild("Legacy")

	if LEGACY then
		MAIN_MODULE_NAME = "MainModuleLegacy"
		if legacyConfig then
			for _, child in legacyConfig:GetChildren() do
				child.Parent = script
			end
		end
		script.Name = "Kohl's Admin Infinite"
		script.Parent = game:GetService("ServerScriptService")
	else
		Package.Parent = game:GetService("ServerScriptService")
	end
	AUTO_UPDATE = AUTO_UPDATE and game.PlaceId ~= DEMO_PLACE

	local localMainModule: any = script:FindFirstChild(MAIN_MODULE_NAME) or Package:FindFirstChild(MAIN_MODULE_NAME)
	if not localMainModule then
		if not AUTO_UPDATE then
			warn(
				`Kohl's Admin AutoUpdate is disabled, but no local {MAIN_MODULE_NAME} was found; falling back to published module`
			)
		end
		localMainModule = MAIN_MODULE_ID
	end
	local localTools = script:FindFirstChild("Tools") or Package:FindFirstChild("Tools", true)

	if typeof(localMainModule) == "Instance" and localTools then
		local targetParent = localMainModule:FindFirstChild("Server") or localMainModule
		if not targetParent:FindFirstChild("Tools") then
			(if AUTO_UPDATE then localTools:Clone() else localTools).Parent = targetParent
		end
	end

	if not game:GetService("RunService"):IsStudio() then
		shared._KAI_TEST_HOOKS = nil
	end

	local ok, result = pcall(require, if AUTO_UPDATE then MAIN_MODULE_ID else localMainModule)

	if not ok then
		if AUTO_UPDATE then
			local function loadModuleAsset(assetId: number)
				local asset = InsertService:LoadAsset(assetId)
				local module = asset:FindFirstChild(MAIN_MODULE_NAME, true) or asset:FindFirstChild("MainModule", true)
				if module then
					if not LEGACY then
						local serverFolder = module:FindFirstChild("Server")
						if serverFolder and not serverFolder:FindFirstChild("Tools") then
							local tools = asset:FindFirstChild("Tools", true)
								or script:FindFirstChild("Tools")
								or Package:FindFirstChild("Tools", true)
							if tools then
								tools:Clone().Parent = serverFolder
							end
						end
					end
					return assert(require(module), ":LoadAsset() module returned invalid values!")
				end
				error(`Failed to find the source for {assetId}.`)
			end

			warn(
				"Kohl's Admin failed to auto-update from MainModule, trying to load from asset\nReason:\t"
					.. tostring(result)
			)
			ok, result = pcall(loadModuleAsset, 172732271)
			if not ok then
				warn(
					"Kohl's Admin failed to auto-update from asset, loading from local package\nReason:\t"
						.. tostring(result)
				)
				ok, result = pcall(require, localMainModule)
				if not ok then
					error(result)
				end
			end
		else
			warn("Kohl's Admin failed to load from local package\nReason:\t" .. tostring(result))
		end
	end

	if not LEGACY and ok and type(result) == "table" and type(result.initialize) == "function" then
		result.initialize(CONFIG, ADDONS)
	end
else
	warn(`Multiple Kohl's Admin models detected; removing duplicate at {Package:GetFullName()}`)
	Package:Destroy()
end
