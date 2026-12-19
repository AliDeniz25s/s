local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local DSS = game:GetService("DataStoreService")
local CS = game:GetService("CollectionService")
local Config = require(RS:WaitForChild("TrailConfig"))
local byId = {}
for i, t in ipairs(Config.Trails) do
	t.Index = i
	byId[t.Id] = t
end
local function getObj(class, name)
	local o = RS:FindFirstChild(name)
	if o and not o:IsA(class) then
		o:Destroy()
		o = nil
	end
	if not o then
		o = Instance.new(class)
		o.Name = name
		o.Parent = RS
	end
	return o
end
local fn = getObj("RemoteFunction", "TrailShopFn")
local openRemote = getObj("RemoteEvent", "TrailShopOpen")
local store
pcall(function()
	store = DSS:GetDataStore("TrailShop_v1")
end)
local data = {} -- [Player] = { owned = {[id]=true}, equipped = id or nil }
local loaded = {}
local pending = 0
local lastCall = {}
local warned = false
local function money(plr)
	local m = plr:GetAttribute("Money")
	return typeof(m) == "number" and m or 0
end
local function spend(plr, amount)
	if typeof(_G.AddPlayerMoney) == "function" then
		_G.AddPlayerMoney(plr, -amount)
	else
		plr:SetAttribute("Money", money(plr) - amount)
	end
end
local function buildVisual(plr)
	local char = plr.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then
		return
	end
	for _, n in ipairs({ "ShopTrailA0", "ShopTrailA1", "ShopTrail", "ShopTrailFx" }) do
		local o = hrp:FindFirstChild(n)
		if o then
			o:Destroy()
		end
	end
	local d = data[plr]
	local t = d and d.equipped and byId[d.equipped]
	if not t then
		return
	end
	local a0 = Instance.new("Attachment")
	a0.Name = "ShopTrailA0"
	a0.Position = Vector3.new(0, 0.9, 0)
	a0.Parent = hrp
	local a1 = Instance.new("Attachment")
	a1.Name = "ShopTrailA1"
	a1.Position = Vector3.new(0, -0.9, 0)
	a1.Parent = hrp
	local pts = {}
	local n = #t.Colors
	if n == 1 then
		table.insert(pts, ColorSequenceKeypoint.new(0, t.Colors[1]))
		table.insert(pts, ColorSequenceKeypoint.new(1, t.Colors[1]))
	else
		for i, c in ipairs(t.Colors) do
			table.insert(pts, ColorSequenceKeypoint.new((i - 1) / (n - 1), c))
		end
	end
	local seq = ColorSequence.new(pts)
	local tr = Instance.new("Trail")
	tr.Name = "ShopTrail"
	tr.Attachment0 = a0
	tr.Attachment1 = a1
	tr.Color = seq
	tr.Lifetime = 0.6 + 0.05 * t.Index
	tr.LightEmission = 1
	tr.MinLength = 0.05
	tr.FaceCamera = true
	tr.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.05), NumberSequenceKeypoint.new(1, 1) })
	tr.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.15) })
	tr.Parent = hrp
	if t.Index >= 5 then
		local pe = Instance.new("ParticleEmitter")
		pe.Name = "ShopTrailFx"
		pe.Color = seq
		pe.Rate = 12 + t.Index * 4
		pe.Lifetime = NumberRange.new(0.6, 1.1)
		pe.Speed = NumberRange.new(1, 3)
		pe.SpreadAngle = Vector2.new(180, 180)
		pe.LightEmission = 1
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 0) })
		pe.Parent = hrp
	end
end
local function applyAttrs(plr)
	local d = data[plr]
	local t = d and d.equipped and byId[d.equipped]
	plr:SetAttribute("TrailId", t and t.Id or "")
	plr:SetAttribute("TrailSpeedMult", t and t.Mult or 1)
	plr:SetAttribute("TrailJumpMult", t and t.Mult or 1)
	buildVisual(plr)
end
local function save(plr)
	local d = data[plr]
	if not store or not d or not loaded[plr] then
		return
	end
	local list = {}
	for id in pairs(d.owned) do
		table.insert(list, id)
	end
	local payload = { owned = list, equipped = d.equipped }
	pending += 1
	for attempt = 1, 4 do
		local ok, err = pcall(function()
			store:SetAsync("T_" .. plr.UserId, payload)
		end)
		if ok then
			break
		end
		if not warned then
			warned = true
			warn("[TrailShop] save failed: " .. tostring(err) .. "  (in Studio: publish the place and enable Studio Access to API Services)")
		end
		task.wait(attempt)
	end
	pending -= 1
