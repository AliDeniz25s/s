local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local player = Players.LocalPlayer
local placeRemote = ReplicatedStorage:WaitForChild("PlaceCarriedEgg")
local selectRemote = ReplicatedStorage:WaitForChild("SelectCarriedEgg")
local noticeRemote = ReplicatedStorage:WaitForChild("EggInventoryNotice")
local MAX = 10
local EGG_CFG = {}
local cfgModule = ReplicatedStorage:FindFirstChild("GameConfig", true)
if cfgModule and cfgModule:IsA("ModuleScript") then
	local ok, cfg = pcall(require, cfgModule)
	if ok and type(cfg) == "table" and cfg.Eggs then EGG_CFG = cfg.Eggs end
end
local gui = Instance.new("ScreenGui")
gui.Name = "EggInventory"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")
local bar = Instance.new("Frame")
bar.AnchorPoint = Vector2.new(0.5, 1)
bar.Position = UDim2.new(0.5, 0, 1, -90)
bar.Size = UDim2.fromOffset(MAX * 60, 64)
bar.BackgroundTransparency = 1
bar.Parent = gui
local layout = Instance.new("UIListLayout")
layout.FillDirection = Enum.FillDirection.Horizontal
layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
layout.Padding = UDim.new(0, 4)
layout.Parent = bar
local slots = {}
local KEYS = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "0" }
for i = 1, MAX do
	local slot = Instance.new("TextButton")
	slot.LayoutOrder = i
	slot.Size = UDim2.fromOffset(56, 64)
	slot.BackgroundColor3 = Color3.fromRGB(30, 34, 44)
	slot.AutoButtonColor = false
	slot.Text = ""
	slot.Parent = bar
	Instance.new("UICorner", slot).CornerRadius = UDim.new(0, 10)
	local stroke = Instance.new("UIStroke", slot)
	stroke.Thickness = 2
	local icon = Instance.new("Frame")
	icon.Size = UDim2.fromOffset(24, 30)
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.new(0.5, 0, 0.42, 0)
	icon.BorderSizePixel = 0
	icon.Parent = slot
	Instance.new("UICorner", icon).CornerRadius = UDim.new(0.45, 0)
	local key = Instance.new("TextLabel")
	key.Size = UDim2.fromOffset(16, 16)
	key.Position = UDim2.fromOffset(4, 1)
	key.BackgroundTransparency = 1
	key.Font = Enum.Font.GothamBold
	key.TextSize = 12
	key.TextColor3 = Color3.fromRGB(200, 205, 215)
	key.Text = KEYS[i]
	key.Parent = slot
	local nm = Instance.new("TextLabel")
	nm.Size = UDim2.new(1, -4, 0, 14)
	nm.Position = UDim2.new(0, 2, 1, -16)
	nm.BackgroundTransparency = 1
	nm.Font = Enum.Font.GothamBold
	nm.TextSize = 9
	nm.TextScaled = false
	nm.TextTruncate = Enum.TextTruncate.AtEnd
	nm.TextColor3 = Color3.new(1, 1, 1)
	nm.Parent = slot
	slots[i] = { btn = slot, stroke = stroke, icon = icon, name = nm }
	slot.Activated:Connect(function()
		local list = string.split(player:GetAttribute("CarriedEggs") or "", ",")
		if list[1] == "" or i > #list then return end
		if i == (player:GetAttribute("CarriedEggSel") or 0) then
			placeRemote:FireServer()
		else
			selectRemote:FireServer(i)
		end
	end)
