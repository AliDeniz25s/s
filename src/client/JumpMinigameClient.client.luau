--!nonstrict
-- LocalScript in StarterPlayer > StarterPlayerScripts, named JumpMinigameClient.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local ContextActionService = game:GetService("ContextActionService")

local player = Players.LocalPlayer
local remote = ReplicatedStorage:WaitForChild("JumpMinigame")

-- ===== Settings =====
local CLICK_GAIN = 0.045   -- power per click (about 22 clicks fills the bar)
local DECAY = 0.12         -- power lost per second
local START_DISTANCE = 8   -- keep the same as the server
local DEBUG_OVERLAY = true -- shows a small box with live numbers on the left (set false when everything works)
local MIN_RELEASE = 0.9    -- earliest moment you can jump with SPACE
local PERFECT_HOLD = 3     -- seconds at PERFECT before the jump fires on its own (SPACE jumps right away)

local RANKS = {
	{ at = 0.15, text = "GOOD!", color = Color3.fromRGB(255, 255, 255) },
	{ at = 0.40, text = "GREAT!", color = Color3.fromRGB(255, 240, 120) },
	{ at = 0.70, text = "AWESOME!", color = Color3.fromRGB(255, 170, 40) },
	{ at = 0.999, text = "PERFECT!", color = Color3.fromRGB(255, 255, 255) },
}

-- ===== UI =====
local gui = Instance.new("ScreenGui")
gui.Name = "JumpMinigameGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 60
gui.Parent = player:WaitForChild("PlayerGui")

local function corner(o, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = o
	return c
end

local function limit(o, maxW, maxH, minW)
	local c = Instance.new("UISizeConstraint")
	c.MaxSize = Vector2.new(maxW, maxH)
	c.MinSize = Vector2.new(minW or 0, 0)
	c.Parent = o
end

local function stroke(o, th, color)
	local s = Instance.new("UIStroke")
	s.Thickness = th
	s.Color = color
	s.Parent = o
	return s
end

local function label(parent, text, size, pos, anchor, textSize)
	local l = Instance.new("TextLabel")
	l.Size = size
	l.Position = pos
	l.AnchorPoint = anchor
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBlack
	l.TextSize = textSize
	l.TextColor3 = Color3.new(1, 1, 1)
	l.Text = text
	l.Parent = parent
	return l
end

local promptBtn = Instance.new("TextButton")
promptBtn.Size = UDim2.fromOffset(320, 56)
promptBtn.AnchorPoint = Vector2.new(0.5, 1)
promptBtn.Position = UDim2.new(0.5, 0, 1, -150)
promptBtn.BackgroundColor3 = Color3.fromRGB(255, 190, 40)
promptBtn.AutoButtonColor = true
promptBtn.Font = Enum.Font.GothamBlack
promptBtn.TextSize = 22
promptBtn.TextColor3 = Color3.fromRGB(45, 25, 0)
promptBtn.Text = "POWER UP JUMP  [E]"
promptBtn.Visible = false
promptBtn.Parent = gui
corner(promptBtn, 16)
stroke(promptBtn, 3, Color3.fromRGB(255, 245, 190))

local main = Instance.new("Frame")
main.Size = UDim2.fromScale(1, 1)
main.BackgroundTransparency = 1
main.Visible = false
main.Parent = gui

local rankLabel = label(main, "", UDim2.new(0.9, 0, 0, 140), UDim2.new(0.5, 0, 0.22, 0), Vector2.new(0.5, 0.5), 100)
rankLabel.TextScaled = true
limit(rankLabel, 820, 140)
rankLabel.TextStrokeTransparency = 1
local rankStroke = stroke(rankLabel, 7, Color3.fromRGB(70, 25, 0))
local rankScale = Instance.new("UIScale")
rankScale.Parent = rankLabel
local rainbow = Instance.new("UIGradient")
rainbow.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 80, 80)),
	ColorSequenceKeypoint.new(0.2, Color3.fromRGB(255, 220, 70)),
	ColorSequenceKeypoint.new(0.4, Color3.fromRGB(110, 255, 130)),
	ColorSequenceKeypoint.new(0.6, Color3.fromRGB(100, 220, 255)),
	ColorSequenceKeypoint.new(0.8, Color3.fromRGB(190, 120, 255)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 80, 80)),
})
rainbow.Enabled = false
rainbow.Parent = rankLabel

local hint = label(main, "CLICK / TAP FAST!   THEN PRESS SPACE TO JUMP!", UDim2.new(0.9, 0, 0, 40), UDim2.new(0.5, 0, 1, -215), Vector2.new(0.5, 1), 28)
hint.TextScaled = true
limit(hint, 700, 40)
stroke(hint, 3, Color3.fromRGB(40, 20, 0))

local barBack = Instance.new("Frame")
barBack.Size = UDim2.new(0.8, 0, 0, 42)
limit(barBack, 580, 42, 240)
barBack.AnchorPoint = Vector2.new(0.5, 1)
barBack.Position = UDim2.new(0.5, 0, 1, -150)
barBack.BackgroundColor3 = Color3.fromRGB(25, 20, 30)
barBack.Parent = main
corner(barBack, 21)
local barStroke = stroke(barBack, 4, Color3.fromRGB(255, 205, 70))
local barScale = Instance.new("UIScale")
barScale.Parent = barBack

local barFill = Instance.new("Frame")
barFill.Size = UDim2.new(0, 0, 1, 0)
barFill.BackgroundColor3 = Color3.new(1, 1, 1)
barFill.BorderSizePixel = 0
barFill.Parent = barBack
corner(barFill, 21)
local barGrad = Instance.new("UIGradient")
barGrad.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 170, 30)),
	ColorSequenceKeypoint.new(0.6, Color3.fromRGB(255, 225, 80)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 255, 255)),
})
barGrad.Parent = barFill

