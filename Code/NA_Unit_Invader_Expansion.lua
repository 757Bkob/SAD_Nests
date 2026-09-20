
--[[
@class InvaderBehaviourPassiveMove
Enables non-aggressive movement to the closest object of a certain class
--]]
DefineClass.InvaderBehaviourSupport = {
	__parents = { "InvaderBehaviourBase", },
	properties = {
		{
			id = "same_species",
			name = "Help same species?",
			help = "Automatically use the species as the primary spawned unit.",
			editor = "bool",
			default = true
		},
		{
			id = "support_species",
			name = "Species to Help",
			help = "The source nest (can be set automatically)",
			editor = "choice",
			default = false,
			items = function() return Get_species_nests() end,
			no_edit = function(self) return self.same_species end
		},
		{
			id = "ArrivalDistance",
			name = "Arrival Distance",
			help = "Distance to get close to the target nest before considering arrival",
			editor = "number",
			default = 50000,
			scale = "m",
			min = 5000,
		},
	},
	EditorName = "Go to the second closest nest and support them.",

	-- Runtime state
	support_thread = false,
	from_nest = false,
	to_nest = false,
	arrival_confirmed = false,
}

function InvaderBehaviourSupport:OnAssign(invader, end_time)
	DebugPrint("assinging support behavior!"..'\n')
	InvaderBehaviourBase.OnAssign(self, invader, end_time)
	invader.pathing = true
	invader.path_until = end_time
	invader.supporting = true
	invader.on_arrive = function(invader, target, progress)
		if IsKindOf(target, "TerritorialNest") then
			target:support_arrived(invader)
		end
		RemoveAttachedUIToObject(invader, 'NestRolePermanent')
		RemoveAttachedUIToObject(invader, 'NestRoleClose')
		RemoveAttachedUIToObject(invader, 'NestRoleFar')
		invader:SetCommand("CmdDespawn")
		return true
	end
	invader.pathing_proximity = self.ArrivalDistance or 50000
	local my_nest_id = invader:GetNestClass()
	invader.pathing_from = MapFindNearest(invader, true, my_nest_id)
	-- Destination = nearest same-species nest that is closer to the survivors than the origin AND within ~60 degrees of
	-- the origin's bearing from the survivor centre. The angular gate keeps support from walking across the player's
	-- base to a ~180-degree-opposite nest. Mirrors EnhancedTerritorialNest:GetSupportTarget on the unit side.
	local center = Get_center_of_survivors()
	local from_bearing = invader.pathing_from and CalcOrientation(center, invader.pathing_from:GetPos())
	invader.pathing_to = MapFindNearest(invader, true, my_nest_id, function(obj, from)
		if obj == from or not obj:IsCloserToPlayer(from) then return end
		if from_bearing and abs(AngleDiff(from_bearing, CalcOrientation(center, obj:GetPos()))) > 60 * 60 then return end
		return true
	end, invader.pathing_from)
	NotificationObjAdd("UnitsSupporting", invader)
	invader:UpdateAttachedUI()
end

function InvaderBehaviourSupport:OnExpire(invader)
	DebugPrint("Expire support behavior!"..'\n')
	rawset(invader, 'pathing', nil)
	rawset(invader, 'path_until', nil)
	rawset(invader, 'supporting', nil)
	rawset(invader, 'on_arrive', nil)
	rawset(invader, 'pathing_proximity', nil)
	rawset(invader, 'pathing_from', nil)
	rawset(invader, 'pathing_to', nil)
	invader:UpdateAttachedUI()
	return InvaderBehaviourBase.OnExpire(self, invader)
end

--[[
@class InvaderBehaviourPassiveMove
Enables non-aggressive movement to the closest object of a certain class
--]]
DefineClass.InvaderBehaviourPassiveMove = {
	__parents = { "InvaderBehaviourBase", },
	properties = {
		{
			id = "target_class",
			name = "Target Class",
			help = "Class of the target to move to. If empty, the unit will move to a random point.",
			editor = "choice",
			default = "TerritorialNest",
			items = function(
				self)
				return GetSpawnClasses()
			end,
		},
		{ id = 'complex_targeting', name = 'Use more complex targeting logic?', help = 'Instead of just picking the closest target, use a more complex logic to pick the target. Currently this is only used for picking the closest target that is also closer to the player than the unit itself.', editor = 'bool',  default = false },
		{
			id = 'targeting_function',
			name = 'Find_Point_to_move_to',
			help = 'Function to find the point to move to.',
			editor = "expression",
			default = function(self, invader, progress) return Get_center_of_survivors() end,
			params = "self, invader, progress",
			no_edit = function(self) return not self.complex_targeting end
		},
		{
			id = "on_arrival",
			name = "OnArrive",
			help = "Function this unit performs once it arrives at the target.",
			editor = "expression",
			default = function(
				invader, target, progress)
				return true
			end,
			params = "invader, target, progress",
		},
		{ id = "proximity",  name = "Stop if this close", help = "When the unit is this many meters close to the target, trigger the on_arrival function and interrupt behavior.", editor = "number", default = 50000, scale = "m", min = 5000, },
	},
	EditorName = "Passive walk to closest target",
}

function InvaderBehaviourPassiveMove:OnAssign(invader, end_time)
	InvaderBehaviourBase.OnAssign(self, invader, end_time)
	invader.pathing = true
	invader.path_until = end_time
	invader.on_arrive = self.on_arrival
	invader.pathing_proximity = self.proximity
	if self.complex_targeting then
		local target = self.targeting_function(self, invader, EventProgress)
		invader.pathing_to = target
	else
		invader.pathing_to = MapFindNearest('map', invader, true, self.target_class)
	end
	invader:UpdateAttachedUI()
