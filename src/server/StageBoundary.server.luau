local Players = game:GetService("Players")
local MARGIN = 8              -- studs outside the inner walls that still count as inside (walls are ~6 thick)
local DROP = 40               -- studs below a stage floor before it counts as out (only matters outside every stage)
local CEILING_EXTRA = 2500    -- how far above the top of the walls you may jump (jump power can be huge, so this is generous)
local CHECK_EVERY = 0.25      -- seconds between checks
local GRACE = 3               -- seconds after spawning / teleporting when nothing is checked
local LOBBY_ABOVE = 400       -- the lobby counts as everything in front of the first stage up to this high
local PRINT_TELEPORTS = true
local stagesFolder = workspace:WaitForChild("stages", 30)
if not stagesFolder then
	warn("[Boundary] no Workspace.stages folder")
	return
end
local function aabb(p)
	local cf, s = p.CFrame, p.Size * 0.5
	local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
	local hx = math.abs(r.X) * s.X + math.abs(u.X) * s.Y + math.abs(l.X) * s.Z
	local hy = math.abs(r.Y) * s.X + math.abs(u.Y) * s.Y + math.abs(l.Y) * s.Z
	local hz = math.abs(r.Z) * s.X + math.abs(u.Z) * s.Y + math.abs(l.Z) * s.Z
	local c = cf.Position
	return c.X - hx, c.X + hx, c.Y - hy, c.Y + hy, c.Z - hz, c.Z + hz
end
local regions = {}
for _, st in ipairs(stagesFolder:GetChildren()) do
	if st:IsA("Folder") or st:IsA("Model") then
		local floor, walls, obst = nil, {}, {}
		for _, d in ipairs(st:GetDescendants()) do
			if d:IsA("BasePart") and not d:FindFirstAncestor("Props") then
				local n = string.lower(d.Name)
				if string.find(n, "floor", 1, true) then
					if not floor or d.Size.X * d.Size.Z > floor.Size.X * floor.Size.Z then floor = d end
				elseif string.find(n, "wall", 1, true) then
					table.insert(walls, d)
				elseif string.find(n, "obst", 1, true) then
					table.insert(obst, d)
				end
			end
		end
		if floor then
			local fx0, fx1, _, fy1, fz0, fz1 = aabb(floor)
			local cx = (fx0 + fx1) / 2
			local innerL, innerR
			local topY = fy1 + 200
			for _, w in ipairs(walls) do
				local x0, x1, _, y1 = aabb(w)
				topY = math.max(topY, y1)
				if (x0 + x1) / 2 > cx then innerR = math.min(innerR or 1e9, x0) else innerL = math.max(innerL or -1e9, x1) end
			end
			for _, o in ipairs(obst) do
				local _, _, _, y1 = aabb(o)
				topY = math.max(topY, y1)
			end
			innerL = innerL or (fx0 + 6)
			innerR = innerR or (fx1 - 6)
			table.insert(regions, {
				name = st.Name,
				x0 = innerL - MARGIN, x1 = innerR + MARGIN,
				z0 = fz0 - 4, z1 = fz1 + 4,
				y0 = fy1 - DROP, y1 = topY + CEILING_EXTRA,
				start = Vector3.new((innerL + innerR) / 2, fy1 + 6, fz1 - 20),
				top = fy1,
			})
		end
	end
end
if #regions == 0 then
	warn("[Boundary] no stages with a floor were found")
	return
end
table.sort(regions, function(a, b) return a.top < b.top end)
local first = regions[1]
print(("[Boundary] watching %d stages"):format(#regions))
local function regionAt(p)
	for _, r in ipairs(regions) do
		if p.X >= r.x0 and p.X <= r.x1 and p.Z >= r.z0 and p.Z <= r.z1 and p.Y >= r.y0 and p.Y <= r.y1 then
			return r
		end
	end
	return nil
end
local function inLobby(p)
	return p.Z > first.z1 - 9 and p.Y < first.top + LOBBY_ABOVE
end
local state = {}
local function reset(plr)
	state[plr] = { onStages = false, safe = nil, region = nil, grace = os.clock() + GRACE }
end
Players.PlayerAdded:Connect(function(plr)
	reset(plr)
	plr.CharacterAdded:Connect(function() reset(plr) end)
end)
Players.PlayerRemoving:Connect(function(plr) state[plr] = nil end)
for _, plr in ipairs(Players:GetPlayers()) do
	reset(plr)
	plr.CharacterAdded:Connect(function() reset(plr) end)
end
local function sendBack(plr, st, reason)
	local char = plr.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	local dest = st.safe or (st.region and st.region.start) or nil
	if not dest then return end
	char:PivotTo(CFrame.new(dest + Vector3.new(0, 4, 0)))
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.AssemblyAngularVelocity = Vector3.zero
	st.grace = os.clock() + GRACE
	if PRINT_TELEPORTS then
		print(("[Boundary] %s was out of bounds (%s) and was sent back"):format(plr.Name, reason))
	end
end
while true do
	task.wait(CHECK_EVERY)
	local now = os.clock()
	for plr, st in pairs(state) do
		local char = plr.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hrp and hum and hum.Health > 0 and now >= st.grace and not plr:GetAttribute("NoBoundary") then
			local p = hrp.Position
			local r = regionAt(p)
			if r then
				st.onStages = true
				st.region = r
				if hum.FloorMaterial ~= Enum.Material.Air then
					st.safe = p
				end
			elseif inLobby(p) then
				st.onStages = false
				st.safe = nil
			elseif st.onStages then
				sendBack(plr, st, "outside every stage")
			end
		end
	end
end
