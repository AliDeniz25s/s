local Players = game:GetService("Players")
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
