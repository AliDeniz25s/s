local Players = game:GetService("Players")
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
