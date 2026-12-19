--!nonstrict
-- Script (not LocalScript) in ServerScriptService.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local DEV_USER_IDS = {
	[751282777] = true,
	[1808310976] = true,
}

local function isDev(player)
	return player ~= nil and DEV_USER_IDS[player.UserId] == true
end

local devVisibilityRemote = ReplicatedStorage:FindFirstChild("EggMonsterDevVisibility")
if not devVisibilityRemote then
	devVisibilityRemote = Instance.new("RemoteEvent")
	devVisibilityRemote.Name = "EggMonsterDevVisibility"
	devVisibilityRemote.Parent = ReplicatedStorage
end

local debugTagContainer = ReplicatedStorage:FindFirstChild("EggMonsterDebugTags")
if not debugTagContainer then
	debugTagContainer = Instance.new("Folder")
	debugTagContainer.Name = "EggMonsterDebugTags"
	debugTagContainer.Parent = ReplicatedStorage
else
	debugTagContainer:ClearAllChildren()
end

local lastText, lastBad = nil, false

local function putStatus(player)
	if not isDev(player) then return end
	if not lastText then return end
	devVisibilityRemote:FireClient(player, lastText, lastBad)
end

-- Sends status messages only to authorized dev UserIds
local function status(text, bad)
	lastText, lastBad = text, bad
	for _, p in ipairs(Players:GetPlayers()) do
		if isDev(p) then
			putStatus(p)
		end
	end
end

Players.PlayerAdded:Connect(function(p)
	if not isDev(p) then return end
	task.wait(1)
	putStatus(p)
end)

