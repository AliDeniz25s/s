local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

-- Lobby limits
local LOBBY_SPEED_CAP = 75
local LOBBY_JUMP_MULT = 1.5

-- Base defaults
local DEFAULT_WALK_SPEED = 16
local DEFAULT_JUMP_POWER = 50
local DEFAULT_JUMP_HEIGHT = 7.2

-- ===================================================================================
--  SPEED / JUMP BALANCE  (everything you tune is here)
--  "Stat" = the Speed / Jump numbers on the leaderboard.
-- ===================================================================================
local REF_STAT            = 3000   -- leaderboard value the two targets below are measured at
local SPEED_AT_REF        = 200    -- WalkSpeed when Speed stat = REF_STAT
local JUMP_AT_REF         = 700    -- JumpHeight in studs when Jump stat = REF_STAT

-- Shape of the climb up to REF_STAT:
local SPEED_EARLY_POW     = 0.6    -- below 1 = speed shoots up early, then flattens
local JUMP_EARLY_POW      = 1.25   -- above 1 = jump starts slow and accelerates (jump is what separates the stages)

-- Past REF_STAT both keep growing in a straight line:
local SPEED_PER_STAT_AFTER = 0.02  -- +20 WalkSpeed per +1,000 Speed stat
local JUMP_PER_STAT_AFTER  = 0.5   -- +500 studs per +1,000 Jump stat
local MAX_WALK_SPEED       = 500   -- speed never goes above this

local PRINT_STAGE_TABLE    = true  -- prints the Jump stat needed to clear each stage's obstacle
-- ===================================================================================

local DEFAULTS = {
	WalkSpeed = DEFAULT_WALK_SPEED,
	JumpPower = DEFAULT_JUMP_POWER,
	JumpHeight = DEFAULT_JUMP_HEIGHT,
}

local CAPS = {
	WalkSpeed = LOBBY_SPEED_CAP,
	JumpPower = DEFAULT_JUMP_POWER * LOBBY_JUMP_MULT,
	JumpHeight = DEFAULT_JUMP_HEIGHT * LOBBY_JUMP_MULT,
}

local function getLinePart()
	local stages = workspace:FindFirstChild("stages")
	local seps = stages and stages:FindFirstChild("seperators")
	return seps and (seps:FindFirstChild("SafeLine") or seps:FindFirstChildWhichIsA("BasePart"))
end

local lobbyPoint, lobbyPointAt = nil, 0
local function getLobbyPoint()
	if lobbyPoint and os.clock() - lobbyPointAt < 3 then
		return lobbyPoint
	end
	lobbyPointAt = os.clock()
	lobbyPoint = nil

	local spawn = workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	if spawn then
		lobbyPoint = spawn.Position
		return lobbyPoint
	end

	local fences = workspace:FindFirstChild("fences (player areas)")
	if fences then
		local sum, n = Vector3.zero, 0
		for _, c in ipairs(fences:GetChildren()) do
			if c:IsA("Model") then
				sum += c:GetPivot().Position
				n += 1
			elseif c:IsA("BasePart") then
				sum += c.Position
				n += 1
			end
		end
		if n > 0 then
			lobbyPoint = sum / n
		end
	end
	return lobbyPoint
end

local function sanitizeValue(prop, val)
	if typeof(val) == "number" and val > 0 then
		return val
	end
	return DEFAULTS[prop]
end

local function getLeaderstat(plr, name)
	local ls = plr and plr:FindFirstChild("leaderstats")
	local valObj = ls and (ls:FindFirstChild(name) or ls:FindFirstChild(string.lower(name)))
	if valObj and valObj:IsA("ValueBase") and typeof(valObj.Value) == "number" and valObj.Value > 0 then
		return valObj.Value
	end
	return nil
end

local function speedForStat(stat)
	if stat <= REF_STAT then
		local r = math.clamp(stat / REF_STAT, 0, 1) ^ SPEED_EARLY_POW
		return DEFAULT_WALK_SPEED + (SPEED_AT_REF - DEFAULT_WALK_SPEED) * r
	end
	return math.min(MAX_WALK_SPEED, SPEED_AT_REF + (stat - REF_STAT) * SPEED_PER_STAT_AFTER)
end

local function jumpHeightForStat(stat)
	if stat <= REF_STAT then
		local r = math.clamp(stat / REF_STAT, 0, 1) ^ JUMP_EARLY_POW
		return DEFAULT_JUMP_HEIGHT + (JUMP_AT_REF - DEFAULT_JUMP_HEIGHT) * r
	end
	return JUMP_AT_REF + (stat - REF_STAT) * JUMP_PER_STAT_AFTER
end

-- inverse of jumpHeightForStat (used for the stage table)
local function statForJumpHeight(h)
	if h <= DEFAULT_JUMP_HEIGHT then
		return 0
	end
	if h <= JUMP_AT_REF then
		return REF_STAT * ((h - DEFAULT_JUMP_HEIGHT) / (JUMP_AT_REF - DEFAULT_JUMP_HEIGHT)) ^ (1 / JUMP_EARLY_POW)
	end
	return REF_STAT + (h - JUMP_AT_REF) / JUMP_PER_STAT_AFTER
end

local function studHeightToJumpPower(studHeight)
	local g = workspace.Gravity > 0 and workspace.Gravity or 196.2
	return math.sqrt(math.max(0, 2 * g * studHeight))
end

local function computeStageWalkSpeed(plr, fallbackSpeed)
	local stat = getLeaderstat(plr, "Speed") or (plr and plr:GetAttribute("SpeedBoost"))
	if typeof(stat) ~= "number" or stat <= 0 then
		return sanitizeValue("WalkSpeed", fallbackSpeed)
	end
	return math.max(DEFAULT_WALK_SPEED, speedForStat(stat))
