--[[
  ServerScriptService.IntroCutsceneServer   (Script)
  * Remembers (DataStore) who has already seen the intro: new players cannot skip it, returning players can.
  * Keeps the player safe + still while the cutscene runs (ForceField + anchored), and ALWAYS releases them again.
  * Sends the camera path (all shot markers) and the stage count to the player, so it also works with StreamingEnabled.
  * Picks the monster whose eyes the player looks through, and streams that area in. If no live monster exists it places a
    still copy of a random monster template at a spawn marker, only for the cutscene.
  * Hides the shot marker parts (workspace.IntroCutscene) so players never see them.
  The camera, GUI and music all run on the player's own device (StarterPlayerScripts.IntroCutsceneClient).
]]
local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("IntroCutsceneConfig"))
local remote = ReplicatedStorage:WaitForChild("IntroCutsceneEvent")

local IS_STUDIO = RunService:IsStudio()
local USE_DATASTORE = (not IS_STUDIO) or Config.Studio.SaveProgress

local store = nil
if USE_DATASTORE then
	pcall(function() store = DataStoreService:GetDataStore(Config.DataStoreName) end)
end

local state = {}          -- [player] = { seen, active, anchored, picks, clone }
local lastStream = {}     -- [player] = os.clock() of the last accepted streaming request

-- ------------------------------------------------------------------ the shot markers
local function markerFolder() return workspace:FindFirstChild("IntroCutscene") end

local function hideMarkers()
	local folder = markerFolder()
	if not folder then return end
	for _, d in ipairs(folder:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Transparency = 1
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Anchored = true
		end
	end
	for _, d in ipairs(folder:GetDescendants()) do
		if d:IsA("BillboardGui") or d:IsA("SurfaceGui") or d:IsA("SelectionBox") or d:IsA("Decal") then
			d:Destroy()
		end
	end
end
hideMarkers()

-- every shot's camera CFrames, read fresh when a cutscene starts
local function collectShots()
	local out = {}
	local folder = markerFolder()
	if not folder then return out end
	for _, shot in ipairs(Config.Shots) do
		local a = folder:FindFirstChild(shot.id .. "_A")
		local b = folder:FindFirstChild(shot.id .. "_B")
		local m = folder:FindFirstChild(shot.id .. "_M")
		if a then
			out[shot.id] = { A = a.CFrame, B = (b or a).CFrame, M = m and m.CFrame or nil }
		end
	end
	return out
end

local function countStages()
	local st = workspace:FindFirstChild("stages")
	if not st then return nil end
	local seen, n = {}, 0
	for _, c in ipairs(st:GetChildren()) do
		local num = c.Name:match("^[Ss]tage[_ ]?(%d+)")
		if num and not seen[num] then
			seen[num] = true
			n += 1
		end
	end
	return n > 0 and n or nil
end

-- ------------------------------------------------------------------ data
local function readSeen(plr)
	if not store then return nil end
	for _ = 1, 3 do
		local ok, res = pcall(function() return store:GetAsync("u" .. plr.UserId) end)
		if ok then return res ~= nil end
		task.wait(1)
	end
	return nil -- unknown (DataStore down): the client then allows skipping
end

local function writeSeen(plr)
	if not store then return end
	for _ = 1, 3 do
		local ok = pcall(function() store:SetAsync("u" .. plr.UserId, true) end)
		if ok then return end
		task.wait(1.5)
	end
end

-- ------------------------------------------------------------------ monsters
local function rootOf(m)
	local r = m:FindFirstChild("HumanoidRootPart")
	if r and r:IsA("BasePart") then return r end
	return m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart")
end

local function templateNames()
	local out = {}
	local folder = ServerStorage:FindFirstChild(Config.Monster.TemplateFolder or "")
	if folder then
		for _, t in ipairs(folder:GetChildren()) do
			local n = (t.Name:lower():gsub("^%d+[%s_%-]*", ""))
			if #n >= 3 then out[#out + 1] = n end
		end
	end
	return out
end

local function liveMonsters()
	local M = Config.Monster
	local out, seen = {}, {}
	local markers = markerFolder()
	local function consider(m)
		if not m or not m:IsA("Model") or seen[m] then return end
		if Players:GetPlayerFromCharacter(m) then return end
		if markers and m:IsDescendantOf(markers) then return end
		local hum = m:FindFirstChildOfClass("Humanoid")
		if hum and hum.Health <= 0 then return end
		local chase = m:GetAttribute("ChaseTarget")   -- EggMonsterSpawner: a monster hunting a player is hidden from everyone else
		if chase ~= nil and chase ~= 0 then return end
		if not rootOf(m) then return end
		local low = m.Name:lower()
		for _, bad in ipairs(M.ExcludeKeywords or {}) do
			if low:find(bad, 1, true) then return end
		end
		seen[m] = true
		out[#out + 1] = m
	end

	-- your EggMonsterSpawner tags every live monster "EggMonster"
	for _, tag in ipairs({ (M.Tag and M.Tag ~= "") and M.Tag or "EggMonster", "EggMonster" }) do
		for _, m in ipairs(CollectionService:GetTagged(tag)) do consider(m) end
		if #out > 0 then break end
	end
	if #out == 0 and M.Folder and M.Folder ~= "" then
		local f = workspace:FindFirstChild(M.Folder, true)
		if f then
			for _, c in ipairs(f:GetDescendants()) do
				if c:IsA("Model") and (c:FindFirstChildOfClass("Humanoid") or c:FindFirstChildOfClass("AnimationController")) then consider(c) end
			end
		end
	end
	local animated = {}
	if #out == 0 then
		for _, d in ipairs(workspace:GetDescendants()) do
			if d:IsA("Model") and (d:FindFirstChildOfClass("Humanoid") or d:FindFirstChildOfClass("AnimationController")) then
				animated[#animated + 1] = d
			end
		end
		-- 1) same name as one of the monster templates
		local names = templateNames()
		for _, d in ipairs(animated) do
			local low = d.Name:lower()
			for _, tn in ipairs(names) do
				if low == tn or low:find(tn, 1, true) then consider(d) break end
			end
		end
		-- 2) name keywords (checked against the full path)
		if #out == 0 then
			for _, d in ipairs(animated) do
				local full = d:GetFullName():lower()
				for _, k in ipairs(M.NameKeywords or {}) do
					if full:find(k, 1, true) then consider(d) break end
				end
			end
		end
		-- 3) any animated model
		if #out == 0 and M.AllowAnyHumanoid then
			for _, d in ipairs(animated) do
				if d:FindFirstChildOfClass("Humanoid") then consider(d) end
			end
		end
	end
	return out
end

local function refPoint()
	local folder = markerFolder()
	local id = Config.Monster.PreferNearShot
	if not folder or not id or id == "" then return nil end
	local p = folder:FindFirstChild(id .. "_B") or folder:FindFirstChild(id .. "_A")
	return p and p.Position or nil
end

