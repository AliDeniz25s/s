local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local player = Players.LocalPlayer
local Config = require(RS:WaitForChild("TrailConfig"))
local fn = RS:WaitForChild("TrailShopFn")
local openRemote = RS:WaitForChild("TrailShopOpen")
local function fmt(n)
	local s = tostring(math.floor(n))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (out:gsub("^,", ""))
end
local function multText(m)
	return "x" .. tostring(math.floor(m * 100 + 0.5) / 100)
end
local gui = Instance.new("ScreenGui")
gui.Name = "TrailShopGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 50
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")
local dim = Instance.new("TextButton")
dim.Size = UDim2.fromScale(1, 1)
dim.BackgroundColor3 = Color3.new(0, 0, 0)
dim.BackgroundTransparency = 0.45
dim.Text = ""
dim.AutoButtonColor = false
dim.Parent = gui
local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.fromScale(0.64, 0.78)
panel.BackgroundColor3 = Color3.fromRGB(14, 16, 28)
panel.BorderSizePixel = 0
panel.Parent = gui
Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 18)
local limit = Instance.new("UISizeConstraint", panel)
limit.MinSize = Vector2.new(520, 380)
limit.MaxSize = Vector2.new(900, 600)
local stroke = Instance.new("UIStroke", panel)
stroke.Color = Color3.fromRGB(0, 225, 255)
stroke.Thickness = 2.5
local scale = Instance.new("UIScale", panel)
local grad = Instance.new("UIGradient", panel)
grad.Rotation = 90
grad.Color = ColorSequence.new(Color3.fromRGB(24, 20, 48), Color3.fromRGB(10, 14, 24))
local function text(parent, props)
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Font = props.font or Enum.Font.GothamBold
	t.TextScaled = props.scaled ~= false
	t.TextSize = props.size or 18
	t.TextColor3 = props.color or Color3.new(1, 1, 1)
	t.Text = props.text or ""
	t.Position = props.pos or UDim2.new()
	t.Size = props.sz or UDim2.fromScale(1, 1)
	t.TextXAlignment = props.align or Enum.TextXAlignment.Center
	t.Parent = parent
	return t
end
local title = text(panel, { text = "TRAIL SHOP", font = Enum.Font.GothamBlack, color = Color3.fromRGB(0, 235, 255), pos = UDim2.new(0, 24, 0, 12), sz = UDim2.new(0.5, 0, 0, 40), align = Enum.TextXAlignment.Left })
text(panel, { text = "Trails multiply the speed and jump you gain from treadmills and trampolines", font = Enum.Font.GothamMedium, color = Color3.fromRGB(170, 180, 210), pos = UDim2.new(0, 24, 0, 54), sz = UDim2.new(0.62, 0, 0, 20), align = Enum.TextXAlignment.Left })
local pill = Instance.new("Frame")
pill.AnchorPoint = Vector2.new(1, 0)
pill.Position = UDim2.new(1, -70, 0, 16)
pill.Size = UDim2.fromOffset(170, 40)
pill.BackgroundColor3 = Color3.fromRGB(20, 40, 28)
pill.Parent = panel
Instance.new("UICorner", pill).CornerRadius = UDim.new(1, 0)
local ps = Instance.new("UIStroke", pill)
ps.Color = Color3.fromRGB(90, 255, 140)
ps.Thickness = 1.5
local moneyLabel = text(pill, { text = "$0", font = Enum.Font.GothamBlack, color = Color3.fromRGB(120, 255, 160), pos = UDim2.fromOffset(10, 4), sz = UDim2.new(1, -20, 1, -8) })
local close = Instance.new("TextButton")
close.AnchorPoint = Vector2.new(1, 0)
close.Position = UDim2.new(1, -16, 0, 16)
close.Size = UDim2.fromOffset(44, 40)
close.BackgroundColor3 = Color3.fromRGB(235, 70, 90)
close.Font = Enum.Font.GothamBlack
close.TextSize = 22
close.TextColor3 = Color3.new(1, 1, 1)
close.Text = "X"
close.Parent = panel
Instance.new("UICorner", close).CornerRadius = UDim.new(0, 10)
local list = Instance.new("ScrollingFrame")
list.Position = UDim2.new(0, 16, 0, 88)
list.Size = UDim2.new(1, -32, 1, -140)
list.BackgroundTransparency = 1
list.BorderSizePixel = 0
list.ScrollBarThickness = 6
list.CanvasSize = UDim2.new()
list.AutomaticCanvasSize = Enum.AutomaticSize.Y
list.Parent = panel
local gl = Instance.new("UIGridLayout", list)
gl.CellSize = UDim2.fromOffset(188, 214)
gl.CellPadding = UDim2.fromOffset(12, 12)
gl.HorizontalAlignment = Enum.HorizontalAlignment.Center
gl.SortOrder = Enum.SortOrder.LayoutOrder
local lp = Instance.new("UIPadding", list)
lp.PaddingTop = UDim.new(0, 4)
lp.PaddingBottom = UDim.new(0, 8)
local msg = text(panel, { text = "", font = Enum.Font.GothamBold, color = Color3.fromRGB(255, 220, 120), pos = UDim2.new(0, 24, 1, -42), sz = UDim2.new(1, -48, 0, 30) })
local current = { owned = {}, equipped = "", money = 0 }
local cards = {}
local function flash(t, good)
	msg.Text = t
	msg.TextColor3 = good and Color3.fromRGB(120, 255, 160) or Color3.fromRGB(255, 130, 130)
	local stamp = os.clock()
	msg:SetAttribute("Stamp", stamp)
	task.delay(3, function()
		if msg:GetAttribute("Stamp") == stamp then
			msg.Text = ""
		end
	end)
