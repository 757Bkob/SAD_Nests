-- Ensure logging of nests
-- scouting report message triggers only that species recalculations
--- Nearest nest to newly discovered things 

function EnhancedTerritorialNest:new_behavior_qa()
	local spawn_def
	spawn_def = SpawnDefs['passive_move']
	local instance = {}
	instance.nest = self
	spawn_def = spawn_def:CreateInstance(instance)
	local t = spawn_def:ResolveTarget()
	spawn_def:ActivateSpawn(t, {}, 100)
end

function UnitInvader:FindNextScoutingPoint()
	if self.from_nest.smart_scouting then
		return self:FindValidScoutPoint_Smart()
	else
		return self:FindValidScoutPoint_Dumb()
	end
end

function UnitInvader:FindValidScoutPoint_Dumb()
	if not self.from_nest then
		--OOPSIE
		self:SetCommand("CmdDespawn")
		return
	end
	local min_away
	local max_away
	if self.from_nest.max_scout_prox == 0 then
		min_away = (50*guim) - self.from_nest.territorial_range
		max_away = 1*50*guim
	else
		min_away = 50*guim*self.from_nest.max_scout_prox
		max_away = 50*guim*(self.from_nest.max_scout_prox + 1)
	end

	local pre_scouted = self.scouted_pos or {}

	local my_pfclass = self:GetPfClass()
	-- origin for connectivity: try to find a passable tile near the centre.
	local my_pos = terrain.FindPassable(self, my_pfclass)
	local dist_of_scouted = self.min_scout_distance

	local function filter(x, y)
		-- check to make sure we are far enough away from a prior scouted point
		for _, pt in ipairs(pre_scouted) do
			if point(x,y):Dist2D(pt) < dist_of_scouted then return false end
		end
		return true
	end

	local seed = AsyncRand()
	local retries = 4096
	-- ConnectivityRandomTile(seed, origin, center, max_dist, min_dist, Human.pfclass, 4096, filter_far_from_nest)
	local pos = ConnectivityRandomTile(seed, my_pos, self.from_nest, max_away, min_away, my_pfclass, retries, filter)

	if not pos then
		DebugPrint("Could not find another scoutable point!")
		return false
	end
	return pos
end

function UnitInvader:FindValidScoutPoint_Smart()
	if not self.from_nest then
		--OOPSIE
		self:SetCommand("CmdDespawn")
		return
	end
	local min_away
	local max_away
	if self.from_nest.max_scout_prox == 0 then
		min_away = (100*guim) - self.from_nest.territorial_range
		max_away = 1*100*guim
	else
		min_away = 100*guim*self.from_nest.max_scout_prox
		max_away = 100*guim*(self.from_nest.max_scout_prox + 1)
	end
	local pre_scouted = self.scouted_pos or {}
	DebugPrint('min dist: ' .. MulDivRound(min_away,1,guim) .. '\n')
	DebugPrint('max dist'..MulDivRound(max_away,1,guim)..'\n')

	local my_pfclass = self:GetPfClass()
	-- origin for connectivity: try to find a passable tile near the centre.
	local my_pos = terrain.FindPassable(self, my_pfclass)
	local angle_to_nest = MulDivTrunc(CalcOrientation(self.from_nest, self), 1, 60)
	DebugPrint("We are at this angle to the nest right now: ".. angle_to_nest ..'\n')
	local dist_of_scouted = self.min_scout_distance

	local function filter(x, y)
		-- allow clockwise movement only, but at most a 45° increase (handle wrap-around)
		local cand_ang = MulDivTrunc(CalcOrientation(self.from_nest, point(x, y)), 1, 60)
		local delta = (cand_ang - angle_to_nest + 360) % 360
		-- require a positive clockwise advance, but no more than 45 degrees
		if delta == 0 or delta > 60 or delta < 30 then
			return false
		end

		-- check to make sure we are far enough away from a prior scouted point
		for _, pt in ipairs(pre_scouted) do
			if point(x, y):Dist2D(pt) < dist_of_scouted then
				return false
			end
		end
		return true
	end

	local seed = AsyncRand()
	local retries = 4096
	-- ConnectivityRandomTile(seed, origin, center, max_dist, min_dist, Human.pfclass, 4096, filter_far_from_nest)
	local pos = ConnectivityRandomTile(seed, my_pos, self.from_nest, max_away, min_away, my_pfclass, retries, filter)

	if not pos then
		DebugPrint("Could not find another scoutable point!"..'\n')
		-- ToDo go to nest and report findings
		return false
	else
		DebugPrint("New point is this many degrees from the nest: " .. MulDivTrunc(CalcOrientation(self.from_nest, pos), 1, 60)..'\n')
	end
	return pos
