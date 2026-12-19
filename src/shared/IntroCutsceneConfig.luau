--[[
  ReplicatedStorage.IntroCutsceneConfig   (ModuleScript)
  Everything about the intro cutscene that you may want to change lives here.

  HOW THE CUTSCENE IS BUILT
    * Each entry of Config.Shots is one camera move. Its camera path is defined by parts in workspace.IntroCutscene:
        <id>_A = where the camera starts      <id>_B = where it ends      <id>_M = optional middle point (bends the path)
      The part's CFrame IS the camera's CFrame (position + the direction its FRONT FACE points). Move them in Studio,
      or fly the Studio camera where you want it and run 3_Capture_Shot to snap a part to it.
    * "time" is seconds. All shot times + the monster part + the swoop = total length (printed in Output when it starts).
    * In a title/sub, {stages} is replaced by the number of Stage_N folders in workspace.stages.
    * Music (Intro_Theme) is timed to the DEFAULT times below. If you change durations a lot, the music stays the same.

  TRANSITIONS (how a shot starts)
    "intro"  fade in from black (use only for the first shot)
    "dip"    the previous shot fades to black, this one fades up (calm, for drone shots)
    "flash"  hard cut with a white flash (punchy)
    "whip"   hard cut with a fast zoom-blur and FOV kick (punchy)
    "cut"    plain hard cut

  EASING  { style, direction }   styles: Linear Sine Quad Cubic Quart Quint Exponential Circular Back Elastic Bounce
                                 directions: In Out InOut
]]

local Config = {}

-- ---------------------------------------------------------------- general
Config.Enabled = true
Config.DataStoreName = "IntroCutsceneSeen_v1"  -- change the suffix to make EVERYONE count as a new player again
Config.ReturningPlayers = "Skippable"          -- "Skippable" = plays every join with a Skip button, "Never" = only new players see it
Config.StartDelay = 1.5                        -- seconds after the character spawns before the cutscene starts
Config.ProtectPlayer = true                    -- player is invulnerable + frozen in place while the cutscene runs
Config.MaxDuration = 200                       -- safety net: server releases the player after this many seconds no matter what
Config.KeepGuisVisible = {}                    -- names of ScreenGuis that must stay on during the cutscene, e.g. { "Chat" }
Config.DuckOtherSounds = true                  -- mute the game's own music while the cutscene plays (restored after)

-- In Studio (Play) you can test it as often as you like
Config.Studio = {
	AlwaysPlay = true,    -- plays on every Play press
	ShowSkip = true,      -- skip button visible even though you count as a "new player"
	SaveProgress = false, -- true = Studio also writes the "seen it" flag to the DataStore
}

-- ---------------------------------------------------------------- music
-- Upload Intro_Theme.mp3 at create.roblox.com > Creations > Audio, then paste the id here: "rbxassetid://1234567890"
Config.MusicSoundId = "rbxassetid://109678755049242"
Config.MusicVolume = 0.55

-- ---------------------------------------------------------------- look
Config.Letterbox = 0.085                       -- height of each black cinema bar (fraction of the screen)
Config.CaptionY = 0.76                         -- vertical position of the caption block (0 top .. 1 bottom)
Config.AccentColor = Color3.fromRGB(150, 90, 255)
Config.FadeInTime = 2.5                        -- first shot fades in from black over this long

