-- NOTE ALL FUNCTIONS EXCEPT THREAD_UPDATE_SCOUT WILL BE INSIDE OF A THREAD
-- THIS IS TO ENSURE THAT NO FUNCTION THROTTLES THE GAME

-- This is after the nests delayed init
function NA_New_Nest(nest_obj)
	nest_obj.support_nest = nest_obj:GetSupportTarget()
	if not nest_obj.support_nest then
		nest_obj.closest = true
		-- need to perform mass update on all nests, because this may make a prior closest nest no longer the closest
		MapForEach(true,nest_obj.class,function(nest)
			Thread_Update_Targets(nest)
		end)
	else
		nest_obj.closest = false
	end
	mark_spawned_nest(nest_obj.nest_species)
end

function NA_Scout_Recalc(source_nest)
	if source_nest.smart_scouting then
		local nest_class = source_nest.class
		MapForEach(true,nest_class,function(nest)
			Thread_Update_Targets(nest)
		end)
	else
		Thread_Update_Targets(source_nest)
	end
end

function Thread_Update_Targets(nest)
	CreateRealTimeThread(function(me)
		DebugPrint(me.handle .. " " .. me.class ..  " is refreshing targets!\n")
		Sleep(5000)
		me.support_nest = me:GetSupportTarget()
		if not me.support_nest then
			me.closest = true
		else
			me.closest = false
		end
		Sleep(5000)
		-- note this is a general aggression flag
		me.aggressive = me:IsAggressive()
		Sleep(5000)
		-- If a nest is attacked by another species, it will remember and can attack even if the species is not aggresive
		me.to_attack = me:Get_non_player_target()
		Sleep(5000)
		if me:is_player_known() and me:IsAggressive('player') and me.closest then
			me.can_attack_player = true
		else
			me.can_attack_player = false
		end
		Sleep(5000)
		me.wake_up_nest = me:ClosestSleepyNest()
		DebugPrint(me.handle .. " " .. me.class ..  " Done refreshing\n")
	end,nest)
end

OnMsg.NANewNest = NA_New_Nest

OnMsg.ScoutingReport = NA_Scout_Recalc

OnMsg.NestGrowthEvent = Thread_Update_Targets

function Nest_debug()
	local results = {}
	local center = Get_center_of_survivors()
	MapForEach(true,'TerritorialNest',function(nest,logs)
		if not logs[nest.class] then
			logs[nest.class]  = {closest_count = 0, count = 0, asleep = 0, awake = 0}
		end
		logs[nest.class]['count']=logs[nest.class]['count']+1
		if nest.closest then
			logs[nest.class]['closest_count']=logs[nest.class]['closest_count']+1
			DbgAddSegment(nest, center, green)
		elseif IsValid(nest.support_nest) then
			DbgAddSegment(nest, nest.support_nest, yellow)
		end
		if nest:IsAsleep() then
		logs[nest.class]['asleep'] = logs[nest.class]['asleep'] + 1
		else
			logs[nest.class]['awake'] = logs[nest.class]['awake'] + 1
		end
	end,results)
	MapForEach(true,'UnitInvader',function(unit)
		if unit.pathing_to then
			DbgAddSegment(unit, unit.pathing_to, green)
		end
	end)
	return results
end

function Get_closest_nest(nest)
	return MapFindNearest(nest,true,nest.class,function(not_me,me) return not (not_me == me) end,nest)
end

function Nest_within_other_nest_arc(nest1,nest2)
	local center = Get_center_of_survivors()
	--local dist_1 = nest1:GetDist2D(center)
	local bearing_1 = MulDivTrunc(CalcOrientation(center, nest1), 1, 60)
	local bearing_2 = MulDivTrunc(CalcOrientation(center, nest2), 1, 60)
	DebugPrint("Nest 1 is this degrees: "..bearing_1..'\n')
	DebugPrint("Nest 2 is this degrees:"..bearing_2..'\n')
	if (abs(bearing_1 - bearing_2) % 360) < 120 then
		DebugPrint('these nests are within the same arc!\n')
	end
	local dist_1 = nest1:GetDist2D(center)
	local dist_2 = nest2:GetDist2D(center)
	if dist_1 > dist_2 then
		DebugPrint("The second nest is the closest!\n")
	else
		DebugPrint("The first nest is the winner!\n")
	end
