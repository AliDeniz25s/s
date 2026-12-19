local Players = game:GetService("Players")
local CS = game:GetService("CollectionService")
local me = Players.LocalPlayer
local function setHidden(root, hidden)
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = hidden and 1 or 0
		elseif d:IsA("BillboardGui") or d:IsA("ParticleEmitter") or d:IsA("Light") or d:IsA("Fire") or d:IsA("Smoke") or d:IsA("Sparkles") then
			if hidden then
				if d:GetAttribute("PrivacyWas") == nil then d:SetAttribute("PrivacyWas", d.Enabled) end
				d.Enabled = false
			else
				local was = d:GetAttribute("PrivacyWas")
				if was ~= nil then
					d.Enabled = was
					d:SetAttribute("PrivacyWas", nil)
				end
			end
		end
	end
end
local function refreshMonster(m)
	local t = m:GetAttribute("ChaseTarget")
	setHidden(m, t ~= nil and t ~= 0 and t ~= me.UserId)
end
local function watchMonster(m)
	refreshMonster(m)
	m:GetAttributeChangedSignal("ChaseTarget"):Connect(function() refreshMonster(m) end)
	m.DescendantAdded:Connect(function() refreshMonster(m) end)
end
for _, m in ipairs(CS:GetTagged("EggMonster")) do watchMonster(m) end
CS:GetInstanceAddedSignal("EggMonster"):Connect(watchMonster)
local function isEggItem(c)
	return (c:IsA("Tool") and c:GetAttribute("CarriedEggTool")) or c.Name == "CarriedEggVisual"
end
local function watchCharacter(char)
	for _, c in ipairs(char:GetChildren()) do
		if isEggItem(c) then setHidden(c, true) end
	end
	char.ChildAdded:Connect(function(c)
		if isEggItem(c) then
			task.defer(setHidden, c, true)
			c.DescendantAdded:Connect(function(d)
				if d:IsA("BasePart") then d.LocalTransparencyModifier = 1 end
			end)
		end
	end)
end
local function watchPlayer(p)
	if p == me then return end
	if p.Character then watchCharacter(p.Character) end
	p.CharacterAdded:Connect(watchCharacter)
end
for _, p in ipairs(Players:GetPlayers()) do watchPlayer(p) end
Players.PlayerAdded:Connect(watchPlayer)