-- a still copy of a random monster template, placed at a spawn marker (only when no live monster exists)
local function spawnStillMonster(plr, ref)
	local M = Config.Monster
	if not M.CloneIfNone then return nil end
	local templates = ServerStorage:FindFirstChild(M.TemplateFolder or "")
	local spawns = workspace:FindFirstChild(M.SpawnFolder or "")
	if not templates or not spawns then return nil end

	local markers, eggs = {}, {}
	for _, p in ipairs(spawns:GetChildren()) do
		if p:IsA("BasePart") then
			local mn = p.Name:match("^Monster(%d+)$")
			local en = p.Name:match("^Egg(%d+)$")
			if mn then markers[#markers + 1] = { num = tonumber(mn), part = p } end
			if en then eggs[tonumber(en)] = p end
		end
	end
	if #markers == 0 then return nil end
	local pick
	if ref then
		local bd
		for _, mk in ipairs(markers) do
			local d = (mk.part.Position - ref).Magnitude
			if not bd or d < bd then pick, bd = mk, d end
		end
	else
		pick = markers[math.random(1, #markers)]
	end

	local models = {}
	for _, t in ipairs(templates:GetChildren()) do
		if t:IsA("Model") and rootOf(t) then models[#models + 1] = t end
	end
	if #models == 0 then return nil end

	local clone = models[math.random(1, #models)]:Clone()
	clone.Name = "IntroMonster_" .. plr.UserId
	for _, d in ipairs(clone:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
		elseif d:IsA("Script") or d:IsA("LocalScript") then
			d:Destroy()
		end
	end
	local hum = clone:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	end
	local root = rootOf(clone)
	local cf0, size = clone:GetBoundingBox()
	local lift = root.Position.Y - (cf0.Position.Y - size.Y / 2)
	local mp = pick.part
	local pos = Vector3.new(mp.Position.X, mp.Position.Y + mp.Size.Y / 2 + lift, mp.Position.Z)
	local egg = eggs[pick.num]
	local look = egg and Vector3.new(egg.Position.X, pos.Y, egg.Position.Z) or (pos + Vector3.new(0, 0, -10))
	if (look - pos).Magnitude < 1 then look = pos + Vector3.new(0, 0, -10) end
	clone:PivotTo(CFrame.lookAt(pos, look))

	local holder = workspace:FindFirstChild("IntroCutsceneMonsters")
	if not holder then
		holder = Instance.new("Folder")
		holder.Name = "IntroCutsceneMonsters"
		holder.Parent = workspace
	end
	clone.Parent = holder
	return clone
end

local function pickMonster(plr)
	local M = Config.Monster
	if not M.Enabled then return nil end
	local ref = refPoint()
	local list = liveMonsters()
	local pool = list
	if ref and #list > 0 then
		local near = {}
		for _, m in ipairs(list) do
			local r = rootOf(m)
			if r and (r.Position - ref).Magnitude <= (M.PreferRadius or 400) then near[#near + 1] = m end
		end
		if #near > 0 then pool = near end
	end
	if #pool > 0 then
		return pool[math.random(1, #pool)]
	end
	local st = state[plr]
	local clone = spawnStillMonster(plr, ref)
	if clone and st then st.clone = clone end
	return clone
end

-- ------------------------------------------------------------------ streaming by moving the (invisible) character
-- Roblox streams the world around the player's character. For far shots the server parks the invisible, anchored character
-- where the camera is, so everything there loads like normal gameplay. It goes back (and is visible again) before the swoop.
local MOVE_PLAYER = Config.MovePlayerToStream ~= false
local STREAM_METHOD = Config.StreamMethod or "character"
local fociBroken = false      -- set when Player:AddReplicationFocus is not available: then the character method takes over
local lastFoci = {}

local function setHidden(plr, on)
	local st = state[plr]
	local char = plr.Character
	if not st then return end
	if on then
		if st.hidden or not char then return end
		local saved = {}
		for _, d in ipairs(char:GetDescendants()) do
			if d:IsA("BasePart") or d:IsA("Decal") or d:IsA("Texture") then
				saved[#saved + 1] = { d, "Transparency", d.Transparency }
				d.Transparency = 1
			elseif d:IsA("BillboardGui") or d:IsA("SurfaceGui") or d:IsA("Trail") or d:IsA("ParticleEmitter") or d:IsA("Beam")
				or d:IsA("Smoke") or d:IsA("Fire") or d:IsA("Sparkles") then
				saved[#saved + 1] = { d, "Enabled", d.Enabled }
				d.Enabled = false
			end
		end
		local hum = char:FindFirstChildOfClass("Humanoid")
		if hum then
			saved[#saved + 1] = { hum, "DisplayDistanceType", hum.DisplayDistanceType }
			hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		end
		st.hidden = saved
	elseif st.hidden then
		for _, e in ipairs(st.hidden) do
			if e[1].Parent then pcall(function() e[1][e[2]] = e[3] end) end
		end
		st.hidden = nil
	end
end

local function nearSegment(p, a, b, r)
	local ab = b - a
	local len2 = ab:Dot(ab)
	local t = len2 > 0 and math.clamp((p - a):Dot(ab) / len2, 0, 1) or 0
	return (p - (a + ab * t)).Magnitude <= r
end

-- the client may only park the character near the camera path / the monster / home (so it cannot be abused as a teleport)
local function allowedStreamPos(st, pos, plr)
	local R = 500
	if st.monsterPos and (pos - st.monsterPos).Magnitude <= R then return true end
	local hp = st.home and st.home.Position
	if not hp then
		local c = plr and plr.Character
		local h = c and c:FindFirstChild("HumanoidRootPart")
		hp = h and h.Position
	end
	if hp and (pos - hp).Magnitude <= R then return true end
	if hp and st.monsterPos and nearSegment(pos, st.monsterPos, hp, R + 200) then return true end
	local folder = markerFolder()
	if not folder then return false end
	for _, shot in ipairs(Config.Shots) do
		local a = folder:FindFirstChild(shot.id .. "_A")
		if a then
			local b = folder:FindFirstChild(shot.id .. "_B") or a
			local m = folder:FindFirstChild(shot.id .. "_M")
			if m then
				if nearSegment(pos, a.Position, m.Position, R) or nearSegment(pos, m.Position, b.Position, R) then return true end
			elseif nearSegment(pos, a.Position, b.Position, R) then
				return true
			end
		end
	end
	return false
end

local function moveCharacter(plr, pos)
	local st = state[plr]
	local char = plr.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not st or not st.active or st.returned or not hrp or not hrp.Anchored then return end
	if not allowedStreamPos(st, pos, plr) then return end
	if not st.home then
		st.home = hrp.CFrame
		st.homeChar = char
		setHidden(plr, true)
	end
	if (hrp.Position - pos).Magnitude < 40 then return end
	char:PivotTo(CFrame.new(pos) * st.home.Rotation)
end

local function returnHome(plr)
	local st = state[plr]
	if not st then return end
	local char = plr.Character
	if st.home and char and char == st.homeChar and char.Parent then
		char:PivotTo(st.home)
	end
	st.home, st.homeChar = nil, nil
	setHidden(plr, false)
end

-- pinned replication foci: invisible anchored parts the engine streams around (for this player) until they are removed
local function clearFoci(plr)
	local st = state[plr]
	if not st or not st.foci then return end
	for _, f in ipairs(st.foci) do
		pcall(function() plr:RemoveReplicationFocus(f) end)
		f:Destroy()
	end
	st.foci = nil
end

local function setFociFor(plr, list)
	local st = state[plr]
	if not st or not st.active or type(list) ~= "table" then return end
	local want = {}
	for i = 1, math.min(#list, 10) do
		local p = list[i]
		if typeof(p) == "Vector3" and p.Magnitude < 1000000 and allowedStreamPos(st, p, plr) then want[#want + 1] = p end
	end
	st.foci = st.foci or {}
	local keep, fresh = {}, {}
	for _, p in ipairs(want) do
		local found
		for _, f in ipairs(st.foci) do
			if not keep[f] and (f.Position - p).Magnitude < 30 then found = f break end
		end
		if found then keep[found] = true else fresh[#fresh + 1] = p end
	end
	for i = #st.foci, 1, -1 do
		local f = st.foci[i]
		if not keep[f] then
			pcall(function() plr:RemoveReplicationFocus(f) end)
			f:Destroy()
			table.remove(st.foci, i)
		end
	end
	if #fresh == 0 then return end
	local holder = workspace:FindFirstChild("IntroCutsceneFoci")
	if not holder then
		holder = Instance.new("Folder")
		holder.Name = "IntroCutsceneFoci"
		holder.Parent = workspace
	end
	for _, p in ipairs(fresh) do
		local part = Instance.new("Part")
		part.Name = "IntroFocus_" .. plr.UserId
		part.Size = Vector3.one
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Transparency = 1
		part.CFrame = CFrame.new(p)
		part.Parent = holder
		local ok = pcall(function() plr:AddReplicationFocus(part) end)
		if ok then
			st.foci[#st.foci + 1] = part
		else
			part:Destroy()
			if not fociBroken then
				fociBroken = true
				warn("[Intro] Player:AddReplicationFocus is not available, set Config.StreamMethod = \"character\" instead")
			end
			break
		end
	end
end

-- ------------------------------------------------------------------ protect / release
local function protect(plr, on)
	local st = state[plr]
	if not st or not Config.ProtectPlayer then return end
	local char = plr.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if on then
		if char and not char:FindFirstChild("IntroForceField") then
			local ff = Instance.new("ForceField")
			ff.Name = "IntroForceField"
			ff.Visible = false
			ff.Parent = char
		end
		if hrp and not hrp.Anchored then
			hrp.Anchored = true
			st.anchored = true
		end
	else
		local ff = char and char:FindFirstChild("IntroForceField")
		if ff then ff:Destroy() end
		if hrp and st.anchored then hrp.Anchored = false end
		st.anchored = false
	end
end

local function finish(plr, completed)
	local st = state[plr]
	if not st or not st.active then return end
	st.active = false
	clearFoci(plr)
	returnHome(plr)
	protect(plr, false)
	if st.clone then
		st.clone:Destroy()
		st.clone = nil
	end
	if completed and not st.seen and USE_DATASTORE then
		st.seen = true
		task.spawn(writeSeen, plr)
	end
end

-- ------------------------------------------------------------------ players
local function onPlayer(plr)
	local st = { seen = false, active = false, anchored = false, picks = 0, clone = nil }
	state[plr] = st

	-- a respawn during the cutscene keeps the protection on
	plr.CharacterAdded:Connect(function()
		if st.active then
			st.home, st.homeChar, st.hidden = nil, nil, nil   -- the old character is gone
			task.wait(0.2)
			protect(plr, true)
		end
	end)

	local autoPlay, canSkip = true, false
	if not USE_DATASTORE then
		canSkip = Config.Studio.ShowSkip
		autoPlay = Config.Studio.AlwaysPlay
	else
		local seen = readSeen(plr)
		if seen == nil then
			canSkip = true                      -- could not check: be kind, allow skipping
		else
			st.seen = seen
			canSkip = seen
			if seen and Config.ReturningPlayers == "Never" then autoPlay = false end
		end
	end
	if not plr.Parent then return end
	plr:SetAttribute("IntroAutoPlay", autoPlay)
	plr:SetAttribute("IntroCanSkip", canSkip)
	plr:SetAttribute("IntroChecked", true)
end

Players.PlayerAdded:Connect(onPlayer)
for _, plr in ipairs(Players:GetPlayers()) do task.spawn(onPlayer, plr) end

Players.PlayerRemoving:Connect(function(plr)
	local st = state[plr]
	if st then
		if st.active then protect(plr, false) end
		clearFoci(plr)
		if st.clone then st.clone:Destroy() end
	end
	state[plr] = nil
	lastStream[plr] = nil
end)

-- ------------------------------------------------------------------ client messages
local function streamFor(plr, pos)
	if not workspace.StreamingEnabled then return end
	task.spawn(function() pcall(function() plr:RequestStreamAroundAsync(pos, 5) end) end)
end

remote.OnServerEvent:Connect(function(plr, action, arg)
	local st = state[plr]
	if not st or type(action) ~= "string" then return end

	if action == "Begin" then
		if st.active then return end
		st.active = true
		st.picks = 0
		st.returned = false
		protect(plr, true)
		remote:FireClient(plr, "Info", { shots = collectShots(), stages = countStages() })
		task.delay(Config.MaxDuration, function()
			if state[plr] == st and st.active then finish(plr, false) end
		end)

	elseif action == "PickMonster" then
		if not st.active or st.picks >= 2 then return end
		st.picks += 1
		local m = pickMonster(plr)
		local r = m and rootOf(m)
		if r then
			st.monsterPos = r.Position
			streamFor(plr, r.Position)
			remote:FireClient(plr, "Monster", r.Position)
		else
			remote:FireClient(plr, "Monster", nil)
		end

	elseif action == "Done" then
		finish(plr, true)

	elseif action == "Park" then
		-- the client asks for the character to be parked behind the camera while its screen is black
		if st.active and STREAM_METHOD == "character" and MOVE_PLAYER and typeof(arg) == "Vector3" and arg.Magnitude < 1000000 then
			moveCharacter(plr, arg)
			pcall(function() plr:RequestStreamAroundAsync(arg, 6) end)   -- yields until the area has been sent
		end
		remote:FireClient(plr, "Parked")

	elseif action == "Foci" then
		if STREAM_METHOD ~= "foci" or not st.active then return end
		local now = os.clock()
		if (lastFoci[plr] or 0) + 0.1 > now then return end
		lastFoci[plr] = now
		setFociFor(plr, arg)

	elseif action == "Return" then
		if 
-- [SCRIPT TRUNCATED]]=]

=== SCRIPT: ServerStorage/MonsterFactory (ModuleScript) ===
[[--!nonstrict
-- ModuleScript named "MonsterFactory". Put it in ServerStorage.
-- Builds 40 different blocky monsters from code (5 body types x 8 colour/feature variants).

local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local RunService = game:GetService("RunService")

local Factory = {}

local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0.05, 0.05, 0.05)
local GOLD = Color3.fromRGB(255, 200, 50)

local function col(t)
	return Color3.fromRGB(t[1], t[2], t[3])
end

-- { name, body type, scale, body colour, accent colour, glow colour, features }
-- features: H horns, S back spikes, C gold halo, N nose ring, T tail, G chest core, W wings, J tusks
local DEFS = {
	-- brutes (big arms, gorilla style)
	{ "Crowned Gorillox", "brute", 1.4, { 38, 44, 72 }, { 225, 190, 70 }, { 255, 205, 60 }, "CG" },
	{ "Ember Mauler", "brute", 1.2, { 110, 40, 30 }, { 255, 140, 40 }, { 255, 120, 30 }, "HSG" },
	{ "Frost Yeti", "brute", 1.3, { 225, 235, 250 }, { 120, 190, 255 }, { 90, 200, 255 }, "HG" },
	{ "Jungle Bruiser", "brute", 1.1, { 60, 110, 60 }, { 200, 230, 90 }, { 190, 255, 90 }, "SJ" },
	{ "Candy Smasher", "brute", 1.0, { 255, 150, 200 }, { 255, 255, 255 }, { 255, 90, 170 }, "HC" },
	{ "Shadow Kong", "brute", 1.6, { 24, 24, 34 }, { 150, 80, 230 }, { 170, 90, 255 }, "SGT" },
	{ "Dune Basher", "brute", 1.2, { 200, 165, 110 }, { 120, 80, 40 }, { 255, 190, 60 }, "HJ" },
	{ "Royal Ape", "brute", 1.5, { 120, 70, 180 }, { 255, 215, 80 }, { 255, 215, 80 }, "CSG" },
	-- titans (tall, four arms, clawed)
	{ "Thunder Wolfen", "titan", 1.8, { 40, 42, 60 }, { 70, 80, 120 }, { 110, 220, 255 }, "HSGT" },
	{ "Void Raptorian", "titan", 1.8, { 20, 20, 30 }, { 130, 50, 200 }, { 200, 80, 255 }, "SGTW" },
	{ "Lava Warlord", "titan", 2.0, { 60, 30, 30 }, { 255, 100, 30 }, { 255, 140, 40 }, "HSGT" },
	{ "Glacier Warden", "titan", 1.9, { 190, 215, 240 }, { 80, 150, 230 }, { 120, 220, 255 }, "HGST" },
	{ "Plague Reaver", "titan", 1.7, { 70, 90, 40 }, { 170, 220, 70 }, { 190, 255, 80 }, "SGJT" },
	{ "Solar Colossus", "titan", 2.1, { 230, 190, 70 }, { 255, 120, 40 }, { 255, 220, 100 }, "CHGS" },
	{ "Abyss Lurker", "titan", 1.9, { 20, 50, 70 }, { 40, 140, 170 }, { 70, 230, 230 }, "SGTJ" },
	{ "Bone Tyrant", "titan", 2.2, { 225, 220, 200 }, { 120, 110, 90 }, { 255, 100, 80 }, "HSGT" },
	-- beasts (four legs: bulls, wolves, lions)
	{ "Ironhorn Bull", "beast", 1.5, { 35, 35, 40 }, { 235, 200, 70 }, { 255, 170, 40 }, "HNST" },
	{ "Dusk Direwolf", "beast", 1.3, { 70, 70, 90 }, { 160, 160, 200 }, { 255, 240, 100 }, "STJ" },
	{ "Magma Buffalo", "beast", 1.6, { 70, 35, 30 }, { 255, 110, 40 }, { 255, 150, 50 }, "HNST" },
	{ "Frostmane Lion", "beast", 1.4, { 210, 225, 245 }, { 110, 170, 230 }, { 120, 230, 255 }, "STC" },
	{ "Thorn Boar", "beast", 1.3, { 95, 75, 50 }, { 200, 240, 100 }, { 255, 230, 90 }, "JSHT" },
	{ "Stormhoof Stag", "beast", 1.5, { 60, 80, 110 }, { 230, 240, 255 }, { 110, 230, 255 }, "HST" },
	{ "Cinder Rhino", "beast", 1.7, { 90, 80, 80 }, { 255, 130, 40 }, { 255, 130, 40 }, "HJT" },
	{ "Phantom Panther", "beast", 1.3, { 30, 25, 45 }, { 130, 70, 220 }, { 190, 90, 255 }, "STW" },
	-- drakes (sharks, crocodiles, long jaws)
	{ "Finjaw Shark", "drake", 2.0, { 45, 80, 135 }, { 170, 215, 245 }, { 110, 230, 255 }, "S" },
	{ "Swamp Crocodon", "drake", 1.9, { 70, 110, 60 }, { 220, 225, 130 }, { 255, 240, 80 }, "S" },
	{ "Abyssal Megalodon", "drake", 2.3, { 25, 40, 75 }, { 90, 130, 190 }, { 80, 220, 255 }, "S" },
	{ "Bone Gator", "drake", 1.8, { 215, 205, 180 }, { 110, 100, 80 }, { 255, 90, 70 }, "S" },
	{ "Lava Salamander", "drake", 1.8, { 100, 35, 25 }, { 255, 120, 30 }, { 255, 160, 50 }, "S" },
	{ "Ice Serpent", "drake", 2.0, { 170, 205, 235 }, { 90, 150, 220 }, { 130, 235, 255 }, "SW" },
	{ "Toxic Basilisk", "drake", 1.8, { 60, 100, 40 }, { 180, 235, 70 }, { 200, 255, 80 }, "S" },
	{ "Golden Leviathan", "drake", 2.4, { 230, 185, 60 }, { 255, 235, 140 }, { 255, 230, 100 }, "SC" },
	-- golems (rocky, crystals)
	{ "Granite Golem", "golem", 1.6, { 120, 125, 135 }, { 90, 95, 105 }, { 255, 210, 80 }, "SG" },
	{ "Crystal Colossus", "golem", 1.8, { 150, 100, 220 }, { 220, 190, 255 }, { 230, 160, 255 }, "GW" },
	{ "Magma Golem", "golem", 1.7, { 50, 40, 40 }, { 255, 100, 30 }, { 255, 140, 40 }, "GH" },
	{ "Mossy Ancient", "golem", 1.8, { 70, 100, 65 }, { 140, 180, 90 }, { 200, 255, 120 }, "SG" },
	{ "Frost Giant", "golem", 1.8, { 200, 225, 245 }, { 110, 170, 230 }, { 130, 230, 255 }, "HG" },
	{ "Obsidian Sentinel", "golem", 1.9, { 25, 25, 35 }, { 120, 50, 190 }, { 190, 90, 255 }, "SGH" },
	{ "Sand Pharaoh", "golem", 1.7, { 215, 185, 115 }, { 70, 150, 170 }, { 90, 230, 255 }, "CG" },
	{ "Cosmic Guardian", "golem", 2.2, { 35, 30, 70 }, { 110, 90, 220 }, { 130, 220, 255 }, "CGSW" },
	{ "Mint Mammoth", "beast", 1.6, { 125, 225, 185 }, { 235, 255, 245 }, { 110, 255, 210 }, "HJST" },
}

Factory.Count = #DEFS

function Factory.getName(index)
	return DEFS[index][1]
end

-- ===== collision groups: the monster wall only blocks monsters, never players =====
pcall(function() PhysicsService:RegisterCollisionGroup("Monsters") end)
pcall(function() PhysicsService:RegisterCollisionGroup("MonsterWall") end)
pcall(function()
	PhysicsService:CollisionGroupSetCollidable("MonsterWall", "Default", false)
	PhysicsService:CollisionGroupSetCollidable("MonsterWall", "MonsterWall", false)
	PhysicsService:CollisionGroupSetCollidable("MonsterWall", "Monsters", true)
end)

-- ===== shared head =====
local function makeHead(c, pos, hs, snoutLen)
	c.part("Head", hs, pos, c.body)
	local sw, sh = hs.X * 0.62, hs.Y * 0.5
	local sPos = pos + Vector3.new(0, -hs.Y * 0.2, -(hs.Z / 2 + snoutLen / 2 - 0.1))
	c.part("Snout", Vector3.new(sw, sh, snoutLen), sPos, c.body)
	c.part("Brow", Vector3.new(hs.X * 1.02, hs.Y * 0.14, 0.7), pos + Vector3.new(0, hs.Y * 0.36, -hs.Z / 2), c.dark)
	for _, s in ipairs({ -1, 1 }) do
		c.part("Eye", Vector3.new(hs.X * 0.2, hs.Y * 0.15, 0.3),
			pos + Vector3.new(s * hs.X * 0.28, hs.Y * 0.14, -hs.Z / 2 - 0.05), c.glow, Enum.Material.Neon)
	end
	local mz = sPos.Z - snoutLen / 2
	local my = sPos.Y - sh / 2
	c.part("Mouth", Vector3.new(sw * 1.02, 0.25, 0.3), Vector3.new(pos.X, my + 0.1, mz + 0.05), BLACK)
	for i = -2, 2 do
		c.part("Tooth", Vector3.new(sw * 0.12, 0.55, 0.25), Vector3.new(pos.X + i * sw * 0.2, my - 0.25, mz + 0.1), WHITE)
	end
	return { pos = pos, size = hs, mouth = Vector3.new(pos.X, my, mz) }
end

-- ===== body types: each returns "anchors" that the shared decorations use =====
local ARCH = {}

function ARCH.brute(c)
	c.root(Vector3.new(5.5, 5, 3.5), c.body)
	c.part("Belly", Vector3.new(3.6, 3, 0.3), Vector3.new(0, -0.5, -1.8), c.accent)
	c.part("Hump", Vector3.new(6.2, 2.4, 3.2), Vector3.new(0, 2.6, 0.2), c.dark)
	for _, s in ipairs({ -1, 1 }) do
		local ph = s == 1 and 0 or math.pi
		local arm = c.limb("Arm", Vector3.new(2.3, 4.4, 2.3), Vector3.new(s * 3.9, 2.4, 0), c.body, "arm", ph)
		c.part("Fist", Vector3.new(3, 2.2, 3), Vector3.new(0, -2.8, 0), c.dark, nil, nil, arm)
		for k = -1, 1 do
			c.part("Claw", Vector3.new(0.5, 1, 0.5), Vector3.new(k * 0.9, -4.3, -1), c.bone, nil, nil, arm)
		end
		local leg = c.limb("Leg", Vector3.new(2.4, 3.2, 2.4), Vector3.new(s * 1.5, -2.5, 0), c.dark, "leg", ph + math.pi)
		c.part("Foot", Vector3.new(2.8, 0.9, 3.4), Vector3.new(0, -1.4, -0.5), c.body, nil, nil, leg)
	end
	c.hip(3.45)
	local h = makeHead(c, Vector3.new(0, 4.4, -0.9), Vector3.new(3.2, 2.8, 3), 1.4)
	return {
		head = h,
		back = { y0 = 3.4, z0 = 1.9, y1 = -0.6, z1 = 2.1 },
		chest = Vector3.new(0, -0.4, -2.0),
		tail = { pos = Vector3.new(0, -1.6, 2.2), thick = 1.2 },
		wing = Vector3.new(0, 3.0, 2.0),
	}
end

function ARCH.titan(c)
	c.root(Vector3.new(4.6, 5.6, 3.2), c.body)
	c.part("Chest", Vector3.new(3.6, 3.4, 0.3), Vector3.new(0, 0.6, -1.7), c.dark)
	c.part("Shoulders", Vector3.new(7.4, 1.6, 3.4), Vector3.new(0, 2.9, 0), c.dark)
	for _, s in ipairs({ -1, 1 }) do
		local ph = s == 1 and 0 or math.pi
		local a1 = c.limb("Arm", Vector3.new(1.9, 4.2, 1.9), Vector3.new(s * 3.7, 2.8, 0), c.body, "arm", ph)
		c.part("Hand", Vector3.new(2.2, 1.6, 2.2), Vector3.new(0, -2.5, 0), c.dark, nil, nil, a1)
		local a2 = c.limb("LowArm", Vector3.new(1.5, 3.4, 1.5), Vector3.new(s * 2.9, 0.2, -0.6), c.body, "arm", ph + math.pi)
		c.part("Hand", Vector3.new(1.8, 1.3, 1.8), Vector3.new(0, -2.1, 0), c.dark, nil, nil, a2)
		for k = -1, 1 do
			c.part("Claw", Vector3.new(0.45, 1.2, 0.45), Vector3.new(k * 0.7, -3.4, -0.9), c.bone, nil, nil, a1)
			c.part("Claw", Vector3.new(0.4, 1, 0.4), Vector3.new(k * 0.55, -2.8, -0.7), c.bone, nil, nil, a2)
		end
		local leg = c.limb("Leg", Vector3.new(2.1, 3.6, 2.1), Vector3.new(s * 1.4, -2.8, 0), c.dark, "leg", ph + math.pi)
		c.part("Foot", Vector3.new(2.6, 0.9, 3.4), Vector3.new(0, -1.6, -0.6), c.body, nil, nil, leg)
	end
	c.hip(3.85)
	local h = makeHead(c, Vector3.new(0, 4.9, -0.7), Vector3.new(3, 2.5, 3), 2)
	return {
		head = h,
		back = { y0 = 4.0, z0 = 1.8, y1 = -1.0, z1 = 1.9 },
		chest = Vector3.new(0, 0.6, -1.95),
		tail = { pos = Vector3.new(0, -1.8, 1.8), thick = 1.6 },
		wing = Vector3.new(0, 3.3, 1.9),
	}
end

function ARCH.beast(c)
	c.root(Vector3.new(4.6, 4, 8), c.body)
	c.part("Hump", Vector3.new(4.8, 2.4, 3.2), Vector3.new(0, 2.6, -2.2), c.dark)
	c.part("Belly", Vector3.new(3, 0.3, 5), Vector3.new(0, -2.05, 0), c.accent)
	c.part("Neck", Vector3.new(3, 2.8, 2.4), Vector3.new(0, 1.3, -4.2), c.body)
	for _, z in ipairs({ -2.9, 2.9 }) do
		for _, s in ipairs({ -1, 1 }) do
			local front = z < 0
			local ph = ((s == 1) == front) and 0 or math.pi
			local leg = c.limb("Leg", Vector3.new(1.9, 3.6, 1.9), Vector3.new(s * 1.6, -2, z), c.dark, "leg", ph)
			c.part("Hoof", Vector3.new(2.3, 0.8, 2.5), Vector3.new(0, -1.5, -0.3), c.bone, nil, nil, leg)
		end
	end
	c.hip(3.7)
	local h = makeHead(c, Vector3.new(0, 1.4, -5.8), Vector3.new(3.2, 3, 3), 1.8)
	return {
		head = h,
		back = { y0 = 4.0, z0 = -3.2, y1 = 2.3, z1 = 3.6 },
		tail = { pos = Vector3.new(0, 1.0, 4.6), thick = 1.0 },
		wing = Vector3.new(0, 3.0, 0),
	}
end

function ARCH.drake(c)
	c.root(Vector3.new(3.8, 3.4, 7), c.body)
	c.part("Belly", Vector3.new(2.6, 0.3, 6), Vector3.new(0, -1.55, 0), c.accent)
	c.part("Skull", Vector3.new(3.8, 2.4, 3.6), Vector3.new(0, 0.4, -5.2), c.body)
	c.part("UpperJaw", Vector3.new(3.2, 1.3, 3.6), Vector3.new(0, 0.3, -8.4), c.body)
	c.part("LowerJaw", Vector3.new(3, 0.9, 5.4), Vector3.new(0, -1.1, -6.5), c.dark)
	for i = 0, 5 do
		for _, s in ipairs({ -1, 1 }) do
			c.part("Tooth", Vector3.new(0.4, 0.8, 0.4), Vector3.new(s * 1.3, -0.75, -7.2 - i * 0.6), WHITE)
			c.part("Tooth", Vector3.new(0.4, 0.8, 0.4), Vector3.new(s * 1.2, -0.25, -6.4 - i * 0.6), WHITE)
		end
	end
	for _, s in ipairs({ -1, 1 }) do
		c.part("Eye", Vector3.new(0.7, 0.7, 1), Vector3.new(s * 1.6, 1.35, -4.4), c.glow, Enum.Material.Neon)
		c.part("Fin", Vector3.new(3, 0.3, 1.8), Vector3.new(s * 3.2, -0.3, -1.5), c.accent, nil, Vector3.new(0, 0, -s * 25))
	end
	c.part("DorsalFin", Vector3.new(0.4, 3.2, 3), Vector3.new(0, 3.2, 0.5), c.accent, nil, Vector3.new(25, 0, 0))
	c.part("DorsalGlow", Vector3.new(0.5, 1.4, 1), Vector3.new(0, 3.0, 0.9), c.glow, Enum.Material.Neon, Vector3.new(25, 0, 0))
	for i = 0, 4 do
		local k = 1 - i * 0.17
		c.part("Tail", Vector3.new(3 * k, 2.8 * k, 2.4), Vector3.new(0, -0.1 - i * 0.1, 4.6 + i * 2.2),
			i % 2 == 0 and c.body or c.dark)
	end
	c.part("TailFin", Vector3.new(0.4, 3.4, 2.2), Vector3.new(0, 0.2, 15.2), c.accent)
	for _, z in ipairs({ -2.4, 2.4 }) do
		for _, s in ipairs({ -1, 1 }) do
			local ph = ((s == 1) == (z < 0)) and 0 or math.pi
			local leg = c.limb("Leg", Vector3.new(1.7, 2.2, 1.7), Vector3.new(s * 2.0, -1.7, z), c.dark, "leg", ph)
			c.part("Foot", Vector3.new(2, 0.5, 2.4), Vector3.new(0, -0.95, -0.5), c.bone, nil, nil, leg)
		end
	end
	c.hip(2.3)
	return {
		head = { pos = Vector3.new(0, 0.4, -5.2), size = Vector3.new(3.8, 2.4, 3.6), mouth = Vector3.new(0, -0.4, -10.2) },
		back = { y0 = 2.3, z0 = -2.5, y1 = 1.0, z1 = 10.5 },
		wing = Vector3.new(0, 1.6, 0),
	}
end

function ARCH.golem(c)
	c.root(Vector3.new(5.4, 5.6, 4), c.body)
	c.part("ChestPlate", Vector3.new(4, 3.6, 0.5), Vector3.new(0, 0.6, -2.2), c.dark)
	c.part("Gut", Vector3.new(3.4, 1.8, 0.5), Vector3.new(0, -1.9, -2.1), c.dark)
	c.part("Shoulders", Vector3.new(8, 2, 4.4), Vector3.new(0, 3.0, 0), c.dark)
	for _, s in ipairs({ -1, 1 }) do
		local ph = s == 1 and 0 or math.pi
		local arm = c.limb("Arm", Vector3.new(2.8, 4.6, 2.8), Vector3.new(s * 4.2, 3.0, 0), c.body, "arm", ph)
		c.part("Fist", Vector3.new(3.4, 2.6, 3.4), Vector3.new(0, -3, 0), c.dark, nil, nil, arm)
		local leg = c.limb("Leg", Vector3.new(2.8, 3.2, 2.8), Vector3.new(s * 1.6, -2.8, 0), c.dark, "leg", ph + math.pi)
		c.part("Foot", Vector3.new(3.4, 1, 4), Vector3.new(0, -1.4, -0.5), c.body, nil, nil, leg)
		c.part("Crystal", Vector3.new(1, 2.6, 1), Vector3.new(s * 3.4, 4.8, 0.5), c.glow, Enum.Material.Neon, Vector3.new(0, 0, -s * 20))
		c.part("Crystal", Vector3.new(0.8, 2, 0.8), Vector3.new(s * 4.8, 4.4, -0.4), c.glow, Enum.Material.Neon, Vector3.new(0, 0, -s * 40))
	end
	c.hip(3.5)
	for i = -1, 1 do
		c.part("Crystal", Vector3.new(0.9, 2.4 - math.abs(i) * 0.6, 0.9), Vector3.new(i * 1.4, 3.6, 2.5), c.glow, Enum.Material.Neon, Vector3.new(30, 0, i * 15))
	end
	local h = makeHead(c, Vector3.new(0, 4.7, -0.8), Vector3.new(2.8, 2.4, 2.6), 0.9)
	return {
		head = h,
		back = { y0 = 3.9, z0 = 2.2, y1 = -0.5, z1 = 2.2 },
		chest = Vector3.new(0, 0.6, -2.5),
		tail = { pos = Vector3.new(0, -1.6, 2.4), thick = 1.4 },
		wing = Vector3.new(0, 3.2, 2.4),
	}
end

-- ===== decorations shared by every body type =====
local function decorate(c, a)
	local f = c.feat
	local hs, hp = a.head.size, a.head.pos

	if f:find("H") then
		for _, s in ipairs({ -1, 1 }) do
			c.part("Horn", Vector3.new(0.9, 2.2, 0.9), hp + Vector3.new(s * hs.X * 0.42, hs.Y / 2 + 0.8, 0.2), c.bone, nil, Vector3.new(0, 0, -s * 22))
			c.part("HornTip", Vector3.new(0.6, 1.4, 0.6), hp + Vector3.new(s * (hs.X * 0.42 + 1.1), hs.Y / 2 + 2.1, 0.2), c.bone, nil, Vector3.new(0, 0, -s * 52))
		end
	end

	if f:find("S") and a.back then
		local b = a.back
		for i = 0, 4 do
			local t = i / 4
			c.part("Spike", Vector3.new(0.7, 1.6, 0.7),
				Vector3.new(0, b.y0 + (b.y1 - b.y0) * t, b.z0 + (b.z1 - b.z0) * t), c.bone, nil, Vector3.new(35, 0, 0))
		end
	end

	if f:find("C") then
		local r = math.max(hs.X, hs.Z) * 0.6
		for i = 0, 7 do
			local ang = i / 8 * math.pi * 2
			c.part("Halo", Vector3.new(1.3, 0.45, 0.6),
				hp + Vector3.new(math.cos(ang) * r, hs.Y / 2 + 3, math.sin(ang) * r), GOLD, Enum.Material.Metal,
				Vector3.new(0, -(math.deg(ang) + 90), 0))
		end
	end

	if f:find("N") then
		local m = a.head.mouth
		for i = 0, 5 do
			local ang = i / 6 * math.pi * 2
			c.part("NoseRing", Vector3.new(0.3, 0.3, 0.3),
				m + Vector3.new(math.cos(ang) * 0.6, -0.9 + math.sin(ang) * 0.6, 0.2), GOLD, Enum.Material.Metal)
		end
	end

	if f:find("J") then
		local m = a.head.mouth
		for _, s in ipairs({ -1, 1 }) do
			c.part("Tusk", Vector3.new(0.5, 1.7, 0.5), m + Vector3.new(s * 0.9, 0.6, 0.3), c.bone, nil, Vector3.new(-12, 0, -s * 10))
		end
	end

	if f:find("G") and a.chest then
		local p = a.chest
		c.part("Core", Vector3.new(1.5, 1.5, 0.35), p, c.glow, Enum.Material.Neon, Vector3.new(0, 0, 45))
		for k = 0, 3 do
			c.part("Vein", Vector3.new(0.2, 2.6, 0.2), p + Vector3.new(0, 0, -0.05), c.glow, Enum.Material.Neon, Vector3.new(0, 0, k * 45))
		end
	end

	if f:find("T") and a.tail then
		local t = a.tail
		for i = 0, 3 do
			local s = t.thick * (1 - i * 0.22)
			c.part("Tail", Vector3.new(s, s, 2), t.pos + Vector3.new(0, -i * 0.5, i * 1.9), c.dark)
		end
		c.part("TailTip", Vector3.new(t.thick * 0.4, t.thick * 0.4, 1.4), t.pos + Vector3.new(0, -1.8, 7), c.glow, Enum.Material.Neon)
	end

	if f:find("W") and a.wing then
		for _, s in ipairs({ -1, 1 }) do
			c.part("Wing", Vector3.new(0.35, 5, 3.4), a.wing + Vector3.new(s * 2.8, 1.6, 0), c.accent, nil, Vector3.new(0, 0, -s * 55))
			c.part("WingBone", Vector3.new(0.5, 5.4, 0.5), a.wing + Vector3.new(s * 2.8, 1.6, -1.6), c.dark, nil, Vector3.new(0, 0, -s * 55))
		end
	end
end

-- ===== build one monster =====
-- groundCF = where it stands (position on the ground). Returns model, humanoid, root, info
function Factory.build(index, groundCF)
	local def = DEFS[index]
	assert(def, "No monster number " .. tostring(index))
	local name, arch, u = def[1], def[2], def[3]
	local body = col(def[4])

	local model = Instance.new("Model")
	model.Name = name

	local hum = Instance.new("Humanoid")
	hum.RequiresNeck = false
	hum.BreakJointsOnDeath = false
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.UseJumpPower = false
	hum.JumpHeight = 6 * u
	hum.Parent = model

	local c = {
		u = u,
		feat = def[7],
		body = body,
		accent = col(def[5]),
		glow = col(def[6]),
		dark = body:Lerp(Color3.new(0, 0, 0), 0.35),
		bone = body:Lerp(WHITE, 0.55),
	}
	local root, hipHeight
	local joints = {}

	function c.root(size, color)
		root = Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.Size = size * u
		root.Color = color
		root.Material = Enum.Material.SmoothPlastic
		root.Anchored = true
		root.CFrame = CFrame.new(0, 100, 0)
		root.Parent = model
		model.PrimaryPart = root
		model.Parent = workspace
	end

	function c.part(nm, size, pos, color, mat, rot, base)
		base = base or root
		local r = rot or Vector3.zero
		local p = Instance.new("Part")
		p.Name = nm
		p.Size = size * u
		p.Color = color
		p.Material = mat or Enum.Material.SmoothPlastic
		p.CanCollide = false
		p.Massless = true
		p.Parent = model
		p.CFrame = base.CFrame * CFrame.new(pos * u) * CFrame.Angles(math.rad(r.X), math.rad(r.Y), math.rad(r.Z))
		local w = Instance.new("WeldConstraint")
		w.Part0 = base
		w.Part1 = p
		w.Parent = p
		return p
	end

	function c.limb(nm, size, pivot, color, kind, phase)
		local p = Instance.new("Part")
		p.Name = nm
		p.Size = size * u
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		p.CanCollide = false
		p.Massless = true
		p.Parent = model
		local c0 = CFrame.new(pivot * u)
		local c1 = CFrame.new(0, p.Size.Y / 2, 0)
		p.CFrame = root.CFrame * c0 * c1:Inverse()
		local j = Instance.new("Motor6D")
		j.Name = nm .. "Joint"
		j.Part0 = root
		j.Part1 = p
		j.C0 = c0
		j.C1 = c1
		j:SetAttribute("Kind", kind)
		j:SetAttribute("Phase", phase)
		j.Parent = root
		table.insert(joints, { j = j, c0 = c0, kind = kind, phase = phase })
		return p
	end

	function c.hip(h)
		hipHeight = h * u
	end

	local anchors = ARCH[arch](c)
	decorate(c, anchors)

	hum.HipHeight = hipHeight
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.CollisionGroup = "Monsters"
		end
	end
	model:PivotTo(groundCF * CFrame.new(0, hipHeight + root.Size.Y / 2 + 0.3, 0))
	root.CanCollide = true
	root.Anchored = false
	model:SetAttribute("Index", index)
	model:SetAttribute("Scale", u)
	pcall(function() root:SetNetworkOwner(nil) end)

	return model, hum, root, { joints = joints, scale = u, root = root, name = name }
end

-- ===== saved models: the installer stores all 40 monsters/eggs in ServerStorage =====
function Factory.infoFromModel(model)
	local joints = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Motor6D") and d:GetAttribute("Kind") then
			table.insert(joints, { j = d, c0 = d.C0, kind = d:GetAttribute("Kind"), phase = d:GetAttribute("Phase") or 0 })
		end
	end
	return { joints = joints, scale = model:GetAttribute("Scale") or 1, root = model.PrimaryPart, name = model.Name }
end

-- uses the saved model from ServerStorage > MonsterModels when it exists, otherwise builds from code
function Factory.spawn(index, groundCF)
	local store = ServerStorage:FindFirstChild("MonsterModels")
	if store then
		for _, m in ipairs(store:GetChildren()) do
			if m:GetAttribute("Index") == index then
				local model = m:Clone()
				local hum = model:FindFirstChildOfClass("Humano
-- [SCRIPT TRUNCATED]]]

=== SCRIPT: ServerStorage/PetFactory (ModuleScript) ===
[=[--!nonstrict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local CollectionService = game:GetService("CollectionService")
local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))
local Factory = {}
Factory.Tag = "EggPet"
Factory.RateScale = 1 -- multiply every particle rate (lower it, e.g. 0.5, if you have lots of pets out)
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.fromRGB(18, 18, 26)
local GOLD = Color3.fromRGB(255, 205, 70)
local BEAK = Color3.fromRGB(255, 170, 60)
local PLASTIC = Enum.Material.SmoothPlastic
local TEX = {
spark = "rbxasset://textures/particles/sparkles_main.dds",
smoke = "rbxasset://textures/particles/smoke_main.dds",
fire = "rbxasset://textures/particles/fire_main.dds",
}
local NAMED = {
W = WHITE, K = BLACK,
gold = Color3.fromRGB(255, 205, 70), orange = Color3.fromRGB(255, 140, 40),
red = Color3.fromRGB(255, 70, 50), yellow = Color3.fromRGB(255, 235, 110),
green = Color3.fromRGB(110, 235, 110), lime = Color3.fromRGB(190, 240, 90),
cyan = Color3.fromRGB(110, 225, 255), ice = Color3.fromRGB(190, 235, 255),
purple = Color3.fromRGB(170, 100, 255), pink = Color3.fromRGB(255, 140, 200),
brown = Color3.fromRGB(130, 95, 60), gray = Color3.fromRGB(150, 150, 160),
blue = Color3.fromRGB(80, 140, 255),
}
local ROWS = {
{ "StarterEgg", "Sprout Pup", "critter", { "leaf", "sparkle" }, "RB" },
{ "SpeedEgg", "Bolt Fox", "critter", { "speed", "electric" }, "PX" },
{ "JumpEgg", "Cloud Hopper", "puff", { "sparkle", "cloud" }, "E" },
{ "MegaEgg", "Crown Dragon", "dragon", { "gold", "sparkle" }, "WCHS" },
{ "MeadowEgg", "Petal Bun", "critter", { "petal" }, "E" },
{ "SunnyEgg", "Sunny Chick", "bird", { "sparkle", "gold" }, "H" },
{ "BerryEgg", "Berry Bear", "critter", { "petal", "sparkle" }, "RM" },
{ "CoralEgg", "Coral Crab", "blob", { "bubble" }, "KA" },
{ "MintEgg", "Mint Slime", "blob", { "bubble", "sparkle" }, "A" },
{ "CloudEgg", "Cumulus", "puff", { "cloud", "rain" }, "" },
{ "MudEgg", "Mud Pup", "critter", { "dust" }, "R" },
{ "StoneEgg", "Pebble Golem", "golem", { "dust" }, "" },
{ "MossEgg", "Moss Golem", "golem", { "leaf" }, "B" },
{ "FrostEgg", "Frost Cub", "critter", { "snow" }, "RM" },
{ "GlacierEgg", "Glacier Drake", "dragon", { "snow", "gem" }, "WS" },
{ "EmberEgg", "Ember Whelp", "dragon", { "fire", "ember" }, "WH" },
{ "MagmaEgg", "Magma Golem", "golem", { "fire", "ember" }, "GHS" },
{ "LavaEgg", "Lava Slug", "blob", { "fire", "ember" }, "A" },
{ "ThunderEgg", "Thunder Hawk", "bird", { "electric" }, "HW" },
{ "StormEgg", "Storm Cloud", "puff", { "electric", "rain" }, "" },
{ "ToxicEgg", "Toxic Toad", "blob", { "toxic" }, "H" },
{ "SwampEgg", "Swamp Croc", "dragon", { "toxic", "bubble" }, "JS" },
{ "ShadowEgg", "Shadow Cat", "critter", { "shadow" }, "PX" },
{ "VoidEgg", "Void Wisp", "spirit", { "void", "cosmic" }, "H" },
{ "CrystalEgg", "Crystal Pal", "golem", { "gem", "sparkle" }, "SG" },
{ "AmethystEgg", "Amethyst Bat", "bird", { "gem", "shadow" }, "PW" },
{ "RubyEgg", "Ruby Drake", "dragon", { "gem", "sparkle" }, "HWS" },
{ "EmeraldEgg", "Emerald Hog", "critter", { "gem", "leaf" }, "SR" },
{ "SapphireEgg", "Sapphire Wisp", "spirit", { "gem", "bubble" }, "" },
{ "TopazEgg", "Topaz Chick", "bird", { "gem", "gold" }, "H" },
{ "CandyEgg", "Candy Cat", "critter", { "candy" }, "P" },
{ "BubblegumEgg", "Bubblegum Blob", "blob", { "bubble", "candy" }, "A" },
{ "RainbowEgg", "Rainbow Pony", "critter", { "rainbow", "sparkle" }, "HMR" },
{ "GalaxyEgg", "Galaxy Wisp", "spirit", { "cosmic" }, "C" },
{ "CosmicEgg", "Cosmic Guardian", "golem", { "cosmic", "gem" }, "SGW" },
{ "SolarEgg", "Solar Phoenix", "bird", { "fire", "gold" }, "HW" },
{ "LunarEgg", "Lunar Rabbit", "critter", { "moon", "sparkle" }, "E" },
{ "RoyalEgg", "Royal Wyvern", "dragon", { "gold", "sparkle" }, "CHW" },
{ "DragonEgg", "Elder Dragon", "dragon", { "fire", "ember", "smoke" }, "WHS" },
{ "TitanEgg", "Titan Colossus", "golem", { "electric", "cosmic" }, "GSHW" },
}
local ROW_BY_PET = {}
for _, row in ipairs(ROWS) do
local egg = Config.Eggs[row[1]]
if egg then
ROW_BY_PET[egg.Pet] = row
end
end
Factory.Count = #ROWS
local FX = {
sparkle = { { at = "body", tex = "spark", c = { "G", "W" }, size = { 0, 0.55, 0 }, tr = { 1, 0.15, 1 }, life = { 1, 1.8 }, rate = 9, speed = { 0.5, 2 }, spread = 180, acc = Vector3.new(0, 1.2, 0), light = 1, rotSpeed = { -120, 120 } } },
fire = { { at = "tip", tex = "fire", c = { "yellow", "orange", "red" }, size = { 0.4, 0.9, 0 }, tr = { 0.2, 0.4, 1 }, life = { 0.5, 0.9 }, rate = 22, speed = { 1, 3 }, spread = 20, acc = Vector3.new(0, 3, 0), light = 1, rotSpeed = { -60, 60 } } },
ember = { { at = "top", tex = "spark", c = { "yellow", "orange", "red" }, size = { 0.3, 0.2, 0 }, tr = { 0, 0.2, 1 }, life = { 0.8, 1.5 }, rate = 10, speed = { 3, 6 }, spread = 35, acc = Vector3.new(0, 2, 0), light = 1, rotSpeed = { -200, 200 } } },
smoke = { { at = "top", tex = "smoke", c = { "gray", "K" }, size = { 0.5, 1.4, 2 }, tr = { 0.5, 0.7, 1 }, life = { 1.2, 2 }, rate = 6, speed = { 1, 2 }, spread = 15, acc = Vector3.new(0, 2, 0), light = 0 } },
snow = { { at = "body", tex = "spark", c = { "W", "ice" }, size = { 0.2, 0.3, 0.1 }, tr = { 0.5, 0, 1 }, life = { 2, 3.2 }, rate = 12, speed = { 0.2, 1 }, spread = 180, acc = Vector3.new(0, -1.5, 0), light = 0.3, rotSpeed = { -90, 90 } } },
gem = { { at = "body", tex = "spark", c = { "W", "G" }, size = { 0, 0.9, 0 }, tr = { 1, 0, 1 }, life = { 0.5, 0.9 }, rate = 5, speed = { 0, 0.5 }, spread = 180, light = 1, rot = { 0, 360 }, rotSpeed = { -180, 180 } } },
electric = { { at = "body", tex = "spark", c = { "W", "yellow" }, size = { 0.5, 0.25, 0 }, tr = { 0, 0, 1 }, life = { 0.15, 0.3 }, rate = 22, speed = { 5, 11 }, spread = 180, light = 1, rot = { 0, 360 }, rotSpeed = { -400, 400 } } },
speed = { { at = "body", tex = "spark", c = { "W", "cyan" }, size = { 0.25, 0.1 }, tr = { 0.2, 1 }, life = { 0.25, 0.4 }, rate = 24, speed = { 7, 10 }, spread = 8, dir = "Back", light = 1 } },
toxic = {
{ at = "top", tex = "smoke", c = { "green", "G" }, size = { 0.4, 1, 1.3 }, tr = { 0.3, 0.5, 1 }, life = { 1.2, 1.8 }, rate = 7, speed = { 0.5, 1.5 }, spread = 25, acc = Vector3.new(0, 1.5, 0), light = 0.6 },
{ at = "body", tex = "spark", c = { "G", "W" }, size = { 0.3, 0.45, 0.2 }, tr = { 0.3, 0, 1 }, life = { 1.2, 2 }, rate = 6, speed = { 0.5, 1.5 }, spread = 180, acc = Vector3.new(0, 1.5, 0), light = 1 },
},
bubble = { { at = "body", tex = "spark", c = { "W", "cyan" }, size = { 0.3, 0.5, 0.35 }, tr = { 0.6, 0.4, 1 }, life = { 1.5, 2.5 }, rate = 7, speed = { 0.4, 1.2 }, spread = 60, acc = Vector3.new(0, 1.5, 0), light = 0.5 } },
leaf = { { at = "body", tex = "spark", c = { "green", "lime" }, size = { 0.35, 0.4, 0.2 }, tr = { 0, 0, 1 }, life = { 2, 3 }, rate = 7, speed = { 0.5, 1.5 }, spread = 180, acc = Vector3.new(0, -1.2, 0), light = 0.2, rot = { 0, 360 }, rotSpeed = { -200, 200 } } },
petal = { { at = "body", tex = "spark", c = { "pink", "W" }, size = { 0.35, 0.4, 0.2 }, tr = { 0, 0, 1 }, life = { 2, 3 }, rate = 7, speed = { 0.5, 1.5 }, spread = 180, acc = Vector3.new(0, -1.2, 0), light = 0.3, rot = { 0, 360 }, rotSpeed = { -200, 200 } } },
shadow = {
{ at = "body", tex = "smoke", c = { "K", "purple" }, size = { 0.6, 1.4, 2 }, tr = { 0.4, 0.6, 1 }, life = { 1.2, 1.9 }, rate = 8, speed = { 0.5, 1.5 }, spread = 180, acc = Vector3.new(0, 1, 0), light = 0 },
{ at = "body", tex = "spark", c = { "G", "W" }, size = { 0.3, 0.5, 0 }, tr = { 0.5, 0, 1 }, life = { 1, 1.6 }, rate = 5, speed = { 0.5, 1.5 }, spread = 180, light = 1 },
},
void = {
{ at = "body", tex = "smoke", c = { "K", "pink" }, size = { 0.8, 1.6, 0.3 }, tr = { 0.3, 0.5, 1 }, life = { 1, 1.6 }, rate = 8, speed = { 0.5, 1.5 }, spread = 180, light = 0.2 },
{ at = "body", tex = "spark", c = { "G", "W" }, size = { 0.3, 0.6, 0 }, tr = { 0.4, 0, 1 }, life = { 1, 1.6 }, rate = 6, speed = { 0.5, 1.5 }, spread = 180, light = 1 },
},
cosmic = { { at = "body", tex = "spark", c = { "cyan", "purple", "W" }, size = { 0.3, 0.7, 0.2 }, tr = { 1, 0, 1 }, life = { 2, 3.2 }, rate = 9, speed = { 0.3, 1 }, spread = 180, light = 1, rotSpeed = { -60, 60 } } },
rainbow = { { at = "body", tex = "spark", c = { "red", "orange", "yellow", "green", "cyan", "purple" }, size = { 0.3, 0.6, 0.2 }, tr = { 0.8, 0, 1 }, life = { 1.2, 2 }, rate = 14, speed = { 1, 3 }, spread = 180, acc = Vector3.new(0, 1, 0), light = 1, rotSpeed = { -150, 150 } } },
gold = { { at = "body", tex = "spark", c = { "W", "gold", "orange" }, size = { 0.25, 0.45, 0 }, tr = { 0.5, 0, 1 }, life = { 1, 1.6 }, rate = 12, speed = { 1.5, 3.5 }, spread = 180, acc = Vector3.new(0, -4, 0), light = 1, rotSpeed = { -180, 180 } } },
dust = { { at = "feet", tex = "smoke", c = { "brown", "gray" }, size = { 0.4, 0.9, 1.2 }, tr = { 0.5, 0.7, 1 }, life = { 0.8, 1.3 }, rate = 6, speed = { 0.5, 1.5 }, spread = 80, acc = Vector3.new(0, 0.8, 0), light = 0 } },
cloud = { { at = "body", tex = "smoke", c = { "W", "W" }, size = { 0.8, 1.4, 1.8 }, tr = { 0.5, 0.7, 1 }, life = { 1.5, 2.5 }, rate = 5, speed = { 0.3, 0.8 }, spread = 180, light = 0.3 } },
rain = { { at = "body", tex = "spark", c = { "cyan", "W" }, size = { 0.15, 0.15 }, tr = { 0.2, 0.6 }, life = { 0.5, 0.7 }, rate = 22, speed = { 0, 1 }, spread = 25, acc = Vector3.new(0, -28, 0), light = 0.6 } },
candy = { { at = "body", tex = "spark", c = { "pink", "W", "cyan", "yellow" }, size = { 0.3, 0.35, 0.15 }, tr = { 0, 0, 1 }, life = { 1, 1.8 }, rate = 12, speed = { 1, 3 }, spread = 180, acc = Vector3.new(0, -3, 0), light = 0.6, rot = { 0, 360 }, rotSpeed = { -240, 240 } } },
moon = { { at = "body", tex = "spark", c = { "W", "ice" }, size = { 0.3, 0.8, 0.2 }, tr = { 1, 0.1, 1 }, life = { 1.5, 2.5 }, rate = 7, speed = { 0.2, 0.8 }, spread = 180, acc = Vector3.new(0, 0.6, 0), light = 1 } },
}
local function lum(col)
return 0.299 * col.R + 0.587 * col.G + 0.114 * col.B
end
local function has(c, letter)
return string.find(c.flags, letter, 1, true) ~= nil
end
local function nseq(list, mul)
mul = mul or 1
if #list == 1 then
return NumberSequence.new(list[1] * mul)
end
local pts = {}
for i, v in ipairs(list) do
pts[i] = NumberSequenceKeypoint.new((i - 1) / (#list - 1), v * mul)
end
return NumberSequence.new(pts)
end
local function resolve(c, tok)
if tok == "G" then return c.glow end
if tok == "M" then return c.main end
if tok == "S" then return c.sec end
return NAMED[tok] or WHITE
end
local function cseq(c, list)
if #list == 1 then
return ColorSequence.new(resolve(c, list[1]))
end
local pts = {}
for i, tok in ipairs(list) do
pts[i] = ColorSequenceKeypoint.new((i - 1) / (#list - 1), resolve(c, tok))
end
return ColorSequence.new(pts)
end
local function P(c, name, size, where, color, o)
o = o or {}
local s = c.s
local p = Instance.new("Part")
p.Name = name
if type(size) == "number" then
p.Shape = Enum.PartType.Ball
local d = math.max(size * s, 0.05)
p.Size = Vector3.new(d, d, d)
else
if o.cyl then
p.Shape = Enum.PartType.Cylinder
end
p.Size = Vector3.new(math.max(size[1] * s, 0.05), math.max(size[2] * s, 0.05), math.max(size[3] * s, 0.05))
end
local cf
if typeof(where) == "CFrame" then
cf = where
else
local r = o.rot or { 0, 0, 0 }
cf = CFrame.new(where[1], where[2], where[3]) * CFrame.Angles(math.rad(r[1]), math.rad(r[2]), math.rad(r[3]))
end
cf = CFrame.new(cf.Position * s) * cf.Rotation
p.Color = color
if o.neon then
p.Material = Enum.Material.Neon
elseif o.plain then
p.Material = PLASTIC
else
p.Material = o.mat or c.mat
end
p.Transparency = o.tr or 0
p.Anchored = false
p.CanCollide = false
p.CanQuery = false
p.CanTouch = false
p.Massless = true
p.TopSurface = Enum.SurfaceType.Smooth
p.BottomSurface = Enum.SurfaceType.Smooth
p.CFrame = cf
local w = Instance.new("Weld")
w.Name = "W"
w.Part0 = c.root
w.Part1 = p
w.C0 = cf
w.Parent = p
local a = o.anim
if a then
p:SetAttribute("AnimType", a.type)
p:SetAttribute("AnimSpeed", a.speed or 3)
p:SetAttribute("AnimAmp", a.amp or 0.3)
p:SetAttribute("AnimAxis", a.axis or "X")
p:SetAttribute("AnimPhase", a.phase or 0)
if a.hinge then
p:SetAttribute("AnimHinge", Vector3.new(a.hinge[1], a.hinge[2], a.hinge[3]) * s)
end
end
p.Parent = c.model
return p
end
local function eyes(c, x, y, z, r, glowy)
for _, sx in ipairs({ -1, 1 }) do
if glowy then
P(c, "Eye", { r * 1.3, r * 1.9, r * 0.5 }, { sx * x, y, z }, c.glow, { neon = true })
else
P(c, "EyeWhite", r * 2, { sx * x, y, z }, WHITE, { plain = true })
P(c, "Pupil", r * 1.2, { sx * x, y - r * 0.05, z - r * 0.55 }, BLACK, { plain = true })
P(c, "Glint", r * 0.4, { sx * x + r * 0.2, y + r * 0.3, z - r * 1.0 }, WHITE, { neon = true })
end
end
end
local ARCH = {}
function ARCH.critter(c)
local f = c.flags
c.foot = -1.25
c.A = { hy = 1.5, hz = -1.0, hw = 0.65, chest = { 0, 0.1, -1.03 }, backY = 0.62, backZ0 = -0.6, backZ1 = 0.8,
wing = { x = 0.75, y = 0.55, z = 0.1, span = 0.95, chord = 0.8 } }
P(c, "Body", { 1.5, 1.2, 2.0 }, { 0, 0, 0 }, c.main)
P(c, "Belly", { 1.1, 0.55, 1.5 }, { 0, -0.36, -0.05 }, c.light)
P(c, "Head", { 1.3, 1.1, 1.1 }, { 0, 0.95, -1.0 }, c.main)
P(c, "Snout", { 0.62, 0.46, 0.5 }, { 0, 0.74, -1.7 }, c.light, { plain = true })
P(c, "Nose", { 0.24, 0.2, 0.1 }, { 0, 0.88, -1.97 }, BLACK, { plain = true })
eyes(c, 0.38, 1.12, -1.55, 0.17)
local ears = has(c, "E") and "E" or (has(c, "P") and "P" or "R")
for _, sx in ipairs({ -1, 1 }) do
local sway = { type = "swing", speed = 2.2, amp = 0.12, axis = "Z", phase = sx, hinge = { sx * 0.5, 1.45, -0.9 } }
if ears == "E" then
local tilt = CFrame.Angles(0, 0, math.rad(-sx * 10))
P(c, "Ear", { 0.3, 1.05, 0.2 }, CFrame.new(sx * 0.45, 2.0, -0.9) * tilt, c.main, { anim = sway })
P(c, "EarInner", { 0.14, 0.8, 0.05 }, CFrame.new(sx * 0.45, 2.0, -1.0) * tilt, c.accent, { anim = sway, plain = true })
elseif ears == "P" then
local tilt = CFrame.Angles(0, 0, math.rad(-sx * 14))
P(c, "Ear", { 0.34, 0.62, 0.16 }, CFrame.new(sx * 0.5, 1.8, -0.9) * tilt, c.main, { anim = sway })
P(c, "EarInner", { 0.16, 0.4, 0.05 }, CFrame.new(sx * 0.5, 1.78, -1.0) * tilt, c.accent, { anim = sway, plain = true })
else
P(c, "Ear", { 0.44, 0.44, 0.2 }, { sx * 0.55, 1.65, -0.85 }, c.main, { anim = sway })
P(c, "EarInner", { 0.24, 0.24, 0.05 }, { sx * 0.55, 1.65, -0.97 }, c.accent, { anim = sway, plain = true })
end
end
for i, sx in ipairs({ -1, 1 }) do
for j, sz in ipairs({ -1, 1 }) do
local trot = { type = "swing", speed = 5, amp = 0.28, axis = "X", phase = ((i + j) % 2) * math.pi, hinge = { sx * 0.5, -0.5, sz * 0.65 } }
P(c, "Leg", { 0.42, 0.7, 0.42 }, { sx * 0.5, -0.85, sz * 0.65 }, c.main, { anim = trot })
P(c, "Paw", { 0.46, 0.2, 0.52 }, { sx * 0.5, -1.15, sz * 0.65 - 0.05 }, c.light, { anim = trot })
end
end
local bushy = has(c, "X")
local tw = bushy and 0.7 or 0.32
local tl = bushy and 1.5 or 0.95
local wag = { type = "swing", speed = 5.5, amp = 0.5, axis = "Y", hinge = { 0, 0.35, 1.0 } }
P(c, "Tail", { tw, tw, tl }, { 0, 0.5, 1.0 + tl / 2 }, c.main, { rot = { -22, 0, 0 }, anim = wag })
c.tip = P(c, "TailTip", { tw * 1.02, tw * 1.02, 0.5 }, { 0, 0.5 + tl * 0.18, 1.0 + tl - 0.1 }, bushy and c.light or c.accent, { rot = { -22, 0, 0 }, anim = wag })
end
function ARCH.bird(c)
local f = c.flags
c.foot = -1.25
c.skip = { W = true, H = true }
c.A = { hy = 1.55, hz = -0.7, hw = 0.55, chest = { 0, -0.1, -0.88 }, backY = 0.85, backZ0 = 0.0, backZ1 = 0.8,
wing = { x = 0.8, y = 0.3, z = 0.1, span = 0.9, chord = 1.0 } }
P(c, "Body", 1.8, { 0, 0, 0 }, c.main)
P(c, "Belly", 1.4, { 0, -0.2, -0.3 }, c.light)
P(c, "Head", 1.25, { 0, 0.95, -0.7 }, c.main)
P(c, "Beak", { 0.34, 0.24, 0.5 }, { 0, 0.85, -1.4 }, BEAK, { plain = true })
P(c, "BeakLow", { 0.28, 0.12, 0.4 }, { 0, 0.7, -1.36 }, BEAK:Lerp(BLACK, 0.2), { plain = true })
eyes(c, 0.4, 1.12, -1.1, 0.16)
for _, sx in ipairs({ -1, 1 }) do
P(c, "Leg", { 0.2, 0.45, 0.2 }, { sx * 0.35, -1.0, -0.15 }, BEAK, { plain = true })
P(c, "Toes", { 0.36, 0.1, 0.42 }, { sx * 0.35, -1.23, -0.27 }, BEAK, { plain = true })
end
for i = -1, 1 do
local flick = { type = "swing", speed = 4, amp = 0.12, axis = "X", phase = i, hinge = { 0, 0.1, 0.8 } }
local cf = CFrame.new(i * 0.3, 0.1, 1.25) * CFrame.Angles(math.rad(-10), math.rad(-i * 18), 0)
local part = P(c, "TailFeather", { 0.3, 0.1, 1.0 }, cf, i == 0 and c.accent or c.main, { anim = flick })
if i == 0 then
c.tip = part
end
end
local big = has(c, "W")
for _, sx in ipairs({ -1, 1 }) do
if big then
local flap = { type = "swing", speed = 6.5, amp = sx * 0.55, axis = "Z", hinge = { sx * 0.8, 0.45, 0.1 } }
local tilt = CFrame.Angles(0, 0, math.rad(sx * 6))
P(c, "WingBone", { 1.7, 0.14, 0.2 }, CFrame.new(sx * 1.65, 0.45, -0.25) * tilt, c.main, { anim = flap })
P(c, "Wing", { 1.7, 0.1, 1.1 }, CFrame.new(sx * 1.65, 0.45, 0.2) * tilt, c.accent, { anim = flap })
P(c, "WingGlow", { 1.7, 0.06, 0.12 }, CFrame.new(sx * 1.65, 0.45, 0.78) * tilt, c.glow, { anim = flap, neon = true })
else
local flutter = { type = "swing", speed = 7, amp = sx * 0.3, axis = "Z", hinge = { sx * 0.9, 0.55, 0.1 } }
P(c, "Wing", { 0.24, 0.9, 0.95 }, { sx * 0.95, 0.05, 0.1 }, c.main, { anim = flutter })
P(c, "WingTip", { 0.26, 0.3, 0.95 }, { sx * 0.95, -0.45, 0.1 }, c.accent, { anim = flutter })
end
end
if has(c, "H") then
for i = 1, 3 do
local sway = { type = "swing", speed = 3, amp = 0.15, axis = "X", phase = i, hinge = { 0, 1.5, -0.1 } }
P(c, "Crest", { 0.12, 0.55 - (i - 1) * 0.1, 0.36 }, CFrame.new(0, 1.7 - (i - 1) * 0.05, -0.15 + i * 0.28) * CFrame.Angles(math.rad(25), 0, 0), c.glow, { neon = true, anim = sway })
end
end
if has(c, "P") then
for _, sx in ipairs({ -1, 1 }) do
local twitch = { type = "swing", speed = 3, amp = 0.15, axis = "Z", phase = sx, hinge = { sx * 0.4, 1.5, -0.6 } }
P(c, "Ear", { 0.34, 0.65, 0.16 }, CFrame.new(sx * 0.42, 1.95, -0.6) * CFrame.Angles(0, 0, math.rad(-sx * 12)), c.main, { anim = twitch })
end
end
end
function ARCH.dragon(c)
local f = c.flags
c.foot = -1.25
c.A = { hy = 1.5, hz = -1.35, hw = 0.6, chest = { 0, 0, -1.13 }, backY = 0.62, backZ0 = -0.8, backZ1 = 1.0,
wing = { x = 0.7, y = 0.65, z = 0.15, span = 1.7, chord = 1.2 } }
P(c, "Body", { 1.4, 1.2, 2.2 }, { 0, 0, 0 }, c.main)
P(c, "Belly", { 1.0, 0.3, 1.9 }, { 0, -0.56, -0.05 }, c.accent)
P(c, "Neck", { 0.9, 0.9, 0.8 }, { 0, 0.55, -1.0 }, c.main)
P(c, "Head", { 1.2, 1.0, 1.1 }, { 0, 1.0, -1.35 }, c.main)
local jaw = has(c, "J")
local snoutZ = jaw and -2.45 or -2.15
local snoutFront = jaw and -3.15 or -2.5
P(c, "Snout", { 0.72, 0.5, jaw and 1.4 or 0.7 }, { 0, 0.82, snoutZ }, c.main)
for _, sx in ipairs({ -1, 1 }) do
P(c, "Nostril", { 0.12, 0.12, 0.06 }, { sx * 0.18, 0.95, snoutFront }, c.glow, { neon = true })
end
if jaw then
for k = 0, 3 do
for _, sx in ipairs({ -1, 1 }) do
P(c, "Tooth", { 0.09, 0.15, 0.09 }, { sx * 0.3, 0.52, -1.95 - k * 0.32 }, WHITE, { plain = true })
end
end
end
eyes(c, 0.42, 1.25, -1.9, 0.13, true)
for _, sx in ipairs({ -1, 1 }) do
for _, sz in ipairs({ -0.7, 0.8 }) do
P(c, "Leg", { 0.45, 0.7, 0.5 }, { sx * 0.6, -0.85, sz }, c.main)
P(c, "Claws", { 0.46, 0.12, 0.24 }, { sx * 0.6, -1.2, sz - 0.3 }, c.light, { plain = true })
end
end
for i = 1, 3 do
local w = 0.85 - (i - 1) * 0.2
local wave = { type = "swing", speed = 3.5, amp = 0.15 + 0.12 * i, axis = "Y", phase = 0.3 * i, hinge = { 0, 0.1, 1.0 } }
P(c, "TailSeg", { w, w, 0.95 }, { 0, 0.12 - i * 0.03, 1.45 + (i - 1) * 0.8 }, c.main, { anim = wave })
end
local tipWave = { type = "swing", speed = 3.5, amp = 0.15 + 0.12 * 3.6, axis = "Y", phase = 1.2, hinge = { 0, 0.1, 1.0 } }
c.tip = P(c, "TailTip", { 0.5, 0.5, 0.5 }, CFrame.new(0, 0.0, 3.75) * CFrame.Angles(0, math.rad(45), 0), c.glow, { neon = true, anim = tipWave })
end
function ARCH.blob(c)
local f = c.flags
c.foot = -1.1
c.A = { hy = 0.9, hz = -0.1, hw = 0.55, chest = { 0, -0.1, -0.97 }, backY = 0.7, backZ0 = 0.0, backZ1 = 0.7,
wing = { x = 0.85, y = 0.2, z = 0.4, span = 1.0, chord = 0.8 } }
P(c, "Body", 2.0, { 0, -0.1, 0 }, c.main, { anim = { type = "pulse", speed = 3, amp = 0.05 } })
P(c, "Shine", 0.38, { -0.5, 0.55, -0.65 }, WHITE, { tr = 0.35, plain = true })
eyes(c, 0.4, 0.25, -0.9, 0.22)
P(c, "Mouth", { 0.45, 0.09, 0.06 }, { 0, -0.12, -0.98 },
-- [SCRIPT TRUNCATED]]=]

=== SCRIPT: ServerStorage/StagePropsLib (ModuleScript) ===
[[local Lib = {}
local C3 = Color3.fromRGB
local M = Enum.Material
local BALL, CYL = Enum.PartType.Ball, Enum.PartType.Cylinder
Lib.SPACING = 30          -- studs between props along each wall (bigger = fewer props)
Lib.WALL_DEPTH = 22       -- how far from the wall props may stand
Lib.SCATTER = 12          -- extra props scattered in the middle of each stage
Lib.KEEP_CLEAR = 26       -- radius kept free around every egg / monster marker
Lib.TILE = 30             -- checker tile size (use 40 on very big stages)
Lib.SCATTER_AREA = 0      -- if > 0, scatter count = max(SCATTER, stageArea / SCATTER_AREA)
Lib.CHECKER_TILES = true  -- flat checker tiles on the floor
Lib.WALL_TRIMS = true     -- neon strips on the walls
Lib.WALL_SIGNS = true     -- "STAGE N - NAME" signs on the walls
local function put(parent, name, size, cf, color, mat, shape, tr)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or M.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then p.Shape = shape end
	if tr then p.Transparency = tr end
	p.Parent = parent
	return p
end
local function builder(parent, base, s)
	local b = { }
	local V = Vector3.new
	function b.box(sz, off, col, mat, rot)
		local cf = base * CFrame.new(off * s)
		if rot then cf = cf * CFrame.Angles(math.rad(rot.X), math.rad(rot.Y), math.rad(rot.Z)) end
		return put(parent, "P", sz * s, cf, col, mat)
	end
	function b.ball(d, off, col, mat)
		return put(parent, "P", V(d, d, d) * s, base * CFrame.new(off * s), col, mat, BALL)
	end
	function b.cyl(h, d, off, col, mat)
		return put(parent, "P", V(h, d, d) * s, base * CFrame.new(off * s) * CFrame.Angles(0, 0, math.pi / 2), col, mat, CYL)
	end
	function b.light(part, col, range)
		local l = Instance.new("PointLight")
		l.Color = col
		l.Range = range
		l.Brightness = 1.2
		l.Shadows = false
		l.Parent = part
	end
	return b
end
local V = Vector3.new
local N = M.Neon
local KITS = {}
function KITS.tree(b, p, r)
	b.box(V(1.6, 8, 1.6), V(0, 4, 0), p.a, M.Wood)
	b.box(V(8, 4, 8), V(0, 9, 0), p.b)
	b.box(V(5.6, 3, 5.6), V(0, 12, 0), p.b)
	b.box(V(3, 2, 3), V(0, 14, 0), p.b)
end
function KITS.pine(b, p, r)
	b.box(V(1.4, 5, 1.4), V(0, 2.5, 0), p.a, M.Wood)
	for i = 0, 3 do b.box(V(9 - i * 2.2, 3, 9 - i * 2.2), V(0, 6 + i * 2.6, 0), p.b) end
end
function KITS.bush(b, p, r)
	b.box(V(5, 3, 5), V(0, 1.5, 0), p.b)
	b.box(V(3.4, 2.4, 3.4), V(1, 3.6, 0.5), p.b)
end
function KITS.flower(b, p, r)
	for i = 1, 3 do
		local x, z = (i - 2) * 2, (r:NextNumber() - 0.5) * 3
		b.box(V(0.3, 2.4, 0.3), V(x, 1.2, z), p.b)
		b.box(V(1.4, 0.5, 1.4), V(x, 2.6, z), p.c, N)
	end
end
function KITS.mushroom(b, p, r)
	b.box(V(1.4, 3, 1.4), V(0, 1.5, 0), C3(240, 235, 220))
	b.box(V(5, 1.6, 5), V(0, 3.6, 0), p.c)
	b.box(V(3.4, 0.6, 3.4), V(0, 4.6, 0), p.c)
	b.box(V(0.8, 0.3, 0.8), V(1, 4.5, 1), C3(255, 255, 255))
end
function KITS.cactus(b, p, r)
	b.box(V(2.2, 9, 2.2), V(0, 4.5, 0), p.b)
	b.box(V(4, 1.6, 1.6), V(-2.2, 5, 0), p.b)
	b.box(V(1.6, 3, 1.6), V(-3.8, 6.4, 0), p.b)
	b.box(V(4, 1.6, 1.6), V(2.2, 3.4, 0), p.b)
	b.box(V(1.6, 2.6, 1.6), V(3.8, 4.5, 0), p.b)
end
function KITS.rock(b, p, r)
	b.box(V(5, 3.4, 4.4), V(0, 1.7, 0), p.d, M.Slate, V(0, 20, 0))
	b.box(V(3, 2.4, 3), V(1.5, 3.6, 0.5), p.d, M.Slate, V(10, 45, 8))
end
function KITS.boulder(b, p, r)
	b.box(V(9, 6, 8), V(0, 3, 0), p.d, M.Slate, V(0, 30, 0))
	b.box(V(5, 4, 5), V(-1, 7, 0), p.d, M.Slate, V(12, 10, 10))
end
function KITS.crystal(b, p, r)
	b.box(V(2.4, 8, 2.4), V(0, 4, 0), p.c, N, V(0, 30, 8))
	b.box(V(1.8, 5.5, 1.8), V(2.6, 2.8, 0.6), p.c, M.Glass, V(0, 10, -18))
	b.box(V(1.6, 4.4, 1.6), V(-2.4, 2.2, -0.4), p.c, N, V(0, 50, 20))
	b.box(V(5, 0.8, 5), V(0, 0.4, 0), p.d, M.Slate)
end
function KITS.icespike(b, p, r)
	b.box(V(2.6, 10, 2.6), V(0, 5, 0), p.c, M.Ice, V(0, 20, 5))
	b.box(V(1.8, 6, 1.8), V(2.4, 3, 1), p.b, M.Ice, V(0, 0, -15))
	b.box(V(1.6, 4, 1.6), V(-2.2, 2, -1), p.b, M.Ice, V(0, 40, 18))
end
function KITS.snowman(b, p, r)
	local w = C3(245, 248, 255)
	b.ball(5, V(0, 2.5, 0), w, M.Snow)
	b.ball(3.6, V(0, 6.3, 0), w, M.Snow)
	b.ball(2.4, V(0, 9, 0), w, M.Snow)
	b.box(V(0.4, 0.4, 1.4), V(0, 9, -1.4), C3(255, 140, 40))
	b.box(V(0.4, 0.4, 0.3), V(-0.5, 9.5, -1), C3(0, 0, 0))
	b.box(V(0.4, 0.4, 0.3), V(0.5, 9.5, -1), C3(0, 0, 0))
end
function KITS.lavapool(b, p, r)
	b.cyl(0.4, 9, V(0, 0.2, 0), p.c, N)
	b.box(V(2.4, 2, 2.4), V(4.4, 1, 1), p.d, M.Slate, V(0, 30, 0))
	b.box(V(2, 1.6, 2), V(-4, 0.8, -1.5), p.d, M.Slate, V(0, 10, 0))
end
function KITS.pool(b, p, r)
	b.cyl(0.4, 10, V(0, 0.2, 0), p.c, M.Glass)
	b.box(V(2.2, 1.6, 2.2), V(4.6, 0.8, 0), p.d, M.Slate)
end
function KITS.spire(b, p, r)
	for i = 0, 4 do b.box(V(4.4 - i * 0.8, 3.2, 4.4 - i * 0.8), V(0, 1.6 + i * 3.2, 0), p.d, M.Slate, V(0, i * 12, 0)) end
	b.box(V(1.4, 2.4, 1.4), V(0, 17.4, 0), p.c, N)
end
function KITS.candycane(b, p, r)
	for i = 0, 5 do b.box(V(1.4, 1.6, 1.4), V(0, 0.8 + i * 1.6, 0), (i % 2 == 0) and C3(255, 255, 255) or C3(255, 60, 90)) end
	for i = 0, 2 do b.box(V(1.6, 1.4, 1.4), V(0.8 + i * 1.4, 10, 0), (i % 2 == 0) and C3(255, 255, 255) or C3(255, 60, 90)) end
end
function KITS.lollipop(b, p, r)
	b.box(V(0.7, 7, 0.7), V(0, 3.5, 0), C3(250, 250, 250))
	b.cyl(0.8, 5, V(0, 8.2, 0) , p.c)
	b.cyl(0.9, 3, V(0, 8.2, 0), C3(255, 255, 255))
end
function KITS.gumdrop(b, p, r)
	b.ball(5.5, V(0, 1.6, 0), p.c, M.SmoothPlastic)
	b.box(V(7, 0.6, 7), V(0, 0.3, 0), C3(255, 255, 255))
end
function KITS.cupcake(b, p, r)
	b.box(V(4.6, 2.6, 4.6), V(0, 1.3, 0), p.a)
	b.box(V(5, 1.6, 5), V(0, 3.4, 0), p.c)
	b.box(V(3.4, 1.4, 3.4), V(0, 4.8, 0), p.b)
	b.ball(1.2, V(0, 6, 0), C3(255, 60, 70))
end
function KITS.planet(b, p, r)
	b.ball(8, V(0, 14, 0), p.b, M.Glass)
	b.cyl(0.4, 14, V(0, 14, 0), p.c, N).CFrame *= CFrame.Angles(0.5, 0, 0)
	b.box(V(1, 9, 1), V(0, 4.5, 0), p.d, M.Metal)
end
function KITS.obelisk(b, p, r)
	b.box(V(3, 12, 3), V(0, 6, 0), p.d, M.Slate)
	b.box(V(2, 2, 2), V(0, 13, 0), p.c, N)
	b.box(V(4.4, 1, 4.4), V(0, 0.5, 0), p.a, M.Slate)
end
function KITS.arch(b, p, r)
	b.box(V(2.4, 11, 2.4), V(-5, 5.5, 0), p.d, M.Slate)
	b.box(V(2.4, 11, 2.4), V(5, 5.5, 0), p.d, M.Slate)
	b.box(V(13, 2.4, 2.8), V(0, 12, 0), p.d, M.Slate)
	b.box(V(8, 0.5, 0.5), V(0, 10.5, -1.2), p.c, N)
end
function KITS.brazier(b, p, r)
	b.box(V(1, 4, 1), V(0, 2, 0), p.d, M.Metal)
	b.box(V(3.4, 1.2, 3.4), V(0, 4.4, 0), p.d, M.Metal)
	local f = b.box(V(2.2, 2.4, 2.2), V(0, 6, 0), p.c, N)
	b.light(f, p.c, 16)
end
function KITS.bones(b, p, r)
	local w = C3(235, 230, 210)
	b.box(V(1, 0.8, 6), V(0, 0.4, 0), w, nil, V(0, 25, 0))
	b.box(V(0.8, 0.8, 4.6), V(1.6, 0.4, 1), w, nil, V(0, -30, 0))
	b.box(V(0.8, 0.8, 4), V(-1.8, 0.4, 0.5), w, nil, V(0, 70, 0))
end
function KITS.skull(b, p, r)
	local w = C3(235, 230, 210)
	b.box(V(4, 3.4, 3.8), V(0, 3.2, 0), w)
	b.box(V(3, 1.2, 3), V(0, 1.2, 0), w)
	b.box(V(0.9, 0.9, 0.5), V(-0.9, 3.4, -1.9), p.c, N)
	b.box(V(0.9, 0.9, 0.5), V(0.9, 3.4, -1.9), p.c, N)
	b.box(V(5, 1.6, 2), V(0, 0.8, 0.4), p.a, M.Slate)
end
function KITS.coral(b, p, r)
	b.box(V(1.4, 5, 1.4), V(0, 2.5, 0), p.c)
	b.box(V(1.2, 3, 1.2), V(1.6, 4.8, 0), p.c, nil, V(0, 0, -25))
	b.box(V(1.2, 3.4, 1.2), V(-1.6, 4.6, 0), p.b, nil, V(0, 0, 25))
	b.box(V(5, 0.8, 5), V(0, 0.4, 0), p.d)
end
function KITS.kelp(b, p, r)
	for i = 1, 3 do
		b.box(V(0.8, 8 + i * 2, 0.8), V((i - 2) * 1.6, 4 + i, 0), p.b, nil, V(0, 0, (i - 2) * 6))
	end
end
function KITS.bubbles(b, p, r)
	for i = 1, 4 do b.ball(1.6 + i * 0.5, V((i - 2.5) * 2, 3 + i * 3.2, (i % 2) * 2), p.c, M.Glass) end
end
function KITS.barrel(b, p, r)
	b.cyl(3.4, 2.8, V(0, 1.7, 0), p.a, M.Wood)
	b.cyl(0.4, 3, V(0, 0.9, 0), p.d, M.Metal)
	b.cyl(0.4, 3, V(0, 2.6, 0), p.d, M.Metal)
	b.box(V(3, 3, 3), V(4, 1.5, 1), p.a, M.Wood, V(0, 20, 0))
end
function KITS.cloud(b, p, r)
	local w = C3(250, 252, 255)
	b.ball(6, V(0, 18, 0), w, M.SmoothPlastic)
	b.ball(7.5, V(4.5, 17, 1), w)
	b.ball(5.4, V(-4.4, 17.4, -1), w)
end
function KITS.banner(b, p, r)
	b.box(V(0.6, 14, 0.6), V(0, 7, 0), p.d, M.Metal)
	b.box(V(0.3, 6, 4), V(0, 10.5, 2.2), p.c, M.Fabric)
	b.box(V(0.4, 2, 2), V(0, 10.5, 2.2), p.b, M.Fabric)
end
function KITS.pillar(b, p, r)
	b.box(V(4, 1, 4), V(0, 0.5, 0), p.d, M.Slate)
	b.box(V(3, 9, 3), V(0, 5.5, 0), p.d, M.Slate)
	b.box(V(4, 1, 4), V(0, 10.5, 0), p.d, M.Slate)
	b.box(V(2.2, 2, 2.2), V(2.6, 0.8, 2.6), p.d, M.Slate, V(0, 25, 0))
end
function KITS.totem(b, p, r)
	for i = 0, 3 do
		b.box(V(3.4, 3, 3.4), V(0, 1.5 + i * 3, 0), (i % 2 == 0) and p.a or p.b, M.Wood)
		b.box(V(0.8, 0.6, 0.4), V(-0.8, 1.9 + i * 3, -1.8), p.c, N)
		b.box(V(0.8, 0.6, 0.4), V(0.8, 1.9 + i * 3, -1.8), p.c, N)
	end
	b.box(V(7, 0.8, 1.4), V(0, 9, 0), p.c, M.Wood)
end
function KITS.dune(b, p, r)
	b.box(V(14, 2, 10), V(0, 1, 0), p.a, M.Sand, V(0, 20, 0))
	b.box(V(8, 2, 6), V(1, 2.6, 0), p.a, M.Sand, V(0, 20, 0))
end
function KITS.deadtree(b, p, r)
	b.box(V(1.6, 9, 1.6), V(0, 4.5, 0), p.d, M.Wood)
	b.box(V(0.9, 5, 0.9), V(2, 8, 0), p.d, M.Wood, V(0, 0, -40))
	b.box(V(0.9, 4, 0.9), V(-1.8, 7, 0), p.d, M.Wood, V(0, 0, 45))
	b.box(V(0.7, 3, 0.7), V(2.9, 10.4, 0), p.d, M.Wood, V(0, 0, 10))
end
function KITS.thorns(b, p, r)
	for i = 1, 5 do
		b.box(V(0.8, 6 - i * 0.5, 0.8), V((i - 3) * 1.4, 3, (i % 2) * 1.2 - 0.6), p.d, nil, V(r:NextNumber(-20, 20), 0, r:NextNumber(-20, 20)))
	end
	b.box(V(0.9, 0.9, 0.9), V(0, 6.2, 0), p.c, N)
end
function KITS.portal(b, p, r)
	b.box(V(1.4, 12, 1.4), V(-4.4, 6, 0), p.d, M.Metal)
	b.box(V(1.4, 12, 1.4), V(4.4, 6, 0), p.d, M.Metal)
	b.box(V(10.2, 1.4, 1.4), V(0, 12.4, 0), p.d, M.Metal)
	b.box(V(8, 11, 0.3), V(0, 6, 0), p.c, N, nil).Transparency = 0.55
end
function KITS.neonpillar(b, p, r)
	b.box(V(2.6, 12, 2.6), V(0, 6, 0), p.d, M.Metal)
	for i = 1, 3 do b.box(V(2.9, 0.5, 2.9), V(0, i * 3, 0), p.c, N) end
end
function KITS.lantern(b, p, r)
	b.box(V(0.6, 8, 0.6), V(0, 4, 0), p.d, M.Metal)
	local f = b.box(V(1.8, 2, 1.8), V(0, 9, 0), p.c, N)
	b.light(f, p.c, 18)
end
function KITS.pumpkin(b, p, r)
	b.box(V(4.4, 3.6, 4.4), V(0, 1.8, 0), C3(240, 120, 20))
	b.box(V(0.7, 1.4, 0.7), V(0, 4.2, 0), C3(60, 110, 40))
	b.box(V(0.9, 0.9, 0.3), V(-1, 2.3, -2.2), C3(255, 230, 100), N)
	b.box(V(0.9, 0.9, 0.3), V(1, 2.3, -2.2), C3(255, 230, 100), N)
end
function KITS.tombstone(b, p, r)
	b.box(V(4, 5.4, 1.2), V(0, 2.7, 0), p.d, M.Slate, V(0, 0, r:NextNumber(-8, 8)))
	b.box(V(3, 0.5, 0.3), V(0, 3.6, -0.7), p.c, N)
	b.box(V(5, 0.8, 3), V(0, 0.4, 0.6), p.d, M.Slate)
end
function KITS.gear(b, p, r)
	b.cyl(1, 8, V(0, 5, 0), p.d, M.Metal).CFrame *= CFrame.Angles(0, 0, 0)
	for i = 0, 3 do b.box(V(2, 9, 1), V(0, 5, 0), p.d, M.Metal, V(0, 0, i * 45)) end
	b.ball(2, V(0, 5, 0), p.c, N)
end
function KITS.pyramid(b, p, r)
	for i = 0, 4 do b.box(V(12 - i * 2.4, 2, 12 - i * 2.4), V(0, 1 + i * 2, 0), p.a, M.Sandstone) end
	b.box(V(1.4, 1.4, 1.4), V(0, 10.6, 0), p.c, N)
end
function KITS.bamboo(b, p, r)
	for i = 1, 4 do
		local x, z = (i - 2.5) * 1.4, (i % 2) * 1.4 - 0.7
		b.box(V(0.7, 12 + i, 0.7), V(x, 6 + i / 2, z), p.b)
		b.box(V(0.9, 0.3, 0.9), V(x, 4, z), p.a)
		b.box(V(0.9, 0.3, 0.9), V(x, 8, z), p.a)
	end
end
function KITS.floaters(b, p, r)
	for i = 1, 3 do
		local y = 8 + i * 4
		b.box(V(4 - i * 0.5, 1.6, 4 - i * 0.5), V((i - 2) * 3, y, (i % 2) * 2), p.d, M.Slate, V(0, i * 30, 0))
		b.box(V(2.4, 0.4, 2.4), V((i - 2) * 3, y - 1, (i % 2) * 2), p.c, N)
	end
end
function KITS.reeds(b, p, r)
	for i = 1, 6 do b.box(V(0.4, 5 + (i % 3), 0.4), V((i - 3.5) * 0.8, 2.6, (i % 2) * 1.2), p.b, nil, V(0, 0, (i - 3.5) * 3)) end
	b.box(V(0.9, 1.6, 0.9), V(0, 5.6, 0), p.a)
end
function KITS.lilypad(b, p, r)
	b.cyl(0.3, 5, V(0, 0.15, 0), p.b)
	b.cyl(0.32, 3.4, V(2.4, 0.15, 2), p.b)
	b.box(V(0.8, 0.8, 0.8), V(0, 0.7, 0), p.c, N)
end
function KITS.stump(b, p, r)
	b.cyl(2.6, 4, V(0, 1.3, 0), p.a, M.Wood)
	b.cyl(0.3, 3.4, V(0, 2.6, 0), p.c, M.Wood)
end
function KITS.rod(b, p, r)
	b.box(V(0.5, 14, 0.5), V(0, 7, 0), p.d, M.Metal)
	b.box(V(1.6, 0.4, 1.6), V(0, 14.2, 0), p.c, N)
	b.box(V(0.4, 3, 0.4), V(1.2, 12, 0), p.d, M.Metal, V(0, 0, -30))
end
function KITS.maple(b, p, r)
	b.box(V(1.8, 7, 1.8), V(0, 3.5, 0), p.a, M.Wood)
	b.box(V(9, 3, 9), V(0, 8, 0), p.c)
	b.box(V(6, 3, 6), V(0, 10.6, 0), p.b)
	b.box(V(5, 0.3, 5), V(6, 0.15, 3), p.c)
end
local function pal(a, b, c, d) return { a = C3(a[1], a[2], a[3]), b = C3(b[1], b[2], b[3]), c = C3(c[1], c[2], c[3]), d = C3(d[1], d[2], d[3]) } end
local SETS = {
	meadow = { kits = { "tree", "bush", "flower", "flower", "rock", "mushroom", "stump" }, pal = pal({ 110, 75, 40 }, { 70, 170, 80 }, { 255, 120, 170 }, { 125, 130, 135 }) },
	jungle = { kits = { "tree", "bamboo", "bush", "totem", "flower", "mushroom", "reeds" }, pal = pal({ 95, 65, 35 }, { 40, 140, 60 }, { 255, 170, 60 }, { 90, 100, 80 }) },
	desert = { kits = { "cactus", "dune", "rock", "pyramid", "bones", "deadtree", "obelisk" }, pal = pal({ 225, 190, 120 }, { 80, 150, 70 }, { 255, 210, 90 }, { 175, 140, 90 }) },
	swamp = { kits = { "deadtree", "reeds", "lilypad", "mushroom", "pool", "stump", "bush" }, pal = pal({ 85, 70, 45 }, { 70, 110, 50 }, { 160, 230, 90 }, { 80, 85, 70 }) },
	ice = { kits = { "icespike", "snowman", "pine", "icespike", "rock", "crystal", "bubbles" }, pal = pal({ 110, 90, 70 }, { 225, 240, 250 }, { 120, 220, 255 }, { 160, 190, 215 }) },
	lava = { kits = { "lavapool", "spire", "brazier", "rock", "thorns", "boulder", "deadtree" }, pal = pal({ 60, 40, 35 }, { 80, 50, 45 }, { 255, 110, 30 }, { 50, 42, 42 }) },
	shadow = { kits = { "deadtree", "tombstone", "thorns", "spire", "neonpillar", "skull", "portal" }, pal = pal({ 50, 40, 60 }, { 60, 50, 85 }, { 170, 90, 255 }, { 38, 34, 50 }) },
	crystal = { kits = { "crystal", "crystal", "crystal", "obelisk", "rock", "arch", "floaters" }, pal = pal({ 100, 90, 130 }, { 150, 110, 220 }, { 220, 150, 255 }, { 90, 85, 120 }) },
	candy = { kits = { "candycane", "lollipop", "gumdrop", "cupcake", "candycane", "lollipop", "gumdrop" }, pal = pal({ 150, 100, 70 }, { 255, 150, 200 }, { 255, 90, 170 }, { 230, 230, 240 }) },
	cosmic = { kits = { "planet", "obelisk", "floaters", "neonpillar", "portal", "crystal", "rod" }, pal = pal({ 60, 50, 110 }, { 90, 80, 200 }, { 120, 220, 255 }, { 38, 34, 80 }) },
	solar = { kits = { "pillar", "brazier", "obelisk", "arch", "banner", "pyramid", "lantern" }, pal = pal({ 225, 185, 80 }, { 255, 215, 90 }, { 255, 150, 40 }, { 205, 170, 80 }) },
	royal = { kits = { "pillar", "banner", "arch", "lantern", "obelisk", "brazier", "pillar" }, pal = pal({ 120, 80, 40 }, { 120, 70, 180 }, { 255, 215, 80 }, { 80, 60, 120 }) },
	dragon = { kits = { "spire", "bones", "skull", "brazier", "boulder", "thorns", "banner" }, pal = pal({ 90, 50, 35 }, { 140, 40, 30 }, { 255, 150, 40 }, { 70, 50, 50 }) },
	void = { kits = { "portal", "floaters", "neonpillar", "obelisk", "thorns", "spire", "crystal" }, pal = pal({ 30, 20, 45 }, { 60, 30, 100 }, { 190, 90, 255 }, { 28, 22, 40 }) },
	toxic = { kits = { "mushroom", "pool", "thorns", "barrel", "deadtree", "bubbles", "reeds" }, pal = pal({ 70, 80, 40 }, { 90, 140, 40 }, { 190, 255, 70 }, { 70, 80, 60 }) },
	ocean = { kits = { "coral", "kelp", "bubbles", "coral", "rock", "barrel", "pool" }, pal = pal({ 150, 120, 80 }, { 50, 160, 140 }, { 255, 130, 150 }, { 80, 110, 140 }) },
	bones = { kits = { "bones", "skull", "tombstone", "deadtree", "pillar", "bones", "thorns" }, pal = pal({ 110, 100, 80 }, { 215, 205, 180 }, { 255, 100, 80 }, { 120, 112, 95 }) },
	storm = { kits = { "rod", "neonpillar", "rock", "boulder", "cloud", "pine", "banner" }, pal = pal({ 80, 70, 60 }, { 80, 100, 130 }, { 120, 230, 255 }, { 70, 80, 100 }) },
	stone = { kits = { "boulder", "pillar", "rock", "obelisk", "arch", "totem", "banner" }, pal = pal({ 110, 100, 90 }, { 120, 125, 135 }, { 255, 210, 80 }, { 110, 115, 125 }) },
	haunted = { kits = { "pumpkin", "tombstone", "deadtree", "lantern", "skull", "thorns", "portal" }, pal = pal({ 70, 50, 40 }, { 90, 70, 110 }, { 255, 160, 40 }, { 60, 55, 75 }) },
	zen = { kits = { "bamboo", "lantern", "rock", "arch", "stump", "banner", "bush" }, pal = pal({ 150, 110, 70 }, { 80, 160, 90 }, { 255, 130, 110 }, { 130, 130, 135 }) },
	tech = { kits = { "gear", "neonpillar", "rod", "portal", "barrel", "lantern", "floaters" }, pal = pal({ 100, 105, 115 }, { 70, 90, 120 }, { 80, 255, 220 }, { 60, 65, 80 }) },
	sky = { kits = { "cloud", "floaters", "banner", "pillar", "arch", "lantern", "cloud" }, pal = pal({ 235, 240, 250 }, { 190, 215, 245 }, { 255, 230, 130 }, { 200, 210, 230 }) },
	autumn = { kits = { "maple", "stump", "pumpkin", "bush", "rock", "deadtree", "mushroom" }, pal = pal({ 100, 65, 35 }, { 190, 80, 30 }, { 240, 170, 50 }, { 120, 100, 85 }) },
}
Lib.SETS = SETS
local KEYWORDS = {
	{ "golden", "solar" }, { "solar", "solar" }, { "sun", "solar" }, { "dawn", "solar" }, { "midas", "solar" }, { "gilded", "solar" },
	{ "meadow", "meadow" }, { "jungle", "jungle" }, { "vine", "jungle" }, { "orchid", "jungle" }, { "moss", "jungle" }, { "thorn", "jungle" },
	{ "desert", "desert" }, { "dune", "desert" }, { "cactus", "desert" }, { "mirage", "desert" }, { "sand", "desert" }, { "pharaoh", "desert" },
	{ "mud", "swamp" }, { "swamp", "swamp" }, { "croc", "swamp" }, { "bog", "swamp" }, { "mangrove", "swamp" }, { "oasis", "swamp" },
	{ "gator", "bones" }, { "bone", "bones" }, { "skeleton", "bones" }, { "grave", "bones" }, { "ribcage", "bones" },
	{ "frost", "ice" }, { "ice", "ice" }, { "yeti", "ice" }, { "glacier", "ice" }, { "blizzard", "ice" }, { "aurora", "ice" }, { "permafrost", "ice" }, { "snow", "ice" },
	{ "magma", "lava" }, { "lava", "lava" }, { "ember", "lava" }, { "cinder", "lava" }, { "volcano", "lava" }, { "ash ", "lava" }, { "obsidian", "lava" }, { "inferno", "lava" },
	{ "shadow", "shadow" }, { "dusk", "shadow" }, { "phantom", "shadow" },
	{ "crystal", "crystal" }, { "amethyst", "crystal" }, { "quartz", "crystal" }, { "emerald", "crystal" }, { "ruby", "crystal" },
	{ "candy", "candy" }, { "gumdrop", "candy" }, { "licorice", "candy" }, { "waffle", "candy" }, { "cotton", "candy" },
	{ "galaxy", "cosmic" }, { "cosmic", "cosmic" }, { "nebula", "cosmic" }, { "comet", "cosmic" }, { "eclipse", "cosmic" }, { "pulsar", "cosmic" },
	{ "royal", "royal" }, { "throne", "royal" }, { "regal", "royal" }, { "duke", "royal" }, { "emperor", "royal" },
	{ "dragon", "dragon" }, { "wyrm", "dragon" }, { "wyvern", "dragon" }, { "rex", "dragon" },
	{ "void", "void" }, { "rift", "void" }, { "null", "void" }, { "abyss", "void" },
	{ "toxic", "toxic" }, { "venom", "toxic" }, { "plague", "toxic" }, { "sludge", "toxic" },
	{ "leviathan", "ocean" }, { "reef", "ocean" }, { "kraken", "ocean" }, { "coral", "ocean" }, { "tidal", "ocean" },
	{ "storm", "storm" }, { "thunder", "storm" }, { "tempest", "storm" }, { "lightning", "storm" },
	{ "pumpkin", "haunted" }, { "reaper", "haunted" }, { "zombie", "haunted" }, { "haunted", "haunted" },
	{ "bamboo", "zen" }, { "samurai", "zen" }, { "cog", "tech" }, { "circuit", "tech" }, { "cyber", "tech" }, { "neon", "tech" },
	{ "cloud", "sky" }, { "sky", "sky" }, { "autumn", "autumn" }, { "maple", "autumn" },
	{ "granite", "stone" }, { "golem", "stone" }, { "stone", "stone" }, { "giant", "stone" },
}
local function spaced(n) return (n:gsub("(%l)(%u)", "%1 %2"):gsub("_", " ")) end
Lib.spaced = spaced
function Lib.pickSet(name, floorColor)
	local l = string.lower(spaced(name)) .. " "
	for _, k in ipairs(KEYWORDS) do
		if string.find(l, k[1], 1, true) then return k[2] end
	end
	if floorColor then
		local h, s, v = floorColor:ToHSV()
		if v < 0.3 then return "shadow" end
		if s < 0.15 then return v > 0.7 and "ice" or "stone" end
		if h < 0.06 or h > 0.94 then return "lava" end
		if h < 0.14 then return "desert" end
		if h < 0.2 then return "solar" end
		if h < 0.45 then return "meadow" end
		if h < 0.7 then return "ice" end
		if h < 0.85 then return "crystal" end
		return "candy"
	end
	return "stone"
end
local function aabb(p)
	local cf, s = p.CFrame, p.Size * 0.5
	local r, u, l = 
-- [SCRIPT TRUNCATED]]]

=== SCRIPT: ServerStorage/StationTierConfig_OLD (ModuleScript) ===
[=[--[[
  ReplicatedStorage.StationTierConfig   (ModuleScript)
  The ONE place where treadmill / trampoline tiers are defined. Nothing else needs editing.

  HOW TO ADD A TIER
   1. Build the machine as a Model. Copy an existing treadmill / trampoline and change it, so that:
        - the anchor part has the same name ("Belt" for treadmills, "BouncePad" for trampolines)
        - every part is a DIRECT child of the Model (the treadmill stripes are Stripe1, Stripe2 ...,
          the trampoline can have a "Disc" part with a ParticleEmitter for the bounce burst)
        - the anchor part faces the same way as in the original (the script lines the anchor part up
          with the spot where the tier 1 machine stands, so your model replaces it exactly there)
      Put the finished Model in  ReplicatedStorage > StationTierModels  and name it e.g. Treadmill_T2.
   2. Add a line below with that model name and the gains. Tiers must be numbered 1, 2, 3 ... with no gaps.
   3. Upgrade a player from your shop script (server side):
          _G.SetStationTier(player, "Treadmill", 2)
      The player's old machine is replaced by the new one right away (only on their own screen, like
      today), a running session is stopped, and the tier is saved with their data.
      Read it with  _G.GetStationTier(player, "Treadmill")  (returns 1 if they never upgraded).

  Fields
    name        shown nowhere yet, handy for your own shop UI
    model       name of the Model inside StationTierModels (leave out for tier 1: it uses the plot's own machine)
    speedGain   speed per second   (treadmill)       before the player's trail multiplier
    jumpGain    jump per bounce    (trampoline)      before the player's trail multiplier
    moneyGain   money per second / per bounce
    padTop      trampoline only: height of the bounce surface above the pad's centre (default 0.25)
]]

return {
	Treadmill = {
		anchor = "Belt",
		[1] = { name = "Basic Treadmill", speedGain = 5, moneyGain = 25 },
		-- [2] = { name = "Pro Treadmill", model = "Treadmill_T2", speedGain = 12, moneyGain = 60 },
	},
	Trampoline = {
		anchor = "BouncePad",
		[1] = { name = "Basic Trampoline", jumpGain = 8, moneyGain = 30 },
		-- [2] = { name = "Pro Trampoline", model = "Trampoline_T2", jumpGain = 20, moneyGain = 70 },
	},
}