end

function UnitInvader:FindValidPoint_NearHomeNest()
	if not self.from_nest then
		--OOPSIE
		self:SetCommand("CmdDespawn")
		return
	end
	local min_away = 3 * guim
	local max_away = 10000

	local my_pfclass = self:GetPfClass()
	-- origin for connectivity: try to find a passable tile near the centre.
	local my_pos = terrain.FindPassable(self, my_pfclass)
	local dist_of_scouted = self.min_scout_distance

	local seed = AsyncRand()
	local retries = 4096
	-- ConnectivityRandomTile(seed, origin, center, max_dist, min_dist, Human.pfclass, 4096, filter_far_from_nest)
	local pos = ConnectivityRandomTile(seed, my_pos, self.from_nest, max_away, min_away, my_pfclass, retries)

	if not pos then
		DebugPrint("Could not find a point near my home nest?!?!!")
		assert(false)
	end
	return pos
end

function Get_point_between_objects(obj1,obj2,percent_closer_to_obj2)
	percent_closer_to_obj2 = percent_closer_to_obj2 or 50
	local one_x = obj1:GetPos():x()
	local one_y = obj1:GetPos():y()
	local two_x = obj2:GetPos():x()
	local two_y = obj2:GetPos():y()
	local highest_x = Max(one_x,two_x)
	local lowest_x = Min(one_x,two_x)
	local highest_y = Max(one_y,two_y)
	local lowest_y = Min(one_y,two_y)
	local band_x = highest_x - lowest_x
	local band_y = highest_y - lowest_y
	local fin_x, fin_y
	if two_x == highest_x then
		fin_x = two_x - MulDivRound(band_x,abs(100-percent_closer_to_obj2),100)
	else
		fin_x = two_x + MulDivRound(band_x,abs(percent_closer_to_obj2-100),100)
	end
	if two_y == highest_y then
		fin_y = two_y - MulDivRound(band_y,abs(100-percent_closer_to_obj2),100)
	else
		fin_y = two_y + MulDivRound(band_y,abs(percent_closer_to_obj2-100),100)
	end
	local pos = point(fin_x,fin_y)
	DebugPrint('fin pos: '..tostring(pos)..'\n')
	return pos
end

function Trianglulated_point(nest, closest_obj, avg_spot)
	if not IsValid(nest) or not IsValid(closest_obj) then
		return
	end

	local nest_pos = nest:GetPos()
	local closest_pos = closest_obj:GetPos()
	if not avg_spot then
		return
	end

	local nest_x, nest_y = nest_pos:xy()
	local closest_x, closest_y = closest_pos:xy()
	local delta_x = closest_x - nest_x
	local delta_y = closest_y - nest_y
	local distance_between = sqrt(delta_x * delta_x + delta_y * delta_y)
	local nest_radius = 200 * guim
	local closest_radius = 150 * guim
	if distance_between == 0
		or distance_between > nest_radius + closest_radius
		or distance_between < abs(nest_radius - closest_radius)
	then
		return
	end

	local along_axis = (nest_radius * nest_radius - closest_radius * closest_radius + distance_between * distance_between) / (2 * distance_between)
	local height_squared = nest_radius * nest_radius - along_axis * along_axis
	local height = sqrt(Max(0, height_squared))
	local midpoint_x = nest_x + along_axis * delta_x / distance_between
	local midpoint_y = nest_y + along_axis * delta_y / distance_between
	local candidate_one = point(
		midpoint_x + height * delta_y / distance_between,
		midpoint_y - height * delta_x / distance_between
	)
	local candidate_two = point(
		midpoint_x - height * delta_y / distance_between,
		midpoint_y + height * delta_x / distance_between
	)
	if candidate_one:Dist2D(avg_spot) >= candidate_two:Dist2D(avg_spot) then
		return candidate_one
	end
	return candidate_two
