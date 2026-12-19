--!nonstrict
-- ModuleScript named "GameConfig". Put it in ReplicatedStorage.
-- Your base script automatically uses it instead of its built-in fallback config.

local function C(t)
	return Color3.fromRGB(t[1], t[2], t[3])
end

-- Egg silhouettes. layers = width of each layer (bottom to top), split = where the lid opens,
-- spots = {X offset, layer}, stripes = layers that get the glowing stripe colour
local SHAPES = {
	classic = { layers = { 4, 6, 7, 7, 7, 6, 5, 3 }, split = 4, stripes = { 3, 6 },
		spots = { { X = -1.5, Layer = 4 }, { X = 1, Layer = 5 }, { X = -0.5, Layer = 3 } } },
	tall = { layers = { 3, 5, 6, 7, 7, 7, 6, 5, 3 }, split = 5, stripes = { 3, 7 },
		spots = { { X = -1.5, Layer = 4 }, { X = 1.5, Layer = 6 }, { X = 0, Layer = 3 } } },
	round = { layers = { 3, 5, 7, 7, 7, 7, 5, 3 }, split = 4, stripes = { 3, 6 },
		spots = { { X = -1.5, Layer = 3 }, { X = 1.5, Layer = 5 }, { X = 0, Layer = 4 } } },
	wide = { layers = { 5, 7, 8, 8, 8, 7, 5 }, split = 4, stripes = { 3, 5 },
		spots = { { X = -2, Layer = 3 }, { X = 2, Layer = 4 }, { X = 0.5, Layer = 5 } } },
	pointy = { layers = { 5, 7, 7, 6, 5, 4, 3, 1 }, split = 3, stripes = { 2, 5 },
		spots = { { X = -1, Layer = 2 }, { X = 1, Layer = 3 }, { X = 0, Layer = 4 } } },
	mini = { layers = { 3, 5, 5, 5, 3 }, split = 3, stripes = { 2, 4 },
		spots = { { X = -1, Layer = 3 }, { X = 1, Layer = 2 } } },
	gem = { layers = { 3, 5, 7, 7, 5, 3 }, split = 3, stripes = { 2, 5 },
		spots = { { X = 0, Layer = 3 }, { X = -2, Layer = 4 }, { X = 2, Layer = 4 } } },
	ringed = { layers = { 5, 7, 7, 5, 7, 7, 5, 3 }, split = 4, stripes = { 4, 7 },
		spots = { { X = 0, Layer = 2 }, { X = 0, Layer = 6 } } },
}