local function main()
	local function loadModule(parent, name)
		local mod = parent:WaitForChild(name, 10)
		if not mod then
			warn("[EggMonster] Missing ModuleScript '" .. name .. "' in " .. parent.Name .. ". Run the installer again.")
			status("EggMonster ERROR: missing ModuleScript " .. name .. ". Run the installer again.", true)
			return nil
		end
		local ok, result = pcall(require, mod)
		if not ok then
			warn("[EggMonster] " .. name .. " has an error: " .. tostring(result))
			status("EggMonster ERROR: " .. name .. " has an error: " .. tostring(result), true)
			return nil
		end
		return result
	end

	local Factory = loadModule(ServerStorage, "MonsterFactory")
	local Config = loadModule(ReplicatedStorage, "GameConfig")
	if not Factory or not Config then
		return
	end

	-- ===== Settings =====
	-- Spawn spots are the marker Parts in  Workspace > EggSpawns:
	--   Egg1 ... Egg40         = where each egg stands (blue discs)
	--   Monster1 ... Monster40 = where each monster waits (red discs)
	-- Move or rotate them anywhere. Delete a marker pair to switch that monster off.
	-- The bottom of a marker disc is the ground level.
	local CHASE_DELAY = 2           -- seconds after pickup before the monster chases
	local CHASE_SPEED = 24          -- monster speed (default player speed is 16)
	local SPEED_ADVANTAGE = 3       -- always at least this much faster than the player
	local MAX_SPEED = 80            -- monsters never go faster than this
	local CATCH_DISTANCE = 4        -- added to the monster's body size
	local EGG_RESPAWN = 6           -- seconds until the egg reappears after a chase ends
	local MONSTER_OFFSET = Vector3.new(18, 0, 0) -- used only when a Monster marker is missing
	local RETURN_WALK_DURATION = 10 -- seconds to walk back before teleporting home
	local FENCE_VOID_BUFFER = 20    -- studs below lowest player-base fence before treating idle monster as out of bounds
	local DEBUG_LABELS = true       -- floating name tags shown ONLY to dev UserIds
	local AUTO_ORIGIN = Vector3.new(0, 0, 0)     -- used only when there is no EggSpawns folder

	print("[EggMonster] starting")

	-- Hide the marker discs and their labels first
	local folder = workspace:FindFirstChild("EggSpawns")
	if folder then
		for _, m in ipairs(folder:GetDescendants()) do
			if m:IsA("BasePart") then
				m.Transparency = 1
				m.CanCollide = false
				m.CanQuery = false
				m.CanTouch = false
			elseif m:IsA("BillboardGui") then
				m.Enabled = false
			end
		end
	else
		warn("[EggMonster] No EggSpawns folder found, so monsters use an automatic grid. Run the installer to create movable markers.")
	end

	-- ===== The yellow line: a Part named exactly  SafeLine  =====
	local safeLine = workspace:FindFirstChild("SafeLine", true)
	if safeLine and not safeLine:IsA("BasePart") then
		safeLine = nil
	end

	if safeLine then
		print("[EggMonster] SafeLine found: " .. safeLine:GetFullName())
		local wall = Instance.new("Part")
		wall.Name = "MonsterWall"
		wall.Anchored = true
		wall.CanCollide = true
		wall.CanQuery = false
		wall.CanTouch = false
		wall.Transparency = 1
		wall.Size = Vector3.new(safeLine.Size.X, 80, safeLine.Size.Z)
		wall.CFrame = safeLine.CFrame * CFrame.new(0, 40, 0)
		wall.CollisionGroup = "MonsterWall"
		wall.Parent = workspace
	else
		warn("[EggMonster] No Part named 'SafeLine' found. Rename your yellow line Part to exactly: SafeLine")
	end

	local function lineSide(pos)
		local lp = safeLine.CFrame:PointToObjectSpace(pos)
		local s = safeLine.Size
		local across = (s.X <= s.Z) and lp.X or lp.Z
		return across >= 0 and 1 or -1
	end

	local function groundAt(pos)
		local hit = workspace:Raycast(pos + Vector3.new(0, 100, 0), Vector3.new(0, -300, 0))
		return hit and hit.Position or pos
	end

	local function flatDist(a, b)
		return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
	end

	local cachedLowestFenceY, cachedFenceAt = nil, 0
	local function getLowestFenceY()
		if cachedLowestFenceY ~= nil and (os.clock() - cachedFenceAt) < 5 then
			return cachedLowestFenceY
		end
		cachedFenceAt = os.clock()
		cachedLowestFenceY = nil

		local fencesFolder = workspace:FindFirstChild("fences (player areas)")
		if not fencesFolder then
			return nil
		end

		local minY = math.huge
		for _, desc in ipairs(fencesFolder:GetDescendants()) do
			if desc:IsA("BasePart") then
				local bottomY = desc.Position.Y - (desc.Size.Y * 0.5)
				if bottomY < minY then
					minY = bottomY
				end
			end
		end

		if minY < math.huge then
			cachedLowestFenceY = minY
			return minY
		end
		return nil
	end

	local function giveEgg(player, eggId)
		if typeof(_G.GiveCarriedEgg) ~= "function" then
			warn("[EggMonster] Your base script has not defined _G.GiveCarriedEgg (it may have an error). Check Output for red errors.")
			return false
		end
		return _G.GiveCarriedEgg(player, eggId)
	end

	-- ===== One egg + one monster =====
	local function spawnPair(index, eggCF, monCF, handEgg, handMon)
		local eggId = Config.EggOrder[index]
		assert(eggId, "No egg number " .. tostring(index))

		local egg = handEgg or Factory.spawnEgg(eggId, eggCF)
		if not handEgg then
			egg.Name = "WorldEgg_" .. eggId
			egg.Parent = workspace
		end
		local eggParent = egg.Parent
		if not egg.PrimaryPart or not egg.PrimaryPart:IsDescendantOf(egg) then
			egg.PrimaryPart = egg:FindFirstChildWhichIsA("BasePart", true)
		end
		for _, d in ipairs(egg:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanQuery = true
				if string.sub(d.Name, 1, 5) == "Layer" then
					d.CanCollide = true
				end
			end
		end

		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Take Egg"
		prompt.ObjectText = Config.Eggs[eggId].Name
		prompt.HoldDuration = 0.5
		prompt.MaxActivationDistance = 14
		prompt.RequiresLineOfSight = false
		prompt.Parent = egg.PrimaryPart

		local monster, monsterHum, monsterRoot, info, homePos
		if handMon then
			monster = handMon
			monsterHum = monster:FindFirstChildOfClass("Humanoid")
			monsterRoot = monster.PrimaryPart or monster:FindFirstChild("HumanoidRootPart")
			for _, d in ipairs(monster:GetDescendants()) do
				if d:IsA("BasePart") then
					d.Anchored = false
				end
			end
			pcall(function() monsterRoot:SetNetworkOwner(nil) end)
			info = Factory.infoFromModel(monster)
			homePos = monsterRoot.Position
		else
			monster, monsterHum, monsterRoot, info = Factory.spawn(index, monCF)
			homePos = monCF.Position
		end
		Factory.animate(info, CHASE_SPEED)

		-- Store dev-only billboard templates in ReplicatedStorage so EggMonsterDevClient renders them for devs
		local function tag(part, text, color)
			if not DEBUG_LABELS or not part then return end
			local bb = Instance.new("BillboardGui")
			bb.Name = "EggMonsterTag"
			bb.Size = UDim2.fromOffset(170, 26)
			bb.StudsOffset = Vector3.new(0, 6, 0)
			bb.AlwaysOnTop = true
			bb.MaxDistance = 1500
			bb.Adornee = part
			bb.Enabled = false
			local t = Instance.new("TextLabel")
			t.Size = UDim2.fromScale(1, 1)
			t.BackgroundTransparency = 0.3
			t.BackgroundColor3 = color
			t.TextColor3 = Color3.new(1, 1, 1)
			t.Font = Enum.Font.GothamBold
			t.TextScaled = true
			t.Text = text
			t.Parent = bb
			bb.Parent = debugTagContainer
		end

		tag(egg.PrimaryPart, "EGG " .. index .. ": " .. Config.Eggs[eggId].Name, Color3.fromRGB(40, 120, 200))
		tag(monsterRoot, "MONSTER " .. index .. ": " .. monster.Name, Color3.fromRGB(190, 50, 50))
		local ep, mp = egg:GetPivot().Position, monsterRoot.Position
		print(string.format("[EggMonster] pair %d: egg at %.0f, %.0f, %.0f | monster at %.0f, %.0f, %.0f", index, ep.X, ep.Y, ep.Z, mp.X, mp.Y, mp.Z))
		local catchDist = CATCH_DISTANCE + math.max(monsterRoot.Size.X, monsterRoot.Size.Z) / 2
		local monsterSide = safeLine and lineSide(homePos) or 0

		local target = nil
		local chasing = false
		local attrConn = nil
		local returnElapsed = 0
		local shieldedUntil = 0

		local function showEgg()
			egg.Parent = eggParent
			prompt.Enabled = true
		end

		local function endChase()
			pcall(function() monster:SetAttribute("ChaseTarget", 0) end)
			if not target then return end
			target = nil
			chasing = false
			returnElapsed = 0
			if attrConn then
				attrConn:Disconnect()
				attrConn = nil
			end
			task.delay(EGG_RESPAWN, function()
				if not target then showEgg() end
			end)
		end

		local function startChase(player)
			pcall(function() monster:SetAttribute("ChaseTarget", player.UserId) game:GetService("CollectionService"):AddTag(monster, "EggMonster") end)
			returnElapsed = 0
			target = player
			chasing = false
			attrConn = player:GetAttributeChangedSignal("CarriedEggs"):Connect(function()
				if not string.find("," .. tostring(player:GetAttribute("CarriedEggs") or "") .. ",", "," .. eggId .. ",", 1, true) then
					endChase()
				end
			end)
			task.delay(CHASE_DELAY, function()
				if target == player then chasing = true end
			end)
		end

		prompt.Triggered:Connect(function(player)
			if target then return end
			if not giveEgg(player, eggId) then return end
			prompt.Enabled = false
			egg.Parent = nil
			startChase(player)
		end)

		Players.PlayerRemoving:Connect(function(player)
			if player == target then endChase() end
		end)

		local lastPos = monsterRoot.Position
		task.spawn(function()
			while monster.Parent do
				task.wait(0.15)

				local isActivelyChasing = (target ~= nil) or chasing
				if not isActivelyChasing then
					local minFenceY = getLowestFenceY()
					local outOfBoundsY = minFenceY and (minFenceY - FENCE_VOID_BUFFER) or (homePos.Y - 1500)
					if monsterRoot.Position.Y < outOfBoundsY then
						warn("[EggMonster] monster " .. index .. " is below fence void threshold while idle, putting it back at its home spot")
						monster:PivotTo(CFrame.new(homePos + Vector3.new(0, 12, 0)))
						returnElapsed = 0
					end
				end

				if target then
					returnElapsed = 0
					local char = target.Character
					local hrp = char and char:FindFirstChild("HumanoidRootPart")
					local hum = char and char:FindFirstChildOfClass("Humanoid")

					if not hrp or not hum or hum.Health <= 0 then
						endChase()
					elseif safeLine and lineSide(hrp.Position) ~= monsterSide then
						endChase()
					elseif chasing then
						monsterHum.WalkSpeed = math.min(MAX_SPEED, math.max(CHASE_SPEED, hum.WalkSpeed + SPEED_ADVANTAGE))
						monsterHum:MoveTo(hrp.Position)

						if (monsterRoot.Position - lastPos).Magnitude < 0.5 then
							monsterHum.Jump = true
						end
						lastPos = monsterRoot.Position

						if flatDist(monsterRoot.Position, hrp.Position) <= catchDist and math.abs(hrp.Position.Y - monsterRoot.Position.Y) <= monsterRoot.Size.Y * 0.5 + 4 + 3 and os.clock() >= shieldedUntil then -- __HEIGHT_CHECK__
							local caught = target
							if typeof(_G.UseEggShield) == "function" and _G.UseEggShield(caught) then
								shieldedUntil = os.clock() + 3 -- an Egg Shield blocked this catch: the player keeps the egg
							else
								if typeof(_G.ClearCarriedEgg) == "function" then
									_G.ClearCarriedEgg(caught, eggId)
								else
									hum.Health = 0
								end
								endChase()
							end
						end
					end
				elseif flatDist(monsterRoot.Position, homePos) > 5 then
					returnElapsed += 0.15
					monsterHum.WalkSpeed = math.max(24, CHASE_SPEED)
					monsterHum:MoveTo(homePos)

					if (monsterRoot.Position - lastPos).Magnitude < 0.5 then
						monsterHum.Jump = true
					end
					lastPos = monsterRoot.Position

					if returnElapsed >= RETURN_WALK_DURATION then
						monster:PivotTo(CFrame.new(homePos + Vector3.new(0, 4, 0)))
						returnElapsed = 0
					end
				else
					returnElapsed = 0
				end
			end
		end)
	end

	local function markerCF(m)
		return m.CFrame * CFrame.new(0, -m.Size.Y / 2, 0)
	end

	-- Models dragged out of ServerStorage into Workspace by hand are used instead of the markers
	local handEggs, handMonsters = {}, {}
	local function isRealMonster(m)
		if not m:FindFirstChildOfClass("Humanoid") then return false end
		for _, x in ipairs(m:GetDescendants()) do
			if x:IsA("Motor6D") and x:GetAttribute("Kind") then
				return true
			end
		end
		return false
	end
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("Model") and not d:FindFirstAncestor("MonsterPreview") and not d:FindFirstAncestor("EggPreview") then
			local id = d:GetAttribute("EggId")
			if id then
				local i = table.find(Config.EggOrder, id)
				if i and d:FindFirstChild("Layer1") then
					if not handEggs[i] then
						handEggs[i] = d
					end
				else
					warn("[EggMonster] ignored '" .. d:GetFullName() .. "': it has an EggId attribute but is not one of the egg models")
				end
			elseif d:GetAttribute("Index") and isRealMonster(d) then
				local i = d:GetAttribute("Index")
				if not handMonsters[i] then
					handMonsters[i] = d
				end
			end
		end
	end

	local spawned = 0
	local failed = 0
	local firstError = nil
	for i = 1, Factory.Count do
		local handEgg, handMon = handEggs[i], handMonsters[i]
		local eggCF, monCF = nil, nil
		if folder then
			local eggMarker = folder:FindFirstChild("Egg" .. i)
			local monMarker = folder:FindFirstChild("Monster" .. i)
			if eggMarker and eggMarker:IsA("BasePart") then
				eggCF = markerCF(eggMarker)
			end
			if monMarker and monMarker:IsA("BasePart") then
				monCF = markerCF(monMarker)
			end
		elseif not handEgg and not handMon then
			local p = AUTO_ORIGIN + Vector3.new(((i - 1) % 8) * 80, 0, math.floor((i - 1) / 8) * 80)
			eggCF = CFrame.new(groundAt(p))
			monCF = CFrame.new(groundAt(p + MONSTER_OFFSET))
		end
		if (eggCF or handEgg) and not monCF and not handMon then
			if handEgg then
				monCF = CFrame.new(groundAt(handEgg:GetPivot().Position + MONSTER_OFFSET))
			else
				monCF = eggCF * CFrame.new(MONSTER_OFFSET)
			end
		end
		if eggCF or handEgg then
			local ok, err = pcall(spawnPair, i, eggCF, monCF, handEgg, handMon)
			if ok then
				spawned += 1
				if handEgg then
					print("[EggMonster] using your hand-placed egg " .. i .. " (" .. handEgg.Name .. ")")
				end
			else
				failed += 1
				firstError = firstError or ("pair " .. i .. ": " .. tostring(err))
				warn("[EggMonster] Could not spawn pair " .. i .. ": " .. tostring(err))
			end
			task.wait()
		elseif handMon then
			warn("[EggMonster] Monster " .. i .. " is placed by hand but egg " .. i .. " has no marker or placed model, so it was skipped")
		end
	end
	print("[EggMonster] Spawned " .. spawned .. " egg + monster pairs")
	if failed > 0 then
		status("EggMonster: spawned " .. spawned .. ", FAILED " .. failed .. ". First error - " .. firstError, true)
	elseif spawned == 0 then
		status("EggMonster: nothing to spawn. No EggSpawns markers and no hand-placed egg models were found.", true)
	elseif not safeLine then
		status("EggMonster: spawned " .. spawned .. " pairs, but NO part named SafeLine was found (rename your yellow line).", true)
	else
		status("EggMonster: spawned " .. spawned .. " egg + monster pairs", false)
	end

end

local okMain, errMain = pcall(main)
if not okMain then
	warn("[EggMonster] crashed: " .. tostring(errMain))
	status("EggMonster CRASHED: " .. tostring(errMain), true)
end
