local CollectionService = game:GetService("CollectionService")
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