end

function Scout_chase_pos_finder(nest,full_unit_def)
	local players_stuff = {}
	if UIPlayer.labels then
		if UIPlayer.labels.ConstructionSites then
			table.append(players_stuff,UIPlayer.labels.ConstructionSites)
		end
		if UIPlayer.labels.Buildings then
			table.append(players_stuff,UIPlayer.labels.Buildings)
		end
	end
	table.append(players_stuff,GetValidSurvivorsOnMap())
	local retries = 4096
	local avg_spot = AveragePoint2D(players_stuff)
	local pfclass = full_unit_def.pfclass
	local nest_pos = terrain.FindPassable(nest,pfclass)
	local seed = InteractionRand(nil, "DailySpawn")
	local min_dist = 15*guim
	local closest_obj
	for _,obj in ipairs(players_stuff) do
		local this_dist = nest:GetDist2D(obj)
		if IsKindOf(obj,'Human') then
			if not min_dist then
				min_dist = this_dist
				closest_obj = obj
			elseif (this_dist < min_dist) then
				min_dist = this_dist
				closest_obj = obj
			end
		end
	end
	DebugPrint("This is the closest a players thing is to this nest: "..MulDivRound(min_dist,1,guim)..'\n')
	local nest_dist = MulDivRound(min_dist,3,4)
	local player_dist = MulDivRound(min_dist,1,4)
	DebugPrint("Selected pos needs to be at least this far away from the nest: " .. MulDivRound(nest_dist,1,guim)..'\n')
	DebugPrint("Selected pos needs to be at least this close to the selected thing: "..MulDivRound(player_dist,1,guim)..'\n')
	local pf_pos
	local function double_check(x, y)
		local candidate = point(x, y)
		--DbgAddCircle(candidate, 10*guim, Green)
		for _, obstacle in ipairs(players_stuff) do
			local dist = obstacle:GetDist2D(candidate)
			if dist <= 30 * guim then
				return false
			end
		end
		local to_nest = nest:GetDist2D(candidate)
		if to_nest > nest_dist then
			return false
		end
		if not ConnectivityCheck(candidate,nest_pos,pfclass) then
			return false
		end
		return true
	end
	local search_center
	--ConnectivityRandomTile(seed, what_needs_to_be_connected_too, center_of_search, max_dist_from_center, min_dist_from_center, my_pfclass, retries, filter)
	if min_dist > 200 * guim then
		DebugPrint("I get to do this the easy way!"..'\n')
		local point_between = Get_point_between_objects(nest,closest_obj,75)
		search_center = point_between
		pf_pos = terrain.FindPassable(point_between, pfclass)
		DebugPrint("Selected point: "..tostring(pf_pos)..'\n')
		if ConnectivityCheck(pf_pos,nest_pos,pfclass) then
			DebugPrint("And the scout can reach the nest!"..'\n')
		end
		-- just place the unit "somewhere" between the nest and that colonist
	else
		DebugPrint("I have to do this the hard way..."..'\n')
		-- need to find a point that is slightly closer to the colonist without spawning near players stuff
		local point_somewhere = Trianglulated_point(nest,closest_obj,avg_spot)
		search_center = point_somewhere
		pf_pos = terrain.FindPassable(point_somewhere, pfclass)
		DebugPrint("Selected point:"..tostring(pf_pos)..'\n')
		if ConnectivityCheck(pf_pos,nest_pos,pfclass) then
			DebugPrint("And the scout can reach the nest!"..'\n')
		end
	end
	local pos = ConnectivityRandomTile(
		seed,
		nest_pos,
		search_center,
		20 * guim,
		0,
		pfclass,
		retries,
		double_check
	)
	if pos and ConnectivityCheck(pos, nest_pos, pfclass) then
		return pos
	end
	if pf_pos and ConnectivityCheck(pf_pos, nest_pos, pfclass) and double_check(pf_pos:x(), pf_pos:y()) then
		return pf_pos
	end
	DebugPrint("COULD NOT FIND A CONNECTED SPOT!"..'\n')
end

