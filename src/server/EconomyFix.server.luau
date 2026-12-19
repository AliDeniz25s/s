local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local START_MONEY = 250
local SHOP_PATCHED = false -- set by the command-bar fix
local store
pcall(function()
	store = DataStoreService:GetDataStore("StuddedMoney_v1")
end)
local canSave = {}
local function syncLeaderstat(plr)
	local ls = plr:FindFirstChild("leaderstats")
	local v = ls and ls:FindFirstChild("Money")
	local m = plr:GetAttribute("Money")
	if v and v:IsA("NumberValue") and typeof(m) == "number" then
		v.Value = m
	end
end
_G.AddPlayerMoney = function(plr, amount)
	amount = tonumber(amount) or 0
	if amount == 0 or not plr or not plr.Parent then
		return 0
	end
	local cur = plr:GetAttribute("Money")
	if typeof(cur) ~= "number" then
		cur = START_MONEY
	end
	if SHOP_PATCHED then
		plr:SetAttribute("MoneyPending", (plr:GetAttribute("MoneyPending") or 0) + amount)
	end
	plr:SetAttribute("Money", cur + amount)
	return amount
end
local function key(plr)
	return "Money_" .. plr.UserId
end
local function save(plr)
	if not store or not canSave[plr] then
		return
	end
	local amount = plr:GetAttribute("Money")
	if typeof(amount) ~= "number" then
		return
	end
	for i = 1, 3 do
		local ok = pcall(function()
			store:SetAsync(key(plr), amount)
		end)
		if ok then
			return
		end
		task.wait(i)
	end
end
local function onPlayer(plr)
	plr:GetAttributeChangedSignal("Money"):Connect(function()
		syncLeaderstat(plr)
	end)
	task.spawn(function()
		plr:WaitForChild("leaderstats", 20)
		local loadedOk, saved = false, nil
		if store then
			for i = 1, 3 do
				local ok, data = pcall(function()
					return store:GetAsync(key(plr))
				end)
				if ok then
					loadedOk, saved = true, data
					break
				end
				task.wait(i)
			end
		end
		if typeof(saved) == "number" then
			local cur = plr:GetAttribute("Money")
			if typeof(cur) == "number" and SHOP_PATCHED then
				plr:SetAttribute("MoneyPending", (plr:GetAttribute("MoneyPending") or 0) + (saved - cur))
			end
			plr:SetAttribute("Money", saved)
		elseif typeof(plr:GetAttribute("Money")) ~= "number" then
			plr:SetAttribute("Money", START_MONEY)
		end
		syncLeaderstat(plr)
		canSave[plr] = loadedOk -- never save over real data if the load failed
	end)
end
Players.PlayerAdded:Connect(onPlayer)
for _, p in ipairs(Players:GetPlayers()) do
	onPlayer(p)
end
Players.PlayerRemoving:Connect(function(plr)
	save(plr)
	canSave[plr] = nil
end)
game:BindToClose(function()
	for _, p in ipairs(Players:GetPlayers()) do
		task.spawn(save, p)
	end
	task.wait(2)
end)
task.spawn(function()
	while true do
		task.wait(90)
		for _, p in ipairs(Players:GetPlayers()) do
			task.spawn(save, p)
		end
	end
end)
