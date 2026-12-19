--!nonstrict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local remote = ReplicatedStorage:FindFirstChild("EggHatchFx")
if not remote then
remote = Instance.new("RemoteEvent")
remote.Name = "EggHatchFx"
remote.Parent = ReplicatedStorage
end
local ROLE = {
Head = "head", Snout = "head", Brow = "head", Skull = "head", UpperJaw = "head",
Horn = "head", HornTip = "head", NoseRing = "head", Tusk = "head",
Mouth = "jaw", LowerJaw = "jaw", Eye = "eye", Halo = "halo",
Tail = "tail", TailTip = "tail", TailFin = "tail",
Wing = "wing", WingBone = "wing", Fin = "fin", DorsalFin = "fin", DorsalGlow = "glow",
Spike = "spike", Crystal = "spike", Core = "core", Vein = "core",
Belly = "chest", Hump = "chest", Shoulders = "chest", Chest = "chest",
ChestPlate = "chest", Gut = "chest", Neck = "chest",
}
local function prep(model)
if model:GetAttribute("AnimRig") or not model:GetAttribute("Index") then
return
end
if model:FindFirstAncestor("MonsterPreview") then
return
end
local hum = model:FindFirstChildOfClass("Humanoid")
local root = model:FindFirstChild("HumanoidRootPart")
if not hum or not root then
return
end
model:SetAttribute("AnimRig", true)
local u = model:GetAttribute("Scale") or 1
local hasLowerJaw = model:FindFirstChild("LowerJaw", true) ~= nil
for _, d in ipairs(model:GetDescendants()) do
if d:IsA("Motor6D") and d:GetAttribute("Kind") and d.Part0 and d.Part1 then
local n = Instance.new("Motor6D")
n.Name = d.Name
n.Part0 = d.Part0
n.Part1 = d.Part1
n.C0 = CFrame.new(d.C0.Position) -- the resting pose, whatever angle the old loop left it at
n.C1 = d.C1
n:SetAttribute("AnimKind", d:GetAttribute("Kind"))
n:SetAttribute("AnimPhase", d:GetAttribute("Phase") or 0)
n.Parent = d.Parent
d:Destroy()
end
end
for _, d in ipairs(model:GetDescendants()) do
if d:IsA("WeldConstraint") and d.Part0 == root and d.Part1 and d.Part1 ~= root then
local p = d.Part1
local role = ROLE[p.Name]
if p.Name == "Tooth" then
if hasLowerJaw then
local y = root.CFrame:ToObjectSpace(p.CFrame).Position.Y
role = (y < -0.5 * u) and "jaw" or "head"
else
role = "jaw"
end
end
if role then
local w = Instance.new("Weld")
w.Name = "W"
w.Part0 = root
w.Part1 = p
w.C0 = root.CFrame:ToObjectSpace(p.CFrame)
w.Parent = p
p:SetAttribute("AnimRole", role)
d:Destroy()
end
end
end
CollectionService:AddTag(model, "EggMonster")
end
local function consider(inst)
if not inst:IsA("Model") then
return
end
if inst:GetAttribute("Index") or inst.Parent == workspace then
task.delay(0.15, function()
if inst.Parent then
local ok, err = pcall(prep, inst)
if not ok then
warn("[AnimServer] could not prepare " .. inst.Name .. ": " .. tostring(err))
end
end
end)
end
end
for _, d in ipairs(workspace:GetDescendants()) do
consider(d)
end
workspace.DescendantAdded:Connect(consider)
