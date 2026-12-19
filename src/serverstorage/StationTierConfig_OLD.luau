--[[
  ReplicatedStorage.StationTierConfig   (ModuleScript)
  The ONE place where treadmill / trampoline tiers are defined. Nothing else needs editing.

  HOW TO ADD A TIER
   1. Build the machine as a Model. Copy an existing treadmill / trampoline and change it, so that:
        - the anchor part has the same name ("Belt" for treadmills, "BouncePad" for trampolines)
        - every part is a DIRECT child of the Model (the treadmill stripes are Stripe1, Stripe2 ...,
          the trampoline can have a "Disc" part with a ParticleEmitter for the bounce burst)
        - the anchor part faces the same way as in the original (the script lines the anchor part up
          with the spot where the tier 1 machine stands, so your model replaces it exactly there)
      Put the finished Model in  ReplicatedStorage > StationTierModels  and name it e.g. Treadmill_T2.
   2. Add a line below with that model name and the gains. Tiers must be numbered 1, 2, 3 ... with no gaps.
   3. Upgrade a player from your shop script (server side):
          _G.SetStationTier(player, "Treadmill", 2)
      The player's old machine is replaced by the new one right away (only on their own screen, like
      today), a running session is stopped, and the tier is saved with their data.
      Read it with  _G.GetStationTier(player, "Treadmill")  (returns 1 if they never upgraded).

  Fields
    name        shown nowhere yet, handy for your own shop UI
    model       name of the Model inside StationTierModels (leave out for tier 1: it uses the plot's own machine)
    speedGain   speed per second   (treadmill)       before the player's trail multiplier
    jumpGain    jump per bounce    (trampoline)      before the player's trail multiplier
    moneyGain   money per second / per bounce
    padTop      trampoline only: height of the bounce surface above the pad's centre (default 0.25)
]]

return {
	Treadmill = {
		anchor = "Belt",
		[1] = { name = "Basic Treadmill", speedGain = 5, moneyGain = 25 },
		-- [2] = { name = "Pro Treadmill", model = "Treadmill_T2", speedGain = 12, moneyGain = 60 },
	},
	Trampoline = {
		anchor = "BouncePad",
		[1] = { name = "Basic Trampoline", jumpGain = 8, moneyGain = 30 },
		-- [2] = { name = "Pro Trampoline", model = "Trampoline_T2", jumpGain = 20, moneyGain = 70 },
	},
}