-- { id, name, body colour, spot colour, shape, material, stripe colour (or false), scale }
local ROWS = {
	{ "StarterEgg", "Common Egg", { 250, 240, 215 }, { 196, 150, 100 }, "classic", "SmoothPlastic", false, 1 },
	{ "SpeedEgg", "Velocity Egg", { 38, 52, 82 }, { 65, 175, 255 }, "classic", "SmoothPlastic", { 65, 175, 255 }, 1 },
	{ "JumpEgg", "Skybound Egg", { 36, 74, 54 }, { 82, 225, 135 }, "round", "SmoothPlastic", { 82, 225, 135 }, 1 },
	{ "MegaEgg", "Golden Mega Egg", { 255, 205, 65 }, { 255, 245, 185 }, "classic", "Metal", { 255, 245, 185 }, 1.2 },
	{ "MeadowEgg", "Meadow Egg", { 190, 235, 170 }, { 255, 170, 190 }, "mini", "SmoothPlastic", false, 1 },
	{ "SunnyEgg", "Sunny Egg", { 255, 232, 110 }, { 255, 160, 60 }, "round", "SmoothPlastic", false, 1 },
	{ "BerryEgg", "Berry Egg", { 140, 80, 190 }, { 255, 150, 210 }, "tall", "SmoothPlastic", false, 1 },
	{ "CoralEgg", "Coral Egg", { 255, 140, 120 }, { 255, 245, 235 }, "wide", "SmoothPlastic", false, 1 },
	{ "MintEgg", "Mint Egg", { 150, 235, 200 }, { 60, 170, 150 }, "classic", "SmoothPlastic", false, 1 },
	{ "CloudEgg", "Cloud Egg", { 245, 248, 255 }, { 170, 205, 245 }, "round", "SmoothPlastic", false, 1 },
	{ "MudEgg", "Mud Egg", { 120, 90, 60 }, { 70, 50, 35 }, "wide", "Slate", false, 1 },
	{ "StoneEgg", "Stone Egg", { 130, 135, 145 }, { 80, 85, 95 }, "classic", "Slate", false, 1 },
	{ "MossEgg", "Moss Egg", { 70, 110, 70 }, { 170, 210, 90 }, "tall", "Slate", false, 1 },
	{ "FrostEgg", "Frost Egg", { 190, 225, 250 }, { 255, 255, 255 }, "gem", "Ice", false, 1 },
	{ "GlacierEgg", "Glacier Egg", { 120, 180, 235 }, { 220, 245, 255 }, "tall", "Ice", { 120, 230, 255 }, 1.05 },
	{ "EmberEgg", "Ember Egg", { 120, 40, 30 }, { 255, 140, 50 }, "pointy", "Slate", { 255, 130, 40 }, 1.05 },
	{ "MagmaEgg", "Magma Egg", { 35, 30, 32 }, { 255, 120, 30 }, "classic", "Slate", { 255, 110, 30 }, 1.1 },
	{ "LavaEgg", "Lava Egg", { 255, 140, 40 }, { 255, 230, 100 }, "round", "SmoothPlastic", { 255, 220, 80 }, 1.1 },
	{ "ThunderEgg", "Thunder Egg", { 30, 38, 70 }, { 255, 235, 80 }, "pointy", "SmoothPlastic", { 255, 235, 80 }, 1.1 },
	{ "StormEgg", "Storm Egg", { 90, 105, 130 }, { 240, 245, 255 }, "ringed", "Slate", { 220, 235, 255 }, 1.1 },
	{ "ToxicEgg", "Toxic Egg", { 40, 70, 40 }, { 150, 255, 80 }, "classic", "SmoothPlastic", { 150, 255, 80 }, 1.1 },
	{ "SwampEgg", "Swamp Egg", { 95, 105, 55 }, { 150, 110, 60 }, "wide", "Slate", false, 1.1 },
	{ "ShadowEgg", "Shadow Egg", { 25, 22, 35 }, { 150, 80, 230 }, "tall", "SmoothPlastic", { 150, 80, 230 }, 1.15 },
	{ "VoidEgg", "Void Egg", { 15, 12, 22 }, { 255, 70, 200 }, "gem", "SmoothPlastic", { 255, 70, 200 }, 1.15 },
	{ "CrystalEgg", "Crystal Egg", { 200, 180, 250 }, { 255, 255, 255 }, "gem", "Glass", { 190, 150, 255 }, 1.15 },
	{ "AmethystEgg", "Amethyst Egg", { 150, 90, 220 }, { 235, 200, 255 }, "pointy", "Glass", { 210, 130, 255 }, 1.15 },
	{ "RubyEgg", "Ruby Egg", { 210, 40, 70 }, { 255, 190, 200 }, "gem", "Glass", { 255, 90, 120 }, 1.2 },
	{ "EmeraldEgg", "Emerald Egg", { 40, 190, 110 }, { 200, 255, 220 }, "tall", "Glass", { 90, 255, 160 }, 1.2 },
	{ "SapphireEgg", "Sapphire Egg", { 50, 90, 220 }, { 190, 215, 255 }, "round", "Glass", { 90, 150, 255 }, 1.2 },
	{ "TopazEgg", "Topaz Egg", { 255, 170, 50 }, { 255, 240, 170 }, "mini", "Glass", { 255, 210, 90 }, 1.2 },
	{ "CandyEgg", "Candy Egg", { 255, 150, 200 }, { 255, 255, 255 }, "ringed", "SmoothPlastic", { 255, 255, 255 }, 1.2 },
	{ "BubblegumEgg", "Bubblegum Egg", { 255, 100, 175 }, { 255, 200, 230 }, "round", "SmoothPlastic", { 255, 200, 230 }, 1.2 },
	{ "RainbowEgg", "Rainbow Egg", { 250, 250, 255 }, { 255, 120, 200 }, "classic", "SmoothPlastic", { 120, 200, 255 }, 1.25 },
	{ "GalaxyEgg", "Galaxy Egg", { 25, 20, 60 }, { 190, 160, 255 }, "tall", "SmoothPlastic", { 150, 110, 255 }, 1.25 },
	{ "CosmicEgg", "Cosmic Egg", { 50, 30, 110 }, { 120, 235, 255 }, "ringed", "SmoothPlastic", { 120, 235, 255 }, 1.25 },
	{ "SolarEgg", "Solar Egg", { 255, 190, 60 }, { 255, 245, 160 }, "round", "Metal", { 255, 150, 40 }, 1.3 },
	{ "LunarEgg", "Lunar Egg", { 205, 215, 235 }, { 110, 130, 190 }, "mini", "Metal", { 170, 200, 255 }, 1.3 },
	{ "RoyalEgg", "Royal Egg", { 110, 60, 170 }, { 255, 215, 80 }, "tall", "Metal", { 255, 215, 80 }, 1.3 },
	{ "DragonEgg", "Dragon Egg", { 120, 25, 25 }, { 255, 200, 70 }, "pointy", "Metal", { 255, 140, 40 }, 1.35 },
	{ "TitanEgg", "Titan Egg", { 20, 24, 36 }, { 90, 230, 255 }, "wide", "Metal", { 90, 230, 255 }, 1.4 },
	{ "SpearmintEgg", "Spearmint Egg", { 110, 225, 170 }, { 235, 255, 245 }, "tall", "SmoothPlastic", { 190, 255, 225 }, 1 },
}

