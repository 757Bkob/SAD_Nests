-- These technically are outcomes that can be called by anything.
-- Even say.... a research!
-- But leaving them in NA_ExpeditionStuff because this mod triggers these from Expedition Storybits

DefineClass.NestingSpeciesAggressionEvent = {
	__parents = { "Effect", },
	__generated_by_class = "EffectDef",

	properties = {
		{ id = "species", name = "species", help = "What species is affected", editor = "choice", default = false, items = function (self) return get_nest_species() end, },
		{ id = "aggression_up", name = "Is this aggression up?", help = "Set to false for it to be an aggression down event", editor = "bool", default = true,},
	},
	EditorView = Untranslated("<species> has an aggression event."),
	Documentation = "Thing makes species mad or docile",
	EditorNestedObjCategory = "Preset",
}

function NestingSpeciesAggressionEvent:__exec(obj, context)
	if self.aggression_up then
		Aggression_up(self.species)
	else
		Aggression_down(self.species)
	end
end

function NestingSpeciesAggressionEvent:GetError()
	if not self.species then
		return "Select an effect the species will do"
	end
end

DefineClass.NestingSpeciesAggressionChange = {
	__parents = { "Effect", },
	__generated_by_class = "EffectDef",

	properties = {
		{ id = "species", name = "species", help = "What species", editor = "choice", default = false, items = function (self) return get_nest_species() end, },
		{ id = "new_aggressive", name = "Now aggressive?", help = "If nests of this species can now attack the player", editor = "bool", default = false },
	},
	EditorView = Untranslated("<species> aggression change."),
	Documentation = "Thing makes species aggressive or stops them from spawning",
	EditorNestedObjCategory = "Preset",
}

