-- ReplicatedStorage.ShopExtra : builds the extra developer products
return function(Config)
	local N = { Speed = 300, Jump = 300, Money = 300, Potion = 150, Shield = 150, Duo = 150, Triple = 150, CashSpeed = 75, CashJump = 75, Party = 50, Storm = 50, Rain = 17 }

	local function tag(i)
		if i % 25 == 0 then return "ULTIMATE" end
		if i % 10 == 0 then return "BEST VALUE" end
		if i % 7 == 0 then return "HOT" end
		if i % 5 == 0 then return "POPULAR" end
		return ""
	end
	local function name(prefix, i)
		return string.format("%s %03d", prefix, i)
	end
	local function add(list, entry)
		entry.ProductId = 0
		table.insert(list, entry)
	end

	local first = { Speed = #Config.SPEED, Jump = #Config.JUMP, Money = #Config.MONEY }

	for i = 1, N.Speed do
		local price = 9 + i * 10
		add(Config.SPEED, { Title = name("Speed Surge", i), Tag = tag(i), Price = price, Base = math.max(2, math.floor(price * 0.16)), Percent = price * 0.0012 })
	end
	for i = 1, N.Jump do
		local price = 9 + i * 10
		add(Config.JUMP, { Title = name("Jump Surge", i), Tag = tag(i), Price = price, Base = math.max(3, math.floor(price * 0.18)), Percent = price * 0.0012 })
	end
	for i = 1, N.Money do
		local price = 9 + i * 10
		add(Config.MONEY, { Title = name("Cash Drop", i), Tag = tag(i), Price = price, Base = math.max(price * 200, math.floor(price * price * 1.2)), Percent = price * 0.002 })
	end
	for i = 1, N.Potion do
		add(Config.POTIONS, { Title = name("Gain Brew", i), Tag = tag(i), Price = 19 + i * 12, Minutes = i * 60 })
	end
	for i = 1, N.Shield do
		add(Config.SHIELDS, { Title = name("Shield Crate", i), Tag = tag(i), Price = 14 + i * 11, Count = i * 5 })
	end
	local k = 0
	for hours = 1, 10 do
		for s = 1, 20 do
			k += 1
			add(Config.KITS, { Title = name("Gear Kit", k), Tag = tag(k), Price = hours * 22 + s * 12, Minutes = hours * 60, Count = s * 5 })
		end
	end
	for i = 1, N.Party do
		add(Config.SERVER, { Title = name("Mega Party", i), Tag = tag(i), Price = 89 + i * 20, Minutes = i * 10, Count = 0 })
	end
	for i = 1, N.Storm do
		add(Config.SERVER, { Title = name("Shield Shower", i), Tag = tag(i), Price = 99 + i * 30, Minutes = 0, Count = i })
	end
	for _, kind in ipairs({ "Speed", "Jump", "Money" }) do
		local label = kind == "Money" and "Cash" or kind
		for i = 1, N.Rain do
			local index = first[kind] + i
			local tier = Config.tierOf(kind, index)
			if tier then
				add(Config.SERVER, { Title = name(label .. " Storm", i), Tag = tag(i), Price = tier.Price * 5, Minutes = 0, Count = 0, Items = { { kind, index } } })
			end
		end
	end
	local function bundle(prefix, i, kinds)
		local items, worth = {}, 0
		for _, kind in ipairs(kinds) do
			local index = first[kind] + i
			local tier = Config.tierOf(kind, index)
			if not tier then return end
			table.insert(items, { kind, index })
			worth += tier.Price
		end
		add(Config.BUNDLES, { Title = name(prefix, i), Tag = tag(i), Price = math.floor(worth * 0.8), Items = items })
	end
	for i = 1, N.Duo do bundle("Twin Deal", i, { "Speed", "Jump" }) end
	for i = 1, N.Triple do bundle("Trio Deal", i, { "Speed", "Jump", "Money" }) end
	for i = 1, N.CashSpeed do bundle("Rich Runner", i, { "Speed", "Money" }) end
	for i = 1, N.CashJump do bundle("Rich Jumper", i, { "Jump", "Money" }) end

	-- fill in ids (also fills your older products that are still 0)
	local ids = require(game:GetService("ReplicatedStorage"):WaitForChild("ShopProductIds"))
	for _, key in ipairs({ "SPEED", "JUMP", "MONEY", "POTIONS", "SHIELDS", "BUNDLES", "KITS", "SERVER" }) do
		for _, t in ipairs(Config[key]) do
			if (t.ProductId or 0) <= 0 and ids[t.Title] then
				t.ProductId = ids[t.Title]
			end
		end
	end
end