for _, r in ipairs({ 0.15, 0.40, 0.70 }) do
	local tick = Instance.new("Frame")
	tick.Size = UDim2.new(0, 3, 1, -10)
	tick.AnchorPoint = Vector2.new(0.5, 0.5)
	tick.Position = UDim2.new(r, 0, 0.5, 0)
	tick.BackgroundColor3 = Color3.new(1, 1, 1)
	tick.BackgroundTransparency = 0.5
	tick.BorderSizePixel = 0
	tick.ZIndex = 3
	tick.Parent = barBack
end

local pct = label(barBack, "0%", UDim2.fromScale(1, 1), UDim2.fromScale(0, 0), Vector2.new(0, 0), 24)
pct.ZIndex = 5
stroke(pct, 3, Color3.fromRGB(30, 15, 0))

local timeBack = Instance.new("Frame")
timeBack.Size = UDim2.new(0.8, 0, 0, 8)
limit(timeBack, 580, 8, 240)
timeBack.AnchorPoint = Vector2.new(0.5, 1)
timeBack.Position = UDim2.new(0.5, 0, 1, -132)
timeBack.BackgroundColor3 = Color3.fromRGB(25, 20, 30)
timeBack.BorderSizePixel = 0
timeBack.Parent = main
corner(timeBack, 4)
local timeFill = Instance.new("Frame")
timeFill.Size = UDim2.fromScale(1, 1)
timeFill.BackgroundColor3 = Color3.fromRGB(120, 230, 255)
timeFill.BorderSizePixel = 0
timeFill.Parent = timeBack
corner(timeFill, 4)

local subHint = label(main, "", UDim2.new(0.9, 0, 0, 30), UDim2.new(0.5, 0, 1, -98), Vector2.new(0.5, 1), 20)
subHint.TextScaled = true
limit(subHint, 700, 30)
stroke(subHint, 2, Color3.fromRGB(40, 20, 0))

local jumpNow = Instance.new("TextButton")
jumpNow.Size = UDim2.fromOffset(190, 50)
jumpNow.AnchorPoint = Vector2.new(0.5, 1)
jumpNow.Position = UDim2.new(0.5, 0, 1, -50)
jumpNow.BackgroundColor3 = Color3.fromRGB(80, 200, 255)
jumpNow.Font = Enum.Font.GothamBlack
jumpNow.TextSize = 22
jumpNow.TextColor3 = Color3.fromRGB(10, 30, 50)
jumpNow.Text = "JUMP NOW!"
jumpNow.Visible = UserInputService.TouchEnabled
jumpNow.Parent = main
corner(jumpNow, 14)

local flash = Instance.new("Frame")
flash.Size = UDim2.fromScale(1, 1)
flash.BackgroundColor3 = Color3.new(1, 1, 1)
flash.BackgroundTransparency = 1
flash.BorderSizePixel = 0
flash.ZIndex = 100
flash.Parent = gui

local toastLabel = label(gui, "", UDim2.new(0.9, 0, 0, 60), UDim2.new(0.5, 0, 0.36, 0), Vector2.new(0.5, 0.5), 44)
toastLabel.TextScaled = true
limit(toastLabel, 760, 60)
toastLabel.TextTransparency = 1
local toastStroke = stroke(toastLabel, 5, Color3.fromRGB(40, 20, 0))
toastStroke.Transparency = 1

-- ===== helpers =====
local function doFlash(strength, time)
	flash.BackgroundTransparency = 1 - strength
	TweenService:Create(flash, TweenInfo.new(time or 0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
end

local toastToken = 0
local function toast(text, color, hold)
	toastToken += 1
	local mine = toastToken
	toastLabel.Text = text
	toastLabel.TextColor3 = color or Color3.new(1, 1, 1)
	toastLabel.TextTransparency = 0
	toastStroke.Transparency = 0
	task.delay(hold or 1.6, function()
		if toastToken == mine then
			TweenService:Create(toastLabel, TweenInfo.new(0.5), { TextTransparency = 1 }):Play()
			TweenService:Create(toastStroke, TweenInfo.new(0.5), { Transparency = 1 }):Play()
		end
	end)
end

local function ripple(pos)
	local r = Instance.new("Frame")
	r.AnchorPoint = Vector2.new(0.5, 0.5)
	r.Position = UDim2.fromOffset(pos.X, pos.Y)
	r.Size = UDim2.fromOffset(14, 14)
	r.BackgroundColor3 = Color3.fromRGB(255, 225, 90)
	r.BackgroundTransparency = 0.3
	r.BorderSizePixel = 0
	r.ZIndex = 20
	r.Parent = gui
	corner(r, 100)
	TweenService:Create(r, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = UDim2.fromOffset(110, 110),
		BackgroundTransparency = 1,
	}):Play()
	task.delay(0.4, function()
		r:Destroy()
	end)
end

-- ===== state =====
local camera = workspace.CurrentCamera
local active, released = false, false
local power, rankIdx = 0, 0
local startedAt, duration, maxHeight, maxDistance = 0, 10, 0, 0
local perfectAt = nil
local lastSend = 0
local nearLine = false
local lineRef = nil
local pending = false
local running = false
local warnedMove = false
local lastMsg = "-"
local frameConn = nil
local baseFov = 70
local cc, bloom, blur = nil, nil, nil

-- turns walking and jumping on or off for the whole run (the player is launched, they don't walk)
local MOVE_KEYS = {
	Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D,
	Enum.KeyCode.Up, Enum.KeyCode.Down, Enum.KeyCode.Left, Enum.KeyCode.Right,
	Enum.KeyCode.Thumbstick1,
}
local LOCK_KEYS = { table.unpack(MOVE_KEYS) }
table.insert(LOCK_KEYS, Enum.KeyCode.Space)
table.insert(LOCK_KEYS, Enum.KeyCode.ButtonA)

local function humanoidNow()
	local c = player.Character
	return c and c:FindFirstChildOfClass("Humanoid")
end

local function lockInput(on)
	if on then
		-- 1) swallow the movement keys before the default controls see them
		pcall(function()
			ContextActionService:BindActionAtPriority("JumpMinigameSink", function()
				return Enum.ContextActionResult.Sink
			end, false, 9000, table.unpack(LOCK_KEYS))
		end)
		-- 2) every frame, after the default controls ran, tell the humanoid to stand still
		pcall(function()
			RunService:UnbindFromRenderStep("JumpMinigameStill")
		end)
		RunService:BindToRenderStep("JumpMinigameStill", Enum.RenderPriority.Last.Value, function()
			local h = humanoidNow()
			if h then
				h:Move(Vector3.new(0, 0, 0), false)
				h.Jump = false
			end
		end)
	else
		pcall(function()
			ContextActionService:UnbindAction("JumpMinigameSink")
		end)
		pcall(function()
			RunService:UnbindFromRenderStep("JumpMinigameStill")
		end)
	end