end

function EnhancedTerritorialNest:GetSupportTarget()
	local center = Get_center_of_survivors()
	local my_dist = self:GetDist2D(center)
	local my_bearing = MulDivTrunc(CalcOrientation(center, self), 1, 60)
	local to_support = MapFindMin("map", self.class, function(nest, me, center, dist2beat, bearing)
		if nest == me then return end
		local n_dist = nest:GetDist2D(center)
		if n_dist > dist2beat then
			return
		end
		local other_nest_bearing = MulDivTrunc(CalcOrientation(center, nest), 1, 60)
		local diff = abs(bearing - other_nest_bearing) % 360
		if diff > 180 then
			diff = 360 - diff
		end
		if diff > 60 then return end
		return me:GetDist2D(nest)
	end, self,center,my_dist,my_bearing)
	return to_support
end

-- Needs to be called in a thread, to not freeze the game
function EnhancedTerritorialNest:Get_non_player_target()
	if not self:IsAggressive() then return end
	local targets = {}
	if self.smart_scouting then
		-- this will include itself in this for loop
		MapForEach(true,self.class,function(nest,target_list)
			if not nest.scouted then
				nest.scouted = {}
			end
			local entries = table.keys(nest.scouted)
			for _,other_nests_enemy in ipairs(entries) do
				local enemy_stats = nest.scouted[other_nests_enemy]
				local already_known = table.find(target_list,other_nests_enemy)
				local outdated = enemy_stats['time'] + const.YearDuration < GameTime()
				if not (already_known or outdated) then
					local old_entry = nest.scouted[other_nests_enemy]['time']+const.YearDuration < GameTime()
					if not old_entry then
						target_list[#target_list+1] = other_nests_enemy
					end
				end
			end
		end,targets)
	else
		local entries = table.keys(self.scouted)
		for _,other_nests_enemy in ipairs(entries) do
			local enemy_stats = self.scouted[other_nests_enemy]
			local already_known = table.find(targets,other_nests_enemy)
			local outdated = enemy_stats['time'] + const.YearDuration < GameTime()
			if not (already_known or outdated) then
				local old_entry = self.scouted[other_nests_enemy]['time']+const.YearDuration < GameTime()
				if not old_entry then
					targets[#targets+1] = other_nests_enemy
				end
			end
		end
	end
	local closest_enemy, closest_dist
	DebugPrint(#table.keys(targets))
	if table.keys(targets) == 0 then return false end
	local to_pop = {}
	for _,target in ipairs(targets) do
		if not IsValid(target) then
			to_pop[#to_pop+1] = target
			goto continue
		end
		local dist = self:GetDist2D(target)
		if not closest_enemy then
			closest_enemy = target
			closest_dist = dist
		elseif dist < closest_dist then
			closest_enemy = target
			closest_dist = dist
		end
		::continue::
	end
	if #to_pop >= 1 then
		MapForEach(true,self.class,function(nest,delete_list)
			for _,bad_nest in ipairs(delete_list) do
				if nest.scouted[bad_nest] then
					nest.scouted[bad_nest]=nil
				end
			end
		end,to_pop)
	end
	return closest_enemy
end

-- Needs to be called in a thread, to not freeze the game
function EnhancedTerritorialNest:ClosestSleepyNest()
	-- failsafe
	if not self.wake_up_range or self:IsAsleep() then return end
	-- force wake up a nest closer to us
	if self.support_nest and self.support_nest:IsAsleep() then return self.support_nest end
	local closest_sleepy = MapFindMin(self, self.wake_up_range, self.class, function(nest,me)
		local asleep = nest:IsAsleep()
		local dist = me:GetDist2D(nest)
		if asleep then
			return dist
		end
	end,self)
	if closest_sleepy then
		return closest_sleepy
	else
		return false
	end
end

--[[
When a new nest spawns, we need to make sure it is not the (now) closest to any target.
Meaning any enemy nest scouted + the player need to be checked.

IF it is the closest, then we need to re-run the vector-distance formula
]]