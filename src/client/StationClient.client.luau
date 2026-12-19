-- StarterPlayer.StarterPlayerScripts.StationClient
-- Builds ONLY the treadmill and trampoline of the plot THIS player owns (client-side, nobody else sees
-- or can use them), shows the prompts, and asks the server to run the session.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local player = Players.LocalPlayer

local exitRemote = RS:WaitForChild("StationExit")
local requestRemote = RS:WaitForChild("StationRequest")
local floatRemote = RS:WaitForChild("StationFloat")

-- tiers: defined in ReplicatedStorage.StationTierConfig, models in ReplicatedStorage.StationTierModels
local TierConfig = require(RS:WaitForChild("StationTierConfig"))
local TierModels = RS:FindFirstChild("StationTierModels")
local KIND_ATTR = { Treadmill = "TreadmillTier", Trampoline = "TrampolineTier" }

---------------------------------------------------------------- HUD (unchanged look)
local gui = Instance.new("ScreenGui")
gui.Name = "StationHud"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")
local function bar(y)
	local l = Instance.new("TextLabel")
	l.AnchorPoint = Vector2.new(0.5, 0)
	l.Position = UDim2.new(0.5, 0, 0, y)
	l.Size = UDim2.fromOffset(560, 40)
	l.BackgroundColor3 = Color3.fromRGB(16, 20, 32)
	l.BackgroundTransparency = 0.2
	l.TextColor3 = Color3.new(1, 1, 1)
	l.Font = Enum.Font.GothamBold
	l.TextSize = 18
	l.Visible = false
	l.Parent = gui
	Instance.new("UICorner", l).CornerRadius = UDim.new(0, 10)
	local st = Instance.new("UIStroke", l)
	st.Color = Color3.fromRGB(0, 225, 255)
	st.Thickness = 1.5
	return l
end
local hud = bar(70)
local toast = bar(118)
toast.TextColor3 = Color3.fromRGB(255, 200, 120)
local stop = Instance.new("TextButton")
stop.AnchorPoint = Vector2.new(0.5, 1)
stop.Position = UDim2.new(0.5, 0, 1, -110)
stop.Size = UDim2.fromOffset(190, 46)
stop.BackgroundColor3 = Color3.fromRGB(235, 70, 90)
stop.TextColor3 = Color3.new(1, 1, 1)
stop.Font = Enum.Font.GothamBlack
stop.TextSize = 20
stop.Text = "STOP RUNNING"
stop.Visible = false
stop.Parent = gui
Instance.new("UICorner", stop).CornerRadius = UDim.new(0, 12)
stop.Activated:Connect(function()
	exitRemote:FireServer()
end)

local function refreshHud()
	local t = player:GetAttribute("StationInfo")
	hud.Visible = typeof(t) == "string" and t ~= ""
	hud.Text = hud.Visible and t or ""
	stop.Visible = player:GetAttribute("StationSession") == true
	stop.Text = (player:GetAttribute("StationKind") == "Trampoline") and "STOP BOUNCING" or "STOP RUNNING"
end
player:GetAttributeChangedSignal("StationInfo"):Connect(refreshHud)
player:GetAttributeChangedSignal("StationSession"):Connect(refreshHud)
player:GetAttributeChangedSignal("StationKind"):Connect(refreshHud)
refreshHud()

local toastId = 0
player:GetAttributeChangedSignal("StationNotice"):Connect(function()
	local raw = player:GetAttribute("StationNotice")
	if typeof(raw) ~= "string" then
		return
	end
	toast.Text = raw:match("^(.-)|") or raw
	toast.Visible = true
	toastId += 1
	local my = toastId
	task.delay(2.5, function()
		if my == toastId then
			toast.Visible = false
		end
	end)
end)

UIS.JumpRequest:Connect(function()
	if player:GetAttribute("StationSession") then
		exitRemote:FireServer()
	end
end)