function UnitInvader:CheckForNewBehaviors()
	if self.pathing or self.pathing_to or self.scouting or self.wallbreaking or self.supporting then
		return true
	end
	return false
end

--FindObstructionTarget for future wall breaker behavior
function UnitInvader:InvaderIdle()
	self.idling = true
	if self:IsTimeToDespawn() and self:CanDespawn() then
		self:SetCommand("CmdDespawn")
		return
	end
	local something_new = self:CheckForNewBehaviors()
	local forced_until = self.forced_aggression_until
	if something_new then
		-- pass to make sure we don't force fail due to the below checks
	elseif not forced_until or self:TryFailForceAggression() then
		return
	end
	DebugPrint("Checking what we as an invader should do!"..'\n')
	if something_new then
		if not (IsValid(self.pathing_to) and self.pathing_proximity and self.pathing_proximity > 0) then
			DebugPrint(self.handle .. " " .. self.class .. " Is doing something new, but in an invalid state. Telling itself to despawn")
			self:SetCommand("CmdDespawn")
			self:Roam()
			return true
		end
		local close_enough = self:IsCloser(self.pathing_to, self.pathing_proximity)
		DebugPrint(close_enough)
		DebugPrint(self.pathing)
		if self.scouting and close_enough then
			--print("Unit is scouting and is close enough to their curtrent point. Recording surroundings and rolling a new point!")
			self:near_scout_point()
			-- we will have a new pathing_to prop from the above function
			self:SetCommand("CmdPassiveMove")
		elseif self.pathing then
			--print('Unit is trying to get to a specific point!')
			if close_enough then
				--print("And they are close enough!")
				--print("Invader Idle call detecting we are too close to the target!")
				self.pathing = false
				--print("Arrived at passive move target!")
				if self.on_arrive then
					local EP = EventProgress
					self.on_arrive(self, self.pathing_to, EP)
				end
				self.pathing = nil
				self.pathing_to = nil
				self:UpdateAttachedUI()
				return true
			else
				DebugPrint("Telling unit to start (passively) moving to a target!"..'\n')
				self:SetCommand("CmdPassiveMove")
			end
		else
			-- if all else fails, just roam till behavior times out
			self:Roam()
		end
	elseif GameTime() >= forced_until then
		DebugPrint("Stop attacking!"..'\n')
		self:ClearForcedAttack()
	elseif self.forced_aggression_roam then
		DebugPrint("Agrily roaming!"..'\n')
		self.forced_aggression_roam = nil
		self:Roam()
		return true
	elseif self:IsAttackSearchActive() then
		local new_target = self:MarkForcedTarget()
		if new_target and not self:IsAttackTargetIgnored(new_target) then
			local range = self:GetMaxAttackRange()
			if pf.GetLinearDist(self, new_target) > range then
				self.roam_start_pos = false
				self:SetCommand("CmdForcedApproach", new_target, range)
			else
				self:TryAttackTargetReason("InvaderIdle", new_target)
			end
		end
		local scheduled_time = self.forced_aggression_roam_scheduled
		if not scheduled_time or scheduled_time > self.roam_at_time then
			-- move to a new position if no attack target is found
			self:RoamSchedule(0, 3333)
			self.forced_aggression_roam_scheduled = self.roam_at_time
		end
	end
end

function UnitInvader:CmdPassiveMove()
	DebugPrint("Got told to move passively!"..'\n')
	if not self.pathing_to then
		DebugPrint("No idea what we are trying to move too! Stopping moving/scouting behaviors!")
		self.scouting = false
		self.pathing = false
		self.pathing_to = false
		self.pathing_proximity = 3000
		return -- no target found
	end
	local closests_exact_pos
	if IsValid(self.pathing_to) then
		closests_exact_pos = self.pathing_to:GetPos()
	else
		closests_exact_pos = self.pathing_to
	end
	if self:IsCloser(self.pathing_to, self.pathing_proximity) then
		--print("I am close enough to trigger my on arrive!")
		if self.on_arrive then
			local EP = EventProgress
			--print("And I do have a function of it! Triggering it")
			self.on_arrive(self, self.pathing_to, EP)
		end
		-- This will stop an infinite loop if the movement behavior is still waiting to timeout
		self.pathing = false
	else
		-- prefer a tile that respects this unit's pfclass and collision
		local closest_to_dest = terrain.FindPassableTile(closests_exact_pos, const.tfpPassClass, self)
		if not closest_to_dest or not ConnectivityCheck(self, closest_to_dest) then
			DebugPrint("We cannot reach this class.... Doing something!")
			if self.scouting and (not self.scout_retry or self.scout_retry == false) then
				self.scout_retry = true
				-- try and reroll once
				self:Get_New_Scout_Point()
				return
			else
				self.scouting = false
				self.pathing = false
				self.pathing_to = false
				self.pathing_proximity = 3000
				return -- no target found
			end
			return
		end
		DebugPrint("Telling myself to GoTo this position: ".. tostring(closest_to_dest)..'\n')
		self.scout_retry = false
		self:Goto(closest_to_dest)
	end
