local og_produce_output = ProductionDeviceComponent.ProduceOutput
function ProductionDeviceComponent:ProduceOutput(recipe, def, count, unit)
	Resource_aggression_check(self.unfinished_item_data.used_resources, self)
	og_produce_output(self, recipe, def, count, unit)
end

-- input a string or classdef, output the nesting species classdef (If we can find it)
function find_nest_class(input)
	local str_check = type(input) == 'string'
	local nest_spec_check, nest_entity_check
	if str_check then
		nest_spec_check = Presets.NestingSpeciesPreset.Default[input]
		nest_entity_check = g_Classes[input]
	else
		nest_spec_check = IsKindOf(input, "NestingSpecies")
		nest_entity_check = IsKindOf(input, "TerritorialNest")
	end
	if nest_entity_check then
		return nest_entity_check
	end
	if nest_spec_check then
		return g_Classes[nest_spec_check.nest_class]
	end
	return false
end

-- middle layer function so that on low difficulties the species take more to become aggresive
function Aggression_log_faction(input)
	local nesting_species = input
	--local nesting_species = find_nest_species(input)
	--if not nesting_species then return nil end
	DebugPrint("Difficulty aggression throttling\n")
	local to_return = false
	local threshold = Faction_aggression_threshold or Max(0, 6 - Get_difficulty_offset())
	local count = 0
	if not Nest_Species_Savegame_Stats then
		NA_create_runtime()
	end
	if Nest_Species_Savegame_Stats[nesting_species] and Nest_Species_Savegame_Stats[nesting_species][nesting_species .. '_aggro_events'] then
		count = Nest_Species_Savegame_Stats[nesting_species][nesting_species .. '_aggro_events']
	else
		DebugPrint("Nesting species did not have an entry in map vars for their aggro events! Alert mod author!"..'\n')
		Nest_Species_Savegame_Stats[nesting_species] = {}
		Nest_Species_Savegame_Stats[nesting_species][nesting_species .. '_aggro_events'] = 0
	end
	count = count + 1
	if count >= threshold then
		to_return = true
		Nest_Species_Savegame_Stats[nesting_species][nesting_species .. '_aggro_events'] = 0
	else
		Nest_Species_Savegame_Stats[nesting_species][nesting_species .. '_aggro_events'] = count
	end
	if to_return then
		DebugPrint("Throttle threshold passed!\n")
	end
	return to_return
end

function Get_species_added_aggro_steps(species_id)
	local added_chance = 0
	if Nest_Species_Savegame_Stats and Nest_Species_Savegame_Stats[species_id] and Nest_Species_Savegame_Stats[species_id]['added_aggro_chance'] then
		added_chance = Nest_Species_Savegame_Stats[species_id]['added_aggro_chance']
	end
	return added_chance
end

function Reset_species_added_aggro_steps(species_id)
	if Nest_Species_Savegame_Stats and Nest_Species_Savegame_Stats[species_id] and Nest_Species_Savegame_Stats[species_id]['added_aggro_chance'] then
		Nest_Species_Savegame_Stats[species_id]['added_aggro_chance'] = 0
	end
end

function Add_species_added_aggro_steps(species_id,count)
	if Nest_Species_Savegame_Stats and Nest_Species_Savegame_Stats[species_id] and Nest_Species_Savegame_Stats[species_id]['added_aggro_chance'] then
		local aggro = Nest_Species_Savegame_Stats[species_id]['added_aggro_chance']
		Nest_Species_Savegame_Stats[species_id]['added_aggro_chance'] = aggro + count
	end
end

