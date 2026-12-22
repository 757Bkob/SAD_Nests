-------------------- MOD SETUP ---------------------
local hour_duration = const.HourDuration

-- Up here, not beside Get_center_of_survivors, so Setup_nest_mod's stamp reset can capture them too.
local survivor_centre_cache = false
local survivor_centre_stamp = false

MapVar("Global_nest_spawn_cd", 0)
MapVar("Nest_Notifications", 1)
MapVar("Nest_Species_Savegame_Stats", {})
MapVar("Faction_aggression_threshold", 0)
MapVar("Nest_tutorial", false)
MapVar("Nest_upgrade", false)
MapVar("Per_species_nest_max", 13)
MapVar("Max_nests_allowed", 20)
MapVar('NA_NestRoleZoom', 3)
MapVar('NA_NestRoleName', false)
MapVar('NA_Aggression_up_logs', {})
MapVar('NA_max_species',5)
MapVar('NA_exp_ignore',true)

function NA_Mod_Set(id)
	id = id or CurrentModId
	if CurrentModId ~= id or not CurrentModOptions then return end
	--ilu_set_map_vars() --
	local options = CurrentModOptions
	local nest_notif = options.nests_awaken_notifications
	local nest_level = 1
	--(nest_notif)
	if nest_notif == 'Full Popup' then
		nest_level = 2
	elseif nest_notif == 'Notifications Only' then
		nest_level = 1
	elseif nest_notif == 'Do not Alert me (<style TextNegative>Warning Dangerous</style>)' then
		nest_level = 0
	end
	Nest_Notifications = nest_level
	local per_species = options.max_nest
	Per_species_nest_max = per_species or 13
	Max_nests_allowed = options.max_global_nests or 15
	local visual_selection = options.NA_Visuals
	if visual_selection == 'Always on' then
		NA_NestRoleZoom = 3
	elseif visual_selection == 'Far (~80 meters)' then
		NA_NestRoleZoom = 2
	elseif visual_selection == 'Close (Same as Resource Piles) (~20 meters)' then
		NA_NestRoleZoom = 1
	elseif visual_selection == 'Always off' then
		NA_NestRoleZoom = 0
	end
	if options.NA_show_name then
		NA_NestRoleName = true
	else
		NA_NestRoleName = false
	end
	if options.NA_max_species_allowed then NA_max_species = options.NA_max_species_allowed end
	if options.NA_expedition_ignore_caps then
		NA_exp_ignore = options.NA_max_species_allowed
	else
		NA_exp_ignore = false
	end
end

function NA_create_runtime()
	local species = Presets.NestingSpeciesPreset.Default --nests = ClassDescendantsList("TerritorialNest")
	for _, v in ipairs(species) do
		if v.nest_class and (not Nest_Species_Savegame_Stats[v.id] or not Nest_Species_Savegame_Stats[v.id]['spawn_allowed']) then
			if not Nest_Species_Savegame_Stats[v.id] then
				Nest_Species_Savegame_Stats[v.id] = {}
			end
			Nest_Species_Savegame_Stats[v.id][v.id .. '_nest_spawn_cd'] = 0
			Nest_Species_Savegame_Stats[v.id][v.id .. '_evo_cd'] = 0
			Nest_Species_Savegame_Stats[v.id][v.id .. '_stored_aggr'] = 0
			Nest_Species_Savegame_Stats[v.id][v.id .. '_aggro_events'] = 0
			Nest_Species_Savegame_Stats[v.id]['aggressive'] = v.aggressive
			Nest_Species_Savegame_Stats[v.id]['know_player'] = false
			Nest_Species_Savegame_Stats[v.id]['attacked_by_others'] = {}
			Nest_Species_Savegame_Stats[v.id]['spawn_allowed'] = v.spawnable
			if not Nest_Species_Savegame_Stats[v.id]['spawn_allowed'] and table.find(v['NaturalInRegions'],Region.id) then
				Nest_Species_Savegame_Stats[v.id]['spawn_allowed'] = true
			end
			Nest_Species_Savegame_Stats[v.id]['added_aggro_chance'] = 0
		end
	end
	if not NA_Aggression_up_logs then
		NA_Aggression_up_logs = {}
	end
end

