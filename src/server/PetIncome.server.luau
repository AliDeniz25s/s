--!nonstrict
-- ServerScriptService.PetIncome: Pays ONLY Money on a timer (never Speed or Jump)

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local Workspace = game:GetService("Workspace")

local PAY_INTERVAL = 2
local DEFAULT_MONEY_PER_TICK = 5

local function getPos(inst: Instance): Vector3?
	if inst:IsA("Model") then
		return inst:GetPivot().Position
	elseif inst:IsA("BasePart") then
		return inst.Position
	end
	return nil
end

local function payMoneyOnly(plr: Player, amount: number)
	if amount <= 0 then return end
	local safeAmount = math.floor(amount)

	-- Update leaderstats.Money directly so Speed and Jump are never modified
	local ls = plr:FindFirstChild("leaderstats")
	local moneyVal = ls and ls:FindFirstChild("Money")
	if moneyVal and (moneyVal:IsA("NumberValue") or moneyVal:IsA("IntValue")) then
		moneyVal.Value += safeAmount
		plr:SetAttribute("Money", moneyVal.Value)
		return
	end

	-- Fallback if _G.Add is available and statName is explicitly "Money"
	if typeof(_G.Add) == "function" then
		pcall(function()
			_G.Add(plr, "Money", safeAmount)
		end)
	end
end

local function spawnMoneyPopup(pos: Vector3, amount: number)
	local part = Instance.new("Part")
	part.Name = "PetCashPopup"
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Transparency = 1
	part.Size = Vector3.new(0.5, 0.5, 0.5)
	part.Position = pos + Vector3.new(0, 3, 0)
	part.Parent = Workspace

	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(120, 36)
	bb.StudsOffset = Vector3.new(0, 1.5, 0)
	bb.AlwaysOnTop = true
	bb.Parent = part

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBlack
	lbl.TextScaled = true
	lbl.TextColor3 = Color3.fromRGB(120, 255, 140)
	lbl.TextStrokeTransparency = 0.2
	lbl.Text = "+$" .. tostring(amount)
	lbl.Parent = bb

	TweenService:Create(part, TweenInfo.new(1.1), { Position = part.Position + Vector3.new(0, 3.5, 0) }):Play()
	Debris:AddItem(part, 1.2)
end

task.spawn(function()
	while true do
		task.wait(PAY_INTERVAL)
		for _, plr in ipairs(Players:GetPlayers()) do
			local totalMoney = 0
			local samplePos: Vector3? = nil
			for _, desc in ipairs(Workspace:GetDescendants()) do
				if (desc:IsA("Model") or desc:IsA("BasePart"))
					and desc:GetAttribute("IsPet") == true
					and desc:GetAttribute("OwnerUserId") == plr.UserId then
					local pos = getPos(desc)
					if pos and pos.Y > -50 then
						local petPay = tonumber(desc:GetAttribute("IncomePerTick"))
							or tonumber(desc:GetAttribute("MoneyPerTick"))
							or DEFAULT_MONEY_PER_TICK
						totalMoney += math.max(0, math.floor(petPay))
						samplePos = samplePos or pos
					end
				end
			end
			if totalMoney > 0 then
				payMoneyOnly(plr, totalMoney)
				if samplePos then
					spawnMoneyPopup(samplePos, totalMoney)
				end
			end
		end
	end
end)
