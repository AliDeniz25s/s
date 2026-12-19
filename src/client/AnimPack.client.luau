--!nonstrict
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")
local player = Players.LocalPlayer
local okCfg, Config = pcall(function()
return require(ReplicatedStorage:WaitForChild("GameConfig", 15))
end)
if not okCfg or type(Config) ~= "table" then
warn("[AnimPack] could not load ReplicatedStorage.GameConfig, animations are off: " .. tostring(Config))
return
end
local TUNE = {
CarryUnit = 0.34,       -- size of the egg held in the arms (a world egg block is 0.85)
HatchBurst = 1.7,       -- seconds from "egg starts to shake" to the burst (must match the server hatch delay)
PetSquash = true,       -- squash and stretch on pets (turn off if you have lots of pets and it lags)
PetAnimDistance = 160,  -- pets further than this are not animated
SquashDistance = 75,    -- squash and stretch only within this distance
MonsterDistance = 240,  -- monsters further than this are not animated
IdleEggDistance = 110,  -- idle egg bouncing only within this distance
Shake = true,           -- camera shake on stomps, roars and hatches
}
local TAU = math.pi * 2
local WHITE = Color3.new(1, 1, 1)
local TEX = {
spark = "rbxasset://textures/particles/sparkles_main.dds",
smoke = "rbxasset://textures/particles/smoke_main.dds",
fire = "rbxasset://textures/particles/fire_main.dds",
}
local function clamp(x, a, b)
return math.max(a, math.min(b, x))
end
local function lerp(a, b, t)
return a + (b - a) * t
end
local function smooth(a, b, x)
local t = clamp((x - a) / (b - a), 0, 1)
return t * t * (3 - 2 * t)
end
local function expo(dt, rate)
return 1 - math.exp(-rate * dt)
end
local function easeOutBack(t)
local c1, c3 = 1.70158, 2.70158
return 1 + c3 * (t - 1) ^ 3 + c1 * (t - 1) ^ 2
end
local function axisRot(axis, ang)
if axis == "X" then
return CFrame.Angles(ang, 0, 0)
elseif axis == "Y" then
return CFrame.Angles(0, ang, 0)
end
return CFrame.Angles(0, 0, ang)
end
local function aroundPoint(pivot, rotation)
return CFrame.new(pivot) * rotation * CFrame.new(-pivot)
end
local function rotBetween(a, b)
a = a.Unit
b = b.Unit
local d = a:Dot(b)
if d > 0.9999 then
return CFrame.new()
end
if d < -0.9999 then
local ax = a:Cross(Vector3.xAxis)
if ax.Magnitude < 1e-3 then
ax = a:Cross(Vector3.yAxis)
end
return CFrame.fromAxisAngle(ax.Unit, math.pi)
end
return CFrame.fromAxisAngle(a:Cross(b).Unit, math.acos(d))
end
local function serverNow()
return workspace:GetServerTimeNow()
end
local function section(name, fn)
local ok, err = pcall(fn)
if not ok then
warn("[AnimPack] " .. name .. " failed: " .. tostring(err))
end
end
local function camPos()
local cam = workspace.CurrentCamera
return cam and cam.CFrame.Position or Vector3.zero
end
local shakeAmt = 0
local function addShake(a)
if TUNE.Shake then
shakeAmt = math.min(1.6, shakeAmt + a)
end
end
local function shakeFrom(pos, strength, range)
local d = (camPos() - pos).Magnitude
if d < range then
addShake(strength * (1 - d / range))
end
end
RunService:BindToRenderStep("AnimPackShake", Enum.RenderPriority.Camera.Value + 1, function(dt)
if shakeAmt > 0.004 then
local cam = workspace.CurrentCamera
local t = os.clock() * 38
local a = shakeAmt
cam.CFrame = cam.CFrame
* CFrame.new(math.noise(t, 1.5) * a * 0.3, math.noise(t, 2.5) * a * 0.3, 0)
* CFrame.Angles(math.noise(t, 3.5) * a * 0.018, math.noise(t, 4.5) * a * 0.018, math.noise(t, 5.5) * a * 0.03)
shakeAmt = shakeAmt * math.exp(-5.5 * dt)
else
shakeAmt = 0
end
end)
local function nseq(list, mul)
mul = mul or 1
local pts = {}
for i, v in ipairs(list) do
pts[i] = NumberSequenceKeypoint.new((i - 1) / math.max(1, #list - 1), v * mul)
end
if #pts == 1 then
pts[2] = NumberSequenceKeypoint.new(1, list[1] * mul)
end
return NumberSequence.new(pts)
end
local function cseq(list)
local pts = {}
for i, c in ipairs(list) do
pts[i] = ColorSequenceKeypoint.new((i - 1) / math.max(1, #list - 1), c)
end
if #pts == 1 then
pts[2] = ColorSequenceKeypoint.new(1, list[1])
end
return ColorSequence.new(pts)
end
local function makeEmitter(parent, o)
local e = Instance.new("ParticleEmitter")
e.Texture = TEX[o.tex or "spark"]
e.Color = cseq(o.colors or { WHITE })
e.Size = nseq(o.size or { 0.5, 0 })
e.Transparency = nseq(o.tr or { 0, 0.2, 1 })
e.Lifetime = NumberRange.new((o.life or { 0.8, 1.4 })[1], (o.life or { 0.8, 1.4 })[2])
e.Speed = NumberRange.new((o.speed or { 5, 10 })[1], (o.speed or { 5, 10 })[2])
e.SpreadAngle = Vector2.new(o.spread or 180, o.spread or 180)
e.Acceleration = o.acc or Vector3.zero
e.LightEmission = o.light or 1
e.Rotation = NumberRange.new(0, 360)
e.RotSpeed = NumberRange.new((o.rot or { -200, 200 })[1], (o.rot or { -200, 200 })[2])
e.Drag = o.drag or 0
e.EmissionDirection = o.dir or Enum.NormalId.Top
e.LockedToPart = false
e.Rate = o.rate or 0
e.Enabled = (o.rate or 0) > 0
e.Parent = parent
return e
end
local function fxPoint(cf, life)
local p = Instance.new("Part")
p.Name = "AnimFx"
p.Anchored = true
p.CanCollide = false
p.CanQuery = false
p.CanTouch = false
p.Transparency = 1
p.Size = Vector3.new(0.2, 0.2, 0.2)
p.CFrame = cf
p.Parent = workspace
if life then
Debris:AddItem(p, life)
end
return p
end
local function neonPart(shape, size, cf, color, transparency)
local p = Instance.new("Part")
p.Name = "AnimNeon"
p.Shape = shape or Enum.PartType.Block
p.Size = size
p.Anchored = true
p.CanCollide = false
p.CanQuery = false
p.CanTouch = false
p.CastShadow = false
p.Material = Enum.Material.Neon
p.Color = color
p.Transparency = transparency or 0
p.CFrame = cf
p.Parent = workspace
return p
end
local function animate(dur, fn, done)
local t0 = os.clock()
local conn
conn = RunService.RenderStepped:Connect(function()
local a = (os.clock() - t0) / dur
if a >= 1 then
conn:Disconnect()
fn(1)
if done then
done()
end
else
fn(a)
end
end)
end
local function shockRing(cf, color, radius, dur, thick)
local p = neonPart(Enum.PartType.Cylinder, Vector3.new(thick or 0.3, 1, 1), cf * CFrame.Angles(0, 0, math.rad(90)), color, 0.15)
animate(dur, function(a)
local r = lerp(1, radius, 1 - (1 - a) ^ 3) * 2
p.Size = Vector3.new(thick or 0.3, r, r)
p.Transparency = lerp(0.15, 1, a ^ 1.4)
end, function()
p:Destroy()
end)
end
local function flashBall(pos, color, radius, dur)
local p = neonPart(Enum.PartType.Ball, Vector3.new(1, 1, 1), CFrame.new(pos), color, 0)
animate(dur, function(a)
local d = lerp(1, radius, 1 - (1 - a) ^ 2) * 2
p.Size = Vector3.new(d, d, d)
p.Transparency = a ^ 0.7
end, function()
p:Destroy()
end)
end
local function lightPillar(cf, color, height, width, dur)
local p = neonPart(Enum.PartType.Cylinder, Vector3.new(height, width, width), cf * CFrame.new(0, height / 2, 0) * CFrame.Angles(0, 0, math.rad(90)), color, 0.1)
animate(dur, function(a)
local w = width * (1 - a) ^ 1.5
p.Size = Vector3.new(height, math.max(0.05, w), math.max(0.05, w))
p.Transparency = lerp(0.1, 1, a)
end, function()
p:Destroy()
end)
end
local function eggSpec(eggId)
local e = Config.Eggs[eggId]
if not e then
return nil
end
local def = Config.EggDefaults or {}
return {
e = e,
unit = e.Unit or ((def.Unit or 0.85) * (e.Scale or 1)),
layers = e.Layers or def.Layers or { 4, 6, 7, 7, 7, 6, 5, 3 },
spots = e.Spots or def.Spots or {},
body = e.Color or Color3.fromRGB(250, 240, 215),
spot = e.SpotColor or Color3.fromRGB(196, 150, 100),
mat = e.Material or Enum.Material.SmoothPlastic,
stripe = e.StripeColor,
stripeLayers = e.StripeLayers or {},
scale = e.Scale or 1,
}
end
local function tierOf(scale)
return (scale <= 1.0 and 1) or (scale <= 1.1 and 2) or (scale <= 1.2 and 3) or (scale <= 1.3 and 4) or 5
end
local TIER_NAMES = { "COMMON", "UNCOMMON", "RARE", "EPIC", "LEGENDARY" }
local TIER_COLORS = {
Color3.fromRGB(235, 235, 240), Color3.fromRGB(110, 235, 130), Color3.fromRGB(90, 170, 255),
Color3.fromRGB(200, 120, 255), Color3.fromRGB(255, 205, 70),
}
local function buildEggParts(spec, unit, parent)
local items = {}
local u = unit
local function mk(name, size, off, color, mat)
local p = Instance.new("Part")
p.Name = name
p.Size = size
p.Anchored = true
p.CanCollide = false
p.CanQuery = false
p.CanTouch = false
p.Color = color
p.Material = mat
p.TopSurface = Enum.SurfaceType.Smooth
p.BottomSurface = Enum.SurfaceType.Smooth
p.Parent = parent
return p
end
for i, w in ipairs(spec.layers) do
local stripe = spec.stripe and table.find(spec.stripeLayers, i) ~= nil
local p = mk("Layer" .. i, Vector3.new(w * u, u, w * u), nil, stripe and spec.stripe or spec.body, stripe and Enum.Material.Neon or spec.mat)
table.insert(items, { part = p, off = CFrame.new(0, (i - 0.5) * u, 0), kind = stripe and "stripe" or "body", base = p.Color, size = p.Size })
end
for k, s in ipairs(spec.spots) do
local lw = spec.layers[s.Layer] or 7
local p = mk("Spot" .. k, Vector3.new(u, u, 0.16 * u / 0.85), nil, spec.spot, Enum.Material.SmoothPlastic)
table.insert(items, { part = p, off = CFrame.new(s.X * u, (s.Layer - 0.5) * u, lw * 0.5 * u + 0.08 * u / 0.85), kind = "spot", base = p.Color, size = p.Size })
end
return items, #spec.layers * u
end
local function poseEgg(items, base, sc)
for _, it in ipairs(items) do
local off = it.off
local pos = off.Position
local cf = base * CFrame.new(pos.X * sc.X, pos.Y * sc.Y, pos.Z * sc.Z) * off.Rotation
it.part.CFrame = cf
if sc ~= it.lastSc then
it.part.Size = Vector3.new(it.size.X * sc.X, it.size.Y * sc.Y, it.size.Z * sc.Z)
it.lastSc = sc
end
end
end
local Shared = { drops = {} } -- drops: { pos = Vector3, t = os.clock() } when someone loses a carried egg
local function monsterList()
return CollectionService:GetTagged("EggMonster")
end
section("carry", function()
local EGG_Y = -0.25 -- height of the egg centre in front of the torso (0 = chest middle)
local function reachArm(S, T, L1, L2, pole)
local d = T - S
local dist = d.Magnitude
if dist < 1e-3 then
return Vector3.new(0, -1, 0), Vector3.new(0, -1, 0)
end
local dir = d / dist
local dc = clamp(dist, math.abs(L1 - L2) + 0.05, (L1 + L2) * 0.98)
local a = (L1 * L1 - L2 * L2 + dc * dc) / (2 * dc)
local h = math.sqrt(math.max(0, L1 * L1 - a * a))
local perp = pole - dir * pole:Dot(dir)
if perp.Magnitude < 1e-3 then
perp = dir:Cross(Vector3.yAxis)
end
perp = perp.Unit
local E = S + dir * a + perp * h
local wristPt = S + dir * dc
return (E - S).Unit, (wristPt - E).Unit
end
local folder = Instance.new("Folder")
folder.Name = "AnimPackCarry"
folder.Parent = workspace
local rigs = {}
local lastEgg = {}
local function findJoints(char, hum)
local r15 = hum.RigType == Enum.HumanoidRigType.R15
local sides = {}
for _, sd in ipairs({ { "Right", 1 }, { "Left", -1 } }) do
local n = sd[1]
local s = { sign = sd[2] }
if r15 then
s.sh = char:FindFirstChild(n .. "Shoulder", true)
s.el = char:FindFirstChild(n .. "Elbow", true)
s.wr = char:FindFirstChild(n .. "Wrist", true)
else
s.sh = char:FindFirstChild(n .. " Shoulder", true)
end
if not (s.sh and s.sh:IsA("Motor6D") and s.sh.Part0 and s.sh.Part1) then
return nil
end
s.c0sh = s.sh.C0
if s.el and s.el:IsA("Motor6D") then
s.c0el = s.el.C0
else
s.el = nil
end
if s.wr and s.wr:IsA("Motor6D") then
s.c0wr = s.wr.C0
else
s.wr = nil
end
table.insert(sides, s)
end
local waist = r15 and char:FindFirstChild("Waist", true) or nil
if waist and not waist:IsA("Motor6D") then
waist = nil
end
return sides, waist
end
local function restoreJoints(r)
for _, s in ipairs(r.sides) do
pcall(function()
s.sh.C0 = s.c0sh
if s.el then s.el.C0 = s.c0el end
if s.wr then s.wr.C0 = s.c0wr end
end)
end
if r.waist then
pcall(function() r.waist.C0 = r.c0waist end)
end
end
local function ghostEgg(items, center, rot, H, vel, glow, model)
local spin = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5).Unit * (4 + math.random() * 5)
local v = vel
local c = center
local R = rot
local last = os.clock()
animate(0.6, function(a)
local now = os.clock()
local dt = math.min(now - last, 0.05)
last = now
v += Vector3.new(0, -70, 0) * dt
c += v * dt
R = CFrame.fromAxisAngle(spin.Unit, spin.Magnitude * dt) * R
local s = 1 - smooth(0.6, 1, a) * 0.9
local sc = Vector3.new(s, s, s)
poseEgg(items, CFrame.new(c) * R * CFrame.new(0, -H / 2 * s, 0), sc)
end, function()
local fx = fxPoint(CFrame.new(c), 1.5)
local e = makeEmitter(fx, { colors = { WHITE, glow }, size = { 0.7, 0 }, life = { 0.4, 0.8 }, speed = { 6, 14 }, acc = Vector3.new(0, -8, 0) })
e:Emit(22)
model:Destroy()
end)
end
local function startRig(p, char, hum, hrp, eggId)
local sides, waist = findJoints(char, hum)
if not sides then
return
end
local spec = eggSpec(eggId)
if not spec then
return
end
local unit = TUNE.CarryUnit * spec.scale
local model = Instance.new("Folder")
model.Name = "Carry_" .. p.Name
model.Parent = folder
local items, H = buildEggParts(spec, unit, model)
local glow = spec.stripe or spec.spot
local W = 0
for _, w in ipairs(spec.layers) do
W = math.max(W, w * unit)
end
for _, s in ipairs(sides) do
s.L1, s.L2 = 1.2, 1.1
if s.el then
s.L1 = math.max(0.3, (s.c0el.Position - s.sh.C1.Position).Magnitude)
if s.wr then
s.L2 = math.max(0.3, (s.c0wr.Position - s.el.C1.Position).Magnitude)
end
end
end
local r = {
p = p, char = char, hum = hum, hrp = hrp, eggId = eggId, sides = sides, waist = waist,
c0waist = waist and waist.C0 or nil,
items = items, H = H, W = W, model = model, glow = glow, spec = spec,
alpha = 0, age = 0, phase = 0, speedS = 0,
sq = 0, sqV = 0,
wasGrounded = true, airVy = 0, lastStep = 0, panic = 0, nextPanic = 0,
isLocal = p == player,
}
local mid = items[math.ceil(#spec.layers / 2)].part
local light = Instance.new("PointLight")
light.Color = glow
light.Range = 9
light.Brightness = 1.1
light.Shadows = false
light.Parent = mid
r.light = light
r.spark = makeEmitter(mid, { colors = { WHITE, glow }, size = { 0, 0.35, 0 }, tr = { 1, 0.1, 1 }, life = { 0.8, 1.4 }, speed = { 0.5, 2 }, light = 1, rate = 7, acc = Vector3.new(0, 1, 0) })
r.spark.Shape = Enum.ParticleEmitterShape.Box
rigs[p] = r
if p == player then
print("[AnimPack] carrying " .. eggId .. " (" .. (hum.RigType == Enum.HumanoidRigType.R15 and "R15" or "R6") .. " rig, " .. #sides .. " arms found)")
end
end
local function endRig(p, r, flyOff)
rigs[p] = nil
restoreJoints(r)
if r.light then r.light:Destroy() end
if r.spark then r.spark:Destroy() end
if flyOff and r.char.Parent and r.items[1] and r.items[1].part.Parent and r.lastCenterCF then
local torso = r.sides[1].sh.Part0
local look = torso.CFrame.LookVector
local base = r.lastCenterCF or torso.CFrame
local vel = look * 9 + Vector3.new(0, 11, 0) + r.hrp.AssemblyLinearVelocity * 0.5
ghostEgg(r.items, base.Position, base.Rotation, r.H, vel, r.glow, r.model)
else
r.model:Destroy()
end
end
local function updateRig(r, dt, now)
local char, hum, hrp = r.char, r.hum, r.hrp
if not (char.Parent and hrp.Parent and hum.Health > 0) then
return false
end
local torso = r.sides[1].sh.Part0
if not torso or not torso.Parent then
return false
end
dt = math.min(dt, 0.033)
local vel = hrp.AssemblyLinearVelocity
local speed = Vector3.new(vel.X, 0, vel.Z).Magnitude
local grounded = hum.FloorMaterial ~= Enum.Material.Air
r.age += dt
r.alpha += (1 - r.alpha) * expo(dt, 12)
r.phase += dt * speed * 0.95
r.speedS += (speed - r.speedS) * expo(dt, 8)
local sp = clamp(r.speedS / 16, 0, 1.5)
if now > r.nextPanic then
r.nextPanic = now + 0.25
local best = 0
for _, m in ipairs(monsterList()) do
local mr = m.PrimaryPart
if mr then
local d = (mr.Position - hrp.Position).Magnitude
best = math.max(best, 1 - clamp(d / 60, 0, 1))
end
end
r.panicT = best
end
r.panic += ((r.panicT or 0) - r.panic) * expo(dt, 5)
if not grounded then
r.airVy = vel.Y
if r.wasGrounded and vel.Y > 4 then
r.sqV += 2.4
end
elseif not r.wasGrounded then
r.sqV -= clamp(-r.airVy * 0.05, 0.5, 3.2)
end
r.wasGrounded = grounded
local stepSign = math.sin(r.phase) >= 0
if stepSign ~= r.stepSign then
r.stepSign = stepSign
if grounded and speed > 3 then
r.sqV -= 0.55 * clamp(sp, 0, 1)
end
end
r.sqV += (-260 * r.sq - 15 * r.sqV) * dt
r.sq += r.sqV * dt
local torsoCF = torso.CFrame
local W, H = r.W, r.H
local rel = Vector3.new(
math.sin(r.phase) * 0.06 * sp,
EGG_Y + math.abs(math.sin(r.phase)) * 0.14 * sp + (grounded and 0 or 0.2) + r.sq * 0.2,
-(0.5 + W * 0.5 * 0.9 + 0.12)
)
if r.panic > 0.02 then
local t = now * 45
rel += Vector3.new(math.noise(t, 1.1), math.noise(t, 2.1), math.noise(t, 3.1)) * 0.07 * r.panic
end
local reach = W * 0.5 - 0.12 - 0.08 * r.panic
local okArms, errArms = pcall(function()
for _, s in ipairs(r.sides) do
local sh = s.sh
local c0 = s.c0sh
local c1 = sh.C1
local S = c0.Position
local T = rel + Vector3.new(s.sign * reach, -H * 0.10, 0)
local dirU, f
if s.el then
dirU, f = reachArm(S, T, s.L1, s.L2, Vector3.new(s.sign * 0.7, -0.7, 0.3))
else
dirU = (T - S).Unit
end
local a0 = -((c0 * c1:Inverse()).UpVector)
local Rp = rotBetween(a0, dirU)
local Jd = CFrame.new(c0.Position) * Rp * c0.Rotation
sh.C0 = c0:Lerp(Jd * sh.Transform:Inverse(), r.alpha)
if s.el then
local uaCF = torsoCF * Jd * c1:Inverse()
local el = s.el
local c0e, c1e = s.c0el, el.C1
local a0e = -((c0e * c1e:Inverse()).UpVector)
local fLocal = uaCF:VectorToObjectSpace(torsoCF:VectorToWorldSpace(f))
local Jde = CFrame.new(c0e.Position) * rotBetween(a0e, fLocal) * c0e.Rotation
el.C0 = c0e:Lerp(Jde * el.Transform:Inverse(), r.alpha)
if s.wr then
s.wr.C0 = s.c0wr:Lerp(s.c0wr * s.wr.Transform:Inverse(), r.alpha)
end
end
end
end)
if not okArms and not r.armWarned then
r.armWarned = true
warn("[AnimPack] carry arms could not be posed (egg still shows): " .. tostring(errArms))
end
if r.waist then
local lean = (0.10 + clamp(sp, 0, 1) * 0.07) * r.alpha
local sway = math.sin(r.phase) * 0.035 * clamp(sp, 0, 1) * r.alpha
r.waist.C0 = r.c0waist * CFrame.Angles(lean, 0, sway)
end
local center = torsoCF:PointToWorldSpace(rel)
local roll = math.sin(r.phase) * 0.06 * sp
local pitch = 0
if r.panic > 0.02 then
roll += math.noise(now * 38, 7.1) * 0.22 * r.panic
pitch += math.noise(now * 38, 8.1) * 0.15 * r.panic
end
local orient = torsoCF.Rotation * CFrame.Angles(0, math.pi, 0) * CFrame.Angles(pitch, 0, roll)
local centerCF = CFrame.new(center) * orient
r.lastCenterCF = centerCF
local pop = easeOutBack(clamp(r.age / 0.45, 0, 1))
local sy = clamp(1 + r.sq, 0.6, 1.4)
local sxz = 1 / math.sqrt(sy)
local sc = Vector3.new(sxz * pop, sy * pop, sxz * pop)
poseEgg(r.items, centerCF * CFrame.new(0, -r.H / 2 * sc.Y, 0), sc)
if r.light then
r.light.Brightness = 1.1 + r.panic * math.sin(now * 40) * 0.9
end
if r.spark then
r.spark.Rate = 7 + 30 * r.panic
end
return true
end
local function refresh(p)
local char = p.Character
local id = p:GetAttribute("CarriedEgg")
local want = (typeof(id) == "string" and id ~= "" and Config.Eggs[id]) and id or nil
local prev = lastEgg[p]
lastEgg[p] = want
if prev and not want then
local hrp = char and char:FindFirstChild("HumanoidRootPart")
if hrp then
table.insert(Shared.drops, { pos = hrp.Position, t = os.clock() })
end
end
local r = rigs[p]
if r and (r.eggId ~= want or r.char ~= char) then
endRig(p, r, want == nil and r.char == char)
r = nil
end
if want and not r and char then
local hum = char:FindFirstChildOfClass("Humanoid")
local hrp = char:FindFirstChild("HumanoidRootPart")
if hum and hrp then
startRig(p, char, hum, hrp, want)
local nr = rigs[p]
if nr then
local pos = (nr.lastCenterCF and nr.lastCenterCF.Position) or hrp.Position
local fx = fxPoint(CFrame.new(pos), 1.5)
makeEmitter(fx, { colors = { WHITE, nr.glow }, size = { 0.8, 0 }, life = { 0.4, 0.8 }, speed = { 5, 12 }, acc = Vector3.new(0, -6, 0) }):Emit(18)
end
end
end
end
local function watch(p)
p:GetAttributeChangedSignal("CarriedEgg"):Connect(function() refresh(p) end)
p.CharacterAdded:Connect(function() task.defer(refresh, p) end)
p.CharacterRemoving:Connect(function() task.defer(refresh, p) end)
refresh(p)
end
for _, p in ipairs(Players:GetPlayers()) do
watch(p)
end
Players.PlayerAdded:Connect(watch)
Players.PlayerRemoving:Connect(function(p)
local r = rigs[p]
if r then
rigs[p] = nil
r.model:Destroy()
end
lastEgg[p] = nil
end)
RunService.Hea
-- [SCRIPT TRUNCATED]]]

=== SCRIPT: StarterPlayer/StarterPlayerScripts/EggCarryClient (LocalScript) ===
[[local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local player = Players.LocalPlayer
local last = nil
local function apply()
	local id = player:GetAttribute("CarriedEgg")
	local carrying = typeof(id) == "string" and id ~= ""
	if last == carrying then
		return
	end
	last = carrying
	task.spawn(function()
		for _ = 1, 10 do
			local ok = pcall(function()
				StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, not carrying)
			end)
			if ok then
				break
			end
			task.wait(0.5)
		end
	end)
end
player:GetAttributeChangedSignal("CarriedEgg"):Connect(apply)
apply()