end

local function setControls(on)
	lockInput(not on)
	pcall(function()
		local scripts = player:WaitForChild("PlayerScripts", 5)
		local module = scripts and scripts:WaitForChild("PlayerModule", 5)
		if module then
			local controls = require(module):GetControls()
			if on then
				controls:Enable()
			else
				controls:Disable()
			end
		end
	end)
end

-- if anything cancels the launch in the first moments, put the arc back (only fixes it, never adds speed)
local function assertVelocity(v)
	local ch = player.Character
	local root = ch and ch:FindFirstChild("HumanoidRootPart")
	if not root or not v then
		return
	end
	local t0 = os.clock()
	local g = workspace.Gravity
	local conn
	conn = RunService.Heartbeat:Connect(function()
		local dt = os.clock() - t0
		if dt > 0.25 or not root.Parent then
			conn:Disconnect()
			return
		end
		local cur = root.AssemblyLinearVelocity
		local expectY = v.Y - g * (dt + 0.05)
		local needY = cur.Y < expectY - g * 0.1
		local needXZ = Vector3.new(cur.X, 0, cur.Z).Magnitude < Vector3.new(v.X, 0, v.Z).Magnitude * 0.7
		if needY or needXZ then
			root.AssemblyLinearVelocity = Vector3.new(needXZ and v.X or cur.X, needY and expectY or cur.Y, needXZ and v.Z or cur.Z)
		end
	end)
end

-- plays Roblox's own jump animation without touching the humanoid's jump state
local function playJumpAnim()
	pcall(function()
		local h = humanoidNow()
		local animator = h and h:FindFirstChildOfClass("Animator")
		if not animator then
			return
		end
		local anim = Instance.new("Animation")
		anim.AnimationId = h.RigType == Enum.HumanoidRigType.R15 and "rbxassetid://507765000" or "rbxassetid://125750702"
		local track = animator:LoadAnimation(anim)
		track.Priority = Enum.AnimationPriority.Action4
		track.Looped = false
		track:Play(0.05)
		task.delay(0.9, function()
			if track.IsPlaying then
				track:Stop(0.3)
			end
		end)
	end)
end

local function aimVector()
	local look = camera.CFrame.LookVector
	return Vector3.new(look.X, 0, look.Z)
end

local function humanoid()
	local c = player.Character
	return c and c:FindFirstChildOfClass("Humanoid")
end

local function makeFx()
	for _, n in ipairs({ "JumpFX_CC", "JumpFX_Bloom", "JumpFX_Blur" }) do
		local old = Lighting:FindFirstChild(n)
		if old then
			old:Destroy()
		end
	end
	cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "JumpFX_CC"
	cc.Parent = Lighting
	bloom = Instance.new("BloomEffect")
	bloom.Name = "JumpFX_Bloom"
	bloom.Intensity = 0
	bloom.Size = 24
	bloom.Threshold = 0.9
	bloom.Parent = Lighting
	blur = Instance.new("BlurEffect")
	blur.Name = "JumpFX_Blur"
	blur.Size = 0
	blur.Parent = Lighting
end

local function fadeFx()
	local a, b, c = cc, bloom, blur
	cc, bloom, blur = nil, nil, nil
	if a then
		TweenService:Create(a, TweenInfo.new(1.2), { Saturation = 0, Contrast = 0, Brightness = 0, TintColor = Color3.new(1, 1, 1) }):Play()
	end
	if b then
		TweenService:Create(b, TweenInfo.new(1.2), { Intensity = 0 }):Play()
	end
	if c then
		TweenService:Create(c, TweenInfo.new(0.8), { Size = 0 }):Play()
	end
	task.delay(1.4, function()
		for _, o in ipairs({ a, b, c }) do
			if o then
				o:Destroy()
			end
		end
	end)
end

local function rankIndexFor(p)
	local r = 0
	for i, rk in ipairs(RANKS) do
		if p >= rk.at then
			r = i
		end
	end
	return r
end

local function pop(i)
	local r = RANKS[i]
	rankLabel.Text = r.text
	rankLabel.TextColor3 = r.color
	rainbow.Enabled = i == 4
	rankStroke.Color = i == 4 and Color3.fromRGB(20, 60, 90) or Color3.fromRGB(70, 25, 0)
	barStroke.Color = r.color
	rankScale.Scale = 0.3
	rankLabel.Rotation = (math.random() - 0.5) * 18
	TweenService:Create(rankScale, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 0.95 + i * 0.12 }):Play()
	TweenService:Create(rankLabel, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Rotation = 0 }):Play()
	doFlash(0.25 + i * 0.1, 0.4)
end

local function endUI()
	if frameConn then
		frameConn:Disconnect()
		frameConn = nil
	end
	active = false
	released = false
	pending = false
	main.Visible = false
	local h = humanoid()
	if h then
		h.CameraOffset = Vector3.new(0, 0, 0)
	end
	fadeFx()
end

local function resetFov()
	TweenService:Create(camera, TweenInfo.new(0.5), { FieldOfView = baseFov }):Play()
