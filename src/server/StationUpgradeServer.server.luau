-- ServerScriptService.StationUpgradeServer
-- Handles "upgrade my station" requests from the workshop GUI. Stations are upgraded ONE tier at a time, each kind on its own:
-- the client only says which kind (Treadmill / Trampoline); the tier, the price and the cash check are all decided here.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local Config = require(RS:WaitForChild("StationTierConfig"))

---------------------------------------------------------------- SETTINGS
local MAX_DISTANCE = 45        -- how close you must be to a workshop (tag "StationUpgradeShop") to buy
local LOAD_GRACE = 6           -- seconds after joining before purchases are accepted (lets saved tiers load first)
----------------------------------------------------------------------

local remote = RS:FindFirstChild("StationUpgradeRequest")
if not remote then
	remote = Instance.new("RemoteFunction")
	remote.Name = "StationUpgradeRequest"
	remote.Parent = RS
end

local busy, joined = {}, {}
Players.PlayerAdded:Connect(function(p) joined[p] = os.clock() end)
for _, p in ipairs(Players:GetPlayers()) do joined[p] = os.clock() - 60 end
Players.PlayerRemoving:Connect(function(p) busy[p] = nil; joined[p] = nil end)

local function maxTier(kind)
	local n = 0
	while Config[kind] and Config[kind][n + 1] do n += 1 end
	return math.max(n, 1)
end

local function balance(plr)
	local ls = plr:FindFirstChild("leaderstats")
	local v = ls and ls:FindFirstChild("Money")
	if v then return v.Value end
	return tonumber(plr:GetAttribute("Money")) or 0
end

local function addMoney(plr, delta)
	if typeof(_G.AddLeaderboardStat) == "function" then
		_G.AddLeaderboardStat(plr, "Money", delta)        -- same call the leaderboard uses, keeps leaderstats + attribute in sync
		return
	end
	local ls = plr:FindFirstChild("leaderstats")
	local v = ls and ls:FindFirstChild("Money")
	if v then v.Value += delta end
	plr:SetAttribute("Money", balance(plr))
end

local function nearWorkshop(plr)
	local char = plr.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then return false end
	for _, shop in ipairs(CollectionService:GetTagged("StationUpgradeShop")) do
		local pos
		if shop:IsA("Model") then pos = shop:GetPivot().Position elseif shop:IsA("BasePart") then pos = shop.Position end
		if pos and (hrp.Position - pos).Magnitude <= MAX_DISTANCE then return true end
	end
	return false
end

remote.OnServerInvoke = function(plr, kind)
	if kind ~= "Treadmill" and kind ~= "Trampoline" then return { ok = false, msg = "Unknown station" } end
	if busy[plr] then return { ok = false, msg = "One moment..." } end
	if os.clock() - (joined[plr] or 0) < LOAD_GRACE then return { ok = false, msg = "Still loading your data, try again in a second" } end
	if not nearWorkshop(plr) then return { ok = false, msg = "Walk up to the workshop first" } end
	if typeof(_G.GetStationTier) ~= "function" or typeof(_G.SetStationTier) ~= "function" then
		return { ok = false, msg = "Station system is not ready yet" }
	end

	busy[plr] = true
	local result = { ok = false, msg = "Something went wrong" }
	local ok, err = pcall(function()
		local cur = _G.GetStationTier(plr, kind)
		if cur >= maxTier(kind) then result = { ok = false, msg = "Already at the highest tier" }; return end
		local nextTier = cur + 1                                   -- always exactly one step up
		local def = Config[kind][nextTier]
		local cost = tonumber(def.cost) or 0
		if balance(plr) < cost then result = { ok = false, msg = "Not enough cash" }; return end
		addMoney(plr, -cost)
		if _G.SetStationTier(plr, kind, nextTier) then
			result = { ok = true, tier = nextTier, msg = "Upgraded to " .. tostring(def.name) }
		else
			addMoney(plr, cost)                                    -- refund if the upgrade itself failed
			result = { ok = false, msg = "Upgrade failed, you were not charged" }
		end
	end)
	busy[plr] = nil
	if not ok then
		warn("[StationUpgrade] " .. tostring(err))
		return { ok = false, msg = "Something went wrong" }
	end
	return result
end

print("[StationUpgrade] server ready")
