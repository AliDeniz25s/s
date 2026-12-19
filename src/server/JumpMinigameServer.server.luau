--!nonstrict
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