end

local function computeStageJumpHeight(plr, fallbackHeight)
	local stat = getLeaderstat(plr, "Jump") or (plr and plr:GetAttribute("JumpBoost"))
	if typeof(stat) ~= "number" or stat <= 0 then
		return sanitizeValue("JumpHeight", fallbackHeight)
	end
	return math.max(DEFAULT_JUMP_HEIGHT, jumpHeightForStat(stat))
end

local function computeStageJumpPower(plr, fallbackPower)
	local stat = getLeaderstat(plr, "Jump") or (plr and plr:GetAttribute("JumpBoost"))
	if typeof(stat) ~= "number" or stat <= 0 then
		return sanitizeValue("JumpPower", fallbackPower)
	end
	local targetHeight = computeStageJumpHeight(plr, DEFAULT_JUMP_HEIGHT)
	return studHeightToJumpPower(targetHeight)
end

local states = setmetatable({}, { __mode = "k" })

local function track(hum, st, prop)
	st.real[prop] = sanitizeValue(prop, hum[prop])
	hum:GetPropertyChangedSignal(prop):Connect(function()
		local v = hum[prop]
		if st.set[prop] ~= nil and v == st.set[prop] then
			return
		end
		if typeof(v) == "number" and v > 0 then
			st.real[prop] = v
		elseif not st.inLobby and v == 0 then
			st.real[prop] = sanitizeValue(prop, st.real[prop])
		end
	end)
end

local function getState(plr, hum)
	local st = states[hum]
	if st then
		return st
	end
	st = { real = {}, set = {}, inLobby = nil }
	states[hum] = st
	track(hum, st, "WalkSpeed")
	track(hum, st, "JumpPower")
	track(hum, st, "JumpHeight")
	return st
end

local function capInLobby(hum, st, prop, stageVal)
	local target = math.min(stageVal, CAPS[prop])
	st.set[prop] = target
	if hum[prop] ~= target then
		hum[prop] = target
	end
end

local function applyStageStats(plr, hum, st)
	local targetWS = computeStageWalkSpeed(plr, st.real.WalkSpeed)
	st.real.WalkSpeed = targetWS
	st.set.WalkSpeed = targetWS
	if hum.WalkSpeed ~= targetWS then
		hum.WalkSpeed = targetWS
	end

	if hum.UseJumpPower then
		local targetJP = computeStageJumpPower(plr, st.real.JumpPower)
		st.real.JumpPower = targetJP
		st.set.JumpPower = targetJP
		if hum.JumpPower ~= targetJP then
			hum.JumpPower = targetJP
		end
	else
		local targetJH = computeStageJumpHeight(plr, st.real.JumpHeight)
		st.real.JumpHeight = targetJH
		st.set.JumpHeight = targetJH
		if hum.JumpHeight ~= targetJH then
			hum.JumpHeight = targetJH
		end
	end
end

RunService.Heartbeat:Connect(function()
	local line = getLinePart()
	local lp = getLobbyPoint()
	if not line or not lp then
		return
	end

	local across = (line.Size.X <= line.Size.Z) and "X" or "Z"
	local lrel = line.CFrame:PointToObjectSpace(lp)
	local sign = (((across == "X") and lrel.X or lrel.Z) >= 0) and 1 or -1

	for _, plr in ipairs(Players:GetPlayers()) do
		local char = plr.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hrp and hum and hum.Health > 0 then
			local rel = line.CFrame:PointToObjectSpace(hrp.Position)
			local coord = (across == "X") and rel.X or rel.Z
			local inLobby = (coord * sign) >= 0
			local st = getState(plr, hum)

			if inLobby then
				if st.inLobby == false and not hrp.Anchored then
					hrp.AssemblyLinearVelocity = Vector3.zero
					hrp.AssemblyAngularVelocity = Vector3.zero
				end
				st.inLobby = true
				capInLobby(hum, st, "WalkSpeed", computeStageWalkSpeed(plr, st.real.WalkSpeed))
				if hum.UseJumpPower then
					capInLobby(hum, st, "JumpPower", computeStageJumpPower(plr, st.real.JumpPower))
				else
					capInLobby(hum, st, "JumpHeight", computeStageJumpHeight(plr, st.real.JumpHeight))
				end
			else
				applyStageStats(plr, hum, st)
				st.inLobby = false
			end
		end
	end
end)

-- One-time printout: which Jump stat clears which stage (stages ranked by floor height).
if PRINT_STAGE_TABLE then
	task.delay(6, function()
		local stages = workspace:FindFirstChild("stages")
		if not stages then return end
		local list = {}
		for _, f in ipairs(stages:GetChildren()) do
			local fl = f:FindFirstChild("floor")
			if fl and fl:IsA("BasePart") then
				local h = 0
				for _, p in ipairs(f:GetChildren()) do
					if p:IsA("BasePart") and p.Name == "obsticle" then h += p.Size.Y end
				end
				list[#list + 1] = { name = f.Name, y = fl.Position.Y, h = h }
			end
		end
		table.sort(list, function(a, b) return a.y < b.y end)
		local lines = { ("[SpeedGuard] at stat %d: speed %d, jump %d studs. Jump stat needed per stage obstacle:"):format(REF_STAT, SPEED_AT_REF, JUMP_AT_REF) }
		for i, s in ipairs(list) do
			local need = statForJumpHeight(s.h)
			lines[#lines + 1] = ("stage %-3d %-26s obstacle %6.0f studs -> Jump stat ~%d (speed there ~%d)"):format(
				i, s.name, s.h, math.ceil(need), math.floor(speedForStat(need)))
		end
		print(table.concat(lines, "\n"))
	end)
end