end
local function load(plr)
	data[plr] = { owned = {}, equipped = nil }
	if store then
		local ok, saved
		for attempt = 1, 4 do
			ok, saved = pcall(function()
				return store:GetAsync("T_" .. plr.UserId)
			end)
			if ok then
				break
			end
			task.wait(attempt)
		end
		if ok then
			if typeof(saved) == "table" then
				for _, id in ipairs(saved.owned or {}) do
					if byId[id] then
						data[plr].owned[id] = true
					end
				end
				if typeof(saved.equipped) == "string" and data[plr].owned[saved.equipped] then
					data[plr].equipped = saved.equipped
				end
			end
			loaded[plr] = true
		else
			warn("[TrailShop] could not read the save for " .. plr.Name .. ", trails will not be saved this session")
		end
	end
	if plr.Parent then
		applyAttrs(plr)
	end
end
local function state(plr)
	local d = data[plr]
	local owned = {}
	if d then
		for id in pairs(d.owned) do
			owned[id] = true
		end
	end
	return { owned = owned, equipped = d and d.equipped or "", money = money(plr) }
end
fn.OnServerInvoke = function(plr, action, id)
	local now = os.clock()
	if now - (lastCall[plr] or 0) < 0.15 then
		return { ok = false, msg = "Slow down", state = state(plr) }
	end
	lastCall[plr] = now
	local d = data[plr]
	if not d then
		return { ok = false, msg = "Loading, try again in a second", state = state(plr) }
	end
	if action == "State" then
		return { ok = true, state = state(plr) }
	end
	if action == "Unequip" then
		d.equipped = nil
		applyAttrs(plr)
		task.spawn(save, plr)
		return { ok = true, msg = "Trail removed", state = state(plr) }
	end
	if typeof(id) ~= "string" or not byId[id] then
		return { ok = false, msg = "Unknown trail", state = state(plr) }
	end
	local t = byId[id]
	if action == "Buy" then
		if d.owned[id] then
			return { ok = false, msg = "You already own this trail", state = state(plr) }
		end
		if money(plr) < t.Price then
			return { ok = false, msg = "Not enough money", state = state(plr) }
		end
		spend(plr, t.Price)
		d.owned[id] = true
		d.equipped = id
		applyAttrs(plr)
		task.spawn(save, plr)
		return { ok = true, msg = t.Name .. " bought and equipped!", state = state(plr) }
	elseif action == "Equip" then
		if not d.owned[id] then
			return { ok = false, msg = "You do not own this trail", state = state(plr) }
		end
		d.equipped = id
		applyAttrs(plr)
		task.spawn(save, plr)
		return { ok = true, msg = t.Name .. " equipped", state = state(plr) }
	end
	return { ok = false, msg = "Unknown request", state = state(plr) }
end
local hooked = {}
local function hookPrompt(p)
	if hooked[p] or not p:IsA("ProximityPrompt") then
		return
	end
	hooked[p] = true
	p.Triggered:Connect(function(plr)
		openRemote:FireClient(plr)
	end)
end
for _, p in ipairs(CS:GetTagged("TrailShopPrompt")) do
	hookPrompt(p)
end
CS:GetInstanceAddedSignal("TrailShopPrompt"):Connect(hookPrompt)
local function watch(plr)
	plr:SetAttribute("TrailId", "")
	plr:SetAttribute("TrailSpeedMult", 1)
	plr:SetAttribute("TrailJumpMult", 1)
	plr.CharacterAdded:Connect(function(char)
		char:WaitForChild("HumanoidRootPart", 10)
		task.wait(0.3)
		buildVisual(plr)
	end)
	task.spawn(load, plr)
end
Players.PlayerAdded:Connect(watch)
for _, p in ipairs(Players:GetPlayers()) do
	watch(p)
end
Players.PlayerRemoving:Connect(function(plr)
	task.spawn(save, plr)
	task.delay(5, function()
		data[plr] = nil
		loaded[plr] = nil
		lastCall[plr] = nil
	end)
end)
game:BindToClose(function()
	for _, p in ipairs(Players:GetPlayers()) do
		task.spawn(save, p)
	end
	task.wait(0.5)
	local t = 0
	while pending > 0 and t < 25 do
		task.wait(0.25)
		t += 0.25
	end
end)
print("[TrailShop] ready")
