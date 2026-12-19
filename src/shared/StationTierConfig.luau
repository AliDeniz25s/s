--[[
  ReplicatedStorage.StationTierConfig   (ModuleScript)
  The ONE place where treadmill / trampoline tiers are defined (names, gains, prices). Nothing else needs editing.

  Fields
    name        shown in the upgrade GUI and on the machine
    model       name of the Model inside ReplicatedStorage.StationTierModels (tier 1 leaves it out: it uses the plot's own machine)
    preview     model the upgrade GUI shows (every tier has one, tier 1 included)
    speedGain   speed per second   (treadmill)       before the player's trail multiplier
    jumpGain    jump per bounce    (trampoline)      before the player's trail multiplier
    moneyGain   money per second / per bounce
    padTop      trampoline only: height of the bounce surface above the pad's centre
    cost        cash price to upgrade INTO this tier (tier 1 is free)
    accent      colour of the tier in the GUI (hex)
    blurb       one-line description in the GUI

  Machine screens (treadmill) show the gains that were current when the models were installed. If you change a gain
  here, also change the text on that tier's Screen (or just re-run the model installer after editing its numbers).
]]

return {
	Treadmill = {
		anchor = "Belt",
		[1] = { name = "Pebble Pacer", preview = "Treadmill_T1", speedGain = 5, moneyGain = 25, cost = 0, accent = "D6C08C", blurb = "Stone slab, timber rails. Everyone starts somewhere." },
		[2] = { name = "Rustbucket Rambler", model = "Treadmill_T2", preview = "Treadmill_T2", speedGain = 12, moneyGain = 60, cost = 1500, accent = "FF9623", blurb = "Salvaged scrap with attitude. Loud, rusty, reliable." },
		[3] = { name = "Zapstride", model = "Treadmill_T3", preview = "Treadmill_T3", speedGain = 28, moneyGain = 140, cost = 7500, accent = "FFF046", blurb = "Tesla coils crackle with every single step." },
		[4] = { name = "Chromedrift", model = "Treadmill_T4", preview = "Treadmill_T4", speedGain = 65, moneyGain = 320, cost = 35000, accent = "5AA0FF", blurb = "Race-tuned chrome with a wing at the back." },
		[5] = { name = "Midas Marathon", model = "Treadmill_T5", preview = "Treadmill_T5", speedGain = 150, moneyGain = 740, cost = 150000, accent = "FFC42D", blurb = "Gold, marble and a finish line that never ends." },
		[6] = { name = "Gemstorm Galloper", model = "Treadmill_T6", preview = "Treadmill_T6", speedGain = 350, moneyGain = 1700, cost = 600000, accent = "F046DC", blurb = "Crystal shards hum louder the faster you run." },
		[7] = { name = "Sunforge Skystrider", model = "Treadmill_T7", preview = "Treadmill_T7", speedGain = 800, moneyGain = 3900, cost = 2500000, accent = "FF8C1E", blurb = "Forged inside a star. Runs hotter than the sun." },
		[8] = { name = "Cometstep Colossus", model = "Treadmill_T8", preview = "Treadmill_T8", speedGain = 2000, moneyGain = 9000, cost = 10000000, accent = "8C5AFF", blurb = "Sprint through a portal with a comet on your tail." },
	},
	Trampoline = {
		anchor = "BouncePad",
		[1] = { name = "Bouncy Doormat", preview = "Trampoline_T1", jumpGain = 8, moneyGain = 30, padTop = 0.25, cost = 0, accent = "D6B07A", blurb = "Wipe your feet, then bounce." },
		[2] = { name = "Springcrate", model = "Trampoline_T2", preview = "Trampoline_T2", jumpGain = 19, moneyGain = 70, padTop = 0.275, cost = 1500, accent = "FF9628", blurb = "Wooden crate, big springs, zero chill." },
		[3] = { name = "Boingatron", model = "Trampoline_T3", preview = "Trampoline_T3", jumpGain = 44, moneyGain = 160, padTop = 0.25, cost = 7500, accent = "50EBFF", blurb = "Beep boop BOING. A toy robot with a lot of heart." },
		[4] = { name = "Jellyjump", model = "Trampoline_T4", preview = "Trampoline_T4", jumpGain = 100, moneyGain = 370, padTop = 0.3, cost = 35000, accent = "FF6EAA", blurb = "Wobbly pudding. Jump in, try not to stick." },
		[5] = { name = "Pogo Palace", model = "Trampoline_T5", preview = "Trampoline_T5", jumpGain = 230, moneyGain = 850, padTop = 0.3, cost = 150000, accent = "FFC42D", blurb = "A castle fit for a bouncing king." },
		[6] = { name = "Cloudhopper Deluxe", model = "Trampoline_T6", preview = "Trampoline_T6", jumpGain = 530, moneyGain = 1950, padTop = 0.275, cost = 600000, accent = "9FD2FF", blurb = "Hop between clouds and chase the rainbow." },
		[7] = { name = "Starlaunch Pad", model = "Trampoline_T7", preview = "Trampoline_T7", jumpGain = 1200, moneyGain = 4500, padTop = 0.3, cost = 2500000, accent = "6EF0FF", blurb = "Four boosters and big orbital ambitions." },
		[8] = { name = "Skyhook Singularity", model = "Trampoline_T8", preview = "Trampoline_T8", jumpGain = 2800, moneyGain = 10000, padTop = 0.325, cost = 10000000, accent = "8C5AFF", blurb = "Bend space and bounce through a black hole." },
	},
}