end

local function doRelease()
	if released or not active then
		return
	end
	released = true
	remote:FireServer("Release", power, aimVector())
	task.delay(2.5, function()
		if active and released then
			endUI()
			resetFov()
		end
	end)
end

local function onFrame(dt)
	if not active then
		return
	end
	local now = os.clock()
	local elapsed = now - startedAt

	if not released then
		if perfectAt then
			power = 1
		else
			power = math.max(0, power - DECAY * dt)
		end
		if power >= 1 and not perfectAt then
			power = 1
			perfectAt = now
		end
	end

	local newRank = rankIndexFor(power)
	if newRank > rankIdx then
		rankIdx = newRank
		pop(newRank)
		remote:FireServer("Power", power, aimVector())
		lastSend = now
	elseif newRank < rankIdx then
		rankIdx = newRank
		if newRank == 0 then
			rankLabel.Text = "CLICK!"
			rankLabel.TextColor3 = Color3.new(1, 1, 1)
			rainbow.Enabled = false
		else
			rankLabel.Text = RANKS[newRank].text
			rankLabel.TextColor3 = RANKS[newRank].color
			rainbow.Enabled = newRank == 4
		end
	end

	if now - lastSend > 0.12 and not released then
		remote:FireServer("Power", power, aimVector())
		lastSend = now
	end

	barFill.Size = UDim2.new(power, 0, 1, 0)
	pct.Text = math.floor(power * 100 + 0.5) .. "%"
	local left = math.max(0, duration - elapsed)
	timeFill.Size = UDim2.fromScale(left / duration, 1)
	if rainbow.Enabled then
		rainbow.Rotation = (rainbow.Rotation + 360 * dt) % 360
	end

	local hum = humanoid()
	if hum then
		local amp = 0.02 + power * 0.4
		hum.CameraOffset = Vector3.new((math.random() - 0.5) * amp, (math.random() - 0.5) * amp, 0)
	end
	camera.FieldOfView += ((baseFov - 12 * power) - camera.FieldOfView) * math.min(1, dt * 6)

	if cc then
		local tint = rankIdx >= 4 and Color3.fromRGB(200, 240, 255) or Color3.fromRGB(255, 230, 150)
		cc.TintColor = Color3.new(1, 1, 1):Lerp(tint, power * 0.7)
		cc.Saturation = 0.5 * power
		cc.Contrast = 0.15 * power
		bloom.Intensity = power * 1.4
		bloom.Threshold = 0.95 - 0.2 * power
	end

	if perfectAt and not released then
		hint.Text = "PERFECT!  PRESS SPACE TO JUMP!"
		hint.TextTransparency = 0.5 + 0.5 * math.sin(now * 14)
	end

	if not released then
		if perfectAt and now - perfectAt >= PERFECT_HOLD then
			doRelease()
		elseif left <= 0 then
			doRelease()
		end
	end
end

local function startUI(data)
	if active then
		return
	end
	active, released, perfectAt = true, false, nil
	warnedMove = false
	power, rankIdx = 0, 0
	startedAt = os.clock()
	lastSend = startedAt
	duration = data.Duration or 10
	maxHeight = data.MaxHeight or 0
	baseFov = camera.FieldOfView
	rankLabel.Text = "CLICK!"
	rankLabel.TextColor3 = Color3.new(1, 1, 1)
	rainbow.Enabled = false
	rankScale.Scale = 1
	barStroke.Color = Color3.fromRGB(255, 205, 70)
	maxDistance = data.MaxDistance or 0
	hint.Text = "CLICK / TAP FAST!   THEN PRESS SPACE TO JUMP!"
	hint.TextTransparency = 0
	subHint.Text = string.format("Max jump: %.0f studs high, %.0f studs far   |   aim with the camera", maxHeight, maxDistance)
	promptBtn.Visible = false
	main.Visible = true
	running = true
	setControls(false)
	task.delay(45, function()
		if running then
			running = false
			setControls(true)
		end
	end)
	makeFx()
	if frameConn then
		frameConn:Disconnect()
	end
	frameConn = RunService.RenderStepped:Connect(onFrame)
	doFlash(0.4, 0.5)
end

local function requestStart()
	if active or pending or running or not nearLine then
		return
	end
	pending = true
	remote:FireServer("Start")
	task.delay(1.5, function()
		pending = false
	end)
end

local function click(input)
	if not active or released then
		return
	end
	power = math.min(1, power + CLICK_GAIN)
	barScale.Scale = 1.06
	TweenService:Create(barScale, TweenInfo.new(0.12), { Scale = 1 }):Play()
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		ripple(UserInputService:GetMouseLocation())
	else
		ripple(Vector2.new(input.Position.X, input.Position.Y))
	end
end

UserInputService.InputBegan:Connect(function(input, processed)
	if active then
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			click(input)
		elseif input.KeyCode == Enum.KeyCode.Space then
			if os.clock() - startedAt >= MIN_RELEASE then
				doRelease()
			end
		elseif table.find(MOVE_KEYS, input.KeyCode) and not warnedMove then
			warnedMove = true
			toast("You can't walk now. Click fast, then press SPACE to jump!", Color3.fromRGB(255, 235, 120), 2)
		end
	elseif input.KeyCode == Enum.KeyCode.E and not processed then
		requestStart()
	end
end)

promptBtn.Activated:Connect(requestStart)
jumpNow.Activated:Connect(function()
	if active and os.clock() - startedAt >= MIN_RELEASE then
		doRelease()
	end
end)

remote.OnClientEvent:Connect(function(action, data)
	lastMsg = tostring(action) .. " @" .. string.format("%.1f", os.clock() % 1000)
	if action == "Begin" then
		startUI(data)
	elseif action == "Deny" then
		pending = false
		toast(tostring(data), Color3.fromRGB(255, 120, 100), 2)
	elseif action == "Launch" then
		local rank = data.Rank or 0
		local c = player.Character
		local hrp = c and c:FindFirstChild("HumanoidRootPart")
		local hum = humanoid()
		if hum then
			hum:ChangeState(Enum.HumanoidStateType.Freefall)
		end
		playJumpAnim()
		assertVelocity(data.Velocity)
		doFlash(0.9, 0.7)
		if blu
-- [SCRIPT TRUNCATED]]]

