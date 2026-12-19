--[[
  StarterPlayer.StarterPlayerScripts.IntroCutsceneClient   (LocalScript)
  Plays the intro cutscene on the player's own device:
    shots (drone sweeps + punchy cuts)  ->  dive into a random monster's eyes  ->  its point of view  ->  swoop down to the player
  Everything you may want to tune is in ReplicatedStorage.IntroCutsceneConfig.
  To replay it while testing (server-side command bar in Play mode):
    for _, p in game.Players:GetPlayers() do p:SetAttribute("ReplayIntro", true) end
]]
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local GuiService = game:GetService("GuiService")
local SoundService = game:GetService("SoundService")
local ContentProvider = game:GetService("ContentProvider")
local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local Lighting = game:GetService("Lighting")

local player = Players.LocalPlayer
local Config = require(ReplicatedStorage:WaitForChild("IntroCutsceneConfig"))
if not Config.Enabled then return end
local remote = ReplicatedStorage:WaitForChild("IntroCutsceneEvent")

local running = false

-- ================================================================== small helpers
local function tw(inst, time, props, style, dir, delay)
	local info = TweenInfo.new(time, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out, 0, false, delay or 0)
	local t = TweenService:Create(inst, info, props)
	t:Play()
	return t
end

local function mk(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do o[k] = v end
	o.Parent = parent
	return o
end

local function easeAlpha(alpha, styleName, dirName)
	local style = Enum.EasingStyle:FromName(styleName or "Sine") or Enum.EasingStyle.Sine
	local dir = Enum.EasingDirection:FromName(dirName or "InOut") or Enum.EasingDirection.InOut
	return TweenService:GetValue(math.clamp(alpha, 0, 1), style, dir)
end

local function bezier(p0, p1, p2, t)
	local u = 1 - t
	return p0 * (u * u) + p1 * (2 * u * t) + p2 * (t * t)
end

local function font(weight)
	return Font.new("rbxasset://fonts/families/Montserrat.json", weight or Enum.FontWeight.Bold)
end

-- how far shots are kept loaded (Config.StreamMethod): "character" = the invisible character is parked behind the camera
-- (moves only while the screen is black), "foci" = pinned replication foci
local METHOD = Config.StreamMethod or "character"

-- StreamingEnabled: ask for far areas to be loaded before the camera gets there (one request every 0.5s)
local streamQueue = {}
local streamRunning = false
local function streamAt(pos, look)
	if METHOD == "character" or not workspace.StreamingEnabled or typeof(pos) ~= "Vector3" then return end
	if look then pos = pos - look * (Config.StreamBehind or 25) end   -- the parked character sits a bit behind the camera
	streamQueue[#streamQueue + 1] = pos
	if streamRunning then return end
	streamRunning = true
	task.spawn(function()
		while #streamQueue > 0 do
			local p = table.remove(streamQueue, 1)
			remote:FireServer("Stream", p)
			task.spawn(function() pcall(function() player:RequestStreamAroundAsync(p, 3) end) end)
			task.wait(0.5)
		end
		streamRunning = false
	end)
end

-- pinned replication foci (the server keeps these areas loaded until they are replaced): much steadier than one moving point
local function setFoci(list)
	if METHOD ~= "foci" or not workspace.StreamingEnabled then return end
	remote:FireServer("Foci", list)
end

-- messages from the server: the camera path + stage count, and which monster to look through
local info = nil
local monsterPos, monsterAnswered = nil, false
local homeCF, homeAnswered = nil, false
local parkAnswered = false
remote.OnClientEvent:Connect(function(action, data)
	if action == "Info" then
		info = data
	elseif action == "Monster" then
		monsterPos = data
		monsterAnswered = true
	elseif action == "Home" then
		homeCF = data
		homeAnswered = true
	elseif action == "Parked" then
		parkAnswered = true
	end
end)

local function shotData(shotsFolder, id)
	local d = info and info.shots and info.shots[id]
	if d then return d.A, d.B or d.A, d.M end
	if not shotsFolder then return nil end
	local A = shotsFolder:FindFirstChild(id .. "_A")
	if not A then return nil end
	local B = shotsFolder:FindFirstChild(id .. "_B") or A
	local M = shotsFolder:FindFirstChild(id .. "_M")
	return A.CFrame, B.CFrame, M and M.CFrame or nil
end

local function fillText(s)
	if not s then return s end
	local n = info and info.stages
	return (s:gsub("{stages}", n and tostring(n) or "ALL THE"))
end

-- ================================================================== monsters
-- finds the monster model the server picked: it streams in around `pos`, then we look for a model with a Humanoid there
local function locateMonster(pos, timeout)
	local t0 = os.clock()
	local params = OverlapParams.new()
	while os.clock() - t0 < timeout do
		local best, bestD
		for _, p in ipairs(workspace:GetPartBoundsInRadius(pos, 30, params)) do
			local m = p:FindFirstAncestorWhichIsA("Model")
			while m and not m:FindFirstChildOfClass("Humanoid") do m = m:FindFirstAncestorWhichIsA("Model") end
			if m and not Players:GetPlayerFromCharacter(m) then
				local d = (p.Position - pos).Magnitude
				if not bestD or d < bestD then best, bestD = m, d end
			end
		end
		if best then return best end
		task.wait(0.3)
	end
	return nil
end

local function monsterEye(m)
	local head = m:FindFirstChild("Head")
	if not (head and head:IsA("BasePart")) then head = m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart") end
	local root = m:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then root = m.PrimaryPart or head end
	if not head or not root then return nil end
	local look = root.CFrame.LookVector
	if Config.Monster.FlipLook then look = -look end
	look = Vector3.new(look.X, look.Y * 0.25, look.Z)
	if look.Magnitude < 0.01 then look = Vector3.new(0, 0, -1) end
	look = look.Unit
	local size = head.Size
	local forward = math.max(size.X, size.Z) * 0.5 + 0.4
	local pos = head.Position + look * forward + Vector3.new(0, size.Y * 0.12, 0)
	return CFrame.lookAt(pos, pos + look), root
end

-- ================================================================== the cutscene
local function run(canSkip)
	local camera = workspace.CurrentCamera
	local shotsFolder = workspace:FindFirstChild("IntroCutscene")   -- only a fallback: the server sends the shots itself

	local cleanups = {}
	local function onCleanup(fn) cleanups[#cleanups + 1] = fn end
	local skipRequested, finished = false, false
	local natural = true

	local origFov = camera.FieldOfView
	local playerGui = player:WaitForChild("PlayerGui")

	-- ------------------------------------------------------------ gui
	local gui = mk("ScreenGui", {
		Name = "IntroCutsceneGui", IgnoreGuiInset = true, ResetOnSpawn = false, DisplayOrder = 1000,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, playerGui)

	local cover = mk("Frame", {
		Name = "Cover", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 100,
	}, gui)
	local flash = mk("Frame", {
		Name = "Flash", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 101,
	}, gui)

	local lb = Config.Letterbox
	local barTop = mk("Frame", {
		Name = "BarTop", Size = UDim2.new(1, 0, lb, 0), Position = UDim2.new(0, 0, -lb, 0), AnchorPoint = Vector2.new(0, 0),
		BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = 90,
	}, gui)
	local barBottom = mk("Frame", {
		Name = "BarBottom", Size = UDim2.new(1, 0, lb, 0), Position = UDim2.new(0, 0, 1 + lb, 0), AnchorPoint = Vector2.new(0, 1),
		BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = 90,
	}, gui)

	local capGroup = mk("CanvasGroup", {
		Name = "Caption", Size = UDim2.fromOffset(760, 110), AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, Config.CaptionY, 0), BackgroundTransparency = 1, GroupTransparency = 1, ZIndex = 95,
	}, gui)
	local capScale = mk("UIScale", { Scale = 1 }, capGroup)
	local capTitle = mk("TextLabel", {
		Name = "Title", Size = UDim2.new(1, 0, 0, 46), BackgroundTransparency = 1, Text = "", TextSize = 38,
		FontFace = font(Enum.FontWeight.Bold), TextColor3 = Color3.new(1, 1, 1), TextXAlignment = Enum.TextXAlignment.Center,
	}, capGroup)
	mk("UIStroke", { Thickness = 1.5, Transparency = 0.6, Color = Color3.new(0, 0, 0), ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual }, capTitle)
	local capLine = mk("Frame", {
		Name = "Line", Size = UDim2.fromOffset(0, 3), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 54),
		BackgroundColor3 = Config.AccentColor, BorderSizePixel = 0,
	}, capGroup)
	mk("UICorner", { CornerRadius = UDim.new(1, 0) }, capLine)
	local capSub = mk("TextLabel", {
		Name = "Sub", Size = UDim2.new(1, 0, 0, 26), Position = UDim2.new(0, 0, 0, 66), BackgroundTransparency = 1, Text = "",
		TextSize = 20, FontFace = font(Enum.FontWeight.Medium), TextColor3 = Color3.fromRGB(228, 230, 242), TextXAlignment = Enum.TextXAlignment.Center,
	}, capGroup)
	mk("UIStroke", { Thickness = 1.2, Transparency = 0.6, Color = Color3.new(0, 0, 0), ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual }, capSub)

	local function rescale()
		capScale.Scale = math.clamp(camera.ViewportSize.Y / 1080, 0.6, 1.25)
	end
	rescale()
	local vpConn = camera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	onCleanup(function() vpConn:Disconnect() end)

	local function showCaption(title, sub)
		if finished then return end
		capTitle.Text = title or ""
		capSub.Text = sub or ""
		capSub.TextTransparency = 1
		capLine.Size = UDim2.fromOffset(0, 3)
		capGroup.GroupTransparency = 1
		capGroup.Position = UDim2.new(0.5, 0, Config.CaptionY, 14)
		tw(capGroup, 0.5, { GroupTransparency = 0, Position = UDim2.new(0.5, 0, Config.CaptionY, 0) }, Enum.EasingStyle.Quint)
		tw(capLine, 0.65, { Size = UDim2.fromOffset(140, 3) }, Enum.EasingStyle.Quint, Enum.EasingDirection.Out, 0.1)
		tw(capSub, 0.5, { TextTransparency = 0.05 }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0.2)
	end
	local function hideCaption()
		if finished then return end
		tw(capGroup, 0.35, { GroupTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	end

	-- skip button (returning players only)
	if canSkip then
		local btn = mk("TextButton", {
			Name = "Skip", Size = UDim2.fromOffset(132, 40), AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -24, 1 - lb, -16), BackgroundColor3 = Color3.fromRGB(18, 20, 40), BackgroundTransparency = 1,
			Text = "SKIP  \u{25B8}\u{25B8}", TextSize = 15, FontFace = font(Enum.FontWeight.Bold), TextColor3 = Color3.new(1, 1, 1),
			TextTransparency = 1, AutoButtonColor = false, ZIndex = 110,
		}, gui)
		mk("UICorner", { CornerRadius = UDim.new(0, 10) }, btn)
		local stroke = mk("UIStroke", { Color = Config.AccentColor, Thickness = 1.5, Transparency = 1 }, btn)
		task.delay(1.5, function()
			if finished then return end
			tw(btn, 0.4, { BackgroundTransparency = 0.25, TextTransparency = 0 })
			tw(stroke, 0.4, { Transparency = 0.2 })
		end)
		btn.Activated:Connect(function() skipRequested = true end)
		ContextActionService:BindAction("IntroSkip", function(_, state)
			if state == Enum.UserInputState.Begin then skipRequested = true end
			return Enum.ContextActionResult.Sink
		end, false, Enum.KeyCode.ButtonX, Enum.KeyCode.Return)
		onCleanup(function() ContextActionService:UnbindAction("IntroSkip") end)
	end

	-- ------------------------------------------------------------ screen effects
	local blur = mk("BlurEffect", { Name = "IntroBlur", Size = 0 }, Lighting)
	local grade = mk("ColorCorrectionEffect", { Name = "IntroGrade" }, Lighting)
	onCleanup(function() blur:Destroy(); grade:Destroy() end)

	-- ------------------------------------------------------------ fade to black before we touch anything
	tw(cover, 0.5, { BackgroundTransparency = 0 })
	task.wait(0.55)

	-- ------------------------------------------------------------ take over the screen
	local hiddenGuis = {}
	local keep = {}
	for _, n in ipairs(Config.KeepGuisVisible or {}) do keep[n] = true end
	local function hideGui(g)
		if g:IsA("ScreenGui") and g ~= gui and not keep[g.Name] and g.Enabled then
			g.Enabled = false
			hiddenGuis[#hiddenGuis + 1] = g
		end
	end
	for _, g in ipairs(playerGui:GetChildren()) do hideGui(g) end
	local guiConn = playerGui.ChildAdded:Connect(function(g) task.defer(hideGui, g) end)
	onCleanup(function()
		guiConn:Disconnect()
		for _, g in ipairs(hiddenGuis) do
			if g.Parent then g.Enabled = true end
		end
	end)

	local coreStates = {}
	for _, t in ipairs(Enum.CoreGuiType:GetEnumItems()) do
		if t ~= Enum.CoreGuiType.All then
			local ok, on = pcall(function() return StarterGui:GetCoreGuiEnabled(t) end)
			if ok then coreStates[t] = on end
		end
	end
	pcall(function() StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, false) end)
    -- no "gameplay paused" popup when the character is parked in an area that is still loading
    pcall(function() GuiService:SetGameplayPausedNotificationEnabled(false) end)
    onCleanup(function() pcall(function() GuiService:SetGameplayPausedNotificationEnabled(true) end) end)
	onCleanup(function()
		for t, on in pairs(coreStates) do pcall(function() StarterGui:SetCoreGuiEnabled(t, on) end) end
	end)

	local controls
	pcall(function()
		local pm = require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule", 5))
		controls = pm:GetControls()
	end)
	if controls then
		pcall(function() controls:Disable() end)
		onCleanup(function() pcall(function() controls:Enable() end) end)
	end

	local ducked = {}
	if Config.DuckOtherSounds then
		for _, s in ipairs(SoundService:GetDescendants()) do
			if s:IsA("Sound") and s.Playing then
				ducked[#ducked + 1] = { s, s.Volume }
				s.Volume = 0
			end
		end
		onCleanup(function()
			for _, e in ipairs(ducked) do
				if e[1].Parent then e[1].Volume = e[2] end
			end
		end)
	end

	-- no trails / particles / beams while the cutscene runs (only on this player's screen, restored afterwards)
	if Config.HideEffects ~= false then
		local fxOff = {}
		local function killFx(d)
			if (d:IsA("ParticleEmitter") or d:IsA("Trail") or d:IsA("Beam") or d:IsA("Smoke") or d:IsA("Fire") or d:IsA("Sparkles")) and d.Enabled then
				fxOff[d] = true
				d.Enabled = false
				if d:IsA("ParticleEmitter") then d:Clear() end
			end
		end
		for _, d in ipairs(workspace:GetDescendants()) do killFx(d) end
		local fxConn = workspace.DescendantAdded:Connect(function(d) task.defer(killFx, d) end)
		onCleanup(function()
			fxConn:Disconnect()
			for d in pairs(fxOff) do
				if d.Parent then d.Enabled = true end
			end
		end)
	end

	camera.CameraType = Enum.CameraType.Scriptable
	onCleanup(function()
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		camera.CameraType = Enum.CameraType.Custom
		if hum then camera.CameraSubject = hum end
		camera.FieldOfView = origFov
	end)

	info, monsterPos, monsterAnswered = nil, nil, false
	homeCF, homeAnswered = nil, false
	remote:FireServer("Begin")
	do
		local t0 = os.clock()
		while not info and os.clock() - t0 < 6 do task.wait(0.1) end
	end

	-- ------------------------------------------------------------ graphics warning (screen is black, controls are off)
	do
		local GW = Config.GraphicsWarning or { Enabled = true, Time = 4 }
		local showWarn = GW.Enabled ~= false
		if showWarn and GW.OnlyIfNotMax then
			local okQ, isMax = pcall(function()
				return UserSettings():GetService("UserGameSettings").SavedQualityLevel == Enum.SavedQualitySetting.QualityLevel10
			end)
			if okQ and isMax then showWarn = false end
		end
		if showWarn and not skipRequested then
			local wf = mk("Frame", {
				Name = "GraphicsWarning", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(8, 8, 10),
				BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 120,
			}, gui)
			local grp = mk("CanvasGroup", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, GroupTransparency = 1, ZIndex = 121 }, wf)
			local function label(text, y, h, maxSize, weight, color)
				local l = mk("TextLabel", {
					Size = UDim2.fromScale(0.92, h), Position = UDim2.fromScale(0.5, y), AnchorPoint = Vector2.new(0.5, 0.5),
					BackgroundTransparency = 1, Text = text, TextScaled = true, TextWrapped = true,
					FontFace = font(weight), TextColor3 = color, ZIndex = 122,
				}, grp)
				mk("UITextSizeConstraint", { MaxTextSize = maxSize, MinTextSize = 8 }, l)
				return l
			end
			local head = label("WARNING", 0.2, 0.1, 72, Enum.FontWeight.ExtraBold, Color3.fromRGB(255, 205, 0))
			label("SET YOUR GRAPHICS TO MAX", 0.4, 0.2, 120, Enum.FontWeight.ExtraBold, Color3.new(1, 1, 1))
			label("Press ESC  >  Settings  >  Graphics  >  drag Graphics Quality all the way up", 0.58, 0.05, 28, Enum.FontWeight.Bold, Color3.fromRGB(225, 228, 240))
			label("On lower settings, models and parts can flicker in and out during the cutscene.", 0.65, 0.04, 24, Enum.FontWeight.Medium, Color3.fromRGB(170, 175, 195))

			local track = mk("Frame", {
				Size = UDim2.fromScale(0.3, 0), Position = UDim2.fromScale(0.5, 0.82), AnchorPoint = Vector2.new(0.5, 0.5),
				BackgroundColor3 = Color3.fromRGB(40, 42, 55), BorderSizePixel = 0, ZIndex = 122,
			}, grp)
			track.Size = UDim2.new(0.3, 0, 0, 5)
			mk("UICorner", { CornerRadius = UDim.new(1, 0) }, track)
			local fill = mk("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Config.AccentColor, BorderSizePixel = 0, ZIndex = 123 }, track)
			mk("UICorner", { CornerRadius = UDim.new(1, 0) }, fill)

			local pulse = TweenService:Create(head, TweenInfo.new(0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { TextTransparency = 0.8 })
			pulse:Play()
			tw(wf, 0.3, { BackgroundTransparency = 0 })
			tw(grp, 0.4, { GroupTransparency = 0 })
			local showFor = GW.Time or 4
			tw(fill, showFor, { Size = UDim2.fromScale(1, 1) }, Enum.EasingStyle.Linear)
			local t0 = os.clock()
			while os.clock() - t0 < showFor and not skipRequested do task.wait(0.05) end
			pulse:Cancel()
			tw(grp, 0.35, { GroupTransparency = 1 })
			task.wait(0.4)
			wf:Destroy()
		end
	end

	-- ------------------------------------------------------------ music
	local music
	if Config.MusicSoundId and Config.MusicSoundId ~= "" then
		music = mk("Sound", { Name = "IntroMusic", SoundId = Config.MusicSoundId, Volume = 0, Looped = false }, SoundService)
		pcall(function() ContentProvider:PreloadAsync({ music }) end)
	end

	-- ------------------------------------------------------------ timeline helpers
	local function phase(duration, update, stopFn)
		local t = 0
		while t < duration do
			if skipRequested then return false end
			if stopFn and stopFn() then return true end
			local dt = RunService.RenderStepped:Wait()
			t = math.min(duration, t + dt)
			update(t / duration, t, dt)
		end
		return not skipRequested
	end

	local function slideBars(on, time)
		time = time or 0.8
		tw(barTop, time, { Position = on and UDim2.new(0, 0, 0, 0) or UDim2.new(0, 0, -lb, 0) }, Enum.EasingStyle.Quint)
		tw(barBottom, time, { Position = on and UDim2.new(0, 0, 1, 0) or UDim2.new(0, 0, 1 + lb, 0) }, Enum.EasingStyle.Quint)
	end

	-- ------------------------------------------------------------ keeping far areas loaded: the (invisible) character is parked behind
	-- the camera and only moves while the screen is black (between shots). waitWorld() waits until map parts exist around a point.
	local COVER = Config.StreamCoverRadius or 450
	local BEHIND = Config.StreamBehind or 25
	local parkPos
	do
		local c0 = player.Character
		local h0 = c0 and c0:FindFirstChild("HumanoidRootPart")
		parkPos = h0 and h0.Position
	end
-- [SCRIPT TRUNCATED]]=]

=== SCRIPT: StarterGui/DevPanelGui/DevPanelClient (LocalScript) ===
[[-- DevPanelGui.DevPanelClient
-- Wires the panel. ANY TextButton inside DevPanelFrame with these attributes works, so to add
-- a new quick button just duplicate one in Studio and change its attributes:
--   Mode = "Add"    StatType = "Speed" | "Jump" | "Money"   Amount = <number>
--   Mode = "Amp"    StatType = "Speed" | "Jump"
--   Mode = "Custom" StatType = ...      (uses the number typed in AmountBox)
--   Mode = "Reset"

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local DEV_IDS = { 751282777, 1808310976 }   -- keep identical to DevPanelServer
local ALLOW_IN_STUDIO = false
local player = Players.LocalPlayer
local gui = script.Parent
local remote = ReplicatedStorage:WaitForChild("GrantDevStatEvent") :: RemoteEvent

local toggleBtn = gui:WaitForChild("OpenDevPanelButton") :: TextButton
local panel = gui:WaitForChild("DevPanelFrame") :: Frame
local header = panel:WaitForChild("Header") :: Frame
local closeBtn = header:WaitForChild("CloseDevButton") :: TextButton
local amountBox = panel:FindFirstChild("AmountBox", true) :: TextBox
local toastLabel = panel:FindFirstChild("ToastLabel", true) :: TextLabel

local WHITE, BLACK = Color3.new(1, 1, 1), Color3.new(0, 0, 0)
local GOOD, BAD = Color3.fromRGB(120, 255, 150), Color3.fromRGB(255, 110, 120)

local function canSeeDevPanel(): boolean
	if ALLOW_IN_STUDIO and RunService:IsStudio() then
		return true
	end
	return table.find(DEV_IDS, player.UserId) ~= nil
end

-- anyone else never even gets the panel
if not canSeeDevPanel() then
	gui:Destroy()
	return
end

toggleBtn.Visible = canSeeDevPanel()
panel.Visible = false

---------------------------------------------------------------- open / close
local function setOpen(open: boolean)
	if open and not canSeeDevPanel() then
		return
	end
	panel.Visible = open
end
toggleBtn.MouseButton1Click:Connect(function()
	setOpen(not panel.Visible)
end)
closeBtn.MouseButton1Click:Connect(function()
	setOpen(false)
end)

---------------------------------------------------------------- dragging by the header
local dragging, dragStart, startPos = false, nil, nil
header.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragging = true
		dragStart = input.Position
		startPos = panel.Position
		input.Changed:Connect(function()
			if input.UserInputState == Enum.UserInputState.End then
				dragging = false
			end
		end)
	end
end)
UserInputService.InputChanged:Connect(function(input)
	if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
		local d = input.Position - dragStart
		panel.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
	end
end)

---------------------------------------------------------------- number helpers
local function fmt(n: number): string
	local s = string.format("%.0f", math.floor(tonumber(n) or 0))
	local r = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	r = r:gsub("^,", "")
	return r
end

-- accepts 5000, 5,000, 2.5k, 1m, 3b, 1e6, -250
local SUFFIX = { k = 1e3, m = 1e6, b = 1e9, t = 1e12 }
local function parseAmount(text: string): number?
	text = text:lower():gsub("[,%s_]", "")
	if text == "" then
		return nil
	end
	local n = tonumber(text)
	if n == nil then
		local num, suf = text:match("^(-?%d*%.?%d+)([kmbt])$")
		if num then
			n = tonumber(num) * SUFFIX[suf]
		end
	end
	if n == nil or n ~= n or math.abs(n) == math.huge then
		return nil
	end
	return n
end

---------------------------------------------------------------- live readout
local function moneyNow(): number
	local ls = player:FindFirstChild("leaderstats")
	local mv = ls and ls:FindFirstChild("Money")
	if mv and mv:IsA("ValueBase") then
		return mv.Value
	end
	return tonumber(player:GetAttribute("Money")) or 250
end

local function setReadout(name: string, title: string, value: number)
	local l = panel:FindFirstChild(name, true)
	if l and l:IsA("TextLabel") then
		l.Text = string.format('<font size="11" color="#9aa7c0">%s</font>\n<b>%s</b>', title, fmt(value))
	end
end

local function refresh()
	setReadout("SpeedValue", "SPEED", tonumber(player:GetAttribute("SpeedBoost")) or 0)
	setReadout("JumpValue", "JUMP", tonumber(player:GetAttribute("JumpBoost")) or 0)
	setReadout("MoneyValue", "MONEY", moneyNow())
end
task.spawn(function()
	while true do
		task.wait(0.4)
		if panel.Visible then
			refresh()
		end
	end
end)
panel:GetPropertyChangedSignal("Visible"):Connect(refresh)

---------------------------------------------------------------- toast
local toastId = 0
local function showToast(text: string, ok: boolean)
	if not toastLabel then
		return
	end
	toastId += 1
	local my = toastId
	toastLabel.Text = text
	toastLabel.TextColor3 = ok and GOOD or BAD
	toastLabel.TextTransparency = 0
	task.delay(2.4, function()
		if my == toastId then
			TweenService:Create(toastLabel, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
		end
	end)
end
remote.OnClientEvent:Connect(function(kind, text, ok)
	if kind == "toast" and typeof(text) == "string" then
		showToast(text, ok == true)
		refresh()
	end
end)

---------------------------------------------------------------- buttons
local function send(action: string, stat: string, amount: number)
	if not canSeeDevPanel() then
		return
	end
	remote:FireServer(action, stat, amount)
end

local function polish(btn: TextButton)
	local base = btn.BackgroundColor3
	local info = TweenInfo.new(0.1)
	local function to(c)
		TweenService:Create(btn, info, { BackgroundColor3 = c }):Play()
	end
	btn.AutoButtonColor = false
	btn.MouseEnter:Connect(function() to(base:Lerp(WHITE, 0.18)) end)
	btn.MouseLeave:Connect(function() to(base) end)
	btn.MouseButton1Down:Connect(function() to(base:Lerp(BLACK, 0.25)) end)
	btn.MouseButton1Up:Connect(function() to(base:Lerp(WHITE, 0.18)) end)
end

local function wire(btn: TextButton)
	local mode = btn:GetAttribute("Mode")
	local stat = btn:GetAttribute("StatType")
	if mode == "Add" then
		local amt = btn:GetAttribute("Amount")
		btn.MouseButton1Click:Connect(function()
			if typeof(amt) == "number" then
				send("Add", stat, amt)
			end
		end)
	elseif mode == "Amp" then
		btn.MouseButton1Click:Connect(function()
			send("Amp", stat, 0)
		end)
	elseif mode == "Custom" then
		btn.MouseButton1Click:Connect(function()
			local n = amountBox and parseAmount(amountBox.Text)
			if not n or n == 0 then
				showToast("Type an amount first, like 5000, 2.5k or 1m", false)
				return
			end
			send("Add", stat, n)
		end)
	elseif mode == "Reset" then
		local idle = btn.Text
		local armed = 0
		btn.MouseButton1Click:Connect(function()
			if armed > 0 and os.clock() - armed < 3 then
				armed = 0
				btn.Text = idle
				send("Reset", "All", 0)
			else
				armed = os.clock()
				btn.Text = "CLICK AGAIN TO CONFIRM"
				task.delay(3, function()
					if armed > 0 and os.clock() - armed >= 3 then
						armed = 0
						btn.Text = idle
					end
				end)
			end
		end)
	end
end

for _, d in ipairs(panel:GetDescendants()) do
	if d:IsA("TextButton") then
		polish(d)
		if d:GetAttribute("Mode") then
			wire(d)
		end
	end
end
polish(toggleBtn)
refresh()
]]

=== SCRIPT: StarterGui/SpeedJumpShopGui/ShopClientController (LocalScript) ===
[[-- StarterGui.SpeedJumpShopGui.ShopClientController
local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local gui = script.Parent :: ScreenGui
local Config = require(ReplicatedStorage:WaitForChild("ShopConfig"))

-- if the config is an old copy, say so on screen instead of crashing
local needed = { "SPEED", "JUMP", "MONEY", "PASSES", "POTIONS", "SHIELDS", "BUNDLES", "KITS", "SERVER", "gain", "format", "tierOf", "bundleWorth", "listed" }
local missing = {}
for _, k in ipairs(needed) do
	if Config[k] == nil then
		table.insert(missing, k)
	end
end
if (Config.VERSION or 0) < 6 then
	table.insert(missing, "VERSION 6")
end
if #missing > 0 then
	warn("[Shop] ReplicatedStorage > ShopConfig is out of date (missing: " .. table.concat(missing, ", ") .. "). Run install_shop.lua in EDIT mode, then press Play.")
	local msg = Instance.new("TextLabel")
	msg.Size = UDim2.fromOffset(420, 44)
	msg.Position = UDim2.new(0, 20, 1, -70)
	msg.BackgroundColor3 = Color3.fromRGB(120, 30, 30)
	msg.TextColor3 = Color3.new(1, 1, 1)
	msg.Font = Enum.Font.GothamBold
	msg.TextSize = 13
	msg.TextWrapped = true
	msg.Text = "SHOP: config out of date. Run install_shop.lua in edit mode."
	msg.Parent = gui
	return
end

local fmt = Config.format
local C = {
	Panel = Color3.fromRGB(14, 17, 32),
	Card = Color3.fromRGB(26, 31, 58),
	CardHi = Color3.fromRGB(38, 46, 86),
	Line = Color3.fromRGB(62, 74, 130),
	Text = Color3.fromRGB(240, 244, 255),
	Muted = Color3.fromRGB(150, 162, 205),
	Dark = Color3.fromRGB(10, 12, 24),
	Speed = Color3.fromRGB(40, 205, 255),
	Jump = Color3.fromRGB(110, 235, 110),
	Money = Color3.fromRGB(255, 200, 50),
	Pass = Color3.fromRGB(190, 120, 255),
	Owned = Color3.fromRGB(80, 92, 120),
	Red = Color3.fromRGB(226, 70, 70),
	Hot = Color3.fromRGB(255, 90, 150),
	Boost = Color3.fromRGB(255, 145, 50),
}
local WHITE = Color3.new(1, 1, 1)
local LEFT = 70 -- where card text starts (icon sits left of it)

---------------------------------------------------------------- animation + small helpers
local function tw(obj, t, props, style, dir)
	local tween = TweenService:Create(obj, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	tween:Play()
	return tween
end
-- endless back-and-forth animation
local function loop(obj, goal, t, delay, style)
	local tween = TweenService:Create(obj, TweenInfo.new(t, style or Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true, delay or 0), goal)
	tween:Play()
	return tween
end
local function corner(i, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = i
	return c
end
local function stroke(i, col, t, tr)
	local s = Instance.new("UIStroke")
	s.Color = col
	s.Thickness = t
	s.Transparency = tr or 0
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = i
	return s
end
local function grad(i, a, b, rot)
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(a, b)
	g.Rotation = rot or 90
	g.Parent = i
	return g
end
-- 3-colour gradient that slowly sweeps across (light band travelling over the object)
local function sweepGrad(i, a, b, seconds)
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, a), ColorSequenceKeypoint.new(0.5, b), ColorSequenceKeypoint.new(1, a) })
	g.Offset = Vector2.new(-1, 0)
	g.Parent = i
	TweenService:Create(g, TweenInfo.new(seconds or 3, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, -1, false), { Offset = Vector2.new(1, 0) }):Play()
	return g
end
local function label(parent, text, size, color, font, xalign)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Text = text
	l.TextSize = size
	l.TextColor3 = color
	l.Font = font or Enum.Font.GothamBold
	l.TextXAlignment = xalign or Enum.TextXAlignment.Left
	l.Parent = parent
	return l
end
-- every button: grows on hover, shrinks when pressed, bounces back
local function juice(btn, hoverScale, pressScale)
	hoverScale = hoverScale or 1.07
	pressScale = pressScale or 0.9
	local s = Instance.new("UIScale")
	s.Name = "FX"
	s.Parent = btn
	local inside = false
	btn.MouseEnter:Connect(function()
		inside = true
		tw(s, 0.15, { Scale = hoverScale }, Enum.EasingStyle.Back)
	end)
	btn.MouseLeave:Connect(function()
		inside = false
		tw(s, 0.15, { Scale = 1 })
	end)
	btn.MouseButton1Down:Connect(function()
		tw(s, 0.07, { Scale = pressScale })
	end)
	btn.MouseButton1Up:Connect(function()
		tw(s, 0.25, { Scale = inside and hoverScale or 1 }, Enum.EasingStyle.Back)
	end)
	return s
end
local function hover(btn, base, up)
	btn.MouseEnter:Connect(function()
		tw(btn, 0.12, { BackgroundColor3 = up })
	end)
	btn.MouseLeave:Connect(function()
		tw(btn, 0.12, { BackgroundColor3 = base })
	end)
end
local function pulse(strokeObj)
	strokeObj.Transparency = 0
	TweenService:Create(strokeObj, TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Transparency = 0.75 }):Play()
end
-- a light streak that sweeps across a card every few seconds
local function shine(row, delay)
	local s = Instance.new("Frame")
	s.Name = "Shine"
	s.Size = UDim2.new(0, 30, 2.4, 0)
	s.AnchorPoint = Vector2.new(0.5, 0.5)
	s.Position = UDim2.new(-0.1, 0, 0.5, 0)
	s.Rotation = 18
	s.BackgroundColor3 = WHITE
	s.BackgroundTransparency = 0.88
	s.BorderSizePixel = 0
	s.ZIndex = 10
	s.Parent = row
	TweenService:Create(s, TweenInfo.new(1.1, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, -1, false, 1.8 + (delay or 0)), { Position = UDim2.new(1.1, 0, 0.5, 0) }):Play()
end
local function hot(tag)
	return tag == "BEST VALUE" or tag == "MAX POWER" or tag == "LIMITED" or tag == "ULTIMATE" or tag == "BEST DEAL"
end
local function serverNow()
	return workspace:GetServerTimeNow()
end
local function mmss(sec)
	sec = math.max(0, math.floor(sec))
	if sec >= 3600 then
		return string.format("%d:%02d:%02d", sec // 3600, (sec % 3600) // 60, sec % 60)
	end
	return string.format("%d:%02d", sec // 60, sec % 60)
end
local function num(attr)
	return tonumber(player:GetAttribute(attr)) or 0
end
local function place(lbl, y, h)
	lbl.Position = UDim2.fromOffset(LEFT, y)
	lbl.Size = UDim2.new(1, -(LEFT + 140), 0, h)
end

---------------------------------------------------------------- shop button (wiggles, grows, shrinks)
local openButton = Instance.new("TextButton")
openButton.Name = "OpenShop"
openButton.Size = UDim2.fromOffset(150, 46)
openButton.Position = UDim2.new(0, 20, 1, -70)
openButton.BackgroundColor3 = C.Speed
openButton.AutoButtonColor = false
openButton.Font = Enum.Font.GothamBlack
openButton.TextSize = 18
openButton.TextColor3 = C.Dark
openButton.Text = "SHOP"
openButton.Parent = gui
corner(openButton, 12)
stroke(openButton, C.Dark, 2.5)
grad(openButton, Color3.fromRGB(110, 230, 255), Color3.fromRGB(30, 170, 235))
juice(openButton, 1.12, 0.88)
openButton.Rotation = -2.5
loop(openButton, { Rotation = 2.5 }, 0.9)
local dot = Instance.new("TextLabel")
dot.Size = UDim2.fromOffset(22, 22)
dot.AnchorPoint = Vector2.new(0.5, 0.5)
dot.Position = UDim2.new(1, -4, 0, 4)
dot.BackgroundColor3 = C.Red
dot.Font = Enum.Font.GothamBlack
dot.TextSize = 14
dot.TextColor3 = C.Text
dot.Text = "!"
dot.Parent = openButton
corner(dot, 11)
loop(dot, { Size = UDim2.fromOffset(28, 28) }, 0.6)

---------------------------------------------------------------- backdrop + main window
local backdrop = Instance.new("TextButton")
backdrop.Name = "Backdrop"
backdrop.Size = UDim2.fromScale(1, 1)
backdrop.BackgroundColor3 = Color3.new(0, 0, 0)
backdrop.BackgroundTransparency = 1
backdrop.AutoButtonColor = false
backdrop.Text = ""
backdrop.Visible = false
backdrop.Parent = gui

local shop = Instance.new("Frame")
shop.Name = "ShopFrame"
shop.AnchorPoint = Vector2.new(0.5, 0.5)
shop.Position = UDim2.fromScale(0.5, 0.5)
shop.Size = UDim2.fromOffset(640, 490)
shop.BackgroundColor3 = C.Panel
shop.Visible = false
shop.ClipsDescendants = true
shop.ZIndex = 2
shop.Parent = gui
corner(shop, 18)
grad(shop, WHITE, Color3.fromRGB(185, 190, 225), 90)
local shopStroke = stroke(shop, C.Line, 3)
loop(shopStroke, { Color = C.Pass }, 1.6)
local scale = Instance.new("UIScale")
scale.Parent = shop
local fitScale = 1
local function fit()
	local cam = workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
	fitScale = math.clamp(math.min(vp.X / 720, vp.Y / 560), 0.55, 1.15)
	scale.Scale = fitScale
end
fit()
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
end

-- floating sparkles in the background (created first so everything draws on top of them)
do
	local colors = { C.Speed, C.Jump, C.Money, C.Pass, C.Hot }
	for _ = 1, 14 do
		local sz = math.random(3, 7)
		local x = math.random()
		local s = Instance.new("Frame")
		s.Size = UDim2.fromOffset(sz, sz)
		s.Position = UDim2.new(x, 0, 1.05, 0)
		s.BackgroundColor3 = colors[math.random(1, #colors)]
		s.BackgroundTransparency = 0.7
		s.BorderSizePixel = 0
		s.Parent = shop
		corner(s, sz)
		TweenService:Create(s, TweenInfo.new(5 + math.random() * 5, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, -1, false, math.random() * 4), { Position = UDim2.new(x, 0, -0.05, 0) }):Play()
	end
end

local header = Instance.new("Frame")
header.Size = UDim2.new(1, 0, 0, 64)
header.BackgroundColor3 = WHITE
header.BorderSizePixel = 0
header.Parent = shop
sweepGrad(header, Color3.fromRGB(24, 29, 58), Color3.fromRGB(58, 68, 128), 3.5)
local title = label(header, "SPEED & JUMP SHOP", 22, C.Text, Enum.Font.GothamBlack)
title.Size = UDim2.new(0, 290, 0, 28)
title.Position = UDim2.fromOffset(20, 8)
sweepGrad(title, Color3.fromRGB(255, 255, 255), Color3.fromRGB(110, 225, 255), 2.2)
local sub = label(header, "Packs grow as your stats grow", 12, C.Muted, Enum.Font.GothamMedium)
sub.Size = UDim2.new(0, 280, 0, 16)
sub.Position = UDim2.fromOffset(20, 38)
local pill = Instance.new("Frame")
pill.Size = UDim2.fromOffset(270, 36)
pill.AnchorPoint = Vector2.new(1, 0.5)
pill.Position = UDim2.new(1, -62, 0.5, 0)
pill.BackgroundColor3 = C.Dark
pill.Parent = header
corner(pill, 10)
stroke(pill, C.Line, 1.5)
local pillFx = Instance.new("UIScale")
pillFx.Parent = pill
local pillText = label(pill, "", 13, C.Text, Enum.Font.GothamBold, Enum.TextXAlignment.Center)
pillText.Size = UDim2.fromScale(1, 1)
pillText.RichText = true
local close = Instance.new("TextButton")
close.Size = UDim2.fromOffset(38, 38)
close.AnchorPoint = Vector2.new(1, 0.5)
close.Position = UDim2.new(1, -14, 0.5, 0)
close.BackgroundColor3 = C.Red
close.AutoButtonColor = false
close.Font = Enum.Font.GothamBlack
close.TextSize = 18
close.TextColor3 = C.Text
close.Text = "X"
close.Parent = header
corner(close, 10)
hover(close, C.Red, C.Red:Lerp(WHITE, 0.25))
juice(close, 1.15, 0.85)
close.MouseEnter:Connect(function()
	tw(close, 0.25, { Rotation = 90 }, Enum.EasingStyle.Back)
end)
close.MouseLeave:Connect(function()
	tw(close, 0.2, { Rotation = 0 })
end)

---------------------------------------------------------------- tabs (explicit order, never alphabetical)
local tabs = Instance.new("Frame")
tabs.Size = UDim2.new(1, -28, 0, 42)
tabs.Position = UDim2.fromOffset(14, 76)
tabs.BackgroundTransparency = 1
tabs.Parent = shop
local tl = Instance.new("UIListLayout")
tl.FillDirection = Enum.FillDirection.Horizontal
tl.Padding = UDim.new(0, 8)
tl.SortOrder = Enum.SortOrder.LayoutOrder
tl.Parent = tabs

local TAB_DEF = {
	{ id = "Deals", text = "DEALS", color = C.Hot },
	{ id = "Boosts", text = "BOOSTS", color = C.Boost },
	{ id = "Speed", text = "SPEED", color = C.Speed },
	{ id = "Jump", text = "JUMP", color = C.Jump },
	{ id = "Money", text = "MONEY", color = C.Money },
	{ id = "Passes", text = "PASSES", color = C.Pass },
}
local tabButtons, menus = {}, {}
for order, t in ipairs(TAB_DEF) do
	local b = Instance.new("TextButton")
	b.Name = string.format("%d_%sTab", order, t.id)
	b.LayoutOrder = order
	b.Size = UDim2.new(1 / #TAB_DEF, -7, 1, 0)
	b.AutoButtonColor = false
	b.Font = Enum.Font.GothamBlack
	b.TextSize = 12
	b.Text = t.text
	b.Parent = tabs
	corner(b, 10)
	juice(b, 1.06, 0.9)
	tabButtons[t.id] = { btn = b, color = t.color, stroke = stroke(b, t.color, 2) }

	local sf = Instance.new("ScrollingFrame")
	sf.Name = t.id .. "Menu"
	sf.Size = UDim2.new(1, -28, 1, -134)
	sf.Position = UDim2.fromOffset(14, 124)
	sf.BackgroundTransparency = 1
	sf.BorderSizePixel = 0
	sf.ScrollBarThickness = 5
	sf.ScrollBarImageColor3 = t.color
	sf.AutomaticCanvasSize = Enum.AutomaticSize.Y
	sf.CanvasSize = UDim2.new()
	sf.Visible = false
	sf.Parent = shop
	local l = Instance.new("UIListLayout")
	l.Padding = UDim.new(0, 8)
	l.SortOrder = Enum.SortOrder.LayoutOrder
	l.Parent = sf
	local p = Instance.new("UIPadding")
	p.PaddingRight = UDim.new(0, 8)
	p.PaddingTop = UDim.new(0, 4)
	p.PaddingBottom = UDim.new(0, 6)
	p.Parent = sf
	-- cards keep the order they were added in
	local n = 0
	sf.ChildAdded:Connect(function(ch)
		if ch:IsA("GuiObject") then
			n += 1
			ch.LayoutOrder = n
		end
	end)
	menus[t.id] = sf
end

local refreshers = {} -- run whenever stats change
local passEntries = {}

---------------------------------------------------------------- card pieces
-- a card: gradient body, bobbing icon, hover glow, pops in when its tab opens
local function card(parent, accent, heightPx, glyph)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, 0, 0, heightPx or 78)
	row.BackgroundColor3 = C.Card
	row.ClipsDescendants = true
	row.Parent = parent
	corner(row, 12)
	grad(row, WHITE, Color3.fromRGB(176, 182, 220), 0)
	local st = stroke(row, C.Line, 1.5)
	local pop = Instance.new("UIScale")
	pop.Name = "Pop"
	pop.Parent = row
	row.MouseEnter:Connect(function()
		tw(pop, 0.14, { Scale = 1.025 }, Enum.EasingStyle.Back)
		tw(st, 0.14, { Color = accent, Thickness = 2.2 })
	end)
	row.MouseLeave:Connect(function()
		tw(pop, 0.14, { Scale = 1 })
		tw(st, 0.14, { Color = C.Line, Thickness = 1.5 })
	end)
	local ic = Instance.new("Frame")
	ic.Name = "Icon"
	ic.Size = UDim2.fromOffset(46, 46)
	ic.Position = UDim2.fromOffset(14, 16)
	ic.BackgroundColor3 = accent
	ic.Parent = row
	corner(ic, 23)
	stroke(ic, C.Dark, 2)
	grad(ic, WHITE, Color3.fromRGB(165, 165, 165), 90)
	local g = label(ic, glyph or "*", 20, C.Dark, Enum.Font.GothamBlack, Enum.TextXAlignment.Center)
	g.AnchorPoint = Vector2.new(0.5, 0.5)
	g.Position = UDim2.fromScale(0.5, 0.5)
	g.Size = UDim2.fromScale(0.75, 0.75)
	g.TextScaled = true
	loop(ic, { Position = UDim2.fromOffset(14, 11) }, 0.8 + math.random() * 0.4, math.random() * 1.5)
	return row
end
local function buyButton(row, accent, text)
	local b = Instance.new("TextButton")
	b.Size = UDim2.fromOffset(112, 46)
	b.AnchorPoint = Vector2.new(1, 0.5)
	b.Position = UDim2.new(1, -14, 0.5, 0)
	b.BackgroundColor3 = accent
	b.AutoButtonColor = false
	b.Font = Enum.Font.GothamBlack
	b.TextSize = 16
	b.TextColor3 = C.Dark
	b.Text = text
	b.Parent = row
	corner(b, 10)
	stroke(b, C.Dark, 2)
	juice(b, 1.1, 0.88)
	return b
end
local function tagBadge(row, text, color)
	if text == nil or text == "" then
		return
	end
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromOffset(98, 16)
	t.Position = UDim2.new(1, -252, 0, 8)
	t.BackgroundColor3 = color
	t.Font = Enum.Font.GothamBlack
	t.TextSize = 10
	t.TextColor3 = C.Dark
	t.Text = text
	t.Parent = row
	corner(t, 5)
	loop(t, { Position = UDim2.new(1, -252, 0, 4) }, 0.7, math.random())
end
-- wires a developer-product buy button
local function productButton(row, accent, productId, price)
	local buy = buyButton(row, accent, productId > 0 and ("R$ " .. price) or "SOON")
	if productId <= 0 then
		buy.BackgroundColor3 = C.Owned
		buy.TextColor3 = C.Text
	else
		hover(buy, accent, accent:Lerp(WHITE, 0.3))
		buy.MouseButton1Click:Connect(function()
			pcall(function()
				MarketplaceService:PromptProductPurchase(player, productId)
			end)
		end)
	end
	return buy
end
local function decorate(row, tag, accent, delay)
	if hot(tag) then
		row.BackgroundColor3 = C.CardHi
		pulse(stroke(row, accent, 2.5))
	end
	if tag ~= nil and tag ~= "" then
		shine(row, delay)
	end
end

local function cashMult()
	local m = 1
	for _, p in ipairs(Config.PASSES) do
		if p.CashBonus and player:GetAttribute("Has" .. p.Key) == true then
			m += p.CashBonus
		end
	end
	return m
end

---------------------------------------------------------------- speed / jump / money packs
local function statCard(menu, tier, kind, accent, glyph, getStat, getMult)
	local row = card(menu, accent, 78, glyph)
	decorate(row, tier.Tag, accent, math.random())
	local name = label(row, tier.Title, 16, C.Text, Enum.Font.GothamBlack)
	place(name, 8, 22)
	local gain = label(row, "", 22, accent, Enum.Font.GothamBlack)
	place(gain, 30, 26)
	local note = label(row, "", 11, C.Muted, Enum.Font.GothamMedium)
	place(note, 57, 14)
	tagBadge(row, tier.Tag, accent)
	productButton(row, accent, tier.ProductId, tier.Price)
	table.insert(refreshers, function()
		local g = Config.gain(tier, getStat(), getMult())
		gain.Text = "+" .. fmt(g) .. " " .. kind
		note.Text = string.format("%s per R$   |   min +%s or %s%% of what you have",
			fmt(g / math.max(1, tier.Price)), fmt(tier.Base), tostring(math.floor(tier.Percent * 1000 + 0.5) / 10))
	end)
end

---------------------------------------------------------------- potions and shields
local function activeLeft()
	return num("BoostUntil") - serverNow()
end
local function boostCard(menu, tier, accent, glyph, bigText, noteFn)
	local row = card(menu, accent, 78, glyph)
	decorate(row, tier.Tag, accent, math.random())
	local name = label(row, tier.Title, 16, C.Text, Enum.Font.GothamBlack)
	place(name, 8, 22)
	local big = label(row, bigText, 22, accent, Enum.Font.GothamBlack)
	place(big, 30, 26)
	local note = label(row, "", 11, C.Muted, Enum.Font.GothamMedium)
	place(note, 57, 14)
	note.TextTruncate = Enum.TextTruncate.AtEnd
	tagBadge(row, tier.Tag, accent)
	productButton(row, accent, tier.ProductId, tier.Price)
	table.insert(refreshers, function()
		note.Text = noteFn()
	end)
end

---------------------------------------------------------------- gamepasses
local function passCard(menu, p, featured)
	local perks = p.Perks or {}
	local h = featured and (112 + #perks * 18) or (70 + #perks * 18)
	local accent = featured and C.Money or C.Pass
	local row = card(menu, featured and C.Hot or C.Pass, h, "*")
	local g = row:FindFirstChildOfClass("UIGradient")
	if featured then
		row.BackgroundColor3 = (p.Key == "DiamondVIP") and Color3.fromRGB(30, 90, 130) or Color3.fromRGB(96, 52, 150)
		if g then
			g.Color = ColorSequence.new(WHITE, Color3.fromRGB(150, 150, 172))
		end
		pulse(stroke(row, (p.Key == "DiamondVIP") and C.Speed or C.Money, 3))
		shine(row, math.random())
	elseif hot(p.Tag) or p.Tag == "MOST POPULAR" then
		pulse(stroke(row, C.Pass, 2.5))
		shine(row, math.random())
	elseif p.Tag == "NEW" or p.Tag == "HOT" then
		shine(row, math.random())
	end
	local name = label(row, p.Title, featured and 22 or 17, featured and C.Money or C.Text, Enum.Font.GothamBlack)
	place(name, 10, 26)
	local d = label(row, p.Desc, 12, featured and C.Text or C.Muted, Enum.Font.GothamMedium)
	place(d, featured and 38 or 36, 18)
	d.TextTruncate = Enum.TextTruncate.AtEnd
	for i, perk in ipairs(perks) do
		local pl = label(row, "+ " .. perk, 12, C.Jump, Enum.Font.GothamBold)
		place(pl, (featured and 62 or 56) + (i - 1) * 18, 16)
		pl.TextTruncate = Enum.TextTruncate.AtEnd
	end
	if (p.Worth or 0) > 0 then
		local w = label(row, "<s>WORTH R$ " .. p.Worth .. "</s>", 12, C.Muted, Enum.Font.GothamBold, Enum.TextXAlignment.Center)
		w.RichText = true
		w.AnchorPoint = Vector2.new(1, 0)
		w.Size = UDim2.fromOffset(112, 16)
		w.Position = UDim2.new(1, -14, 0.5, -42)
	end
	tagBadge(row, p.Tag or "", accent)
	local buy = buyButton(row, accent, p.PassId > 0 and ("R$ " .. p.Price) or "SOON")
	if p.PassId <= 0 
-- [SCRIPT TRUNCATED]]]

=== SCRIPT: ReplicatedStorage/GameConfig (ModuleScript) ===
[[--!nonstrict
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
]]

=== SCRIPT: ReplicatedStorage/TrailConfig (ModuleScript) ===
[[return {
	Trails = {
		{ Id = "spark", Name = "Spark Trail", Price = 500, Mult = 1.25, Colors = { Color3.fromRGB(255, 235, 120), Color3.fromRGB(255, 160, 60) } },
		{ Id = "mint", Name = "Mint Trail", Price = 2500, Mult = 1.5, Colors = { Color3.fromRGB(110, 255, 190), Color3.fromRGB(40, 200, 140) } },
		{ Id = "aqua", Name = "Aqua Trail", Price = 10000, Mult = 2, Colors = { Color3.fromRGB(90, 230, 255), Color3.fromRGB(40, 120, 255) } },
		{ Id = "sunset", Name = "Sunset Trail", Price = 40000, Mult = 2.75, Colors = { Color3.fromRGB(255, 190, 70), Color3.fromRGB(255, 70, 120) } },
		{ Id = "violet", Name = "Violet Trail", Price = 150000, Mult = 3.5, Colors = { Color3.fromRGB(200, 130, 255), Color3.fromRGB(110, 60, 255) } },
		{ Id = "inferno", Name = "Inferno Trail", Price = 600000, Mult = 5, Colors = { Color3.fromRGB(255, 235, 90), Color3.fromRGB(255, 90, 20), Color3.fromRGB(170, 20, 20) } },
		{ Id = "galaxy", Name = "Galaxy Trail", Price = 2500000, Mult = 7.5, Colors = { Color3.fromRGB(90, 60, 255), Color3.fromRGB(215, 90, 255), Color3.fromRGB(60, 225, 255) } },
		{ Id = "rainbow", Name = "Rainbow Trail", Price = 10000000, Mult = 10, Colors = {
			Color3.fromRGB(255, 70, 70), Color3.fromRGB(255, 160, 40), Color3.fromRGB(255, 240, 60), Color3.fromRGB(70, 255, 110),
			Color3.fromRGB(60, 200, 255), Color3.fromRGB(150, 90, 255), Color3.fromRGB(255, 90, 220),
		} },
	},
}
]]

=== SCRIPT: ReplicatedStorage/StationTierConfig (ModuleScript) ===
[=[--[[
  ReplicatedStorage.StationTierConfig   (ModuleScript)
  The ONE place where treadmill / trampoline tiers are defined (names, gains, prices). Nothing else needs editing.

  Fields
    name        shown in the upgrade GUI and on the machine
    model       name of the Model inside ReplicatedStorage.StationTierModels (tier 1 leaves it out: it uses the plot's own machine)
    preview     model the upgrade GUI shows (every tier has one, tier 1 included)
    speedGain   speed per second   (treadmill)       before the player's trail multiplier
    jumpGain    jump per bounce    (trampoline)      before the player's trail multiplier
    moneyGain   money per second / per bounce
    padTop      trampoline only: height of the bounce surface above the pad's centre
    cost        cash price to upgrade INTO this tier (tier 1 is free)
    accent      colour of the tier in the GUI (hex)
    blurb       one-line description in the GUI

  Machine screens (treadmill) show the gains that were current when the models were installed. If you change a gain
  here, also change the text on that tier's Screen (or just re-run the model installer after editing its numbers).
]]

return {
	Treadmill = {
		anchor = "Belt",
		[1] = { name = "Pebble Pacer", preview = "Treadmill_T1", speedGain = 5, moneyGain = 25, cost = 0, accent = "D6C08C", blurb = "Stone slab, timber rails. Everyone starts somewhere." },
		[2] = { name = "Rustbucket Rambler", model = "Treadmill_T2", preview = "Treadmill_T2", speedGain = 12, moneyGain = 60, cost = 1500, accent = "FF9623", blurb = "Salvaged scrap with attitude. Loud, rusty, reliable." },
		[3] = { name = "Zapstride", model = "Treadmill_T3", preview = "Treadmill_T3", speedGain = 28, moneyGain = 140, cost = 7500, accent = "FFF046", blurb = "Tesla coils crackle with every single step." },
		[4] = { name = "Chromedrift", model = "Treadmill_T4", preview = "Treadmill_T4", speedGain = 65, moneyGain = 320, cost = 35000, accent = "5AA0FF", blurb = "Race-tuned chrome with a wing at the back." },
		[5] = { name = "Midas Marathon", model = "Treadmill_T5", preview = "Treadmill_T5", speedGain = 150, moneyGain = 740, cost = 150000, accent = "FFC42D", blurb = "Gold, marble and a finish line that never ends." },
		[6] = { name = "Gemstorm Galloper", model = "Treadmill_T6", preview = "Treadmill_T6", speedGain = 350, moneyGain = 1700, cost = 600000, accent = "F046DC", blurb = "Crystal shards hum louder the faster you run." },
		[7] = { name = "Sunforge Skystrider", model = "Treadmill_T7", preview = "Treadmill_T7", speedGain = 800, moneyGain = 3900, cost = 2500000, accent = "FF8C1E", blurb = "Forged inside a star. Runs hotter than the sun." },
		[8] = { name = "Cometstep Colossus", model = "Treadmill_T8", preview = "Treadmill_T8", speedGain = 2000, moneyGain = 9000, cost = 10000000, accent = "8C5AFF", blurb = "Sprint through a portal with a comet on your tail." },
	},
	Trampoline = {
		anchor = "BouncePad",
		[1] = { name = "Bouncy Doormat", preview = "Trampoline_T1", jumpGain = 8, moneyGain = 30, padTop = 0.25, cost = 0, accent = "D6B07A", blurb = "Wipe your feet, then bounce." },
		[2] = { name = "Springcrate", model = "Trampoline_T2", preview = "Trampoline_T2", jumpGain = 19, moneyGain = 70, padTop = 0.275, cost = 1500, accent = "FF9628", blurb = "Wooden crate, big springs, zero chill." },
		[3] = { name = "Boingatron", model = "Trampoline_T3", preview = "Trampoline_T3", jumpGain = 44, moneyGain = 160, padTop = 0.25, cost = 7500, accent = "50EBFF", blurb = "Beep boop BOING. A toy robot with a lot of heart." },
		[4] = { name = "Jellyjump", model = "Trampoline_T4", preview = "Trampoline_T4", jumpGain = 100, moneyGain = 370, padTop = 0.3, cost = 35000, accent = "FF6EAA", blurb = "Wobbly pudding. Jump in, try not to stick." },
		[5] = { name = "Pogo Palace", model = "Trampoline_T5", preview = "Trampoline_T5", jumpGain = 230, moneyGain = 850, padTop = 0.3, cost = 150000, accent = "FFC42D", blurb = "A castle fit for a bouncing king." },
		[6] = { name = "Cloudhopper Deluxe", model = "Trampoline_T6", preview = "Trampoline_T6", jumpGain = 530, moneyGain = 1950, padTop = 0.275, cost = 600000, accent = "9FD2FF", blurb = "Hop between clouds and chase the rainbow." },
		[7] = { name = "Starlaunch Pad", model = "Trampoline_T7", preview = "Trampoline_T7", jumpGain = 1200, moneyGain = 4500, padTop = 0.3, cost = 2500000, accent = "6EF0FF", blurb = "Four boosters and big orbital ambitions." },
		[8] = { name = "Skyhook Singularity", model = "Trampoline_T8", preview = "Trampoline_T8", jumpGain = 2800, moneyGain = 10000, padTop = 0.325, cost = 10000000, accent = "8C5AFF", blurb = "Bend space and bounce through a black hole." },
	},
}