end

local detect_enum_flags = const.efVisible | const.efAttackable
local detect_game_flags = const.gofDamageable | const.gofSyncObject

function Scout_Detect(unit, self, detected_units)
	if self == unit
		or not unit.detect_spot
		or not self:IsDetectionTarget(unit)
		or not self:CanDetect(unit)
		or not self.scouting then
		return
	end
	for _, v in ipairs(self.looking_for) do
		if IsKindOf(unit, v) then
			--print("I detected this, a thing I'm looking for: " .. unit.class)
			table.insert_unique(self.observed_objects, unit)
		end
	end
	if unit.player then
		--print("I detected something owned by the player!")
		self.found_player = true
		NotificationObjRem("UnitsScouting", self)
		NotificationObjAdd("NA_Scout_Special", self)
		self:UpdateAttachedUI()
	end
end

function UnitDetection:Nearby_nests()
	--print("Looking for nearby nests!")
	local from_nest = self.from_nest or self.nest
	local range = self:GetDetectionRange()
	if not self.observed_objects then
		self.observed_objects = {}
	end
	MapForEach(self,range,"TerritorialNest", function(nest, me, source)
		if me:CanSee(nest) and not (source == nest) and me:CanDetect(nest) then
			table.insert_unique(me.observed_objects, nest)
		end
	end,self,from_nest)
end

-- Only called in scouting functions, does not interact with UnitDetection:OnObjUpdate
function UnitDetection:detect_nearby()
	local units = self.detected_units
	if not self.detect_spot then
		if units then
			self:ClearDetectionCache()
		end
		return
	end
	local seed = self:RandSeed("DetectUnits")
	if not units then
		units = {}
		self.detected_units = units
	end
	local range = self:GetDetectionRange()
	self:GetMaxCollisionRadius(range + const.MaxLosTargetRadius) -- cache information about the surrounding, boosting the surf enum effectiveness
	self.los_checks = self.los_max_checks  -- Limit the maximum allowed LOS checks. The enum is randomized, so we should eventually check all units.
	local collection_idx = self:GetDetectCollectionIdx()
	self:Nearby_nests()
	MapForEach(self, range, "!collection", collection_idx, "shuffle", seed, "UnitDetection", detect_enum_flags, nil,
		detect_game_flags, Scout_Detect, self, units)
	self.los_checks = nil
	-- Scout_Detect fills self.observed_objects (the scout's report); it does not maintain the
	-- detected_units cache, so the engine's copied prune loop here was both broken (undefined
	-- `time`, and no per-pass timestamps to compare) and redundant with the engine's own
	-- UnitDetection:OnObjUpdate, which owns that cache. Removed.
end

