-- StarterPlayerScripts.StationUpgradeClient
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