-- the original four pets, so nothing you already built changes
local ORIGINAL_PETS = {
	StarterEgg = "SproutPup",
	SpeedEgg = "BoltFox",
	JumpEgg = "CloudHopper",
	MegaEgg = "CrownDragon",
}

local Pets = {
	SproutPup = { Name = "Sprout Pup", Color = Color3.fromRGB(255, 220, 130), Shape = "Block", Size = 2.2, HopSpeed = 2.2, Speed = 2, Jump = 2 },
	BoltFox = { Name = "Bolt Fox", Color = Color3.fromRGB(70, 195, 255), Shape = "Block", Size = 2.3, HopSpeed = 3.4, Speed = 6, Jump = 2 },
	CloudHopper = { Name = "Cloud Hopper", Color = Color3.fromRGB(100, 245, 155), Shape = "Ball", Size = 2.4, HopSpeed = 2.8, Speed = 2, Jump = 6 },
	CrownDragon = { Name = "Crown Dragon", Color = Color3.fromRGB(255, 190, 60), Shape = "Tall", Size = 2.8, HopSpeed = 2.5, Speed = 15, Jump = 15 },
	Pet_SpearmintEgg = { Name = "Spearmint Pal", Color = Color3.fromRGB(150, 255, 210), Shape = "Ball", Size = 2.4, HopSpeed = 2.6, Speed = 5, Jump = 4 },
}

local Eggs = {}
local EggOrder = {}
local PET_SHAPES = { "Block", "Ball", "Tall" }

for i, r in ipairs(ROWS) do
	local id, name, body, spot, shapeKey, material, stripe, scale = table.unpack(r)
	local shape = SHAPES[shapeKey]
	local petId = ORIGINAL_PETS[id] or ("Pet_" .. id)

	Eggs[id] = {
		Name = name,
		Color = C(body),
		SpotColor = C(spot),
		Pet = petId,
		Scale = scale,
		Layers = shape.layers,
		SplitAfterLayer = shape.split,
		Spots = shape.spots,
		Material = Enum.Material[material],
		StripeColor = stripe and C(stripe) or nil,
		StripeLayers = stripe and shape.stripes or {},
	}
	table.insert(EggOrder, id)

	if not Pets[petId] then
		Pets[petId] = {
			Name = (string.gsub(name, " Egg", "")) .. " Pal",
			Color = C(spot),
			Shape = PET_SHAPES[i % 3 + 1],
			Size = 2.2 + i * 0.02,
			HopSpeed = 2 + (i % 5) * 0.3,
			Speed = 1 + math.floor(i * 0.45), -- raise or lower to taste
			Jump = 1 + math.floor(i * 0.4),
		}
	end
end

return {
	Areas = {
		FolderPrefix = "fences (player areas)",
		FenceClearance = 3.5,
		MinDistFromFencePart = 2.5,
		LockDuration = 30,
		LockCooldown = 45,
	},
	Eggs = Eggs,
	EggOrder = EggOrder,
	Pets = Pets,
	EggDefaults = {
		Unit = 0.85,
		Layers = { 4, 6, 7, 7, 7, 6, 5, 3 },
		SplitAfterLayer = 4,
		Spots = { { X = -1.5, Layer = 4 }, { X = 1, Layer = 5 }, { X = -0.5, Layer = 3 } },
	},
}
