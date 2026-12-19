local Config = {}
-- ===================================================================================================
--  SHOP CONFIG: every number, price and id lives here.
--  Pack reward = max(Base, Percent of what the player already has) x their gain multiplier
--  -> a normal small amount at the start, bigger and bigger as the player's stats grow.
--  ProductId / PassId = 0 means "not created yet": hidden from players, greyed "SOON" card in Studio only.
-- ===================================================================================================
Config.ShowSoon = game:GetService("RunService"):IsStudio()   -- set to true to show SOON cards to players too

Config.SPEED = {
	{ Title = "Speed Pack I", Tag = "", ProductId = 3742702629, Price = 15, Base = 2, Percent = 0.02 },
	{ Title = "Speed Pack II", Tag = "POPULAR", ProductId = 3742704121, Price = 35, Base = 5, Percent = 0.05 },
	{ Title = "Speed Pack III", Tag = "BEST VALUE", ProductId = 3742704179, Price = 79, Base = 12, Percent = 0.12 },
	{ Title = "Speed Pack IV", Tag = "HOT", ProductId = 3746800997, Price = 199, Base = 30, Percent = 0.25 },
	{ Title = "Speed Pack MAX", Tag = "MAX POWER", ProductId = 3746801159, Price = 499, Base = 80, Percent = 0.60 },
	{ Title = "Speed Pack ULTRA", Tag = "ULTIMATE", ProductId = 3746831487, Price = 999, Base = 200, Percent = 1.50 },
	{ Title = "Speed Pack OMEGA", Tag = "LIMITED", ProductId = 3746826102, Price = 1999, Base = 500, Percent = 3.50 },
}
Config.JUMP = {
	{ Title = "Jump Pack I", Tag = "", ProductId = 3742704252, Price = 15, Base = 3, Percent = 0.02 },
	{ Title = "Jump Pack II", Tag = "POPULAR", ProductId = 3742704317, Price = 35, Base = 7, Percent = 0.05 },
	{ Title = "Jump Pack III", Tag = "BEST VALUE", ProductId = 3742704431, Price = 79, Base = 15, Percent = 0.12 },
	{ Title = "Jump Pack IV", Tag = "HOT", ProductId = 3746801283, Price = 199, Base = 35, Percent = 0.25 },
	{ Title = "Jump Pack MAX", Tag = "MAX POWER", ProductId = 3746801485, Price = 499, Base = 90, Percent = 0.60 },
	{ Title = "Jump Pack ULTRA", Tag = "ULTIMATE", ProductId = 3746831357, Price = 999, Base = 220, Percent = 1.50 },
	{ Title = "Jump Pack OMEGA", Tag = "LIMITED", ProductId = 3746826342, Price = 1999, Base = 550, Percent = 3.50 },
}
Config.MONEY = {
	{ Title = "Pocket Cash", Tag = "", ProductId = 3746408779, Price = 25, Base = 5000, Percent = 0.05 },
	{ Title = "Cash Stack", Tag = "POPULAR", ProductId = 3746408955, Price = 75, Base = 25000, Percent = 0.15 },
	{ Title = "Cash Crate", Tag = "", ProductId = 3746409172, Price = 199, Base = 120000, Percent = 0.40 },
	{ Title = "Cash Vault", Tag = "BEST VALUE", ProductId = 3746409459, Price = 499, Base = 500000, Percent = 1.00 },
	{ Title = "Cash Mountain", Tag = "MAX POWER", ProductId = 3746801645, Price = 999, Base = 2000000, Percent = 3.00 },
	{ Title = "Cash Galaxy", Tag = "ULTIMATE", ProductId = 3746831263, Price = 1999, Base = 6000000, Percent = 7.00 },
	{ Title = "Cash Universe", Tag = "LIMITED", ProductId = 3746826500, Price = 3999, Base = 20000000, Percent = 16.00 },
}
-- Passes. Optional effect fields:  AddSpeed / AddJump = extra gain multiplier (0.75 = +75%),
--                                  FlatSpeed / FlatJump = permanent extra stat.
Config.PASSES = {
	{ Key = "SuperStarter", PassId = 2116705387, Title = "HYPER STARTER PACK", Tag = "BEST VALUE", Price = 149, Worth = 600,
		Desc = "The ultimate head start. Pays for itself in minutes.",
		Perks = { "INSTANT free boost: 10% of your Speed, Jump and Cash (with a big minimum)", "+25% on EVERY speed / jump gain forever (packs, pets, all)", "+50 permanent Speed and +60 permanent Jump" } },
	{ Key = "DiamondVIP", PassId = 2123555461, Title = "DIAMOND VIP", Tag = "ULTIMATE", Price = 599, Worth = 900,
		Desc = "The highest rank in the whole game.",
		Perks = { "+100% on EVERY speed / jump gain forever", "Shiny cyan [DIAMOND] tag over your head", "Stacks with VIP, 2x passes and the Starter Pack" },
		AddSpeed = 1, AddJump = 1 },
	{ Key = "VIP", PassId = 2124022530, Title = "VIP", Tag = "NEW", Price = 249, Worth = 500,
		Desc = "Be the star of the server.",
		Perks = { "+50% on EVERY speed / jump gain forever", "Golden [VIP] tag over your head", "Stacks with 2x passes and the Starter Pack" } },
	{ Key = "DoubleSpeed", PassId = 2118265325, Title = "2x Speed", Tag = "MOST POPULAR", Price = 99, Worth = 0,
		Desc = "Doubles ALL the speed you earn: packs, pets, everything.", Perks = {} },
	{ Key = "DoubleJump", PassId = 2116555326, Title = "2x Jump", Tag = "", Price = 99, Worth = 0,
		Desc = "Doubles ALL the jump you earn: packs, pets, everything.", Perks = {} },
	{ Key = "LightningLegs", PassId = 2126612780, Title = "Lightning Legs", Tag = "NEW", Price = 129, Worth = 0,
		Desc = "+75% on every speed gain, forever.", Perks = { "Stacks with 2x Speed, VIP and potions" }, AddSpeed = 0.75 },
	{ Key = "RocketBoots", PassId = 2126131026, Title = "Rocket Boots", Tag = "NEW", Price = 129, Worth = 0,
		Desc = "+75% on every jump gain, forever.", Perks = { "Stacks with 2x Jump, VIP and potions" }, AddJump = 0.75 },
	{ Key = "TitanStats", PassId = 2123593344, Title = "TITAN STATS", Tag = "HOT", Price = 199, Worth = 350,
		Desc = "Start every run like a veteran.", Perks = { "+100 permanent Speed", "+100 permanent Jump" }, FlatSpeed = 100, FlatJump = 100 },
	{ Key = "ShieldKeeper", PassId = 2123789374, Title = "Egg Guardian", Tag = "NEW", Price = 89, Worth = 0,
		Desc = "A free Egg Shield every 10 minutes (keeps up to 5).", Perks = { "Monsters cannot steal your egg while you have a shield" } },
	{ Key = "GoldenTrail", PassId = 2124017050, Title = "Golden Trail", Tag = "", Price = 59, Worth = 0,
		Desc = "A glowing golden trail follows every step you take.", Perks = {} },
	{ Key = "RainbowAura", PassId = 2127144679, Title = "Rainbow Aura", Tag = "", Price = 79, Worth = 0,
		Desc = "Rainbow sparkles swirl around you everywhere you go.", Perks = {} },
	{ Key = "GravityFeather", PassId = 2116951344, Title = "Low Gravity Mode", Tag = "", Price = 79, Worth = 0,
		Desc = "Floaty, higher jumps that feel amazing, and easier stages.", Perks = {} },
	-- v5 passes
	{ Key = "MegaSpeed", PassId = 2125615482, Title = "MEGA Speed", Tag = "HOT", Price = 249, Worth = 0,
		Desc = "+150% on every speed gain, forever.", Perks = { "Stacks with every other speed bonus" }, AddSpeed = 1.5 },
	{ Key = "MegaJump", PassId = 2125309660, Title = "MEGA Jump", Tag = "HOT", Price = 249, Worth = 0,
		Desc = "+150% on every jump gain, forever.", Perks = { "Stacks with every other jump bonus" }, AddJump = 1.5 },
	{ Key = "ColossusStats", PassId = 2123895246, Title = "COLOSSUS STATS", Tag = "ULTIMATE", Price = 449, Worth = 0,
		Desc = "A giant permanent head start.", Perks = { "+500 permanent Speed", "+500 permanent Jump" }, FlatSpeed = 500, FlatJump = 500 },
	{ Key = "CashMachine", PassId = 2124033180, Title = "Cash Machine", Tag = "NEW", Price = 199, Worth = 0,
		Desc = "Free cash every minute while you play.", Perks = { "1% of your cash each minute (at least 1,000)" }, CashPercent = 0.01, CashMin = 1000 },
	{ Key = "CashBooster", PassId = 2123681619, Title = "2x Shop Cash", Tag = "NEW", Price = 299, Worth = 0,
		Desc = "Cash packs and bundle cash give double.", Perks = {}, CashBonus = 1 },
	{ Key = "PotionMaster", PassId = 2124209043, Title = "Potion Master", Tag = "", Price = 149, Worth = 0,
		Desc = "Potions and kits you buy last 50% longer.", Perks = {}, PotionTime = 0.5 },
	{ Key = "ShieldDoubler", PassId = 2126700829, Title = "Shield Doubler", Tag = "", Price = 149, Worth = 0,
		Desc = "Shield packs and kits you buy give double.", Perks = {}, ShieldBonus = 1 },
	{ Key = "AutoTrainer", PassId = 2125165731, Title = "Auto Trainer", Tag = "NEW", Price = 179, Worth = 0,
		Desc = "Train without doing anything.", Perks = { "Free speed and jump every 30 seconds" }, TrainBase = 2 },
	{ Key = "FlameSteps", PassId = 2126233035, Title = "Flame Steps", Tag = "", Price = 69, Worth = 0,
		Desc = "Fire burns at your feet wherever you run.", Perks = {} },
	{ Key = "NeonGlow", PassId = 2126814851, Title = "Neon Glow", Tag = "", Price = 49, Worth = 0,
		Desc = "A bright neon outline around your character.", Perks = {} },
	-- v6 passes
	{ Key = "UltraSpeed", PassId = 2124001261, Title = "ULTRA Speed", Tag = "ULTIMATE", Price = 599, Worth = 0,
		Desc = "+300% on every speed gain, forever.", Perks = { "Stacks with every other speed bonus" }, AddSpeed = 3 },
	{ Key = "UltraJump", PassId = 2123815379, Title = "ULTRA Jump", Tag = "ULTIMATE", Price = 599, Worth = 0,
		Desc = "+300% on every jump gain, forever.", Perks = { "Stacks with every other jump bonus" }, AddJump = 3 },
	{ Key = "KingCrown", PassId = 2126568839, Title = "KING", Tag = "LIMITED", Price = 999, Worth = 0,
		Desc = "Rule the server.", Perks = { "+200% on every speed and jump gain", "Royal [KING] tag over your head" }, AddSpeed = 2, AddJump = 2 },
	{ Key = "GodStats", PassId = 2127102757, Title = "GOD STATS", Tag = "ULTIMATE", Price = 999, Worth = 0,
		Desc = "The biggest head start there is.", Perks = { "+2500 permanent Speed", "+2500 permanent Jump" }, FlatSpeed = 2500, FlatJump = 2500 },
	{ Key = "CashTycoon", PassId = 2123641611, Title = "Cash Tycoon", Tag = "HOT", Price = 499, Worth = 0,
		Desc = "A bigger free income while you play.", Perks = { "2% of your cash each minute (at least 5,000)", "Adds to Cash Machine" }, CashPercent = 0.02, CashMin = 5000 },
	{ Key = "CashOverdrive", PassId = 2123679653, Title = "Cash Overdrive", Tag = "NEW", Price = 449, Worth = 0,
		Desc = "Even more cash from packs and bundles.", Perks = { "+100% shop cash, adds to 2x Shop Cash" }, CashBonus = 1 },
	{ Key = "EliteTrainer", PassId = 2123937302, Title = "Elite Trainer", Tag = "NEW", Price = 399, Worth = 0,
		Desc = "Much faster training without doing anything.", Perks = { "Every 30 seconds, adds to Auto Trainer" }, TrainBase = 6 },
	{ Key = "PotionLegend", PassId = 2124143134, Title = "Potion Legend", Tag = "", Price = 249, Worth = 0,
		Desc = "Potions and kits you buy last 50% longer.", Perks = { "Adds to Potion Master" }, PotionTime = 0.5 },
	{ Key = "ShieldLegend", PassId = 2123853291, Title = "Shield Legend", Tag = "", Price = 249, Worth = 0,
		Desc = "More shields from every shield purchase.", Perks = { "+100% shields, adds to Shield Doubler" }, ShieldBonus = 1 },
	{ Key = "FrostTrail", PassId = 2127464253, Title = "Frost Trail", Tag = "", Price = 59, Worth = 0,
		Desc = "An icy blue trail follows every step you take.", Perks = {} },
}
Config.PotionBonus = 1   -- +100% on all speed / jump gains while a potion is active (x2)
Config.POTIONS = {
	{ Title = "Gain Potion 30 min", Tag = "", ProductId = 3746419160, Price = 39, Minutes = 30 },
	{ Title = "Gain Potion 2 hours", Tag = "POPULAR", ProductId = 3746419344, Price = 99, Minutes = 120 },
	{ Title = "Gain Potion 8 hours", Tag = "BEST VALUE", ProductId = 3746419479, Price = 249, Minutes = 480 },
	{ Title = "Gain Potion 24 hours", Tag = "MAX POWER", ProductId = 3746803506, Price = 499, Minutes = 1440 },
	{ Title = "Gain Potion 72 hours", Tag = "LIMITED", ProductId = 3746831016, Price = 999, Minutes = 4320 },
	{ Title = "Gain Potion 7 days", Tag = "ULTIMATE", ProductId = 3746831126, Price = 1999, Minutes = 10080 },
}
Config.SHIELDS = {
	{ Title = "Egg Shield x3", Tag = "", ProductId = 3746419804, Price = 29, Count = 3 },
	{ Title = "Egg Shield x10", Tag = "POPULAR", ProductId = 3746419914, Price = 79, Count = 10 },
	{ Title = "Egg Shield x30", Tag = "BEST VALUE", ProductId = 3746420019, Price = 199, Count = 30 },
	{ Title = "Egg Shield x100", Tag = "MAX POWER", ProductId = 3746803607, Price = 399, Count = 100 },
	{ Title = "Egg Shield x300", Tag = "BEST VALUE", ProductId = 3746830882, Price = 899, Count = 300 },
	{ Title = "Egg Shield x1000", Tag = "ULTIMATE", ProductId = 3746826734, Price = 2499, Count = 1000 },
}
-- Kits: a potion and shields in one purchase.
Config.KITS = {
	{ Title = "Survival Kit", Tag = "NEW", ProductId = 3746830802, Price = 89, Minutes = 60, Count = 8 },
	{ Title = "Raid Kit", Tag = "HOT", ProductId = 3746830679, Price = 249, Minutes = 360, Count = 25 },
	{ Title = "Starter Kit", Tag = "", ProductId = 3746826920, Price = 49, Minutes = 30, Count = 3 },
	{ Title = "Mega Kit", Tag = "POPULAR", ProductId = 3746827179, Price = 599, Minutes = 1440, Count = 75 },
	{ Title = "Ultimate Kit", Tag = "BEST VALUE", ProductId = 3746827324, Price = 1499, Minutes = 4320, Count = 250 },
}
-- Server gifts: EVERY player in the server gets the reward, the buyer included.
Config.SERVER = {
	{ Title = "Server Party 15 min", Tag = "NEW", ProductId = 3746830200, Price = 99, Minutes = 15, Count = 0 },
	{ Title = "Server Party 1 hour", Tag = "HOT", ProductId = 3746830057, Price = 299, Minutes = 60, Count = 0 },
	{ Title = "Shield Rain", Tag = "NEW", ProductId = 3746829911, Price = 149, Minutes = 0, Count = 3 },
	{ Title = "Server Party 3 hours", Tag = "BEST VALUE", ProductId = 3746827535, Price = 699, Minutes = 180, Count = 0 },
	{ Title = "Shield Storm", Tag = "HOT", ProductId = 3746827701, Price = 399, Minutes = 0, Count = 10 },
	{ Title = "Server Festival", Tag = "ULTIMATE", ProductId = 3746827836, Price = 999, Minutes = 180, Count = 10 },
	{ Title = "Speed Rain", Tag = "NEW", ProductId = 3746828012, Price = 149, Minutes = 0, Count = 0, Items = { { "Speed", 2 } } },
	{ Title = "Jump Rain", Tag = "NEW", ProductId = 3746828316, Price = 149, Minutes = 0, Count = 0, Items = { { "Jump", 2 } } },
	{ Title = "Cash Rain", Tag = "NEW", ProductId = 3746828469, Price = 299, Minutes = 0, Count = 0, Items = { { "Money", 2 } } },
}
Config.KEEPER = { Every = 600, Max = 5 }   -- Egg Guardian pass: 1 free shield every 10 min, up to 5
Config.VIP = { MultBonus = 0.5 }
Config.STARTER = {
	MultBonus = 0.25,        -- +25% on speed / jump gains (adds to the 2x passes: 2x + starter = 2.25x)
	FlatSpeed = 50,          -- permanent extra Speed stat
	FlatJump = 60,           -- permanent extra Jump stat
	InstantPercent = 0.10,   -- one-time gift: this share of your current Speed / Jump / Cash...
	InstantMinSpeed = 500,   -- ...but never less than this
	InstantMinJump = 500,
	InstantMinMoney = 25000,
}
-- Bundles (Developer Products). Items = { kind, tier index in SPEED / JUMP / MONEY }.
Config.BUNDLES = {
	{ Title = "Duo Pack", Tag = "STARTER DEAL", ProductId = 3746622962, Price = 59, Items = { { "Speed", 3 }, { "Jump", 3 } } },
	{ Title = "Triple Crown", Tag = "MOST POPULAR", ProductId = 3746623083, Price = 149, Items = { { "Speed", 3 }, { "Jump", 3 }, { "Money", 3 } } },
	{ Title = "MEGA BUNDLE", Tag = "BEST VALUE", ProductId = 3746623170, Price = 349, Items = { { "Speed", 3 }, { "Jump", 3 }, { "Money", 4 }, { "Speed", 3 }, { "Jump", 3 } } },
	{ Title = "Speed Demon", Tag = "NEW", ProductId = 3746803870, Price = 99, Items = { { "Speed", 3 }, { "Speed", 4 } } },
	{ Title = "Sky Walker", Tag = "NEW", ProductId = 3746804017, Price = 99, Items = { { "Jump", 3 }, { "Jump", 4 } } },
	{ Title = "Cash Rush", Tag = "", ProductId = 3746804112, Price = 129, Items = { { "Money", 2 }, { "Money", 3 } } },
	{ Title = "WHALE VAULT", Tag = "LIMITED", ProductId = 3746804216, Price = 999, Items = { { "Speed", 5 }, { "Jump", 5 }, { "Money", 5 } } },
	{ Title = "Double Trouble", Tag = "HOT", ProductId = 3746830444, Price = 349, Items = { { "Speed", 4 }, { "Jump", 4 } } },
	{ Title = "GRAND SLAM", Tag = "ULTIMATE", ProductId = 3746830563, Price = 2999, Items = { { "Speed", 6 }, { "Jump", 6 }, { "Money", 6 } } },
	{ Title = "Rookie Deal", Tag = "", ProductId = 3746828596, Price = 49, Items = { { "Speed", 2 }, { "Jump", 2 } } },
	{ Title = "Pro Pack", Tag = "POPULAR", ProductId = 3746829099, Price = 599, Items = { { "Speed", 4 }, { "Jump", 4 }, { "Money", 4 } } },
	{ Title = "Legend Pack", Tag = "BEST VALUE", ProductId = 3746829272, Price = 999, Items = { { "Speed", 5 }, { "Jump", 5 }, { "Money", 4 } } },
	{ Title = "Cash Combo", Tag = "", ProductId = 3746829475, Price = 499, Items = { { "Money", 3 }, { "Money", 4 } } },
	{ Title = "Speed Overload", Tag = "HOT", ProductId = 3746829571, Price = 999, Items = { { "Speed", 5 }, { "Speed", 6 } } },
	{ Title = "Jump Overload", Tag = "HOT", ProductId = 3746829655, Price = 999, Items = { { "Jump", 5 }, { "Jump", 6 } } },
}

