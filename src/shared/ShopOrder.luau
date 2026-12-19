-- ReplicatedStorage.ShopOrder : picks the priciest product of each tab and makes it the best value
return function(Config)
	local EDGE = 1.15 -- the top item gives at least 15% more per Robux than the next best

	local function priciest(keys)
		local top, topList
		for _, key in ipairs(keys) do
			for _, t in ipairs(Config[key]) do
				if Config.listed(t) and (not top or t.Price > top.Price) then
					top, topList = t, Config[key]
				end
			end
		end
		return top, topList
	end
	local function boost(top, list, field)
		if (top[field] or 0) <= 0 then return end
		local best = 0
		for _, t in ipairs(list) do
			if t ~= top and Config.listed(t) then
				best = math.max(best, (t[field] or 0) / t.Price)
			end
		end
		local value = best * EDGE * top.Price
		if field ~= "Percent" then value = math.ceil(value) end
		if field == "Minutes" then value = math.ceil(value / 60) * 60 end
		top[field] = math.max(top[field], value)
	end
	local function mark(top)
		top.Top = true
		top.Tag = "BEST DEAL"
	end

	-- only one card per tab may claim to be the best
	for _, key in ipairs({ "SPEED", "JUMP", "MONEY", "POTIONS", "SHIELDS", "KITS", "SERVER", "BUNDLES" }) do
		for _, t in ipairs(Config[key]) do
			if t.Tag == "BEST VALUE" then t.Tag = "" end
		end
	end

	for _, keys in ipairs({ { "SPEED" }, { "JUMP" }, { "MONEY" }, { "POTIONS", "SHIELDS", "KITS", "SERVER" } }) do
		local top, list = priciest(keys)
		if top then
			for _, field in ipairs({ "Base", "Percent", "Minutes", "Count" }) do
				boost(top, list, field)
			end
			mark(top)
		end
	end

	-- bundles: give the top one extra copies of its packs until it has the biggest saving
	local top = priciest({ "BUNDLES" })
	if top then
		local bestSave = 0
		for _, b in ipairs(Config.BUNDLES) do
			if b ~= top and Config.listed(b) then
				bestSave = math.max(bestSave, 1 - b.Price / math.max(1, Config.bundleWorth(b)))
			end
		end
		local needed = top.Price / (1 - math.min(0.95, bestSave + 0.05))
		local worth = Config.bundleWorth(top)
		if worth > 0 then
			local items = {}
			for _ = 1, math.max(1, math.ceil(needed / worth)) do
				for _, it in ipairs(top.Items) do
					table.insert(items, it)
				end
			end
			top.Items = items
		end
		mark(top)
	end
end
