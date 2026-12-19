local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local MAX = 10
local cfgOk, Config = pcall(function() return require(RS:WaitForChild("GameConfig", 15)) end)
local EGGS = (cfgOk and type(Config) == "table" and Config.Eggs) or {}
local function remote(name)
	local r = RS:FindFirstChild(name)
	if not r then
		r = Instance.new("RemoteEvent")
		r.Name = name
		r.Parent = RS
	end
	return r
end
local selectRemote = remote("SelectCarriedEgg")
local noticeRemote = remote("EggInventoryNotice")
local inv = {}
local function sync(plr, st)
	st.sel = math.clamp(st.sel, 1, math.max(1, #st.list))
	plr:SetAttribute("CarriedEggs", table.concat(st.list, ","))
	plr:SetAttribute("CarriedEggCount", #st.list)
	plr:SetAttribute("CarriedEggSel", (#st.list > 0) and st.sel or 0)
	plr:SetAttribute("CarriedEgg", st.list[st.sel] or "")
end
local function state(plr)
	local st = inv[plr]
	if not st then
		st = { list = {}, sel = 1 }
		inv[plr] = st
		sync(plr, st)
	end
	return st
end
local function onPlayer(plr)
	local st = state(plr)
	plr:GetAttributeChangedSignal("CarriedEgg"):Connect(function()
		local s = inv[plr]
		if not s then return end
		local v = plr:GetAttribute("CarriedEgg")
		local exp = s.list[s.sel] or ""
		if v == exp then return end
		if v == "" then
			table.remove(s.list, s.sel)
			s.sel = math.min(s.sel, #s.list)
		elseif EGGS[v] and #s.list < MAX then
			table.insert(s.list, v)
			s.sel = #s.list
		end
		sync(plr, s)
	end)
	plr.CharacterAdded:Connect(function()
		local s = inv[plr]
		if s then
			s.list = {}
			s.sel = 1
			sync(plr, s)
		end
	end)
end
Players.PlayerAdded:Connect(onPlayer)
for _, p in ipairs(Players:GetPlayers()) do onPlayer(p) end
Players.PlayerRemoving:Connect(function(plr) inv[plr] = nil end)
selectRemote.OnServerEvent:Connect(function(plr, idx)
	local st = inv[plr]
	if not st or typeof(idx) ~= "number" then return end
	idx = math.floor(idx)
	if idx >= 1 and idx <= #st.list and idx ~= st.sel then
		st.sel = idx
		sync(plr, st)
	end
end)
local function give(plr, eggId)
	if typeof(eggId) ~= "string" or not EGGS[eggId] then return false end
	local st = state(plr)
	if #st.list >= MAX then
		noticeRemote:FireClient(plr, "Inventory full (" .. MAX .. "/" .. MAX .. ") - place an egg in your base first")
		return false
	end
	table.insert(st.list, eggId)
	st.sel = #st.list
	sync(plr, st)
	return true
end
local function clear(plr, eggId)
	local st = inv[plr]
	if not st or #st.list == 0 then return end
	local at = st.sel
	if typeof(eggId) == "string" and eggId ~= "" then
		at = table.find(st.list, eggId) or at
	end
	table.remove(st.list, at)
	st.sel = math.min(st.sel, #st.list)
	sync(plr, st)
end
task.spawn(function()
	local waited = 0
	while typeof(_G.GiveCarriedEgg) ~= "function" and waited < 60 do
		task.wait(0.25)
		waited += 0.25
	end
	_G.GiveCarriedEgg = give
	_G.ClearCarriedEgg = clear
	_G.GetCarriedEggs = function(plr)
		local st = inv[plr]
		return st and table.clone(st.list) or {}
	end
	print("[EggInventory] ready (max " .. MAX .. " eggs per player)")
end)