-- ---------------------------------------------------------------------------------------------------
local KIND_LIST = { Speed = "SPEED", Jump = "JUMP", Money = "MONEY" }
function Config.tierOf(kind, index)
	local list = KIND_LIST[kind] and Config[KIND_LIST[kind]]
	return list and list[index]
end
function Config.bundleWorth(bundle)
	local total = 0
	for _, it in ipairs(bundle.Items) do
		local t = Config.tierOf(it[1], it[2])
		if t then total += t.Price end
	end
	return total
end
function Config.gain(tier, currentStat, multiplier)
	local viaPercent = math.floor(math.max(0, currentStat or 0) * tier.Percent + 0.5)
	return math.max(tier.Base, viaPercent) * math.max(1, multiplier or 1)
end
function Config.listed(entry, idField)
	return (entry[idField or "ProductId"] or 0) > 0 or Config.ShowSoon == true
end
local SUFFIX = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc" }
function Config.format(n)
	n = tonumber(n) or 0
	local neg = n < 0
	n = math.abs(n)
	local i = 1
	while n >= 1000 and i < #SUFFIX do
		n = n / 1000
		i += 1
	end
	local s
	if i == 1 then
		s = tostring(math.floor(n + 0.5))
	elseif n >= 100 then
		s = string.format("%.0f", n)
	elseif n >= 10 then
		s = string.format("%.1f", n)
	else
		s = string.format("%.2f", n)
	end
	return (neg and "-" or "") .. s .. SUFFIX[i]
end
Config.VERSION = 6
require(game:GetService("ReplicatedStorage"):WaitForChild("ShopExtra"))(Config)
require(game:GetService("ReplicatedStorage"):WaitForChild("ShopOrder"))(Config)
return Config