-- Note to future me, the wierd_res_table is:
-- { res = amount, res2 = amount2, .... }
-- So we cannot loop through it, just check if any res that a nest species cares about is in the table
function Resource_aggression_check(unfinished_table, bench)
	local aggroed = {}
	if not unfinished_table then return end
	DebugPrint("Checking if recipe pissed off a species.\n")
	-- res table already scaled because it is in the UI editor
	local res_table = get_nest_res_table()
	if #res_table == 0 then
		Build_species_pivot_table()
		res_table = get_nest_res_table()
	end
	local recipe_res = table.keys(unfinished_table)
	local species_aggro = {}
	local species_names = table.keys(Nest_Species_Savegame_Stats)
	for i=1,#species_names do
		local name = species_names[i]
		species_aggro[name] =  Get_species_added_aggro_steps(name)
	end
	--local scale = const.ResourceScale -- 1000 base
	for _, res in ipairs(recipe_res) do
		DebugPrint("Checking res: " .. res..'\n')
		if res_table[res] then
			-- already scaled because this is from the recipe
			local consumed = unfinished_table[res]
			for _, v in ipairs(res_table[res]) do
				local roll = AsyncRand(100)
				local extra_chance = species_aggro[v.species]
				local aggression_roll = roll > (DivRound(consumed * 100, v.chance)+extra_chance)
				if consumed >= v.chance or aggression_roll then
					DebugPrint("This species saw this and hated it: " .. v.species..'\n')
					Aggression_up(v.species, bench)
					species_aggro[v.species] = 0
					Reset_species_added_aggro_steps(v.species)
					aggroed[#aggroed + 1] = v.species
				else
					local special_diff_mod,to_add
					local diff = Get_difficulty_offset()
					if diff > 4 then
						special_diff_mod = 2
					else
						special_diff_mod = 3
					end
					to_add = MulDivRound(consumed,1,special_diff_mod)
					Add_species_added_aggro_steps(v.species,to_add)
					species_aggro[v.species] = species_aggro[v.species] + to_add
				end
			end
		end
	end
	-- return which species got aggression up calls
	return aggroed
end

local function can_give_evo(input)
	if not Nest_Species_Savegame_Stats then
		NA_create_runtime()
	end
	local nest_species = find_nest_species(input)
	if not nest_species then return nil end
	local species_id = nest_species.id
	if MapCount(true, nest_species.nest_class) <= 0 then
		return false
	end
	local new_evo_time = GameTime() + DivRound(MoonInstance.AttackCooldownMin, 2)
	local species_evo_var = species_id .. '_evo_cd'
	if not Nest_Species_Savegame_Stats[species_id] or not Nest_Species_Savegame_Stats[species_id][species_evo_var] then
		Nest_Species_Savegame_Stats[species_id] = Nest_Species_Savegame_Stats[species_id] or {}
		Nest_Species_Savegame_Stats[species_id][species_evo_var] = new_evo_time
		DebugPrint("Nesting species did not have an entry in map vars for their evo events! Alert mod author!"..'\n')
		return true
	elseif Nest_Species_Savegame_Stats[species_id] and Nest_Species_Savegame_Stats[species_id][species_evo_var] then
		if GameTime() < Nest_Species_Savegame_Stats[species_id][species_evo_var] then
			-- cannot evo due to species specific cd
			return false
		else
			Nest_Species_Savegame_Stats[species_id][species_evo_var] = new_evo_time
			return true
		end
	else
		return false
	end
end

function Aggression_up(input, location)
	if not Nest_Species_Savegame_Stats then
		NA_create_runtime()
	end
	local nest_species = find_nest_species(input)
	if not nest_species then
		nest_species = find_nest_species(Get_nest_species_by_region())
	end
	if not nest_species then
		DebugPrint("Aggression_up: could not resolve a nesting species; skipping\n")
		return
	end
	local species_name = nest_species.id
	local species_nest_name = nest_species.nest_class
	if not Aggression_log_faction(species_name) then return end
	DebugPrint("past the aggression check!"..'\n')
	local count_total = MapCount("map", species_nest_name)
	local count_awake = MapCount("map", species_nest_name, function(this_nest)
		if not (this_nest.state == 'sleepy') then
			return true
		end
	end)
	local count_prox_one = MapGet("map", species_nest_name, function(this_nest)
		if this_nest.proximity <= 1  then
			return true
		end
	end)
	local prox_one_sleepy = false
	for _,nest in ipairs(count_prox_one) do
		if nest:IsAsleep() then
			prox_one_sleepy = true
		end
	end
	local choice = {}
	choice[#choice + 1] = { event = 'bank', weight = 100 }
	local can_spawn = Can_spawn_nest(species_name)
	if can_spawn then
		choice[#choice + 1] = { event = 'spawn', weight = 250 }
	end
	if count_total > 0 then
		choice[#choice + 1] = { event = 'consume', weight = 150 }
		if can_give_evo(species_name) then
			choice[#choice + 1] = { event = 'evo', weight = 200 }
		end
		if DivRound(count_awake * 100, count_total) < 75 then
			choice[#choice + 1] = { event = 'wakeup', weight = 150 }
		end
	end
	-- we REALLY want to make sure there is a nest nearby & it be awake
	if prox_one_sleepy then
		choice[#choice + 1] = { event = 'unspotted_scout', weight = 400 }
	elseif can_spawn and #count_prox_one <= 1 then
		choice[#choice + 1] = { event = 'spawn', weight = 500 }
	end
	DebugPrint("Possible response options: "..tostring(choice)..'\n')
	local option, _, __ = table.weighted_rand(choice, 'weight')
	local option_picked = option.event
	DebugPrint("option picked: "..option.event..'\n')
	local weakest_nest
	if option_picked == 'evo' or option_picked == 'consume' then
		local nests = MapGet("map", species_nest_name, function(this_nest)
			if this_nest.state == 'asleep' then
				return true
			end
		end)
		local lowest_evo = 10
		for _, v in ipairs(nests or empty_table) do
			local tier = EE_get_tier(v.elder_class) -- lazy-inits EE's tier pivot; nil if species unmapped
			if tier and tier < lowest_evo then
				weakest_nest = v
				lowest_evo = tier
			end
		end
		if not weakest_nest then return end
		DebugPrint("Weakest nest calculation was performed"..'\n')
	end
	if option_picked == 'spawn' then
		local sb = nest_species.spawner_storybit
		ForceActivateStoryBit(sb)
	elseif option_picked == 'evo' then
		weakest_nest.attacks_done = weakest_nest.attacks_done + 1
		if weakest_nest.attacks_to_evo == weakest_nest.attacks_done then
			weakest_nest:change_nest_herd(true)
		end
	elseif option_picked == 'wakeup' then
		local nest_picked
		if location then
			nest_picked = MapFindNearest(location, "map", species_nest_name, function(this_nest)
				return this_nest.state == 'asleep'
			end)
		else
			nest_picked = MapFindNearest(Get_center_of_survivors(), species_nest_name, function(this_nest)
				return this_nest.state == 'asleep'
			end)
		end
		if nest_picked then
			nest_picked:deploy_scout()
		end
	elseif option_picked == 'bank' then
		local species_banked_aggr = species_name .. '_banked_aggr'
		if Nest_Species_Savegame_Stats[species_name] and Nest_Species_Savegame_Stats[species_name][species_banked_aggr] then
			Nest_Species_Savegame_Stats[species_name][species_banked_aggr] = Nest_Species_Savegame_Stats[species_name][species_banked_aggr] + 5
		else
			DebugPrint("Nesting species does not have an entry in map vars for their banked aggro! Alert mod author!"..'\n')
			Nest_Species_Savegame_Stats[species_name] = Nest_Species_Savegame_Stats[species_name] or {}
			Nest_Species_Savegame_Stats[species_name][species_banked_aggr] = 5
		end
	elseif option_picked == 'consume' then
		for i = 1, Max(1, Get_difficulty_offset()) do
			weakest_nest:consume_closest_node()
		end
	elseif option_picked == 'unspotted_scout' then
		local nest_index = AsyncRand(#count_prox_one)+1
		local nest_to_trigger = count_prox_one[nest_index]
		nest_to_trigger:Unspotted_Scout_mission()
	end
end

function Aggression_down(input)
	local nest_species = find_nest_species(input)
	if not nest_species then
		nest_species = find_nest_species(Get_nest_species_by_region())
	end
	if not nest_species then
		DebugPrint("Aggression_down: could not resolve a nesting species; skipping\n")
		return
	end
	local species_nest_name = nest_species.nest_class
	DebugPrint("Aggression down called\n")
	-- Will deactivate a nest if possible, eventually will lower attack chance/faction
	local nest
	nest = MapGetFirst("map", species_nest_name, function(this_nest)
		if this_nest.state == 'sleepy' then
			return true
		end
	end)
	if nest then
		nest:SwitchState("asleep")
	end
end