function NestingSpeciesAggressionChange:__exec(obj, context)
	if not Presets.NestingSpeciesPreset.Default[self.species] then return end
	if self.new_aggressive == Presets.NestingSpeciesPreset.Default[self.species]['aggressive'] then return end
	Presets.NestingSpeciesPreset.Default[self.species]['aggressive'] = self.new_aggressive
	if self.new_aggressive then
		NA_Aggression_up_logs[#NA_Aggression_up_logs+1]=self.species
	end
end

function NestingSpeciesAggressionChange:GetError()
	if not self.species then
		return "Select an effect the species will do"
	end
end

DefineClass.NestingSpeciesSpawnableChange = {
	__parents = { "Effect", },
	__generated_by_class = "EffectDef",

	properties = {
		{ id = "species", name = "species", help = "What species", editor = "choice", default = false, items = function (self) return get_nest_species() end, },
		{ id = "new_spawnable", name = "Now spawnable?", help = "If nests of this species can now spawn on the map", editor = "bool", default = false},
	},
	EditorView = Untranslated("<species> spawning rules edit"),
	Documentation = "Thing makes species spawnable or stops them from spawning",
	EditorNestedObjCategory = "Preset",
}

function NestingSpeciesSpawnableChange:__exec(obj, context)
	if not Presets.NestingSpeciesPreset.Default[self.species] then return end
	if self.new_spawnable and #Species_on_map() <= 5 then
		Presets.NestingSpeciesPreset.Default[self.species]['spawn_allowed'] = true
	else
		Presets.NestingSpeciesPreset.Default[self.species]['spawn_allowed'] = false
	end
end

function NestingSpeciesSpawnableChange:GetError()
	if not self.species then
		return "Select an effect the species will do"
	end
end

function IsPosFree(x, y)
	return not occupied[EncodeVoxelPos(x, y)] 
		and not occupied[EncodeVoxelPos(x + dx, y + dy)]
		and GetPassType(x, y) == 0
end


---- Ok the below is the stuff used _just_ in expeditions
--[[ commenting as the Ejecting is not scoped for 3.0

function UnitExpedition:TraumaBond()
	DebugPrint("Starting to spawn a unit around a colonist!"..'\n')
    local spawn_def = SpawnDefs['spawn_nearby']
	local map = Region.id
	local animals = {}
	-- make it so off map animals are more likely
	if map == 'Saltu' then
		animals[#animals+1] = {id='Shrieker_T4',weight='100' }
		animals[#animals+1] = {id='Ulfen_T4',weight='100' }
		animals[#animals+1] = {id='Draka_T4',weight='100' }
		animals[#animals+1] = {id='Tecatli_T4',weight='10' }
		animals[#animals+1] = {id='Gujo_T4',weight='50' }
		animals[#animals+1] = {id='Noth_T4',weight='50' }
		animals[#animals+1] = {id='Scissorhands_T4',weight='50' }
		animals[#animals+1] = {id='Shogu_T4',weight='50' }
	else 

	end
	local def = class and g_Classes[class]
	local instance = {}
	instance.SpawnClass = class
	instance.location = self
	if who and IsKindOf(def,'UnitAnimal') then
		instance.PostSpawn = function(self,obj,target,context)
				if not obj.Tameable then
					DebugPrint("Animal can't be tamed"..'\n')
					return
				end
				obj:CheatResearch()
				obj:Tame()
				Msg("AnimalTamed", nil, obj, true)
				if instance.name then
					obj.DisplayName = instance.name
				end
			end
	end
	-- one of two spawns
	spawn_def = spawn_def:CreateInstance(instance)
	local t = spawn_def:ResolveTarget()
	spawn_def:ActivateSpawn(t,{},100)
	-- Let's go again!
	spawn_def = spawn_def:CreateInstance(instance)
	local t = spawn_def:ResolveTarget()
	spawn_def:ActivateSpawn(t,{},100)
	local animal = MapGetNearest
	self:BondWithAnimal(animal, 'Found and bonded on a journey home')
end

function UnitAnimal:ForceSetGender(male_flag)
	local reproduction = self.ReproductionType
	if reproduction == "two sexes" then
		if male_flag then
			self.Gender = "male"
		else
			self.Gender = "female"
		end
	end
end

function UnitExpedition:EjectAndStrand(unit,damage)
    -- detach from balloon if still attached and remove from passenger list
	unit = unit or self
	damage = damage or 75
	local balloon_base
	if unit.in_balloon then
        local balloon = unit.in_balloon
		balloon_base = unit.in_balloon.landing_pad

		-- Remove unit from expedition
	    unit:LeaveBalloon(balloon)
		unit:SetVisible(false)
		-- because this colonist will be gone for multiple days
		unit:CheatToggleGodMode()
		unit:ChangeEnergy(unit.MaxEnergyAvailable)

		-- damage landing pad
		local max = pad.MaxHealth
		local net_loss = MulDivRound(max*percentage,1,100)
		unit:DamageLandingPad(damage)
		local net_loss = MulDivRound(max*percentage,1,100)
    	balloon_base:ChangeHealth(-net_loss, "balloon_damage")
	else
		balloon_base = MapGetFirst(true,"HotairBalloon")
	end
	CreateGameTimeThread(function(balloon_base,unit)
		Sleep(const.Scale.h)
		local pfclass = unit.pfclass
		local target_dist_min = closest_dist
		local target_dist_max = max_int
		local connectivity_target = terrain.FindPassable(balloon_base, pfclass, target_dist_max)
		local rand = InteractionRandCreate("BalloonEject")
		local seed = rand()
		local rand_retries = 4096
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
		local dest = ConnectivityRandomTile(seed, connectivity_target, balloon_base, target_dist_max, target_dist_min, pfclass, rand_retries, filter_far_from_nest)
		unit:FallAt(dest)
		unit.unit_stranded = true
		unit:ClearPath()
		unit:SetVisible(true)
		unit:SetOpacity(100)
		local give_traits = {}
		give_traits[#give_traits+1]='NA_balloon_ejected_1' -- horse with no name
		give_traits[#give_traits+1]='NA_balloon_ejected_2' -- starvation
		give_traits[#give_traits+1]='NA_balloon_ejected_3' -- was a boy scout in a past life
		give_traits[#give_traits+1]='NA_balloon_ejected_3' -- trauma bonded
		local give_trait = give_traits[AsyncRand(#give_traits)]
		unit:SetTrait(give_trait,true,false)
		unit:CheatToggleGodMode()
		ObjModified(unit)
		ForceActivateStoryBit('NA_ExpeditionStranded',unit)
	end,balloon_base,unit)
end

function UnitExpedition:DamageLandingPad(percentage)
	local balloon = self.in_balloon
    if not percentage or percentage == 0 then return end
    local pad = balloon.landing_pad
    if not IsValid(pad) then return end
	local max = pad.MaxHealth
	local net_loss = MulDivRound(max*percentage,1,100)
    pad:ChangeHealth(-net_loss, "balloon_damage")
    ObjModified(pad)
end
--]]

function PlaceRandomExplorationSites(survivor)
	local travel_time = 4
	local valid = {}
	ForEachPreset("ExpeditionPreset", function(preset, group, valid)
		if preset.FoundByExploration and CheckExpeditionSpawnPrerequisites(preset) then
			valid[#valid + 1] = preset
		end
	end, valid)
	local chosen = survivor:TableWeightedRand(valid, "FoundByExplorationWeight", "SpawnExplorationSite")
	if chosen then
		local site = PlaceExpeditionSiteByTravelTime(chosen.id, travel_time)
	end
end

local og_start_con = UnitConstruction.StartConstructionProgress

function UnitConstruction:StartConstructionProgress(csite, activity, work_step, efficiency)
	self.current_construction = csite
	self.construction_work_step = work_step
	self.current_construction_activity = activity
	self.start_construction_time = GameTime()
	self.last_construction_check_time = GameTime()
	self.current_construction_points_gained = 0
	if UIPlayer.research_center:IsTechResearched("deathfly_construction") then
		self.current_construction_efficiency = efficiency * 2
	else
		self.current_construction_efficiency = efficiency
	end
end