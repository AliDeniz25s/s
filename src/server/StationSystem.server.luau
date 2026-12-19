-- ServerScriptService.StationSystem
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