function Setup_nest_mod()
	-- Reset across maps: GameTime restarts, so a stamp from a prior map could match and return a stale
	-- off-map centre.
	survivor_centre_stamp = false
	CreateGameTimeThread(function()
		WaitInitialDlcLoad()
		-- Unguarded on purpose: an `if not Nest_Species_Savegame_Stats` check is a trap (the MapVar defaults
		-- to {}, always truthy), and NA_create_runtime is idempotent, so a guard would only ever skip it.
		NA_create_runtime()
		Faction_aggression_threshold = Max(0, 6 - Get_difficulty_offset())
		Msg("UpdateNestRoleVisuals")
		local to_wake_up = Max(Get_difficulty_offset() - 3,0)
		while to_wake_up > 0 do
			to_wake_up = to_wake_up - 1
			local center = Get_center_of_survivors()
			local closest = MapFindMin(true,'TerritorialNest',function(nest,center)
				if nest:IsAsleep() then
					return nest:GetDist2D(center)
				end
			end,center)
			if closest then closest:cheat_wake_up() end
		end
	end)
end

OnMsg.ApplyModOptions = NA_Mod_Set
OnMsg.GameStarted = Setup_nest_mod -- first start
OnMsg.LoadGame = Setup_nest_mod    -- savegame load

-- note we are switching cases, and no MapVar in use should start with a lowercase character
function SavegameFixups.NA_MapVarCleanup()
	local flag = false
	if MapVarValues["global_nest_spawn_cd"] ~= 0 then
		Global_nest_spawn_cd = MapVarValues["global_nest_spawn_cd"]
		MapVarValues["Global_nest_spawn_cd"] = 0
		flag = true
	end
	if MapVarValues["Nest_Notifications"] ~= 1 then
		Nest_Notifications = MapVarValues["Nest_Notifications"]
		MapVarValues["Nest_Notifications"] = 1
		flag = true
	end
	if MapVarValues['per_species_nest_max'] ~= 13 then
		Per_species_nest_max = MapVarValues['per_species_nest_max']
		MapVarValues['Per_species_nest_max'] = 13
		flag = true
	end
	if MapVarValues["faction_aggression_threshold"] ~= 0 then
		Faction_aggression_threshold = MapVarValues["faction_aggression_threshold"]
		MapVarValues["Faction_aggression_threshold"] = 0
		flag = true
	end
	if MapVarValues["nest_tutorial"] ~= false then
		Nest_tutorial = MapVarValues["nest_tutorial"]
		MapVarValues["Nest_tutorial"] = 1
		flag = true
	end
	if MapVarValues["Nest_Notifications"] ~= 1 then
		Nest_Notifications = MapVarValues["Nest_Notifications"]
		MapVarValues["Nest_Notifications"] = 1
		flag = true
	end
	if MapVarValues["Max_nests_allowed"] ~= 1 then
		Max_nests_allowed = MapVarValues["Max_nests_allowed"]
		MapVarValues["Max_nests_allowed"] = 1
		flag = true
	end
	local species = Presets.NestingSpeciesPreset.Default --nests = ClassDescendantsList("TerritorialNest")
	for _, v in ipairs(species) do
		if v.nest_class then
			if not Nest_Species_Savegame_Stats[v.id] then
				Nest_Species_Savegame_Stats[v.id] = {}
				Nest_Species_Savegame_Stats[v.id][v.id .. '_nest_spawn_cd'] = 0
				Nest_Species_Savegame_Stats[v.id][v.id .. '_evo_cd'] = 0
				Nest_Species_Savegame_Stats[v.id][v.id .. '_stored_aggr'] = 0
				Nest_Species_Savegame_Stats[v.id][v.id .. '_aggro_events'] = 0
			end
			if MapVarValues[v.id .. '_nest_spawn_cd'] ~= 0 then
				Nest_Species_Savegame_Stats[v.id][v.id .. '_nest_spawn_cd'] = MapVarValues[v.id .. '_nest_spawn_cd']
				-- we are not resetting this MapVar because we will never use this MapVar
				flag = true
			end
			if MapVarValues[v.id .. '_evo_cd'] ~= 0 then
				Nest_Species_Savegame_Stats[v.id][v.id .. '_evo_cd'] = MapVarValues[v.id .. '_evo_cd']
				-- we are not resetting this MapVar because we will never use this MapVar
				flag = true
			end
			if MapVarValues[v.id .. '_stored_aggr'] ~= 0 then
				Nest_Species_Savegame_Stats[v.id][v.id .. '_stored_aggr'] = MapVarValues[v.id .. '_stored_aggr']
				-- we are not resetting this MapVar because we will never use this MapVar
				flag = true
			end
			if MapVarValues[v.id .. '_aggro_events'] ~= 0 then
				Nest_Species_Savegame_Stats[v.id][v.id .. '_aggro_events'] = MapVarValues[v.id .. '_aggro_events']
				-- we are not resetting this MapVar because we will never use this MapVar
				flag = true
			end
		end
	end
	if flag then
		DebugPrint("NA had to clean up some vars!\n")
	end
