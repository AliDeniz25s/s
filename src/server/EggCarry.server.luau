local Players = game:GetService("Players")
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