end
local function refresh()
	local m = player:GetAttribute("Money")
	current.money = typeof(m) == "number" and m or current.money
	moneyLabel.Text = "$" .. fmt(current.money)
	for _, c in pairs(cards) do
		local t = c.trail
		local owned = current.owned[t.Id]
		local equipped = current.equipped == t.Id
		if equipped then
			c.button.Text = "EQUIPPED"
			c.button.BackgroundColor3 = Color3.fromRGB(40, 150, 90)
			c.stroke.Color = Color3.fromRGB(110, 255, 160)
			c.stroke.Thickness = 3
		elseif owned then
			c.button.Text = "EQUIP"
			c.button.BackgroundColor3 = Color3.fromRGB(50, 120, 235)
			c.stroke.Color = t.Colors[1]
			c.stroke.Thickness = 1.5
		else
			local can = current.money >= t.Price
			c.button.Text = can and ("BUY  $" .. fmt(t.Price)) or ("$" .. fmt(t.Price))
			c.button.BackgroundColor3 = can and Color3.fromRGB(235, 160, 40) or Color3.fromRGB(70, 74, 92)
			c.stroke.Color = Color3.fromRGB(60, 66, 92)
			c.stroke.Thickness = 1.5
		end
	end
end
local busy = false
local function request(action, id)
	if busy then
		return
	end
	busy = true
	local ok, res = pcall(function()
		return fn:InvokeServer(action, id)
	end)
	busy = false
	if ok and typeof(res) == "table" then
		if res.state then
			current = res.state
		end
		if res.msg then
			flash(res.msg, res.ok)
		end
	else
		flash("Could not reach the shop, try again", false)
	end
	refresh()
end
for i, t in ipairs(Config.Trails) do
	local card = Instance.new("Frame")
	card.LayoutOrder = i
	card.BackgroundColor3 = Color3.fromRGB(22, 25, 42)
	card.Parent = list
	Instance.new("UICorner", card).CornerRadius = UDim.new(0, 14)
	local st = Instance.new("UIStroke", card)
	st.Thickness = 1.5
	local prev = Instance.new("Frame")
	prev.Position = UDim2.fromOffset(10, 10)
	prev.Size = UDim2.new(1, -20, 0, 70)
	prev.BackgroundColor3 = Color3.new(1, 1, 1)
	prev.Parent = card
	Instance.new("UICorner", prev).CornerRadius = UDim.new(0, 10)
	local pts = {}
	local n = #t.Colors
	if n == 1 then
		pts = { ColorSequenceKeypoint.new(0, t.Colors[1]), ColorSequenceKeypoint.new(1, t.Colors[1]) }
	else
		for k, c in ipairs(t.Colors) do
			table.insert(pts, ColorSequenceKeypoint.new((k - 1) / (n - 1), c))
		end
	end
	local g = Instance.new("UIGradient", prev)
	g.Color = ColorSequence.new(pts)
	g.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 0.75) })
	text(card, { text = t.Name, font = Enum.Font.GothamBlack, color = Color3.new(1, 1, 1), pos = UDim2.fromOffset(10, 86), sz = UDim2.new(1, -20, 0, 26) })
	text(card, { text = multText(t.Mult) .. " speed & jump gain", font = Enum.Font.GothamMedium, color = t.Colors[1], pos = UDim2.fromOffset(10, 114), sz = UDim2.new(1, -20, 0, 20) })
	local btn = Instance.new("TextButton")
	btn.Position = UDim2.new(0, 10, 1, -54)
	btn.Size = UDim2.new(1, -20, 0, 42)
	btn.Font = Enum.Font.GothamBlack
	btn.TextSize = 17
	btn.TextColor3 = Color3.new(1, 1, 1)
	btn.Text = ""
	btn.Parent = card
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 10)
	cards[t.Id] = { trail = t, button = btn, stroke = st }
	btn.Activated:Connect(function()
		if current.equipped == t.Id then
			request("Unequip")
		elseif current.owned[t.Id] then
			request("Equip", t.Id)
		else
			request("Buy", t.Id)
		end
	end)
end
local function hide()
	gui.Enabled = false
end
close.Activated:Connect(hide)
dim.Activated:Connect(hide)
local function show()
	gui.Enabled = true
	scale.Scale = 0.88
	TweenService:Create(scale, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	task.spawn(function()
		request("State")
	end)
end
openRemote.OnClientEvent:Connect(show)
player:GetAttributeChangedSignal("Money"):Connect(function()
	if gui.Enabled then
		refresh()
	end
end)
refresh()