end

--------------- SAVEGAME FIXUPS ---------------
-- brute force method.... not ideal
function SavegameFixups.NA_Disaster_clean()
	if GameState.SolarEclipse then
		DisasterPresets['SolarEclipse']:StopDisaster()
	end
end

function SavegameFixups.Nest_cap_clean()
	Align_global_nest_cap()
end

function Align_global_nest_cap()
	local nests = MapGet(true, "TerritorialNest")
	local cap = Max_nests_allowed
	if not cap then
		cap = 19
	end
	DebugPrint("I need to delete ".. #nests - cap .. " nests!\n")
	if #nests > (cap) then
		local types = ClassDescendantsList('TerritorialNest')
		local min = DivRound(cap, #types) - 1
		local needed_delete = #nests - cap
		local saved = {}
		local count = 0
		for _, nest in ipairs(nests) do
			DebugPrint("looking at a nest of this species: "..tostring(nest.nesting_species)..'\n')
			count = count + 1
			if saved[nest.class] and saved[nest.class] > min and needed_delete > 0 then
				DebugPrint("Deleting this nest!"..'\n')
				-- delete
				local members = nest.nest_members
				for i = #members, 1, -1 do
					members[i]:SetNest(false)
				end
				for i = #members, 1, -1 do
					members[i]:CheatDelete()
				end
				nest:CheatDelete()
				needed_delete = needed_delete - 1
			elseif not saved[nest.class] then
				DebugPrint("Saving this nest!"..'\n')
				saved[nest.class] = 1
				DebugPrint("This many saved of this class: "..nest.class..' '..saved[nest.class]..'\n')
			else
				DebugPrint("Saving this nest!"..'\n')
				saved[nest.class] = saved[nest.class] + 1
				DebugPrint("This many saved of this class: "..nest.class..' '..saved[nest.class]..'\n')
			end
		end
	end
end

------------------------------ HELPER FUNCTIONS ------------------------------

function is_inside_of(box, pos)
	if box:Dist2D(pos) == 0 then
		return true
	else
		return false
	end
end

function get_species()
	local presets = Presets.UnitSpeciesGroup.Default
	local to_return = {}
	for _,v in ipairs(presets) do
		if v.id and v.primary_combat_group then
			table.insert_unique(to_return,v.id)
		end
	end
	return to_return
end

function get_nest_species()
	local presets = Presets.NestingSpeciesPreset.Default
	local to_return = {}
	for _,v in ipairs(presets) do
		if v.id then
			table.insert_unique(to_return,v.id)
		end
	end
	return to_return
end


function All_aggression_ups()
	local retur = ''
	for _,species in ipairs(NA_Aggression_up_logs) do
		local name = species:sub(9)
		name = name:gsub("^%l", string.upper)
		retur = retur .. '\n<em>'..name..'</em>'
	end
	return retur
end

function TFormat.NestSpeciesAggression(context_obj,obj)
	local append = All_aggression_ups()
	if append then
		return T{121134512100821,"The following nests and the units surrounding them are now aggressive towards us!"..append..'\n\n Note this is all species aggressive to us, the newest one is the last entry.'}
	end
end

-- input a preset id, nest class name, preset, or nest object; output the NestingSpeciesPreset (or false)
function find_nest_species(input)
	-- Always resolve to the NestingSpeciesPreset object (or false), regardless of whether
	-- the caller passed a preset id, a nest class name, the preset itself, or a nest object.
	if type(input) == 'string' then
		local by_id = Presets.NestingSpeciesPreset.Default[input] -- preset id, e.g. "nesting_consortium"
		if by_id then return by_id end
		if g_Classes[input] then                            -- nest class name, e.g. "ConsortiumNest"
			local species_id = get_species_from_nest(input)
			if species_id then return Presets.NestingSpeciesPreset.Default[species_id] end
		end
		return false
	end
	if IsKindOf(input, "NestingSpeciesPreset") then return input end
	if IsKindOf(input, "TerritorialNest") then
		local species_id = get_species_from_nest(input.class)
		if species_id then return Presets.NestingSpeciesPreset.Default[species_id] end
	end
	return false
end

-- PXImpossible is the Project X (Repaired) mod's added difficulty, not vanilla; `or 7` covers an
-- unknown mod-added difficulty or a nil result when there is no active Game.
local DIFFICULTY_OFFSET = { Easy = 1, Medium = 2, Hard = 3, VeryHard = 4, Insane = 5, PXImpossible = 6 }
function Get_difficulty_offset()
	return DIFFICULTY_OFFSET[GetGameDifficulty()] or 7
end

--assuming a string of the nest class
function get_species_from_nest(nest_class)
	local found = false
	for _, v in ipairs(ClassDescendantsList('TerritorialNest')) do
		if v == nest_class then
			found = true
		end
	end
	if not found then return end
	local entries = #Presets.NestingSpeciesPreset.Default
	for i = 1, entries do
		local species = Presets.NestingSpeciesPreset.Default[i]
		if species and species.unit_species then
			if species.nest_class == nest_class then
				return species.id
			end
		end
	end
end

local NEST_BY_REGION = { Desertum = 'ShriekerNest', Sobrius = 'ShriekerNest', Saltu = 'ScissorhandsNest' }
function Get_nest_species_by_region(region)
	region = region or Region.id
	DebugPrint("Getting nest class id by region\n")
	return get_species_from_nest(NEST_BY_REGION[region] or 'ShriekerNest')
end

function All_Species_Allowed(aggressive_flag,ignore_species)
	local subset = {}
	ignore_species = ignore_species or ''
	for _,id in ipairs(table.keys(Nest_Species_Savegame_Stats)) do
		local stats = Nest_Species_Savegame_Stats[id]
		if (not (id == ignore_species)) and stats['spawn_allowed'] and aggressive_flag == stats['aggressive'] then
			subset[#subset+1] = id
		end
	end
	return subset
end

function All_Species_Allowed_Preset_Only(aggressive_flag,ignore_species)
	local subset = {}
	for i = 1, #Presets.NestingSpeciesPreset.Default do
		if Presets.NestingSpeciesPreset.Default[i] then
			local nesting_species = Presets.NestingSpeciesPreset.Default[i]
			local id = nesting_species.id
			local aggressive = nesting_species.aggressive
			local map = table.find(nesting_species['NaturalInRegions'],Region.id)
			local spawnable = nesting_species.spawnable
			if (not (id == ignore_species)) and aggressive_flag == aggressive and (map or spawnable) then
				subset[#subset+1] = id
			end
		end
	end
	return subset
end

function Species_on_map()
	local spec = {}
	local nests = MapGet(true,'TerritorialNest')
	for _,nest in ipairs(nests) do
		if not table.find(spec,nest.class) then
			spec[#spec+1] = nest.class
		end
	end
	return spec
end

function Turn_one_species_aggressive()
	local choices = {}
	for _,species in ipairs(table.keys(Nest_Species_Savegame_Stats)) do
		local savegame_stats = Nest_Species_Savegame_Stats[species]
		local nest_species_preset = Presets.NestingSpeciesPreset.Default[species]
		local base_species = nest_species_preset['unit_species']
		local base_species_preset = Presets.UnitSpeciesGroup.Default[base_species]
		local smart = base_species_preset['intelligence'] == 'coordinated'
		local passive = not savegame_stats['aggressive']
		if (not smart) and passive then
			choices[#choices+1] = species
		end
	end
	local to_aggro
	if #choices > 0 then
		to_aggro = choices[AsyncRand(#choices)+1]
		Nest_Species_Savegame_Stats[to_aggro]['aggressive'] = true
		NA_Aggression_up_logs[#NA_Aggression_up_logs+1]=to_aggro
	end
end

function General_aggression_up()
	DebugPrint('General agression triggered!\n')
	local species_to_trigger = Get_difficulty_offset() >= 6 and 2 or 1
	local on_map = Species_on_map()
	local aggressive = {}
	for _,spec in ipairs(on_map) do
		local species = get_species_from_nest(spec)
		local stats = Nest_Species_Savegame_Stats[species]
		if stats and stats.aggressive then
			aggressive[#aggressive+1] = spec
		end
	end
	local triggered = 0
	if #aggressive < species_to_trigger then
		aggressive[#aggressive+1] = Random_allowed_species(false,true)
	end
	while species_to_trigger > 0 and triggered < #aggressive do
		species_to_trigger = species_to_trigger - 1
		Aggression_up(aggressive[triggered],nil)
		triggered = triggered + 1
	end
	if AsyncRand(100)+1 < 3*Get_difficulty_offset() then
		Turn_one_species_aggressive()
	end
end

function Specific_Species_Allowed(species,def_only)
	if not Presets.NestingSpeciesPreset.Default[species] then return end
	if def_only then
		local def = Presets.NestingSpeciesPreset.Default[species]
		if not( def.spawnable or table.find(def['NaturalInRegions'],Region.id)) then return false end
	else
		local real = Nest_Species_Savegame_Stats[species]
		-- In case we trigger at the start of the game and
		-- Nest_Species_Savegame_Stats is not initiatilized yet
		if not real then return true end
		if not real.spawn_allowed then return false end
	end
	return true
end

function Random_allowed_species(def_only,aggressive_flag, ignore_species)
	local subset = {}
	if def_only then
		subset = All_Species_Allowed_Preset_Only(aggressive_flag,ignore_species)
	else
		subset = All_Species_Allowed(aggressive_flag,ignore_species)
	end
	return subset[AsyncRand(#subset)+1]
end

function Randomize_nesting_species()
	local garunteed_predator = Get_nest_species_by_region()
	local primary_herd_species = Random_allowed_species(true,false)
	primary_herd_species = Presets.NestingSpeciesPreset.Default[primary_herd_species]
	local prim_spawn_story = primary_herd_species['spawner_storybit']
	local secondary_predator_species = Random_allowed_species(true,true,garunteed_predator)
	secondary_predator_species =Presets.NestingSpeciesPreset.Default[secondary_predator_species]
	local sec_spawn_story = secondary_predator_species['spawner_storybit']
	local nest_count = MapCount(true,'TerritorialNest')
	local bonus_adds = 4
	if nest_count < Max_nests_allowed - 1 then
		bonus_adds = bonus_adds - 1
		ForceActivateStoryBit(prim_spawn_story, nil, nil, nil, true)
		nest_count = nest_count + 1
		if not Nest_Species_Savegame_Stats[primary_herd_species.id] then NA_create_runtime() end
		Nest_Species_Savegame_Stats[primary_herd_species.id]['spawn_allowed'] = true
	end
	if nest_count < Max_nests_allowed - 1 then
		bonus_adds = bonus_adds - 1
		ForceActivateStoryBit(sec_spawn_story, nil, nil, nil, true)
		nest_count = nest_count + 1
		if not Nest_Species_Savegame_Stats[secondary_predator_species.id] then NA_create_runtime() end
		Nest_Species_Savegame_Stats[secondary_predator_species.id]['spawn_allowed'] = true
	end
	while nest_count < Max_nests_allowed and bonus_adds > 0 do
		bonus_adds = bonus_adds - 1
		ForceActivateStoryBit(prim_spawn_story, nil, nil, nil, true)
		nest_count = nest_count + 1
	end
end

function Is_DLC_Present()
	DebugPrint("Checking if DLC loaded\n")
	return TradingShips['SmallCargoShip']
end

function mark_spawned_nest(species_name)
	Global_nest_spawn_cd = GameTime() + MoonInstance.AttackCooldownMin
	if Nest_Species_Savegame_Stats[species_name] and Nest_Species_Savegame_Stats[species_name][species_name .. '_nest_spawn_cd'] then
		Nest_Species_Savegame_Stats[species_name][species_name .. '_nest_spawn_cd'] = GameTime() +
			(MoonInstance.AttackCooldownMin * 3)
	else
		DebugPrint("Nesting species"..species_name.." does not have an entry in map vars for their nest spawn cd! Alert mod author!"..'\n')
	end
	Msg("UpdateNestRoleVisuals")
end

function NA_log_nest_evolved(nest)
	local notif_level = Nest_Notifications or 1
	if notif_level == 2 then
		ForceActivateStoryBit('nests_evolving', true)
	elseif notif_level == 1 then
		--AddGameNotification("nests_evolving", nil, nil, { nest })
		NotificationObjAdd("nests_evolving", nest)
	end
end

function NA_tutorial()
	if Nest_tutorial then return end
	Presets.TutorialHint.Default['nests_awaken_tutorial']:ShowNotification()
	Nest_tutorial = true
end

-- Identical for every caller within a GameTime tick, but a wave of nest updates would re-average the
-- whole party once per nest -- so cache it per tick.
function Get_center_of_survivors()
	if survivor_centre_stamp == GameTime() then
		return survivor_centre_cache
	end
	local surv = GetValidSurvivorsOnMap()
	local sum_x = 0
	local sum_y = 0
	local count = 0
	local x = 0
	local y = 0
	for _, v in ipairs(surv) do
		x, y, _ = v:GetVisualPosXYZ()
		sum_x = sum_x + x
		sum_y = sum_y + y
		count = count + 1
	end
	local center
	if count == 0 then
		-- no valid survivors (rare; e.g. a wipe) -> fall back to map centre to avoid a /0 crash
		center = GetMapBox():Center()
	else
		center = point(DivRound(sum_x, count), DivRound(sum_y, count))
	end
	survivor_centre_cache = center
	survivor_centre_stamp = GameTime()
	return center
end

function UnitInvader:IsForcedAttackTarget(target)
	if target == self or not self.forced_aggression then
		return
	end
	local combat_group = target.CombatGroup
	if combat_group == self.CombatGroup then
		return
	-- makes base attacking units ignore ALL creatures with a nest and nest buildings.
	elseif (self.nest or target.nest or IsKindOf(target,'TerritorialNest')) and (self.CombatGroup == 'base_attacker' or target.CombatGroup == 'base_attacker') then
		return
	end
	local forced
	local forced_groups = self.forced_aggression_groups
	if forced_groups then
		assert(next(forced_groups))
		if not forced_groups[combat_group or "Humans"] then
			return
		end
		forced = true
	end
	local forced_classes = self.forced_aggression_classes
	if forced_classes then
		assert(#forced_classes > 0)
		if not IsKindOfClasses(target, forced_classes) then
			return
		end
		forced = true
	end
	return forced
end

function NA_QA(full_log)
	Setup_nest_mod()
	Build_species_pivot_table()
	build_pivot_tables()
	EE_Instantiate()
	full_log = full_log or false
	EE_debug = full_log
	print("Testing regions default nests")
	print(Get_nest_species_by_region('Desertum') == 'nesting_shriekers')
	print(Get_nest_species_by_region('Sobrius') == 'nesting_shriekers')
	print(Get_nest_species_by_region('Saltu') == 'nesting_scissorhands')
	--assert(Get_nest_by_region('Desertum')=='nesting_shriekers')
	--assert(Get_nest_by_region('Sobrius')=='nesting_shriekers')
	--assert(Get_nest_by_region('Saltu')=='nesting_scissorhands')
	DebugPrint("Testing Nest spawner storybits!"..'\n')
	local all_nest_species = Presets.NestingSpeciesPreset.Default
	-- this ensures there is one of each nest on the map for continued testing
	local og_EP = EventProgress
	for _, v in ipairs(all_nest_species) do
		if not v.nest_class then goto continue end
		if v.nest_class then
			ForceActivateStoryBit(v.spawner_storybit, nil, "immediate", nil, true)
		end
		CreateRealTimeThread(function(nestclass)
			print("Testing nest: " .. nestclass)
			Sleep(5000)
			local nest_on_map = MapGetFirst(true, nestclass)
			local EP_nums = { 100, 800, 1200, 5000, 15000, 30000, 75000, 140000, 300000 }
			local def = g_Classes[nestclass]
			local attack_at = GameTime() + (2 * hour_duration)
			local attacked = false
			local deleted = false
			local og_hatch = def.hatchling_class
			local og_adult = def.adult_class
			local og_elder = def.elder_class
			local elder_chain = Find_evo_chain(og_elder)
			local reset = function(nest)
				nest.hatchling_class = og_hatch
				nest.adult_class = og_adult
				nest.elder_class = og_elder
			end
			nest_on_map:expand()
			for i = 1, 10 do
				nest_on_map:consume_closest_node()
			end
			nest_on_map:SwitchState("sleepy")
			print("State should be sleepy: " .. nest_on_map.state)
			nest_on_map:SwitchState("awake")
			print("State should be awake: " .. nest_on_map.state)
			nest_on_map:SwitchState("asleep")
			print("State should be asleep: " .. nest_on_map.state)
			for _, int in ipairs(EP_nums) do
				print("Testing with EP: ")
				print(int)
				EventProgress = int
				local correct_elder = elder_chain:get_correct_evo(int)
				nest_on_map:change_nest_herd()
				local possible = #correct_elder
				table.insert_unique(correct_elder, nest_on_map.elder_class)
				if possible ~= #correct_elder then
					print("Something went wrong evolving!")
				end
				Sleep(6000)
				nest_on_map:attack()
				reset(nest_on_map)
			end
		end, v.nest_class)
		::continue::
	end
	print("Testing resources!")
	local res_table = get_nest_res_table()
	for _, res in ipairs(table.keys(res_table)) do
		print(res)
		for _, species_entry in ipairs(res_table[res]) do
			print("This should aggro: " .. species_entry.species)
			local to_send = {}
			to_send[res] = species_entry.chance
			print(to_send)
			for i = 1, 20 do
				Resource_aggression_check(to_send)
			end
		end
	end
	EventProgress = og_EP
end

function Get_species_nests()
	local ret = {}
	for i = 1, #Presets.NestingSpeciesPreset.Default do
		local nest_def = Presets.NestingSpeciesPreset.Default[i]
		if nest_def and nest_def.nest_class then
			ret[#ret + 1] = nest_def.nest_class
		end
	end
	return ret
end

function UnitInvader:Get_Nesting_Species()
	for i = 1, #Presets.NestingSpeciesPreset.Default do
		if Presets.NestingSpeciesPreset.Default[i] then
			local nestS = Presets.NestingSpeciesPreset.Default[i]
			if self.SpeciesGroup == nestS.unit_species then return nestS.id end
		end
	end
	return false
end

function UnitInvader:GetNestClass()
	local species = self:Get_Nesting_Species()
	if not species then return Presets.NestingSpeciesPreset.Default['nesting_shriekers'].nest_class end
	return Presets.NestingSpeciesPreset.Default[species].nest_class
end

function EnhancedTerritorialNest:Cheat_Find_all_enemies()
	if not self.scouted then
		self.scouted = {}
	end
	DebugPrint("Looking for nests that are not: "..self.nest_species..'\n')
	MapForEach(true,'TerritorialNest',function(nest,me)
		local my_species = me.nest_species
		if not (nest.nest_species == my_species) then
			DebugPrint("Adding it to the list!\n")
			me.scouted[nest]={object=nest,time=GameTime()}
		end
	end,self)
end

-- This uses the savegame stats to check
function Can_spawn_nest(species_id,ignore_cds)
	if not Presets.NestingSpeciesPreset.Default[species_id] then return end
	if not Specific_Species_Allowed(species_id) then return false end

	local _preset = Presets.NestingSpeciesPreset.Default[species_id]
	local cap = Per_species_nest_max
	local global_cap = Max_nests_allowed
	local nest_class = _preset['nest_class']
	local species_count = MapCount(true,nest_class)
	local global_count = MapCount(true,'TerritorialNest')
	if species_count >= cap or global_count >= global_cap then return false end
	if species_count == 0 and #Species_on_map() >= NA_max_species then return false end
	if not ignore_cds then
		local cd = Nest_Species_Savegame_Stats[species_id][species_id .. '_nest_spawn_cd']
		local global_cd = Global_nest_spawn_cd
		if GameTime() < cd or GameTime() < global_cd then return false end
	end

	return true
end

function Natural_terrain_for(species)
	if not Presets.NestingSpeciesPreset.Default[species] then return end
	local _preset = Presets.NestingSpeciesPreset.Default[species]
	if table.find(_preset['NaturalInRegions'],Region.id) then return true end
end

function Can_spawn_any_nest()
	for _,species in ipairs(table.keys(Nest_Species_Savegame_Stats)) do
		if Can_spawn_nest(species) then return true end
	end
end

function Which_nests_can_spawn(cd_flag)
	local can = {}
	for _,species in ipairs(table.keys(Nest_Species_Savegame_Stats)) do
		if cd_flag and Can_spawn_nest(species) then
			can[#can+1] = species
		elseif Can_spawn_nest(species,true) then
			can[#can+1] = species
		end
	end
	return can
end

function Spawn_random_nests(count)
	count = count or 5
	while count > 0 do
		local options = Which_nests_can_spawn()
		if #options == 0 then return end
		local ind = AsyncRand(#options)+1
		local selected = options[ind]
		local storybit = Presets.NestingSpeciesPreset.Default[selected]['spawner_storybit']
		ForceActivateStoryBit(storybit, nil, nil, nil, true)
		count = count - 1
	end
end

-- Removed this function from debug mode to test scouting / overrides needed for behaviors
function UnitInvader:DbgPrintInvaderBehaviours()
	if not self.invader_behaviours then
		DebugPrint("never had invader behaviours.\n")
		return
	end
	if IsValidThread(self.invader_behaviours_thread) then
		DebugPrint("invader behaviours are running\n")
	else
		DebugPrint("invader behaviours aren't running\n")
	end
	local previous = {}
	local current, current_until
	local now = GameTime()
	if self.forced_aggression_until then
		local str = "aggressive"
		local against = {}
		for _, group in ipairs(self.forced_aggression_groups) do
			table.insert(against, "(grp)" .. group)
		end
		for _, label in ipairs(self.forced_aggression_labels) do
			table.insert(against, "(lbl)" .. label)
		end
		for _, class in ipairs(self.forced_aggression_classes) do
			table.insert(against, "(cls)" .. class)
		end
		if next(against) then
			str = str .. " against " .. table.concat(against, ", ")
		end
		if now < self.forced_aggression_until then
			current = str
			current_until = self.forced_aggression_until
		else
			table.insert(previous, "aggressive")
		end
	elseif self.food_binge_until then
		if now < self.food_binge_until then
			current = "food binge"
			current_until = self.food_binge_until
		else
			table.insert(previous, "food binge")
		end
	elseif self.time_to_despawn then
		if now < self.time_to_despawn then
			current = "despawn"
			current_until = self.time_to_despawn
		else
			table.insert(previous, "despawn")
		end
	elseif self.pathing then
		DebugPrint("new behavior detected!\n")
		current = "passive pathing"
		current_until = self.path_until
		-- inject new checks above this stay_awake_until, as this is the catchall from teh base bevahior bool
	elseif self.combat_passive_until then
		if now < self.combat_passive_until then
			current = "passive"
			current_until = self.combat_passive_until
		else
			table.insert(previous, "passive")
		end
	elseif self.stay_awake_until and
		self.combat_rage_until == self.stay_awake_until
	then
		if now < self.stay_awake_until then
			current = "berserk"
			current_until = self.combat_rage_until
		else
			table.insert(previous, "berserk")
		end
	else
		current = "(possibly) idle"
		current_until = max_int
	end
	if next(previous) then
		DebugPrint("previous behaviours (in no particular order):\n")
		for i, str in ipairs(previous) do
			previous[i] = " - " .. str
		end
	end
	if current then
		local until_str = (current_until == max_int) and "forever" or
			("for " .. tostring(current_until / (const.HourDuration * 1.0)) .. " more hours")
		DebugPrint("current behaviour:", current, until_str,'\n')
	end
	if next(self.invader_behaviours) then
		DebugPrint("future behaviours:\n")
		for i, behavior in ipairs(self.invader_behaviours) do
			DebugPrint("-", _InternalTranslate(behavior.EditorView, behavior),'\n')
		end
	end
end

function TestConnectivityRandomTile(center)
	DbgClear()
	center = center or SelectedObj or GameStartPos

	local nests = MapGet("map", "TerritorialNest")
	local function filter_far_from_nest(x, y)
		-- check for distance to shrieker nests
		for _, nest in ipairs(nests or empty_table) do
			if nest:IsCloser2D(x, y, nest.territorial_range) then
				return false
			end
		end
		return true
	end
	local x, y
	local seed = InteractionRand(nil, "LandHuman")
	local max_dist, min_dist = const.Gameplay.SurvivorSpawnNearBaseMaxRadius,
		const.Gameplay.SurvivorSpawnNearBaseMinRadius
	local origin = terrain.FindAreaPassable(center, 4086, 64 * guim, Human.pfclass)

	local stA = GetPreciseTicks(1000000)
	local pos = ConnectivityRandomTile(seed, origin, center, max_dist, min_dist, Human.pfclass, 4096,
		filter_far_from_nest)
	local timeA = GetPreciseTicks(1000000) - stA

	DbgAddVector(origin, 15 * guim, red)
	DbgAddVector(center, 10 * guim, blue)
	DbgAddCircle(center, min_dist, blue)
	DbgAddCircle(center, max_dist, yellow)
	if pos then
		DbgAddVector(pos, 10 * guim, green)
		DbgAddSegment(origin, pos)
	end

	print("pos", pos, "time", timeA / 1000.0)
end