end

function InvaderBehaviourPassiveMove:OnExpire(invader)
	rawset(invader, 'pathing', nil)
	rawset(invader, 'path_until', nil)
	rawset(invader, 'on_arrive', nil)
	rawset(invader, 'pathing_proximity', nil)
	rawset(invader, 'pathing_to', nil)
	return InvaderBehaviourBase.OnExpire(self, invader)
end

--[[
@class InvaderBehaviourNestScout
Enables a non-aggressive movement to another more complicated location
00]]
DefineClass.InvaderBehaviourNestScout = {
	__parents = { "InvaderBehaviourBase", },
	properties = {
		{ id = "map_hack", name = "Give scout map hacks?", help = "The scout will always learn of all classes it is looking for in the 4% of the map it is exploring", editor = "bool", default = false },
		{ id = "log_classes", name = "What class should the unit record?", help = "What is this unit looking for?", editor = "string_list", items = function(self) return GetSpawnClasses() end, default = false },
		{ id = 'distance_points',	name = 'Distance between scouting points (in guim)', editor = 'number', default = 25, scale = 'm' },
		{ id = "attack_hostile", name = "Is the scout hostile?", help = "Will this unit fight anyone while it is roaming?", editor = "bool", default = false, no_edit = function(self) return self.attack_hostile end },
		{ id = "ForcedGroups", name = "Combat Groups", help ="Define specific combat groups as priority targets. If empty, all groups from the specified combat classes will be targeted. If no classes are specified too, the unit will be aggressive towards everything, but its own.", editor = "set",	default = set("Humans"), items = function(self) return CombatGroupsSetItems() end, no_edit = function(self) return self.attack_hostile end },
		{ id = "SearchLabels", name = "Search Labels", help = "Define a label where to search for the targets. If missing, the search will be limited to a radius around.", editor = "string_list", default = { "Survivors" }, item_default = "", items = function(self) return BuildingLabelComboItems() end, no_edit = function(self) return self.attack_hostile end },
		{ id = "SearchRadius", name = "Search Radius", help = "Search range for the targets if no search label is defined. Leave 0 to use the invader's default.", editor = "number", default = 200000, scale = "m", no_edit = function(self) return self.attack_hostile end },
		{
			id = "ForcedClasses",
			name = "Target Classes",
			help = "Define specific combat classes as priority targets. If empty, all classes with the specified combat groups will be targeted. If no groups are specified too, the unit will be aggressive towards everything, but its own..",
			editor = "string_list",
			default = {},
			item_default = "",
			items = function(
				self)
				return ClassDescendantsList("AttackableObject")
			end,
			no_edit = function(
				self)
				return self.attack_hostile
			end
		},
		{
			id = "KeepFormation",
			name = "Keep Group Formation",
			help = "I true, the invaders will approach keeping close to each other.",
			editor = "bool",
			default = true,
			no_edit = function(
				self)
				return self.attack_hostile
			end
		},
	},
	EditorName = "Scout around the map (based on species logs)",
}

--self:SetCommand("CmdForcedApproach", new_target, range)

function InvaderBehaviourNestScout:OnAssign(invader, end_time)
	print("Assigning scout behavior!\n")
	invader.CombatHostile = false
    invader.forced_aggression = false
    invader.forced_aggression_until = nil
	invader.combat_passive_until = end_time
	if self.attack_hostile then
		invader:ForceAggressionStart(self.ForcedGroups, self.ForcedClasses, end_time, self.SearchLabels,
			self.SearchRadius, self.KeepFormation)
	end
	-- Initialize scouting state
	invader.scouting = true
	invader.observed_objects = {}
	invader.scouted_pos = {}
	invader.pathing = true
	invader.min_scout_distance = self.distance_points
	invader.looking_for = self.log_classes
	invader.map_hack = self.map_hack
	invader.player_found = false
	invader.pathing_proximity = 3000
	NotificationObjAdd("UnitsScouting", invader)
	-- grant a buff to all scouts, making them able to see past 30 meters
	if invader:GetDetectionRange() < 30 * guim then
		if IsKindOf(invader, 'Robot') then
			invader:AddRobotCondition('scouting_sight_buff_robot', 'mod')
		else
			invader:AddHealthCondition('scouting_sight_buff_animal', 'mod')
		end
	end
	if self.map_hack then
		print("I got map hacks! Cheat finding everything!\n")
		for _,type in ipairs(self.log_classes) do
			local objects_found = Cheat_scout_find_all(type)
			for _,obj in ipairs(objects_found) do
				table.insert_unique(invader.observed_objects,obj)
			end
		end
		print("Objects found: "..tostring(invader.observed_objects)..'\n')
		invader.player_found = Cheat_scout_find_player()
	end
	-- need to do this last in case there is no scout-able point and we "reset" down to a move back to the nest
	invader:Get_New_Scout_Point()
	invader:UpdateAttachedUI()
end

function InvaderBehaviourNestScout:OnExpire(invader)
	rawset(invader, 'scouting', nil)
	rawset(invader, 'observed_objects', nil)
	rawset(invader, 'scouted_pos', nil)
	rawset(invader, 'pathing_to', nil)
	--rawset(invader, 'min_scout_distance', nil)
	rawset(invader, 'looking_for', nil)
	rawset(invader, 'map_hack', nil)
	if IsKindOf(invader, 'Robot') then
		invader:RemoveRobotCondition('scouting_sight_buff_animal')
	else
		invader:RemoveHealthCondition('scouting_sight_buff_animal')
	end
	invader:UpdateAttachedUI()
	return InvaderBehaviourBase.OnExpire(self, invader)
end
