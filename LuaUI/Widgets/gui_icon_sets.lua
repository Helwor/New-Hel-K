function widget:GetInfo() return {
	name      = "Icon Sets",
	desc      = "Manages alternate icon/buildpic sets.",
	author    = "Sprung",
	license   = "PD",
	layer     = 1,
	enabled   = true,
} end

local spSetUnitIcon    = Spring.SetUnitIcon
local spSetUnitDefIcon = Spring.SetUnitDefIcon

local function SwitchUnitIcon(unitID)
	local unitDefID = Spring.GetUnitDefID(unitID)
	local name = (unitDefID and UnitDefs[unitDefID].iconType or 'default'):gsub('_hidden', '')
	spSetUnitIcon(unitID, name)
end

local function UpdateLiveUnitsIcon()
	if WG.UnitDefIconsChanged then
		-- Radar Icon GL4 is updating them
		WG.UnitDefIconsChanged()
	else
		-- we update the live units that we can (engine limitation)
		for _, unitID in ipairs(Spring.GetAllUnits()) do
			SwitchUnitIcon(unitID)
		end
	end
end

options_path = 'Settings/Graphics/Unit Visibility/Radar Icons'
options_order = { 'coniconchassis', 'ships' }
options = {
	coniconchassis = {
		name = 'Show constructor chassis',
		desc = 'Do constructor icons show chassis? Conveys more information but reduces visibility somewhat.',
		type = 'bool',
		value = false,
		noHotkey = true,
		OnChange = function(self)
			if not self.value then
				spSetUnitDefIcon(UnitDefNames["cloakcon"].id, "builder")
				spSetUnitDefIcon(UnitDefNames["shieldcon"].id, "builder")
				spSetUnitDefIcon(UnitDefNames["vehcon"].id, "builder")
				spSetUnitDefIcon(UnitDefNames["tankcon"].id, "builder")
				spSetUnitDefIcon(UnitDefNames["amphcon"].id, "builder")
				spSetUnitDefIcon(UnitDefNames["jumpcon"].id, "builder")
				spSetUnitDefIcon(UnitDefNames["spidercon"].id, "builder")
				spSetUnitDefIcon(UnitDefNames["hovercon"].id, "builder")
				spSetUnitDefIcon(UnitDefNames["shipcon"].id, "builder")
			else
				spSetUnitDefIcon(UnitDefNames["cloakcon"].id, "kbotbuilder")
				spSetUnitDefIcon(UnitDefNames["shieldcon"].id, "walkerbuilder")
				spSetUnitDefIcon(UnitDefNames["vehcon"].id, "vehiclebuilder")
				spSetUnitDefIcon(UnitDefNames["tankcon"].id, "tankbuilder")
				spSetUnitDefIcon(UnitDefNames["amphcon"].id, "amphbuilder")
				spSetUnitDefIcon(UnitDefNames["jumpcon"].id, "jumpjetbuilder")
				spSetUnitDefIcon(UnitDefNames["spidercon"].id, "spiderbuilder")
				spSetUnitDefIcon(UnitDefNames["hovercon"].id, "hoverbuilder")
				if options.ships.value then
					spSetUnitDefIcon(UnitDefNames["shipcon"].id, "shipbuilder_alt")
				else
					spSetUnitDefIcon(UnitDefNames["shipcon"].id, "shipbuilder")
				end
			end
			UpdateLiveUnitsIcon()

		end,
	},
	ships = {
		name = 'Use standard ship icons',
		desc = 'Do ships use the standarized chassis-role icons instead of hull shape pictograms?',
		type = 'bool',
		value = false,
		noHotkey = true,
		OnChange = function(self)
			if not self.value then
				spSetUnitDefIcon(UnitDefNames["shipscout"].id, "shipscout")
				spSetUnitDefIcon(UnitDefNames["shiptorpraider"].id, "shiptorpraider")
				spSetUnitDefIcon(UnitDefNames["shipriot"].id, "shipriot")
				spSetUnitDefIcon(UnitDefNames["shipskirm"].id, "shipskirm")
				spSetUnitDefIcon(UnitDefNames["shipassault"].id, "shipassault")
				spSetUnitDefIcon(UnitDefNames["shiparty"].id, "shiparty")
				spSetUnitDefIcon(UnitDefNames["shipaa"].id, "shipaa")
				if options.coniconchassis.value then
					spSetUnitDefIcon(UnitDefNames["shipcon"].id, "shipbuilder")
				end
			else
				spSetUnitDefIcon(UnitDefNames["shipscout"].id, "shipscout_alt")
				spSetUnitDefIcon(UnitDefNames["shiptorpraider"].id, "shipraider_alt")
				spSetUnitDefIcon(UnitDefNames["shipriot"].id, "shipriot_alt")
				spSetUnitDefIcon(UnitDefNames["shipskirm"].id, "shipskirm_alt")
				spSetUnitDefIcon(UnitDefNames["shipassault"].id, "shipassault_alt")
				spSetUnitDefIcon(UnitDefNames["shiparty"].id, "shiparty_alt")
				spSetUnitDefIcon(UnitDefNames["shipaa"].id, "shipaa_alt")
				if options.coniconchassis.value then
					spSetUnitDefIcon(UnitDefNames["shipcon"].id, "shipbuilder_alt")
				end
			end
			UpdateLiveUnitsIcon()
		end,
	},
}