=== SCRIPT: StarterPlayer/StarterPlayerScripts/StationUpgradeClient (LocalScript) ===
[[-- StarterPlayerScripts.StationUpgradeClient
-- The station upgrade GUI. Opens when you use the prompt on the workshop terminal. Same look as the shop, calmer animations
-- (smooth fades and slides, no overshoot). Also spins the showcase models inside the workshop, locally only.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local PPS = game:GetService("ProximityPromptService")
local CollectionService = game:GetService("CollectionService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local Config = require(RS:WaitForChild("StationTierConfig"))
local Models = RS:WaitForChild("StationTierModels")
local upgradeRemote = RS:WaitForChild("StationUpgradeRequest")

---------------------------------------------------------------- theme
local T = {
	bg = Color3.fromRGB(13, 16, 40), card = Color3.fromRGB(21, 25, 60), row = Color3.fromRGB(24, 28, 66),
	rowHover = Color3.fromRGB(33, 38, 86), view = Color3.fromRGB(15, 18, 46), stroke = Color3.fromRGB(140, 88, 255),
	text = Color3.fromRGB(255, 255, 255), dim = Color3.fromRGB(133, 142, 196), pink = Color3.fromRGB(255, 92, 168),
	pinkHover = Color3.fromRGB(255, 124, 188), green = Color3.fromRGB(96, 232, 120), gold = Color3.fromRGB(255, 200, 60),
	red = Color3.fromRGB(235, 70, 100), cyan = Color3.fromRGB(70, 214, 255), dark = Color3.fromRGB(10, 14, 30),
	locked = Color3.fromRGB(44, 48, 90),
}
local function F(w) return Font.new("rbxasset://fonts/families/Montserrat.json", w) end
local XBOLD, BOLD, MED = F(Enum.FontWeight.ExtraBold), F(Enum.FontWeight.Bold), F(Enum.FontWeight.Medium)

local KINDS = {
	{ id = "Treadmill", label = "TREADMILL", attr = "TreadmillTier", color = T.cyan, gain = "speedGain", unit = "speed / sec", model = "Treadmill_T" },
	{ id = "Trampoline", label = "TRAMPOLINE", attr = "TrampolineTier", color = T.green, gain = "jumpGain", unit = "jump / bounce", model = "Trampoline_T" },
}

---------------------------------------------------------------- helpers
local function new(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do o[k] = v end
	if parent then o.Parent = parent end
	return o
end
local function corner(p, r) return new("UICorner", { CornerRadius = UDim.new(0, r) }, p) end
local function stroke(p, color, th, tr) return new("UIStroke", { Color = color, Thickness = th, Transparency = tr or 0, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, p) end
local function tw(obj, t, props, style, dir)
	local tween = TweenService:Create(obj, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	tween:Play()
	return tween
end
local function text(parent, str, size, font, color, pos, sz, props)
	local l = new("TextLabel", {
		BackgroundTransparency = 1, Text = str, TextSize = size, FontFace = font, TextColor3 = color,
		Position = pos, Size = sz, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center,
	}, nil)
	if props then for k, v in pairs(props) do l[k] = v end end
	l.Parent = parent
	return l
end
local function fmt(n)
	n = math.floor((tonumber(n) or 0) + 0.5)
	if n < 1000 then return tostring(n) end
	local units = { "K", "M", "B", "T", "Qa" }
	local v, i = n, 0
	while v >= 1000 and i < #units do v = v / 1000; i += 1 end
	local s = string.format(v >= 100 and "%.0f" or (v >= 10 and "%.1f" or "%.2f"), v)
	if s:find("%.") then s = s:gsub("0+$", ""); s = s:gsub("%.$", "") end
	return s .. units[i]
end

local function maxTier(kind)
	local n = 0
	while Config[kind.id][n + 1] do n += 1 end
	return math.max(n, 1)
end
local function tierOf(kind) return math.clamp(math.floor(tonumber(player:GetAttribute(kind.attr)) or 1), 1, maxTier(kind)) end
local function cash()
	local ls = player:FindFirstChild("leaderstats")
	local v = ls and ls:FindFirstChild("Money")
	if v then return v.Value end
	return tonumber(player:GetAttribute("Money")) or 0
end
local function stat(name)
	local ls = player:FindFirstChild("leaderstats")
	local v = ls and ls:FindFirstChild(name)
	return v and v.Value or 0
end

---------------------------------------------------------------- 3D previews
local function setupViewport(vp)
	vp.Ambient = Color3.fromRGB(150, 150, 175)
	vp.LightColor = Color3.fromRGB(255, 244, 230)
	vp.LightDirection = Vector3.new(-0.5, -1, -0.6)
	local cam = new("Camera", { FieldOfView = 32 }, vp)
	vp.CurrentCamera = cam
	return cam
end
-- returns { center, dist } for orbiting
local function fillViewport(vp, modelName)
	for _, c in ipairs(vp:GetChildren()) do
		if c:IsA("Model") or c:IsA("BasePart") then c:Destroy() end
	end
	local tpl = Models:FindFirstChild(modelName)
	if not tpl then return nil end
	local m = tpl:Clone()
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("ProximityPrompt") or d:IsA("ParticleEmitter") or d:IsA("Light") or d:IsA("BillboardGui") or d:IsA("SurfaceGui") then d:Destroy() end
	end
	m.Parent = vp
	local cf, size = m:GetBoundingBox()
	local d = math.max(size.X, size.Z) * 1.12
	new("Part", {
		Anchored = true, Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, d, d), Material = Enum.Material.SmoothPlastic,
		Color = Color3.fromRGB(34, 40, 92), CFrame = CFrame.new(cf.Position.X, cf.Position.Y - size.Y / 2 - 0.15, cf.Position.Z) * CFrame.Angles(0, 0, math.pi / 2),
	}, vp)
	return { center = cf.Position, dist = size.Magnitude * 1.35 }
end
local function aim(vp, info, angle)
	if not info or not vp.CurrentCamera then return end
	local p = math.rad(24)
	local dir = Vector3.new(math.sin(angle) * math.cos(p), math.sin(p), math.cos(angle) * math.cos(p))
	vp.CurrentCamera.CFrame = CFrame.lookAt(info.center + dir * info.dist, info.center)
end

---------------------------------------------------------------- GUI skeleton
local gui = new("ScreenGui", { Name = "StationUpgradeGui", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 40, Enabled = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, playerGui)
local dim = new("TextButton", { Name = "Dim", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, gui)

local panel = new("Frame", { Name = "Panel", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(820, 530), BackgroundColor3 = T.bg, BackgroundTransparency = 1, Active = true }, gui)
corner(panel, 16)
local panelStroke = stroke(panel, T.stroke, 2.5, 1)
local panelScale = new("UIScale", { Scale = 1 }, panel)
local body = new("CanvasGroup", { Name = "Body", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, GroupTransparency = 1 }, panel)

-- header
text(body, "STATION UPGRADES", 22, XBOLD, T.text, UDim2.fromOffset(24, 14), UDim2.fromOffset(340, 28))
text(body, "Upgrade each station one tier at a time", 12, MED, T.dim, UDim2.fromOffset(24, 44), UDim2.fromOffset(340, 16))

local statsPill = new("Frame", { Position = UDim2.fromOffset(372, 15), Size = UDim2.fromOffset(212, 40), BackgroundColor3 = T.dark }, body)
corner(statsPill, 10); stroke(statsPill, Color3.fromRGB(48, 58, 112), 1.5)
local statsLabel = text(statsPill, "", 14, XBOLD, T.text, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), { TextXAlignment = Enum.TextXAlignment.Center, RichText = true })

local cashPill = new("Frame", { Position = UDim2.fromOffset(594, 15), Size = UDim2.fromOffset(160, 40), BackgroundColor3 = T.dark }, body)
corner(cashPill, 10); stroke(cashPill, Color3.fromRGB(48, 100, 70), 1.5)
local cashLabel = text(cashPill, "$0", 17, XBOLD, T.green, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), { TextXAlignment = Enum.TextXAlignment.Center })

local closeBtn = new("TextButton", { Position = UDim2.fromOffset(756, 15), Size = UDim2.fromOffset(40, 40), BackgroundColor3 = Color3.fromRGB(150, 48, 84), Text = "X", FontFace = XBOLD, TextSize = 16, TextColor3 = T.text, AutoButtonColor = false }, body)
corner(closeBtn, 10)

-- tabs
local tabs = {}
local tabBar = new("Frame", { Position = UDim2.fromOffset(24, 72), Size = UDim2.fromOffset(772, 40), BackgroundTransparency = 1 }, body)

-- content (fades when switching tabs)
local content = new("CanvasGroup", { Position = UDim2.fromOffset(24, 124), Size = UDim2.fromOffset(772, 384), BackgroundTransparency = 1 }, body)

-- left card
local card = new("Frame", { Size = UDim2.fromOffset(292, 384), BackgroundColor3 = T.card }, content)
corner(card, 12)
local cardStroke = stroke(card, T.cyan, 1.5)
local badge = text(card, "NEXT UPGRADE", 11, BOLD, T.dim, UDim2.fromOffset(16, 10), UDim2.fromOffset(260, 16))
local bigVP = new("ViewportFrame", { Position = UDim2.fromOffset(14, 30), Size = UDim2.fromOffset(264, 168), BackgroundColor3 = T.view, ImageTransparency = 0 }, card)
corner(bigVP, 10)
local bigCam = setupViewport(bigVP)
local nameL = text(card, "", 21, XBOLD, T.text, UDim2.fromOffset(16, 206), UDim2.fromOffset(262, 26))
local tierL = text(card, "", 11, BOLD, T.dim, UDim2.fromOffset(16, 232), UDim2.fromOffset(262, 14))
local blurbL = text(card, "", 12, MED, T.dim, UDim2.fromOffset(16, 248), UDim2.fromOffset(260, 32), { TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
local gainL = text(card, "", 13, XBOLD, T.green, UDim2.fromOffset(16, 284), UDim2.fromOffset(262, 18))
local moneyL = text(card, "", 13, XBOLD, T.gold, UDim2.fromOffset(16, 304), UDim2.fromOffset(262, 18))
local buyBtn = new("TextButton", { Position = UDim2.fromOffset(14, 332), Size = UDim2.fromOffset(264, 40), BackgroundColor3 = T.pink, Text = "", AutoButtonColor = false, ClipsDescendants = true }, card)
corner(buyBtn, 10)
local buyText = text(buyBtn, "UPGRADE", 15, XBOLD, T.text, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), { TextXAlignment = Enum.TextXAlignment.Center })
local buyScale = new("UIScale", { Scale = 1 }, buyBtn)
local shine = new("Frame", { Size = UDim2.new(0, 46, 1.6, 0), Position = UDim2.new(-0.3, 0, -0.3, 0), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, Rotation = 18, BorderSizePixel = 0 }, buyBtn)

-- right list
local list = new("ScrollingFrame", { Position = UDim2.fromOffset(304, 0), Size = UDim2.fromOffset(468, 384), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4, ScrollBarImageColor3 = T.stroke, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y }, content)
new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, list)
new("UIPadding", { PaddingRight = UDim.new(0, 8) }, list)

---------------------------------------------------------------- state
local state = { open = false, kind = KINDS[1], selected = 1, busy = false, shop = nil, switching = false }
local rows = {}          -- rows[kindId][tier] = { frame, outline, sel, pill, pillText, base }
local holders = {}      -- holders[kindId] = the list frame of that tab
local bigInfo, bigAngle = nil, 0.6
local shownCash = 0

local function setBtnStyle(color, label, enabled, textColor)
	buyBtn:SetAttribute("Base", color)
	buyBtn:SetAttribute("Enabled", enabled)
	buyBtn.BackgroundColor3 = color
	buyText.Text = label
	buyText.TextColor3 = textColor or T.text
end

local function selectTier(i, instant)
	local kind = state.kind
	state.selected = math.clamp(i, 1, maxTier(kind))
	local def = Config[kind.id][state.selected]
	local cur = tierOf(kind)
	local prevDef = Config[kind.id][math.max(cur, 1)]
	local accent = def.accent and Color3.fromHex(def.accent) or kind.color
	cardStroke.Color = accent
	nameL.Text = string.upper(def.name)
	nameL.TextColor3 = accent
	tierL.Text = ("TIER %d OF %d"):format(state.selected, maxTier(kind))
	blurbL.Text = def.blurb or ""
	local gainNow, gainNew = prevDef[kind.gain] or 0, def[kind.gain] or 0
	local moneyNow, moneyNew = prevDef.moneyGain or 0, def.moneyGain or 0
	local delta = state.selected > cur and ("  (now +%s)"):format(fmt(gainNow)) or ""
	gainL.Text = ("+%s %s%s"):format(fmt(gainNew), kind.unit, delta)
	moneyL.Text = ("+$%s / sec%s"):format(fmt(moneyNew), state.selected > cur and ("  (now +$%s)"):format(fmt(moneyNow)) or "")
	badge.Text = state.selected == cur and "EQUIPPED" or (state.selected < cur and "OWNED" or (state.selected == cur + 1 and "NEXT UPGRADE" or "LOCKED"))
	badge.TextColor3 = state.selected <= cur and T.green or (state.selected == cur + 1 and T.pink or T.dim)
	-- crossfade the preview
	if not instant then bigVP.ImageTransparency = 0.6 end
	bigInfo = fillViewport(bigVP, def.preview or (kind.model .. state.selected))
	aim(bigVP, bigInfo, bigAngle)
	if not instant then tw(bigVP, 0.25, { ImageTransparency = 0 }) end
	-- row highlight
	for t, r in pairs(rows[kind.id] or {}) do
		r.sel.Transparency = (t == state.selected) and 0 or 1
	end
end

local function updateButton()
	local kind, sel, cur = state.kind, state.selected, tierOf(state.kind)
	local def = Config[kind.id][sel]
	if sel < cur then setBtnStyle(Color3.fromRGB(40, 90, 64), "OWNED", false, T.green)
	elseif sel == cur then setBtnStyle(Color3.fromRGB(34, 74, 100), "EQUIPPED", false, T.cyan)
	elseif cur >= maxTier(kind) then setBtnStyle(T.locked, "MAX TIER", false, T.dim)
	elseif sel > cur + 1 then setBtnStyle(T.locked, ("UPGRADE TIER %d FIRST"):format(cur + 1), false, T.dim)
	else
		local cost = def.cost or 0
		if cash() >= cost then setBtnStyle(T.pink, ("UPGRADE   $%s"):format(fmt(cost)), true, T.text)
		else setBtnStyle(Color3.fromRGB(110, 40, 64), ("NEED $%s MORE"):format(fmt(cost - cash())), false, Color3.fromRGB(255, 170, 190)) end
	end
end

local function refreshRows()
	local kind, cur = state.kind, tierOf(state.kind)
	for t, r in pairs(rows[kind.id] or {}) do
		local def = Config[kind.id][t]
		if t < cur then
			r.pill.BackgroundColor3 = Color3.fromRGB(34, 80, 58); r.pillText.Text = "OWNED"; r.pillText.TextColor3 = T.green; r.base.Transparency = 0.15
			r.frame.BackgroundColor3 = T.row; r.outline.Color = Color3.fromRGB(44, 96, 70); r.outline.Transparency = 0.2
		elseif t == cur then
			r.pill.BackgroundColor3 = kind.color; r.pillText.Text = "EQUIPPED"; r.pillText.TextColor3 = T.dark; r.base.Transparency = 0
			r.frame.BackgroundColor3 = T.row; r.outline.Color = kind.color; r.outline.Transparency = 0
		elseif t == cur + 1 then
			r.pill.BackgroundColor3 = T.pink; r.pillText.Text = "$" .. fmt(def.cost or 0); r.pillText.TextColor3 = T.text; r.base.Transparency = 0
			r.frame.BackgroundColor3 = T.row; r.outline.Color = T.pink; r.outline.Transparency = 0
		else
			r.pill.BackgroundColor3 = T.locked; r.pillText.Text = "$" .. fmt(def.cost or 0); r.pillText.TextColor3 = T.dim; r.base.Transparency = 0.45
			r.frame.BackgroundColor3 = Color3.fromRGB(19, 22, 52); r.outline.Color = Color3.fromRGB(40, 46, 90); r.outline.Transparency = 0.4
		end
	end
	for _, tb in ipairs(tabs) do
		tb.count.Text = ("%d/%d"):format(tierOf(tb.kind), maxTier(tb.kind))
	end
end

local function updateHeader()
	statsLabel.Text = ('<font color="#46D6FF">SPD</font> %s   <font color="#60E878">JMP</font> %s'):format(fmt(stat("Speed")), fmt(stat("Jump")))
end

local function refresh(keepSelection)
	updateHeader()
	refreshRows()
	if not keepSelection then
		local cur = tierOf(state.kind)
		selectTier(math.min(cur + 1, maxTier(state.kind)), true)
	end
	updateButton()
end

---------------------------------------------------------------- rows (built lazily per kind)
local function buildRows(kind)
	if rows[kind.id] then return end
	rows[kind.id] = {}
	local holder = new("Frame", { Name = kind.id .. "List", Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Visible = false }, list)
	new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, holder)
	for t = 1, maxTier(kind) do
		local def = Config[kind.id][t]
		local row = new("TextButton", { LayoutOrder = t, Size = UDim2.new(1, 0, 0, 64), BackgroundColor3 = T.row, Text = "", AutoButtonColor = false }, holder)
		corner(row, 10)
		local outline = stroke(row, T.stroke, 1.5)
		local sel = new("UIStroke", { Color = T.text, Thickness = 1, Transparency = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, row)
		local vp = new("ViewportFrame", { Position = UDim2.fromOffset(8, 6), Size = UDim2.fromOffset(52, 52), BackgroundColor3 = T.view }, row)
		corner(vp, 8)
		setupViewport(vp)
		local info = fillViewport(vp, def.preview or (kind.model .. t))
		aim(vp, info, 0.7)
		local accent = def.accent and Color3.fromHex(def.accent) or kind.color
		local base = text(row, def.name, 15, XBOLD, T.text, UDim2.fromOffset(72, 9), UDim2.fromOffset(280, 20))
		text(row, ("+%s %s   +$%s / sec"):format(fmt(def[kind.gain] or 0), kind.unit, fmt(def.moneyGain or 0)), 11, MED, T.dim, UDim2.fromOffset(72, 31), UDim2.fromOffset(290, 14))
		text(row, ("TIER %d"):format(t), 10, BOLD, accent, UDim2.fromOffset(72, 46), UDim2.fromOffset(120, 12))
		local pill = new("Frame", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(94, 28), BackgroundColor3 = T.locked }, row)
		corner(pill, 8)
		local pillText = text(pill, "", 12, XBOLD, T.text, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), { TextXAlignment = Enum.TextXAlignment.Center })
		rows[kind.id][t] = { frame = row, outline = outline, sel = sel, pill = pill, pillText = pillText, base = base }
		row.MouseEnter:Connect(function() if state.kind == kind then tw(row, 0.12, { BackgroundColor3 = T.rowHover }) end end)
		row.MouseLeave:Connect(function() if state.kind == kind then refreshRows() end end)
		row.Activated:Connect(function()
			if state.kind ~= kind or state.switching then return end
			selectTier(t); updateButton()
		end)
	end
	holders[kind.id] = holder
end

---------------------------------------------------------------- tabs
local function styleTab(tb, selected, instant)
	local goal = {
		BackgroundColor3 = selected and tb.kind.color or T.dark,
	}
	local tcol = selected and T.dark or tb.kind.color
	if instant then
		for k, v in pairs(goal) do tb.btn[k] = v end
		tb.label.TextColor3 = tcol; tb.count.TextColor3 = tcol
	else
		tw(tb.btn, 0.18, goal); tw(tb.label, 0.18, { TextColor3 = tcol }); tw(tb.count, 0.18, { TextColor3 = tcol })
	end
end
for i, kind in ipairs(KINDS) do
	local btn = new("TextButton", { Position = UDim2.fromOffset((i - 1) * 196, 0), Size = UDim2.fromOffset(186, 40), BackgroundColor3 = T.dark, Text = "", AutoButtonColor = false }, tabBar)
	corner(btn, 10); stroke(btn, kind.color, 1.5)
	local label = text(btn, kind.label, 14, XBOLD, kind.color, UDim2.fromOffset(16, 0), UDim2.fromOffset(120, 40))
	local count = text(btn, "1/8", 12, BOLD, kind.color, UDim2.new(1, -62, 0, 0), UDim2.fromOffset(48, 40), { TextXAlignment = Enum.TextXAlignment.Right })
	tabs[i] = { kind = kind, btn = btn, label = label, count = count }
	btn.Activated:Connect(function()
		if state.kind == kind or state.switching or state.busy then return end
		state.switching = true
		tw(content, 0.12, { GroupTransparency = 1 }).Completed:Wait()
		if holders[state.kind.id] then holders[state.kind.id].Visible = false end
		state.kind = kind
		buildRows(kind)
		holders[kind.id].Visible = true
		list.CanvasPosition = Vector2.new(0, 0)
		for _, tb in ipairs(tabs) do styleTab(tb, tb.kind == kind) end
		refresh()
		content.Position = UDim2.fromOffset(24, 134)
		tw(content, 0.22, { GroupTransparency = 0, Position = UDim2.fromOffset(24, 124) }, Enum.EasingStyle.Quint)
		state.switching = false
	end)
end

---------------------------------------------------------------- feedback
local function toast(msg, color)
	local t = new("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, -6), Size = UDim2.fromOffset(250, 30), BackgroundColor3 = color, BackgroundTransparency = 1,
		Text = msg, FontFace = XBOLD, TextSize = 13, TextColor3 = T.dark, TextTransparency = 1, ZIndex = 20,
	}, card)
	corner(t, 8)
	tw(t, 0.22, { Position = UDim2.new(0.5, 0, 0, 38), BackgroundTransparency = 0, TextTransparency = 0 }, Enum.EasingStyle.Quint)
	task.delay(1.8, function()
	
-- [SCRIPT TRUNCATED]]]

=== SCRIPT: StarterPlayer/StarterPlayerScripts/IntroCutsceneClient (LocalScript) ===
[=[--[[
  StarterPlayer.StarterPlayerScripts.IntroCutsceneClient   (LocalScript)
  Plays the intro cutscene on the player's own device:
    shots (drone sweeps + punchy cuts)  ->  dive into a random monster's eyes  ->  its point of view  ->  swoop down to the player
  Everything you may want to tune is in ReplicatedStorage.IntroCutsceneConfig.
  To replay it while testing (server-side command bar in Play mode):
    for _, p in game.Players:GetPlayers() do p:SetAttribute("ReplayIntro", true) end