-- Title card (the game's name). Leave empty until you pick a name, it is simply skipped.
Config.GameTitle = ""
Config.GameTitleSub = ""

-- ---------------------------------------------------------------- shots (default total about 84s)
Config.Shots = {
	{ id = "01_Lobby",     title = "THE LOBBY",       sub = "Where every run begins",                time = 10, transition = "intro", ease = { "Sine", "InOut" },  fov = { 72, 64 }, shake = 0.004 },
	{ id = "02_Plots",     title = "YOUR OWN PLOT",   sub = "Claim a space and make it yours",       time = 9,  transition = "dip",   ease = { "Sine", "InOut" },  fov = { 66, 70 }, shake = 0.004 },
	{ id = "03_Stations",  title = "TRAIN",           sub = "Treadmills for speed, trampolines for jump", time = 8, transition = "flash", ease = { "Quint", "Out" }, fov = { 78, 62 }, shake = 0.012 },
	{ id = "04_Workshop",  title = "THE WORKSHOP",    sub = "Upgrade every station, one tier at a time", time = 8, transition = "dip", ease = { "Sine", "InOut" },  fov = { 70, 66 }, shake = 0.004 },
	{ id = "05_Stages",    title = "{stages} STAGES", sub = "Train your jump to clear every obstacle", time = 12, transition = "dip", ease = { "Quad", "InOut" },  fov = { 68, 74 }, shake = 0.004 },
	{ id = "06_Eggs",      title = "EGGS",            sub = "Find them. Hatch them.",                time = 8,  transition = "whip",  ease = { "Quint", "Out" },   fov = { 80, 60 }, shake = 0.014 },
	{ id = "07_Pets",      title = "PETS",            sub = "They earn while you play",              time = 7,  transition = "dip",   ease = { "Sine", "InOut" },  fov = { 64, 68 }, shake = 0.004 },
	{ id = "08_Shop",      title = "THE SHOP",        sub = "Boosts and upgrades",                   time = 7,  transition = "flash", ease = { "Cubic", "Out" },   fov = { 74, 64 }, shake = 0.010 },
	{ id = "09_Trails",    title = "TRAIL SHOP",      sub = "Run in style",                          time = 7,  transition = "dip",   ease = { "Sine", "InOut" },  fov = { 66, 70 }, shake = 0.004 },
	{ id = "10_Guardians", title = "THE GUARDIANS",   sub = "Every egg has a protector",             time = 8,  transition = "whip",  ease = { "Quint", "Out" },   fov = { 82, 66 }, shake = 0.016 },
}

-- ---------------------------------------------------------------- the monster's point of view (plays after the last shot)
Config.Monster = {
	Enabled = true,
	DiveTime = 1.5,          -- the camera rushes into the monster's eyes
	PovTime = 24,            -- seconds seen through its eyes (never longer than 30)
	PovFov = 84,
	Title = "THEIR WORLD",
	Sub = "Watch your step",
	Tint = Color3.fromRGB(255, 205, 205),   -- slight red tint while in its eyes
	FlipLook = false,        -- set true if the view is looking out of the monster's BACK
	-- How the SERVER finds the live monsters (first rule that finds something wins):
	Tag = "EggMonster",      -- a) a CollectionService tag on the monster models, e.g. "Monster"
	Folder = "",             -- b) the name of a Folder/Model in workspace that contains the monsters, e.g. "Monsters"
	--                          c) models named like the ones in ServerStorage.TemplateFolder (below)   <- your game
	NameKeywords = { "monster", "boss", "guard", "mob", "enemy", "beast", "spider", "golem", "slime", "zombie", "skeleton" }, -- d)
	ExcludeKeywords = { "pet", "plot", "dummy", "shop" },  -- models whose own name contains one of these are never picked
	AllowAnyHumanoid = true, -- e) last resort: any non-player model with a Humanoid
	-- Which one: random. If shot PreferNearShot has live monsters within PreferRadius studs, the pick is random among THOSE
	-- (so the monster you fly into is in the same area as the guardians shot). Set PreferNearShot = "" for fully random.
	PreferNearShot = "10_Guardians",
	PreferRadius = 400,
	-- No live monster anywhere (they spawn late, or per player)? Then a still copy of a random template is placed on a spawn
	-- marker (EggSpawns.Monster1, Monster2, ... facing its Egg marker) just for the cutscene and removed afterwards.
	CloneIfNone = true,
	TemplateFolder = "MonsterModels",  -- ServerStorage folder with the monster models
	SpawnFolder = "EggSpawns",         -- workspace folder with the Monster# / Egg# marker parts
}

-- ---------------------------------------------------------------- the swoop down to the player (the end)
Config.Swoop = {
	Time = 9,
	Height = 140,            -- how high above the player the camera arcs
	EndDistance = 12,        -- final distance behind the player (matches the normal game camera)
	EndHeight = 5,
}

return Config