function UnitInvader:Get_New_Scout_Point()
	self.scouted_pos[#self.scouted_pos+1] = self.pathing_to
	local new_pos = self:FindNextScoutingPoint()
	if not new_pos then
		DebugPrint("Because I am unable to find other scoutable points, going back to the base!\n")
		self.scouting = false
		self.pathing = true
		self.pathing_to = self:FindValidPoint_NearHomeNest()
		self.pathing_proximity = 10000
		self.on_arrive = function(invader,pathing_to,EP)
			invader:ReportScoutingResult()
			invader.on_arrive = nil
			invader:SetCommand("CmdDespawn")
			return true
		end
	else
		self.pathing_to = new_pos
	end
end

function UnitInvader:near_scout_point()
	--print("Recording things around me!")
	self:Get_New_Scout_Point()
	self:detect_nearby()
end

function UnitNesting:ReportScoutingResult()
	local nest = self.from_nest or self.nest
	if not nest then return end
	local recalc_flag = false
	local list_of_found = self.observed_objects
	local found_player = self.found_player
	if found_player then
		DebugPrint("Player was found while scouting!")
		if nest.smart_scouting then
			if Nest_Species_Savegame_Stats[self.nest_species] then
				Nest_Species_Savegame_Stats[self.nest_species]['know_player'] = true
			end
		end
		if nest:IsAsleep() then
			DebugPrint("Had to wake up my home nest!")
			DebugPrint("Waking up my nest because of this!\n")
			nest:SwitchState('sleepy')
			recalc_flag = true
		end
		nest.know_player = true
	end
	if not nest.max_scout_prox then
		nest.max_scout_prox = 1
	else
		nest.max_scout_prox = nest.max_scout_prox + 1
	end
	if not nest.scouted then
		nest.scouted = {}
	end
	for _,thing in ipairs(list_of_found) do
		local allied
		if IsKindOf(thing,'TerritorialNest') and nest.class == thing.class then
			allied = true
			DebugPrint("Tried to report an allied nest!\n")
		end
		if not allied and not table.find(nest.scouted,thing) then
			DebugPrint("This nest was not known to our parent nest!\n")
			nest.scouted[thing]={object=thing,time=GameTime()}
			recalc_flag = true
		elseif not allied and nest.scouted[thing]['time']+const.YearDuration > GameTime() then
			DebugPrint("This nest was known to us! Updating timestamp!\n")
			table.remove(nest.scouted,thing)
			nest.scouted[thing]={object=thing,time=GameTime()}
			recalc_flag = true
		end
	end
	if recalc_flag then
		DebugPrint("We need the nests to recalculate attack vectors!\n")
		Msg('ScoutingReport',nest)
	end
end

-- Debug helper: draw N circles where `FindValidScoutPoint_Smart` would pick points
-- Usage: Debug_DrawSmartScouts(unit, N, duration_ms)
function Debug_DrawSmartScouts(unit, n, duration)
	if not IsValidPos(unit) then return end
	n = n or 15
	duration = duration or 10000
	unit.scouting = true
	if not unit:HasHealthCondition('scouting_sight_buff_animal') then
		unit:AddHealthCondition('scouting_sight_buff_animal','testing')
	end
	if not unit.FindValidScoutPoint_Smart then
		DebugPrint("Unit has no FindValidScoutPoint_Smart method")
		return
	end
	unit:ClearPath()
	unit:SetHolder(false)
	-- preserve original state
	local og_pos = terrain.FindPassable(unit, unit:GetPfClass())
	local orig_scouted = unit.scouted_pos
	local orig_from_nest = unit.from_nest
	unit.min_scout_distance = 30 * guim
	unit.looking_for = {}
	unit.looking_for[#unit.looking_for+1] = "TerritorialNest"
	unit.observed_objects = {}

	-- tolerate different naming for nest property
	if not unit.from_nest and unit.nest then
		unit.from_nest = unit.nest
	end
	local min_away = unit.from_nest.max_scout_prox or 0
	unit.scouted_pos = unit.scouted_pos or {}
	local temp_scouted = {}
	unit.scouted_pos = temp_scouted

	local objs = {}
	for i = 1, n do
		local pos = unit:FindValidScoutPoint_Smart()
		if not pos then
			DebugPrint("Unable to find another point after this many others!"..i..'\n')
			break
		end
		local radius = unit.min_scout_distance or 50 * guim
		objs[#objs + 1] = DbgAddCircle(pos, radius, RandColor(i))
		table.insert(temp_scouted, pos)
		unit:SetPos(pos)
		unit:detect_nearby()
	end

	-- restore originals
	DebugPrint("We have found "..#unit.observed_objects.." after scouting\n")
	DebugPrint("Did we find the player? "..tostring(unit.found_player)..'\n')
	unit.scouted_pos = orig_scouted
	unit.from_nest = orig_from_nest
	unit:SetPos(og_pos)
	return
end