end
local counter = Instance.new("TextLabel")
counter.AnchorPoint = Vector2.new(0.5, 1)
counter.Size = UDim2.fromOffset(300, 18)
counter.Position = UDim2.new(0.5, 0, 1, -158)
counter.BackgroundTransparency = 1
counter.Font = Enum.Font.GothamBold
counter.TextSize = 14
counter.TextColor3 = Color3.fromRGB(255, 225, 120)
counter.TextStrokeTransparency = 0.5
counter.Parent = gui
local hint = Instance.new("TextLabel")
hint.AnchorPoint = Vector2.new(0.5, 1)
hint.Size = UDim2.fromOffset(420, 16)
hint.Position = UDim2.new(0.5, 0, 1, -176)
hint.BackgroundTransparency = 1
hint.Font = Enum.Font.GothamMedium
hint.TextSize = 12
hint.TextColor3 = Color3.fromRGB(230, 235, 245)
hint.TextStrokeTransparency = 0.5
hint.Text = "1-0 switch egg   -   F or click the selected egg to place it in your base"
hint.Parent = gui
local notice = Instance.new("TextLabel")
notice.AnchorPoint = Vector2.new(0.5, 0)
notice.Size = UDim2.fromOffset(420, 30)
notice.Position = UDim2.new(0.5, 0, 0, 90)
notice.BackgroundColor3 = Color3.fromRGB(190, 50, 50)
notice.BackgroundTransparency = 1
notice.TextTransparency = 1
notice.Font = Enum.Font.GothamBold
notice.TextSize = 15
notice.TextColor3 = Color3.new(1, 1, 1)
notice.Parent = gui
Instance.new("UICorner", notice).CornerRadius = UDim.new(0, 8)
local noticeId = 0
noticeRemote.OnClientEvent:Connect(function(msg)
	noticeId += 1
	local mine = noticeId
	notice.Text = tostring(msg)
	notice.BackgroundTransparency = 0.15
	notice.TextTransparency = 0
	task.delay(2.5, function()
		if noticeId == mine then
			TweenService:Create(notice, TweenInfo.new(0.4), { BackgroundTransparency = 1, TextTransparency = 1 }):Play()
		end
	end)
end)
local function update()
	local raw = player:GetAttribute("CarriedEggs")
	local list = (typeof(raw) == "string" and raw ~= "") and string.split(raw, ",") or {}
	local sel = player:GetAttribute("CarriedEggSel") or 0
	bar.Visible = #list > 0
	hint.Visible = #list > 0
	counter.Visible = #list > 0
	counter.Text = "Eggs " .. #list .. "/" .. MAX
	for i = 1, MAX do
		local s = slots[i]
		local id = list[i]
		s.icon.Visible = id ~= nil
		s.name.Text = id and ((EGG_CFG[id] and EGG_CFG[id].Name) or "Egg") or ""
		s.btn.BackgroundTransparency = id and 0 or 0.6
		if id then
			s.icon.BackgroundColor3 = (EGG_CFG[id] and EGG_CFG[id].Color) or Color3.fromRGB(250, 240, 215)
		end
		s.stroke.Color = (id and i == sel) and Color3.fromRGB(255, 210, 90) or Color3.fromRGB(90, 100, 120)
		s.stroke.Thickness = (id and i == sel) and 3 or 2
	end
end
local keyIndex = {
	[Enum.KeyCode.One] = 1, [Enum.KeyCode.Two] = 2, [Enum.KeyCode.Three] = 3, [Enum.KeyCode.Four] = 4, [Enum.KeyCode.Five] = 5,
	[Enum.KeyCode.Six] = 6, [Enum.KeyCode.Seven] = 7, [Enum.KeyCode.Eight] = 8, [Enum.KeyCode.Nine] = 9, [Enum.KeyCode.Zero] = 10,
}
UserInputService.InputBegan:Connect(function(input, processed)
	if processed then return end
	local count = player:GetAttribute("CarriedEggCount") or 0
	if count <= 0 then return end
	local idx = keyIndex[input.KeyCode]
	if idx then
		if idx <= count then selectRemote:FireServer(idx) end
	elseif input.KeyCode == Enum.KeyCode.F then
		placeRemote:FireServer()
	end
end)
player:GetAttributeChangedSignal("CarriedEggs"):Connect(update)
player:GetAttributeChangedSignal("CarriedEggSel"):Connect(update)
update()
