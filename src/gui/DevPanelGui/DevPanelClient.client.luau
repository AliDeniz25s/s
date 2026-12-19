-- DevPanelGui.DevPanelClient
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
