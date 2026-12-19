-- StarterGui.SpeedJumpShopGui.ShopClientController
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