---------------------------------------------------------------- floating "+jump +$" text (only for you)
floatRemote.OnClientEvent:Connect(function(pos, text)
	if typeof(pos) ~= "Vector3" or typeof(text) ~= "string" then
		return
	end
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.Position = pos
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(190, 34)
	bb.AlwaysOnTop = true
	bb.Parent = p
	local tl = Instance.new("TextLabel")
	tl.BackgroundTransparency = 1
	tl.Size = UDim2.fromScale(1, 1)
	tl.Font = Enum.Font.GothamBold
	tl.TextScaled = true
	tl.TextColor3 = Color3.fromRGB(120, 255, 140)
	tl.TextStrokeTransparency = 0.4
	tl.Text = text
	tl.Parent = bb
	p.Parent = workspace
	TweenService:Create(p, TweenInfo.new(0.9, Enum.EasingStyle.Quad), { Position = pos + Vector3.new(0, 4, 0) }):Play()
	Debris:AddItem(p, 1.1)
end)

---------------------------------------------------------------- your private machines (only YOUR plot's)
local template = RS:WaitForChild("TrainingStationsClient", 30)
local fences = workspace:WaitForChild("fences (player areas)", 30)
if not template then
	warn("[Stations] ReplicatedStorage.TrainingStationsClient missing, run install_stations.lua first")
	return
end
if not fences then
	warn("[Stations] 'fences (player areas)' not found, cannot tell which plot is yours")
end
for _, o in ipairs(workspace:GetChildren()) do
	if o.Name == "TrainingStations" then
		o:Destroy() -- never show a shared copy
	end
end
local container = Instance.new("Folder")
container.Name = "TrainingStations"
container.Parent = workspace

local byId = {}       -- ["Plot_3|Treadmill"] = station
local treadmills = {} -- [model] = stripe data
local active = nil    -- the station you are using right now
local shownPlot = "init"

local function makePrompt(parent, name, text, objectText)
	local prompt = parent:FindFirstChildOfClass("ProximityPrompt") or Instance.new("ProximityPrompt")
	prompt.Name = name
	prompt.ActionText = text
	prompt.ObjectText = objectText
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Enabled = true
	prompt.Parent = parent
	return prompt
end

local function register(plotName, kind, model, anchorPart, prompt, idleText)
	local station = { id = plotName .. "|" .. kind, kind = kind, model = model, part = anchorPart, prompt = prompt, idle = idleText }
	byId[station.id] = station
	prompt.Triggered:Connect(function()
		requestRemote:FireServer(kind, plotName)
	end)
	return station
end

local function maxTier(kind)
	local n = 0
	while TierConfig[kind] and TierConfig[kind][n + 1] do
		n += 1
	end
	return math.max(1, n)
end

-- swap the plot's tier 1 machine for the player's tier (the old one is simply not built)
local function applyTier(plot, kind)
	local tier = math.clamp(math.floor(tonumber(player:GetAttribute(KIND_ATTR[kind])) or 1), 1, maxTier(kind))
	if tier <= 1 then
		return
	end
	local def = TierConfig[kind][tier]
	local anchorName = TierConfig[kind].anchor
	local base = plot:FindFirstChild(kind)
	local baseAnchor = base and base:FindFirstChild(anchorName)
	local tpl = def and def.model and TierModels and TierModels:FindFirstChild(def.model)
	if not (baseAnchor and tpl) then
		warn(("[Stations] %s tier %d: model '%s' not found in StationTierModels, showing tier 1"):format(kind, tier, tostring(def and def.model)))
		return
	end
	local m = tpl:Clone()
	local a = m:FindFirstChild(anchorName)
	if not a then
		warn(("[Stations] %s tier %d: model has no '%s' part, showing tier 1"):format(kind, tier, anchorName))
		m:Destroy()
		return
	end
	-- put the new model's anchor exactly where the old one stood
	m:PivotTo(baseAnchor.CFrame * a.CFrame:ToObjectSpace(m:GetPivot()))
	m.Name = kind
	base:Destroy()
	m.Parent = plot
end

local function build(plot)
	local tm = plot:FindFirstChild("Treadmill")
	local belt = tm and tm:FindFirstChild("Belt")
	if tm and tm:IsA("Model") and belt and belt:IsA("BasePart") then
		tm:SetAttribute("Running", false)
		local prompt = makePrompt(belt, "TreadmillPrompt", "Run", "Treadmill")
		register(plot.Name, "Treadmill", tm, belt, prompt, "Run")
		local stripes = {}
		for _, c in ipairs(tm:GetChildren()) do
			if c:IsA("BasePart") and c.Name:sub(1, 6) == "Stripe" then
				table.insert(stripes, { part = c, z0 = belt.CFrame:ToObjectSpace(c.CFrame).Z })
			end
		end
		treadmills[tm] = { belt = belt, stripes = stripes, off = 0 }
	end

	local tr = plot:FindFirstChild("Trampoline")
	local pad = tr and tr:FindFirstChild("BouncePad")
	if tr and pad and pad:IsA("BasePart") then
		local prompt = makePrompt(pad, "TrampolinePrompt", "Bounce", "Trampoline")
		register(plot.Name, "Trampoline", tr, pad, prompt, "Bounce")
	end
end

-- the machine the server says you are on
local function setActive(station)
	if active == station then
		return
	end
	if active then
		active.model:SetAttribute("Running", false)
		active.prompt.ActionText = active.idle
	end
	active = station
	if station then
		station.model:SetAttribute("Running", true)
		station.prompt.ActionText = "Stop"
	end
end
local function syncActive()
	local id = player:GetAttribute("StationId")
	if player:GetAttribute("StationSession") == true and typeof(id) == "string" then
		setActive(byId[id])
	else
		setActive(nil)
	end
end
player:GetAttributeChangedSignal("StationId"):Connect(syncActive)
player:GetAttributeChangedSignal("StationSession"):Connect(syncActive)

-- which machine set is yours? The server tags each fence with StationPlot = "Plot_N" (matched by
-- position), and the fence you own has OwnerUserId = you.
local function myPlotName()
	if not fences then
		return nil
	end
	for _, f in ipairs(fences:GetChildren()) do
		if f:GetAttribute("OwnerUserId") == player.UserId then
			local n = f:GetAttribute("StationPlot")
			if typeof(n) == "string" then
				return n
			end
		end
	end
	return nil
end

local function rebuild(plotName)
	setActive(nil)
	for _, child in ipairs(container:GetChildren()) do
		child:Destroy()
	end
	table.clear(byId)
	table.clear(treadmills)
	shownPlot = plotName
	if not plotName then
		return
	end
	local plot = template:FindFirstChild(plotName)
	if plot then
		local clone = plot:Clone()
		applyTier(clone, "Treadmill")
		applyTier(clone, "Trampoline")
		clone.Parent = container
		build(clone)
	end
	syncActive()
end

local function refreshPlot()
	local name = myPlotName()
	if name ~= shownPlot then
		rebuild(name)
	end
end

if fences then
	local function watchFence(f)
		f:GetAttributeChangedSignal("OwnerUserId"):Connect(refreshPlot)
		f:GetAttributeChangedSignal("StationPlot"):Connect(refreshPlot)
	end
	for _, f in ipairs(fences:GetChildren()) do
		watchFence(f)
	end
	fences.ChildAdded:Connect(function(f)
		watchFence(f)
		refreshPlot()
	end)
end
refreshPlot()
-- an upgrade replaces the machine straight away
local function rebuildCurrent()
	shownPlot = "init"
	refreshPlot()
end
player:GetAttributeChangedSignal("TreadmillTier"):Connect(rebuildCurrent)
player:GetAttributeChangedSignal("TrampolineTier"):Connect(rebuildCurrent)
task.spawn(function() -- safety net in case a change was missed
	while true do
		task.wait(2)
		refreshPlot()
	end
end)

---------------------------------------------------------------- trampoline burst + sound
local function burst(pad)
	local disc = pad.Parent and pad.Parent:FindFirstChild("Disc")
	local em = disc and disc:FindFirstChildOfClass("ParticleEmitter")
	if em then
		em:Emit(14)
	end
	local s = Instance.new("Sound")
	s.SoundId = "rbxasset://sounds/electronicpingshort.wav"
	s.Volume = 0.6
	s.PlaybackSpeed = 1
	s.Parent = pad
	s:Play()
	Debris:AddItem(s, 1.5)
end
player:GetAttributeChangedSignal("StationBounce"):Connect(function()
	if active and active.kind == "Trampoline" then
		burst(active.part)
	end
end)

---------------------------------------------------------------- treadmill stripes
RunService.RenderStepped:Connect(function(dt)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	for model, d in pairs(treadmills) do
		if model:GetAttribute("Running") and (d.belt.Position - cam.CFrame.Position).Magnitude < 170 then
			d.off += dt * 8
			for _, s in ipairs(d.stripes) do
				local z = ((s.z0 + d.off + 3.8) % 7.6) - 3.8
				s.part.CFrame = d.belt.CFrame * CFrame.new(0, 0.175, z)
			end
		end
	end
end)
