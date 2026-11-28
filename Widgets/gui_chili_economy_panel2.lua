do -- Hel-K: stand down on games without the files this widget needs
	local gameCheck = VFS.Include("LuaUI/Widgets/Include/helk_core/game_check.lua", nil, VFS.RAW_FIRST)
	local skip = gameCheck and gameCheck.Widget(
		"LuaUI/Widgets/gui_chili_economy_panel2.lua",
		gameCheck.ZK,
		"LuaRules/Configs/constants.lua",
		"LuaUI/Headers/ecopanels.lua",
		"LuaUI/Headers/overdrive.lua"
	)
	if skip then return unpack(skip, 1, skip.n) end
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

function widget:GetInfo()
	return {
		name      = "Chili Economy Panel Default",
		desc      = "Implements the default resource bars",
		author    = "jK, Shadowfury333, GoogleFrog",
		date      = "2014",
		license   = "GNU GPL, v2 or later",
		layer     = 0,
		enabled   = true
	}
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

include("colors.lua")
VFS.Include("LuaRules/Configs/constants.lua")
local MIN_STORAGE = 0.5

WG.allies = 1
--[[
WG.windEnergy = 0
WG.highPriorityBP = 0
WG.lowPriorityBP = 0
--]]

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local abs = math.abs
local spGetMyTeamID = Spring.GetMyTeamID
local spGetTeamResources = Spring.GetTeamResources
local spGetModKeyState = Spring.GetModKeyState
local Chili


local spGetTeamRulesParam = Spring.GetTeamRulesParam

local WARNING_IMAGE = LUAUI_DIRNAME .. "Images/Crystal_Clear_app_error.png"

local GetGridColor = VFS.Include("LuaUI/Headers/overdrive.lua")
local GetFlowStr = VFS.Include("LuaUI/Headers/ecopanels.lua")

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local col_metal   = {136/255,214/255,251/255,1}
local col_energy  = {.93,.93,0,1}
local col_line    = {220/255,220/255,220/255,1}
local col_reserve = {0, 0, 0, 0}
local text_red    = '\255\255\100\100'


local symbols = {
	wind = '🚩',
	overdrive = '⚡', 
	usage = '⚖️', -- balance
	efficiency = '〰', 
}
-- ⚡ HIGH VOLTAGE SIGN (U+26A1)
-- 📈 CHART WITH UPWARDS TREND (U+1F4C8)
-- 📉 CHART WITH DOWNWARDS TREND (U+1F4C9)
-- 📊 BAR CHART (U+1F4CA)
-- ↕ ARROW UP DOWN (U+2195)
-- ↨ ARROW UP DOWN BASE (U+21A8)
-- ⇅ DOUBLE ARROW UP DOWN (U+21C5)
-- 🔄 ANTICLOCKWISE ARROWS BUTTON (U+1F504)
-- 〰 SINUSOIDAL U+3030
-- 🔩 NUT AND BOLT (U+1F529)
-- 🌀 TYPHOON (U+1F300)
-- ⚖️ BALANCE SCALE (U+2696)
-- 💨 DASH SYMBOL (U+1F4A8)
-- 🚩 TRIANGULAR FLAG (U+1F6A9)
-- 🔋 BATTERY (U+1F50B)
-- 🔰 JAPONESE APPRENTICE(U+1F530)
-- ➗ DIVIDE (U+2797)
-- 🍃 LEAVES (U+1F343)
-- ⚠ WARNING SIGN (U+26A0)
-- 📌 PIN (U+1F4CC)
-- ⛓ CHAIN (U+26D3)
-- 📏 RULER (U+1F4CF)
-- ◫ DIVIDED SQUARE (U+25EB)
-- 📐 SQUARE (U+1F4D0)
-- 🔍 MAGNIFYING GLASS (U+1F50D)
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local window

local extraPanels

local fancySkinLeft, fancySkinRight

local metalWarningPanel
local energyWarningPanel
local metalNoStorage
local energyNoStorage


local window_main_display
local window_metal
local image_metal
local bar_metal
local bar_reserve_metal
local window_energy
local image_energy
local bar_energy
local bar_overlay_energy
local bar_reserve_energy
local lbl_storage_metal
local lbl_storage_energy
local lbl_expense_metal
local lbl_expense_energy
local lbl_income_metal
local lbl_income_reclaim
local lbl_income_overdrive
local lbl_income_energy


local positiveColourStr
local negativeColourStr
local metalColourStr
local energyColourStr
local teamWasteColourStr
local col_income
local col_expense
local col_highlight
local col_overdrive

local RESERVE_SEND_TIME = 1

local updateOpacity = false

local reserveSentTimer = false
local blinkMetal = 0
local blinkEnergy = 0
local BLINK_UPDATE_RATE = 0.06
local blinkM_status = false
local blinkE_status = false
local excessE = false
local flashModeEnabled = true
local externalForceHide = false
local forceUpdate = false -- force update when game is paused and user reload the widget

local strings = {
	local_metal_economy = "",
	local_energy_economy = "",
	team_metal_economy = "",
	team_energy_economy = "",
	resbar_expenses = "",
	resbar_income = "",
	resbar_storage = "",
	resbar_base_extraction = "",
	resbar_overdrive = "",
	resbar_reclaim = "",
	resbar_cons = "",
	resbar_sharing = "",
	resbar_construction = "",
	resbar_reserve = "",
	resbar_stored = "",
	resbar_no_storage = "",
	resbar_inc = "",
	resbar_pull = "",
	resbar_generators = "",
	resbar_sharing_and_overdrive = "",
	resbar_other = "",
	resbar_waste = "",
	resbar_waste_total = "",
	resbar_reclaim_total = "",
	resbar_unit_value = "",
	resbar_nano_value = "",
	resbar_overdrive_efficiency = "",
	resbar_economy_advice = "",
	advie_add_metal = "",
	advice_add_energy = "",
	advice_expand_both = "",
	metal = "",
	metal_excess_warning = "",
	energy_stall_warning = "",
}

function languageChanged ()
	for k, v in pairs(strings) do
		strings[k] = WG.Translate ("interface", k) or "MISSING " .. k
	end
	if lbl_storage_metal then
		lbl_storage_metal.tooltip = WG.Translate("interface", "resbar_metal_storage_tooltip")
	end
	if lbl_storage_energy then
		lbl_storage_energy.tooltip = WG.Translate("interface", "resbar_energy_storage_tooltip")
	end
	if lbl_income_metal then
		lbl_income_metal.tooltip = WG.Translate("interface", "resbar_metal_income_tooltip")
	end
	if lbl_income_energy then
		lbl_income_energy.tooltip = WG.Translate("interface", "resbar_energy_income_tooltip")
	end
	if bar_metal then
		bar_metal.tooltip = WG.Translate("interface", "resbar_metal_bar_tooltip")
	end
	if bar_energy then
		bar_energy.tooltip = WG.Translate("interface", "resbar_energy_bar_tooltip")
	end
	if lbl_expense_metal then
		lbl_expense_metal.tooltip = WG.Translate("interface", "resbar_metal_expense_tooltip")
	end
	if lbl_expense_energy then
		lbl_expense_energy.tooltip = WG.Translate("interface", "resbar_energy_expense_tooltip")
	end
	if metalWarningPanel then
		metalWarningPanel.SetText(strings.metal_excess_warning)
	end
	if energyWarningPanel then
		energyWarningPanel.SetText(strings.energy_stall_warning)
	end
	if metalNoStorage then
		metalNoStorage.SetText(strings.resbar_no_storage)
	end
	if energyNoStorage then
		energyNoStorage.SetText(strings.resbar_no_storage)
	end
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local function Format(input, override)
	local leadingString = positiveColourStr .. "+"
	if input < 0 then
		leadingString = negativeColourStr .. "-"
	end
	leadingString = override or leadingString
	input = math.abs(input)
	
	if input < 0.05 then
		if override then
			return override .. "0.0"
		end
		return WhiteStr .. "0"
	elseif input < 100 then
		return leadingString .. ("%.1f"):format(input) .. WhiteStr
	elseif input < 10^3 - 0.5 then
		return leadingString .. ("%.0f"):format(input) .. WhiteStr
	elseif input < 10^4 then
		return leadingString .. ("%.2f"):format(input/1000) .. "k" .. WhiteStr
	elseif input < 10^5 then
		return leadingString .. ("%.1f"):format(input/1000) .. "k" .. WhiteStr
	else
		return leadingString .. ("%.0f"):format(input/1000) .. "k" .. WhiteStr
	end
end

local lastWind = 0
local blinkWind = false
local function FormatPercent(input, colorFunc, symbol)
	local leadingString = ""
	if colorFunc then
		local color = colorFunc(input)
		leadingString = string.char(255, color[1] * 255, color[2] * 255, color[3] * 255)
	end
	if symbol == symbols.wind then
		local diff = (input - lastWind) / 0.015
		local num = math.min(4, math.floor(math.abs(diff) + 0.5))
		blinkWind = num >= 1
		local chev = diff < 0 and "<" or ">"
		return leadingString .. chev:rep(num) .. symbol .. ("%.0f"):format(100*input) .. "%" .. WhiteStr
	else
		return leadingString .. (symbol and (symbol .. ' ') or '') .. ("%.0f"):format(100*input) .. "%" .. WhiteStr
	end
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local function UpdateWindPanel()
	if extraPanels.wind and extraPanels.wind.window then
		local windStrength = Spring.GetGameRulesParam("WindStrength")

		if windStrength then
			extraPanels.wind.window.SetText(FormatPercent(windStrength,  extraPanels.wind.colorFunc, extraPanels.wind.symbol))
			lastWind = windStrength
		end

	end
end

extraPanels = {
	efficiency = {
		title = "Efficiency",
		labelRight = "0%",
		colorFunc = function (value)
			if value <= 0 then
				return {0.5, 0.8, 0.3}
			end
			value = 1/value
			if value < 0.2 then
				return {1, 0.3, 0.3}
			end
			if value < 1.2 then
				local prop = (value - 0.2)
				return {1 - 0.7*prop, 0.3 + 0.7*prop, 0.3}
			end
			if value < 2 then
				return {0.3, 1, 0.3}
			end
			if value < 3.5 then
				local prop = (value - 2)/1.5
				return {0.3 + 0.2*prop, 1 - 0.2*prop, 0.3}
			end
			return {0.5, 0.8, 0.3}
		end,
	},
	usage = {
		title = "Usage",
		labelRight = "0%",
		colorFunc = function (value)
			if value < 0.2 then
				return {1, 0.3, 0.3}
			end
			if value < 1.2 then
				local prop = (value - 0.2)
				return {1 - 0.7*prop, 0.3 + 0.7*prop, 0.3}
			end
			if value < 2 then
				return {0.3, 1, 0.3}
			end
			if value < 3.5 then
				local prop = (value - 2)/1.5
				return {0.3 + 0.2*prop, 1 - 0.2*prop, 0.3}
			end
			return {0.5, 0.8, 0.3}
		end,
	},
	overdrive = {
		title = "Overdrive",
		labelCount = 3,
	},
	wind = {
		title = "Wind",
		onShow = UpdateWindPanel,
		labelRight = "0%",
		colorFunc = function (value)
			return {1 - 0.7*value, 0.3 + 0.7*value, 0.7}
		end,
	},
}

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

options_path = 'Settings/HUD Panels/Economy Panel'

local function UpdateExtraPanelHide(wantHide, windHide)
	for key, panel in pairs(extraPanels) do
		if panel.window then
			panel.window.SetTempHide(wantHide, windHide)
		end
	end
end

local function option_recreateWindow()
	local x,y,w,h = DestroyWindow()
	if options.ecoPanelHideSpec.value then
		local spectating = select(1, Spring.GetSpectatingState())
		if spectating then
			local windHide = options.windPanelHideSpec.value

			UpdateExtraPanelHide(true, windHide)

			-- if not windHide and extraPanels.wind then
			-- 	UpdateWindPanel()
			-- end
			return true
		end
	end
	
	if externalForceHide then
		UpdateExtraPanelHide(true, true)
		return false
	end
	
	CreateWindow(x,y,w,h)
	UpdateExtraPanelHide(false)
	return true
end

local function ChangeWindowClass(window, className)
	local currentSkin = Chili.theme.skin.general.skinName
	local skin = Chili.SkinHandler.GetSkin(currentSkin)
	local newSkin = skin[className]
	if not newSkin then
		Echo('['..widget.Getinfo().name..']: '..'error no such skin for class', className)
		return
	end
	window.class = className
	window.tiles = newSkin.tiles
	window.TileImageFG = newSkin.TileImageFG
	-- window.backgroundColor = newSkin.backgroundColor
	window.TileImageBK = newSkin.TileImageBK
	window.DrawControl = newSkin.DrawControl
	if newSkin.padding then
		window.padding = newSkin.padding
		window:UpdateClientArea()
	end
	window:Invalidate()
end

local function ApplySkin(skinWindow, className)
	local currentSkin = Chili.theme.skin.general.skinName
	local skin = Chili.SkinHandler.GetSkin(currentSkin)
	
	local newClass = skin.panel
	if className and skin[className] then
		newClass = skin[className]
	end
	
	skinWindow.tiles = newClass.tiles
	skinWindow.TileImageFG = newClass.TileImageFG
	--skinWindow.backgroundColor = newClass.backgroundColor
	skinWindow.TileImageBK = newClass.TileImageBK
	if newClass.padding then
		skinWindow.padding = newClass.padding
		skinWindow:UpdateClientArea()
	end
	skinWindow:Invalidate()
end

local function option_colourBlindUpdate()
	positiveColourStr = (options.colourBlind.value and YellowStr) or GreenStr
	metalColourStr = string.color(col_metal)
	energyColourStr = string.color(col_energy)
	teamWasteColourStr = string.color({.9,.1,.9,1})
	negativeColourStr = (options.colourBlind.value and BlueStr) or RedStr
	col_income = (options.colourBlind.value and {.9,.9,.2,1}) or {.1,1,.2,1}
	col_expense = (options.colourBlind.value and {.2,.3,1,1}) or {1,.3,.2,1}
	col_overdrive = (options.colourBlind.value and {1,1,1,1}) or {.5,1,0,1}
	col_highlight = {1, 0.5, 0.5, 1}
end

local function option_toggleExtra(self, value)
	-- Global func
	DoExtraToggle(self.extraKey, self.value)
end

local helk_path = 'Hel-K/' .. widget.GetInfo().name

options_order = {
	'lbl_metal', 'metalFlash', 'metalWarning',
	'lbl_energy', 'energyFlash', 'energyWarning', 'eExcessFlash',
	'lbl_reserve', 'enableReserveBar', 'defaultEnergyReserve','defaultMetalReserve',
	'lbl_extra', 'panel_efficiency', 'panel_usage', 'panel_overdrive', 'panel_wind', 'compact',
	'lbl_visual', 'ecoPanelHideSpec', 'windPanelHideSpec',
	'flowAsArrows', 'opacity',
	'colourBlind','fontSize', 'extraFontSize', 'warningFontSize', 'fancySkinning'}

options = {
	lbl_metal = {name='Metal Warnings', type='label'},
	metalFlash = {
		name  = "Metal Excess Flash",
		type  = "number",
		value = 0.9, min = 0,max = 1, step = 0.02,
		desc = "Metal storage will flash when metal storage exceeds this value."
	},
	metalWarning = {
		name  = "Metal Excess Warning",
		type  = "number",
		value = 0.9, min = 0,max = 1, step = 0.02,
		desc = "Recieve a warning when metal storage exceeds this value."
	},
	lbl_energy = {name='Energy Warnings', type='label'},
	energyFlash = {
		name  = "Energy Stall Flash",
		type  = "number",
		value = 0.1, min=0,max=1,step=0.02,
		desc = "Energy storage will flash when it drops below this fraction of your total storage."
	},
	energyWarning = {
		name  = "Energy Stall Warning",
		type  = "number",
		value = 0.1, min = 0,max = 1, step = 0.02,
		desc = "Recieve a warning when energy storage drops below this value."
	},
	eExcessFlash = {
		name  = 'Flash On Energy Excess',
		type  = 'bool',
		value = false,
		noHotkey = true,
		desc = "When enabled, energy storage will flash if energy is being excessed. This only occurs if too much energy is left unlinked to metal extractors because normally excess is used for overdrive."
	},
	lbl_reserve = {name='Reserve', type='label'},
	enableReserveBar = {
		name  = 'Enable Reserve',
		type  = 'bool',
		value = true,
		noHotkey = true,
		desc = "Ctrl+Click on the resource bars will set reserve when enabled. Low and Normal priority constructors cannot use resources in reserve storage."
	},
	defaultEnergyReserve = {
		name  = "Initial Energy Reserve",
		type  = "number",
		value = 0.05, min = 0, max = 1, step = 0.01,
	},
	defaultMetalReserve = {
		name  = "Initial Metal Reserve",
		type  = "number",
		value = 0, min = 0, max = 1, step = 0.01,
	},
	lbl_extra = {name='Extras', type='label'},
	panel_efficiency = {
		name  = 'Show Efficiency',
		type  = 'bool',
		value = false,
		desc = "Show the minimum of Metal Income/Metal Pull and Energy Income/Energy Pull as a percentage. Use Ctrl+F11 to reposition as Escape to cancel.",
		OnChange = option_toggleExtra,
		extraKey = 'efficiency',
	},
	panel_usage = {
		name  = 'Show Usage',
		type  = 'bool',
		value = false,
		desc = "Show the Metal Pull/Metal Income as a percentage. Use Ctrl+F11 to reposition and Escape to cancel.",
		OnChange = option_toggleExtra,
		extraKey = 'usage',
	},
	panel_overdrive = {
		name  = 'Show Overdrive',
		type  = 'bool',
		value = false,
		desc = "Show overdrive energy:metal ratio, metal income, and energy cost. Use Ctrl+F11 to reposition and Escape to cancel.",
		OnChange = option_toggleExtra,
		extraKey = 'overdrive',
	},
	panel_wind = {
		name  = 'Show Wind',
		type  = 'bool',
		value = false,
		desc = "Show wind strength as a percentage. Use Ctrl+F11 to reposition and Escape to cancel.",
		OnChange = option_toggleExtra,
		extraKey = 'wind',
	},
	compact = {
		name  = 'Compact Extra Panels',
		desc  = 'Discreet panels with no borders and symbol instead of caption',
		type  = 'bool',
		value = false,
		OnChange = function(self)
			if extraPanels then
				for name, panel in pairs(extraPanels) do
					if panel.window then
						panel.window.UpdateCompact(self.value)
					end
				end
			end
		end,
		path =  helk_path,
	},
	lbl_visual = {name='Visuals', type='label'},
	ecoPanelHideSpec = {
		name  = 'Hide if spectating',
		type  = 'bool',
		value = false,
		noHotkey = true,
		desc = "Should the panels hide when spectating? (except Wind Panel)",
		OnChange = option_recreateWindow,
	},
	windPanelHideSpec = {
		name  = 'Hide Include Wind Panel',
		type  = 'bool',
		value = false,
		noHotkey = true,
		desc = "Should the Wind Panel hide when spectating?",
		OnChange = option_recreateWindow,
		path =  helk_path,
	},
	flowAsArrows = {
		name  = "Flow as arrows",
		desc = "Use arrows instead of a number for the flow. Each arrow is 5 resources per second.",
		type  = "bool",
		value = true,
		noHotkey = true,
		OnChange = function(self)
			if bar_metal then
				bar_metal.font = WG.GetFont((self.value and 20) or 16)
				bar_metal.fontOffset = self.value and -2 or 1
				if bar_metal.net then
					bar_metal:SetCaption(GetFlowStr(bar_metal.net, self.value, positiveColourStr, negativeColourStr))
				end
				bar_metal:Invalidate()
			end
			if bar_overlay_energy then
				bar_overlay_energy.font = WG.GetFont((self.value and 20) or 16)
				bar_overlay_energy.fontOffset = self.value and -2 or 1
				if bar_overlay_energy.net then
					bar_overlay_energy:SetCaption(GetFlowStr(bar_overlay_energy.net, self.value, positiveColourStr, negativeColourStr))
				end
				bar_overlay_energy:Invalidate()
			end
		end,
	},
	opacity = {
		name  = "Opacity",
		type  = "number",
		value = 0.6, min = 0, max = 1, step = 0.01,
		OnChange = function(self)
			updateOpacity = self.value
		end,
	},
	colourBlind = {
		name  = "Colourblind mode",
		type  = "bool",
		value = false,
		noHotkey = true,
		OnChange = option_colourBlindUpdate,
		desc = "Uses Blue and Yellow instead of Red and Green for number display"
	},
	fontSize = {
		name  = "Font Size",
		type  = "number",
		value = 20, min = 8, max = 40, step = 1,
		OnChange = option_recreateWindow,
	},
	extraFontSize = {
		name  = "Extra Panels Font Size",
		type  = "number",
		value = 20, min = 8, max = 40, step = 1,
		OnChange = function(self)
			if extraPanels then
				for name, panel in pairs(extraPanels) do
					if panel.window then
						panel.window.UpdateFontSize(self.value)
					end
				end
			end
		end
	},
	warningFontSize = {
		name  = "Warning Font Size",
		type  = "number",
		value = 14, min = 8, max = 40, step = 1,
		OnChange = option_recreateWindow
	},
	fancySkinning = {
		name = 'Fancy Skinning',
		type = 'radioButton',
		value = 'panel',
		items = {
			-- Item keys correspond to what the metal panel should look like.
			{key = 'panel', name = 'None'},
			{key = 'panel_2021', name = 'Flush',},
			{key = 'panel_2011', name = 'Not Flush',},
		},
		OnChange = function (self)
			if self.value == "panel_2011" then
				fancySkinLeft = "panel_2011"
				fancySkinRight = "panel_1021"
			else
				fancySkinLeft = self.value
				fancySkinRight = self.value
			end
			
			ApplySkin(window_metal, fancySkinLeft)
			ApplySkin(window_energy, fancySkinRight)
		end,
		hidden = true,
		noHotkey = true,
	}
}

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local cp = {}

-- note works only in communism mode
function UpdateCustomParamResourceData()

	local teamID = Spring.GetLocalTeamID()
	cp.allies               = spGetTeamRulesParam(teamID, "OD_allies") or 1
	
	if cp.allies < 1 then
		cp.allies = 1
	end
	
	cp.team_metalBase       = spGetTeamRulesParam(teamID, "OD_team_metalBase") or 0
	cp.team_metalOverdrive  = spGetTeamRulesParam(teamID, "OD_team_metalOverdrive") or 0
	cp.team_metalMisc       = spGetTeamRulesParam(teamID, "OD_team_metalMisc") or 0
	
	cp.team_energyIncome    = spGetTeamRulesParam(teamID, "OD_team_energyIncome") or 0
	cp.team_energyMisc      = spGetTeamRulesParam(teamID, "OD_team_energyMisc") or 0
	cp.team_energyOverdrive = spGetTeamRulesParam(teamID, "OD_team_energyOverdrive") or 0
	cp.team_energyWaste     = spGetTeamRulesParam(teamID, "OD_team_energyWaste") or 0
	
	cp.metalBase       = spGetTeamRulesParam(teamID, "OD_metalBase") or 0
	cp.metalOverdrive  = spGetTeamRulesParam(teamID, "OD_metalOverdrive") or 0
	cp.metalMisc       = spGetTeamRulesParam(teamID, "OD_metalMisc") or 0
	cp.metalSkim       = spGetTeamRulesParam(teamID, "OD_metalSkim") or 0

	cp.metalReclaimTotal = spGetTeamRulesParam(teamID, "stats_history_metal_reclaim_current") or 0
	cp.metalValue        = spGetTeamRulesParam(teamID, "stats_history_unit_value_current") or 0
	cp.nanoframeValue    = spGetTeamRulesParam(teamID, "stats_history_nano_partial_current") or 0
	cp.nanoframeTotal    = spGetTeamRulesParam(teamID, "stats_history_nano_total_current") or 0

	cp.team_metalReclaimTotal = 0
	cp.team_metalValue = 0
	cp.team_nanoframeTotal = 0
	cp.team_nanoframeValue = 0
	cp.team_metalExcess = 0
	local allies = Spring.GetTeamList(Spring.GetMyAllyTeamID())
	if allies then
		for i = 1, #allies do
			local allyID = allies[i]
			cp.team_metalReclaimTotal = cp.team_metalReclaimTotal + (spGetTeamRulesParam(allyID, "stats_history_metal_reclaim_current") or 0)
			cp.team_metalValue        = cp.team_metalValue        + (spGetTeamRulesParam(allyID, "stats_history_unit_value_current")    or 0)
			cp.team_metalExcess       = cp.team_metalExcess       + (spGetTeamRulesParam(allyID, "stats_history_metal_excess_current")  or 0)
			cp.team_nanoframeValue    = cp.team_nanoframeValue    + (spGetTeamRulesParam(allyID, "stats_history_nano_partial_current")  or 0)
			cp.team_nanoframeTotal    = cp.team_nanoframeTotal    + (spGetTeamRulesParam(allyID, "stats_history_nano_total_current")    or 0)
		end
	end
	
	cp.energyIncome    = spGetTeamRulesParam(teamID, "OD_energyIncome") or 0
	cp.energyMisc      = spGetTeamRulesParam(teamID, "OD_energyMisc") or 0
	cp.energyOverdrive = spGetTeamRulesParam(teamID, "OD_energyOverdrive") or 0
	cp.energyChange    = spGetTeamRulesParam(teamID, "OD_energyChange") or 0
	
	-- Spectators read the reserve state of the player they are spectating.
	-- Players have the resource bar keep track of reserve locally.
	if (not reserveSentTimer) or Spring.GetSpectatingState() then
		local teamID = Spring.GetLocalTeamID()
		local mStor = select(2, spGetTeamResources(teamID, "metal")) - HIDDEN_STORAGE
		cp.metalStorageReserve = Spring.GetTeamRulesParam(teamID, "metalReserve") or 0
		if mStor <= 0  then
			if bar_reserve_metal.bars[1].percent ~= 0 then
				bar_reserve_metal.bars[1].percent = 0
				bar_reserve_metal:Invalidate()
			end
		elseif bar_reserve_metal.bars[1].percent*mStor ~= cp.metalStorageReserve then
			bar_reserve_metal.bars[1].percent = cp.metalStorageReserve/mStor
			bar_reserve_metal:Invalidate()
		end
		
		local eStor = select(2, spGetTeamResources(teamID, "energy")) - HIDDEN_STORAGE
		cp.energyStorageReserve = Spring.GetTeamRulesParam(teamID, "energyReserve") or 0
		if eStor <= 0 then
			if  bar_reserve_energy.bars[1].percent ~= 0 then
				bar_reserve_energy.bars[1].percent = 0
				bar_reserve_energy:Invalidate()
			end
		elseif bar_reserve_energy.bars[1].percent*eStor ~= cp.energyStorageReserve then
			bar_reserve_energy.bars[1].percent = cp.energyStorageReserve/eStor
			bar_reserve_energy:Invalidate()
		end
	end
end

local function UpdateReserveBars(metal, energy, value, overrideOption, localOnly)
	if options.enableReserveBar.value or overrideOption then
		if value < 0 then
			value = 0
		end
		if value > 1 then
			value = 1
		end
		
		reserveSentTimer = RESERVE_SEND_TIME
		
		if metal then
			local _, mStor = spGetTeamResources(spGetMyTeamID(), "metal")
			if not localOnly then
				Spring.SendLuaRulesMsg("mreserve:"..value*(mStor - HIDDEN_STORAGE))
			end
			cp.metalStorageReserve = value*(mStor - HIDDEN_STORAGE)
			bar_reserve_metal.bars[1].percent = value
			bar_reserve_metal:Invalidate()
		end
		if energy then
			local _, eStor = spGetTeamResources(spGetMyTeamID(), "energy")
			if not localOnly then
				Spring.SendLuaRulesMsg("ereserve:"..value*(eStor - HIDDEN_STORAGE))
			end
			cp.energyStorageReserve = value*(eStor - HIDDEN_STORAGE)
			bar_reserve_energy.bars[1].percent = value
			bar_reserve_energy:Invalidate()
		end
	end
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local function Mix(startColour, endColour, interpParam)
	return {endColour[1] * interpParam + startColour[1] * (1 - interpParam),
	endColour[2] * interpParam + startColour[2] * (1 - interpParam),
	endColour[3] * interpParam + startColour[3] * (1 - interpParam),
	endColour[4] * interpParam + startColour[4] * (1 - interpParam), }
end

local BlinkStatusFunc = {
	[1] = function (index)
		index = index%12
		if index < 6 then
			return 0.05 + index*0.9/5
		else
			return 0.05 + (11 - index)*0.9/5
		end
	end,
	[2] = function (index)
		index = index%8
		if index < 4 then
			return 0.2 + index*0.8/3
		else
			return 0.2 + (7 - index)*0.8/3
		end
	end,
}

local timer = 0
local blinkIndex = 0
local function UpdateBlink(dt)
	timer = timer + dt
	if timer < BLINK_UPDATE_RATE then
		return
	end
	timer = timer - BLINK_UPDATE_RATE
	blinkIndex = (blinkIndex + 1)%24
	
	if blinkM_status then
		bar_metal:SetColor(Mix({col_metal[1], col_metal[2], col_metal[3], 0.6}, col_highlight, BlinkStatusFunc[blinkM_status](blinkIndex)))
	end
	
	if blinkE_status then
		bar_overlay_energy:SetColor(col_expense[1], col_expense[2], col_expense[3], BlinkStatusFunc[blinkE_status](blinkIndex))
	end
	
	metalNoStorage.UpdateFlash(blinkIndex)
	energyNoStorage.UpdateFlash(blinkIndex)
end

local function UpdateWindowOpacity()
	if updateOpacity then
		if (window_metal) then
			window_metal.backgroundColor[4] = updateOpacity
			window_metal:Invalidate()
		end
		if (window_energy) then
			window_energy.backgroundColor[4] = updateOpacity
			window_energy:Invalidate()
		end
		updateOpacity = false
	end
end

local function UpdateReserveSentTimer(dt)
	if not reserveSentTimer then
		return
	end
	reserveSentTimer = reserveSentTimer - dt
	if reserveSentTimer < 0 then
		reserveSentTimer = false
	end
end

local function NoStorageEnergyStall(mInco, mPull, eInco, ePull)
	if eInco >= ePull then
		return false
	end
	-- Known: eInco < ePull
	if mInco >= mPull then
		return true
	end
	-- Known: eInco < ePull, mInco < mPull
	if ePull == 0 or mPull == 0 then
		-- Should be impossible
		return false
	end
	-- The following fails with some priority arrangements.
	return eInco/ePull > mInco/mPull
end

local  metalWarnOpt = options.metalWarning
local energyWarnOpt = options.energyWarning

local initialReserveSet = false
function widget:GameFrame(n)
	if blinkWind and n%(TEAM_SLOWUPDATE_RATE/2) < 1 then
		if not extraPanels.wind then
			blinkWind = false
		else
			extraPanels.wind.window.SetText("")
		end
	end
	if (n%TEAM_SLOWUPDATE_RATE ~= 0) then
		return
	end
	if not window then
		if not option_recreateWindow() then
			return
		end
	end
	if not window then
		if extraPanels.wind then
			UpdateWindPanel()
		end
		return
	end
	if n > 5 and not initialReserveSet then
		UpdateReserveBars(true, false, options.defaultMetalReserve.value, true)
		UpdateReserveBars(false, true, options.defaultEnergyReserve.value, true)
		initialReserveSet = true
	end
	
	UpdateCustomParamResourceData()
	local myTeamID = Spring.GetLocalTeamID()
	local myAllyTeamID = Spring.GetMyAllyTeamID()
	local teams = Spring.GetTeamList(myAllyTeamID)
	
	local totalPull = 0
	local teamEnergyExp = 0
	
	local teamMInco = 0
	local teamMSpent = 0
	local teamMPull = 0
	local teamFreeStorage = 0
	
	local teamEnergyReclaim = 0
	
	local teamTotalMetalStored = 0
	local teamTotalMetalCapacity = 0
	local teamTotalEnergyStored = 0
	local teamTotalEnergyCapacity = 0
	for i = 1, #teams do
		local mCurr, mStor, mPull, mInco, mExpe, mShar, mSent, mReci = spGetTeamResources(teams[i], "metal")
		mStor = math.max(mStor - HIDDEN_STORAGE, MIN_STORAGE)
		teamMInco = teamMInco + mInco
		teamMSpent = teamMSpent + mExpe
		teamFreeStorage = teamFreeStorage + mStor - mCurr
		teamTotalMetalStored = teamTotalMetalStored + mCurr
		teamTotalMetalCapacity = teamTotalMetalCapacity + mStor
		
		local extraMetalPull = spGetTeamRulesParam(teams[i], "extraMetalPull") or 0
		teamMPull = teamMPull + mPull + extraMetalPull
		
		local eCurr, eStor, ePull, eInco, eExpe, eShar, eSent, eReci = spGetTeamResources(teams[i], "energy")
		eStor = math.max(eStor - HIDDEN_STORAGE, MIN_STORAGE)
		local extraEnergyPull = spGetTeamRulesParam(teams[i], "extraEnergyPull") or 0
		
		local energyOverdrive = spGetTeamRulesParam(teams[i], "OD_energyOverdrive") or 0
		local energyChange    = spGetTeamRulesParam(teams[i], "OD_energyChange") or 0
		local extraChange     = math.min(0, energyChange) - math.min(0, energyOverdrive)
		
		totalPull = totalPull + ePull + extraEnergyPull + extraChange
		teamEnergyExp = teamEnergyExp + eExpe + extraChange
		teamEnergyReclaim = teamEnergyReclaim + eInco - math.max(0, energyChange)
		
		teamTotalEnergyStored = teamTotalEnergyStored + eCurr
		teamTotalEnergyCapacity = teamTotalEnergyCapacity + eStor
	end

	local teamEnergyIncome = teamEnergyReclaim + cp.team_energyIncome
	
	local eCurr, eStor, ePull, eInco, eExpe, eShar, eSent, eReci = spGetTeamResources(myTeamID, "energy")
	local mCurr, mStor, mPull, mInco, mExpe, mShar, mSent, mReci = spGetTeamResources(myTeamID, "metal")
	
	local eReclaim = eInco - math.max(0, cp.energyChange)
	eInco = eReclaim + cp.energyIncome
	
	totalPull = totalPull - cp.team_energyWaste
	teamEnergyExp = teamEnergyExp - cp.team_energyWaste
	
	local extraMetalPull = spGetTeamRulesParam(myTeamID, "extraMetalPull") or 0
	local extraEnergyPull = spGetTeamRulesParam(myTeamID, "extraEnergyPull") or 0
	mPull = mPull + extraMetalPull
	
	local extraChange = math.min(0, cp.energyChange) - math.min(0, cp.energyOverdrive)
	eExpe = eExpe + extraChange
	ePull = ePull + extraEnergyPull + extraChange - cp.team_energyWaste/cp.allies
	-- Waste energy is reported as the equal fault of all players.
	
	-- reduce by hidden storage
	mStor = math.max(mStor - HIDDEN_STORAGE, MIN_STORAGE)
	eStor = math.max(eStor - HIDDEN_STORAGE, MIN_STORAGE)
	
	local teamMetalWaste = math.min(0, teamTotalMetalCapacity - teamTotalMetalStored)
	local metalWaste = math.min(0, mStor - mCurr)
	metalWaste = math.max(teamMetalWaste, metalWaste)
	if teamTotalMetalStored > teamTotalMetalCapacity then
		teamTotalMetalStored = teamTotalMetalCapacity
	end

	--// Storage, income and pull numbers
	local realEnergyPull = ePull
	local netMetal = mInco - mPull + mReci
	local netEnergy = eInco - realEnergyPull
	
	-- Metal Blink
	local metalFlashOptValue = options.metalFlash.value
	if flashModeEnabled and ((netMetal > 0 and mCurr >= mStor) or teamMetalWaste > 0) and metalFlashOptValue < 1 then
		blinkM_status = 2
	elseif flashModeEnabled and (netMetal > 0 and mCurr >= mStor * metalFlashOptValue and metalFlashOptValue < 1) then
		-- Blink less fast
		blinkM_status = 1
	elseif blinkM_status then
		blinkM_status = false
		bar_metal:SetColor(col_metal)
	end

	-- cap by storage
	if eCurr > eStor then
		eCurr = eStor
	end
	if mCurr > mStor then
		mCurr = mStor
	end
	
	local ODEFlashThreshold = 0.1

	-- Energy Blink
	local wastingE = false
	if options.eExcessFlash.value then
		wastingE = (cp.team_energyWaste > 0)
	end
	local stallingE = (eCurr <= eStor * options.energyFlash.value) and (eCurr < 1000) and (eCurr >= 0)
	if flashModeEnabled and (stallingE or wastingE) then
		if stallingE and netEnergy < 0 then
			blinkE_status = 2
		else
			blinkE_status = 1
		end
		bar_energy:SetValue( 100 )
		excessE = wastingE
	elseif blinkE_status then
		blinkE_status = false
		bar_energy:SetColor( col_energy )
		bar_overlay_energy:SetColor({0,0,0,0})
	end

	-- Warnings
	local  metalWarnLevel =  metalWarnOpt.value
	local energyWarnLevel = energyWarnOpt.value
	local  metalWarning = (netMetal > 0 and mStor > 1 and mCurr > mStor *  metalWarnLevel) or (mStor <= 1 and netMetal > 0  and  metalWarnLevel < 1)
	local energyWarning = (eStor > 1 and eCurr < eStor * energyWarnLevel) or (eStor <= 1 and eInco < mInco and energyWarnLevel > 0 and not metalWarning)
	metalWarningPanel.ShowWarning(flashModeEnabled and (metalWarning and not energyWarning))
	energyWarningPanel.ShowWarning(flashModeEnabled and energyWarning)
	
	local mPercent, ePercent
	if mStor > 1 then
		mPercent = 100 * mCurr / mStor
	else
		mPercent = 0
		mCurr = 0
		metalNoStorage.SetFlash(metalWarning)
	end
	
	if eStor > 1 then
		ePercent = 100 * eCurr / eStor
	else
		ePercent = 0
		eCurr = 0
		energyNoStorage.SetFlash((cp.team_energyWaste > 0) or NoStorageEnergyStall(mInco+mReci, mPull, eInco, realEnergyPull))
	end
	
	metalNoStorage.Show(mStor <= 1)
	energyNoStorage.Show(eStor <= 1)
	
	mPercent = math.min(math.max(mPercent, 0), 100)
	ePercent = math.min(math.max(ePercent, 0), 100)
	bar_metal:SetValue( mPercent )
	bar_energy:SetValue( ePercent )
	
	local metalBase = Format(cp.metalBase)
	local rawMetalOverdrive = cp.metalOverdrive
	local metalOverdrive = Format(rawMetalOverdrive)
	local rawMetalReclaim = math.max(0, mInco - cp.metalOverdrive - cp.metalBase - cp.metalMisc - mReci)
	local metalReclaim = Format(rawMetalReclaim)
	local metalConstructor = Format(cp.metalMisc)
	local metalShare = Format(mReci - mSent - cp.metalSkim)
	local metalConstruction = Format(-mExpe)
	
	local team_metalTotalIncome = Format(teamMInco)
	local team_metalPull = Format(-teamMPull)
	local team_metalBase = Format(cp.team_metalBase)
	local team_metalOverdrive = Format(cp.team_metalOverdrive)
	local team_metalReclaim = Format(math.max(0, teamMInco - cp.team_metalOverdrive - cp.team_metalBase - cp.team_metalMisc))
	local team_metalConstructor = Format(cp.team_metalMisc)
	local team_metalConstruction = Format(-teamMSpent)
	local team_metalWaste = Format(teamMetalWaste)
	
	local energyGenerators = Format(cp.energyIncome - cp.energyMisc)
	local energyReclaim = Format(eReclaim)
	local energyMisc = Format(cp.energyMisc)
	local energyOverdrive = Format(cp.energyOverdrive)
	local energyOther = Format(-eExpe + mExpe - math.min(0, cp.energyOverdrive))
	
	local team_energyIncome = Format(teamEnergyIncome)
	local team_energyGenerators = Format(cp.team_energyIncome - cp.team_energyMisc)
	local team_energyReclaim = Format(teamEnergyReclaim)
	local team_energyMisc = Format(cp.team_energyMisc)
	local team_energyPull = Format(-totalPull)
	local team_energyOverdrive = Format(-cp.team_energyOverdrive)
	local team_energyWaste = Format(-cp.team_energyWaste)
	local team_energyOther = Format(-teamEnergyExp + teamMSpent + cp.team_energyOverdrive)

	local odEff = (cp.team_metalOverdrive > 0) and (cp.team_energyOverdrive / cp.team_metalOverdrive) or 0
	local odColor = GetGridColor((odEff < 1) and 0 or (odEff < 4.2 and 4.2 or odEff)) -- grids below 4.2 have dark colors which make the text illegible; 0 is okay though
	local odStrColor = string.char(255, odColor[1] * 255, odColor[2] * 255, odColor[3] * 255)
	local odEffStr = odStrColor .. ("%.1f"):format(odEff) .. WhiteStr
	--Figure out what advice to show

	local advice = strings["advice_expand_both"]

	if odEff < 5 then
		advice = strings["advice_expand_both"]
	elseif odEff < 8 and odEff > 5 then
		advice = strings["advice_add_energy"]
	elseif odEff > 8 then
		advice = strings["advie_add_metal"]
	end

	image_metal.tooltip = table.concat({
		"" .. strings["local_metal_economy"],
		"   " .. strings["resbar_income"],
		"      " .. strings["resbar_base_extraction"] .. ": " .. metalBase,
		"      " .. strings["resbar_overdrive"] .. ": " .. metalOverdrive,
		"      " .. strings["resbar_reclaim"] .. ": " .. metalReclaim,
		"      " .. strings["resbar_cons"] .. ": " .. metalConstructor,
		"   " .. strings["resbar_expenses"],
		"      " .. strings["resbar_construction"] .. ": " .. metalConstruction,
		"      " .. strings["resbar_sharing"] .. ": " .. metalShare,
		"   " .. strings["resbar_storage"],
		"      " .. strings["resbar_reserve"] .. ": " .. math.ceil(cp.metalStorageReserve or 0),
		"      " .. strings["resbar_stored"] .. ": " .. ("%i / %i"):format(mCurr, mStor) ,
		"      " .. strings["resbar_unit_value"] .. ": " .. math.ceil(cp.metalValue or 0),
		"      " .. strings["resbar_nano_value"] .. ": " .. math.ceil(cp.nanoframeValue or 0) .. " / " .. math.ceil(cp.nanoframeTotal or 0),
		"      " .. strings["resbar_reclaim_total"] .. ": " .. math.ceil(cp.metalReclaimTotal or 0),
		"",
		"" .. strings["team_metal_economy"],
		"   " .. strings["resbar_income"],
		"      " .. strings["resbar_inc"] .. ": " .. team_metalTotalIncome,
		"      " .. strings["resbar_base_extraction"] .. ": " .. team_metalBase,
		"      " .. strings["resbar_overdrive"] .. ": " .. team_metalOverdrive,
		"      " .. strings["resbar_reclaim"] .. " : " .. team_metalReclaim,
		"      " .. strings["resbar_cons"] .. ": " .. team_metalConstructor,
		"   " .. strings["resbar_expenses"],
		"      " .. strings["resbar_pull"] .. ": " .. team_metalPull,
		"      " .. strings["resbar_construction"] .. ": " .. team_metalConstruction,
		"      " .. strings["resbar_waste"] .. ": " .. team_metalWaste,
		"   " .. strings["resbar_storage"],
		"      " .. strings["resbar_stored"] .. ": " .. ("%i / %i"):format(teamTotalMetalStored, teamTotalMetalCapacity),
		"      " .. strings["resbar_unit_value"] .. ": " .. math.ceil(cp.team_metalValue or 0),
		"      " .. strings["resbar_nano_value"] .. ": " .. math.ceil(cp.team_nanoframeValue or 0) .. " / " .. math.ceil(cp.team_nanoframeTotal or 0),
		"      " .. strings["resbar_reclaim_total"] .. ": " .. math.ceil(cp.team_metalReclaimTotal or 0),
		"      " .. strings["resbar_waste_total"] .. ": " .. math.ceil(cp.team_metalExcess or 0),
	}, "\n")


	image_energy.tooltip = table.concat({
		strings["local_energy_economy"],
		"   " .. strings["resbar_income"],
		"      " .. strings["resbar_generators"] .. ": " .. energyGenerators,
		"      " .. strings["resbar_reclaim"] .. ": " .. energyReclaim,
		"      " .. strings["resbar_cons"] .. ": " .. energyMisc,
		"   " .. strings["resbar_expenses"],
		"      " .. strings["resbar_sharing_and_overdrive"] .. ": " .. energyOverdrive,
		"      " .. strings["resbar_construction"] .. ": " .. metalConstruction,
		"      " .. strings["resbar_other"] .. ": " .. energyOther,
		"   " .. strings["resbar_storage"],
		"      " .. strings["resbar_reserve"] .. ": " .. math.ceil(cp.energyStorageReserve or 0),
		"      " .. strings["resbar_stored"] .. ": " .. ("%i / %i"):format(eCurr, eStor) ,
		" ",
		"" .. strings["team_energy_economy"],
		"   " .. strings["resbar_income"],
		"      " .. strings["resbar_inc"] .. ": " .. team_energyIncome,
		"      " .. strings["resbar_generators"] .. ": " .. team_energyGenerators,
		"      " .. strings["resbar_reclaim"] .. ": " .. team_energyReclaim,
		"      " .. strings["resbar_cons"] .. ": " .. team_energyMisc,
		"   " .. strings["resbar_expenses"],
		"      " .. strings["resbar_pull"] .. ": " .. team_energyPull,
		"      " .. strings["resbar_construction"] .. ": " .. team_metalConstruction,
		"      " .. strings["resbar_other"] .. ": " .. team_energyOther,
		"      " .. strings["resbar_waste"] .. ": " .. team_energyWaste,
		"      " .. strings["resbar_overdrive"] .. ": " .. team_energyOverdrive .. " -> " .. team_metalOverdrive .. " " .. strings["metal"],
		"      " .. strings["resbar_overdrive_efficiency"] .. ": " .. odEffStr .. " E/M",
		"   " .. strings["resbar_storage"],
		"      " .. strings["resbar_stored"] .. ": " .. ("%i / %i"):format(teamTotalEnergyStored, teamTotalEnergyCapacity),
		" ",
		"" .. strings["resbar_economy_advice"] .. ": " .. advice
	}, "\n")
	

	lbl_expense_metal:SetCaption( Format(mPull, negativeColourStr.." -") )
	lbl_expense_waste:SetCaption( Format(metalWaste, negativeColourStr)  )
	lbl_expense_team_waste:SetCaption( Format(teamMetalWaste, teamWasteColourStr)   )
	lbl_expense_energy:SetCaption( negativeColourStr..Format(realEnergyPull, negativeColourStr.." -") )
	lbl_income_metal:SetCaption( Format(mInco+mReci, positiveColourStr.."+") )
	lbl_income_reclaim:SetCaption(Format(rawMetalReclaim, metalColourStr))
	lbl_income_overdrive:SetCaption(Format(rawMetalOverdrive, energyColourStr))
	lbl_income_energy:SetCaption( Format(eInco, positiveColourStr.."+") )
	lbl_storage_energy:SetCaption(("%.0f"):format(eCurr))
	lbl_storage_metal:SetCaption(("%.0f"):format(mCurr))

	--// Net income indicator on resource bars.
	bar_metal:SetCaption(GetFlowStr(netMetal, options.flowAsArrows.value, positiveColourStr, negativeColourStr))
	bar_overlay_energy:SetCaption(GetFlowStr(netEnergy, options.flowAsArrows.value, positiveColourStr, negativeColourStr))
	local odPanel = extraPanels.overdrive
	if odPanel.window then
		local symbol = odPanel.symbol
		if symbol then
			odPanel.window.SetText(odStrColor .. symbol .. ' ' .. odEffStr, 1)
		else
			odPanel.window.SetText(odEffStr, 1)
		end
		odPanel.window.SetText(team_metalOverdrive, 2)
		odPanel.window.SetText(team_energyOverdrive, 3)
	end
	local usagePanel = extraPanels.usage
	if usagePanel.window then
		if mInco + mReci > 0 then
			usagePanel.window.SetText(FormatPercent(mPull/(mInco + mReci), usagePanel.colorFunc, usagePanel.symbol))
		else
			usagePanel.window.SetText(FormatPercent(0, usagePanel.colorFunc, usagePanel.symbol))
		end
	end
	local effPanel = extraPanels.efficiency
	if effPanel.window then
		local energyEff = (realEnergyPull > 0 and eInco/realEnergyPull) or 0
		local metalEff = (mPull > 0 and (mInco+mReci)/mPull) or 0
		local efficiency = math.min(energyEff, metalEff)
		effPanel.window.SetText(FormatPercent(efficiency, effPanel.colorFunc, effPanel.symbol))
	end
	UpdateWindPanel()

	-- save so that we can switch representation without recalculating
	bar_metal.net = netMetal
	bar_overlay_energy.net = netEnergy
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
-- Warning Panels

local function GetWarningPanel(parentControl, x, y, right, bottom, text)
	local holder = Chili.Control:New{
		x = x,
		y = y,
		right = right,
		bottom = bottom,
		padding = {0, 0, 0, 0},
		parent = parentControl
	}
	
	local image = Chili.Image:New{
		name   = "warningImage",
		x      = "1%",
		y      = 0,
		bottom = 0,
		width  = "20%",
		keepAspect = true,
		file   = WARNING_IMAGE,
		parent = holder,
	}
	
	local label = Chili.Label:New{
		name   = "warningLabel",
		x      = "21%",
		y      = 0,
		bottom = "8%",
		width  = 200,
		caption = text,
		valign = "center",
		align  = "left",
		autosize = false,
		objectOverrideFont = WG.GetSpecialFont(options.warningFontSize.value, "res_outline", {
			outline = true, outlineWidth = 2, outlineWeight = 2,
		}),
		parent = holder,
	}

	image:SetVisibility(false)
	label:SetVisibility(false)
	local externalFunctions = {}
	
	function externalFunctions.ShowWarning(newShow)
		image:SetVisibility(newShow)
		label:SetVisibility(newShow)
	end
	function externalFunctions.SetText(newText)
		label:SetCaption(newText)
	end
	
	return externalFunctions
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
-- No Storage Warning Panels

local function GetNoStorageWarning(parentControl, x, y, right, height, barHolder)
	local holder = Chili.Control:New{
		x = x,
		y = y,
		right = right,
		height = height,
		padding = {0, 0, 0, 0},
		parent = parentControl
	}
	
	local line = Chili.Line:New{
		x = 0,
		y = "25%",
		right = 0,
		height = 4,
		borderColor = col_line,
		parent = holder,
	}
	
	local label = Chili.Label:New{
		name   = "warningLabel",
		x      = "5%",
		y      = 0,
		bottom = "8%",
		width  = "90%",
		caption = strings.resbar_no_storage,
		valign = "center",
		align  = "center",
		autosize = false,
		objectOverrideFont = WG.GetSpecialFont(options.warningFontSize.value, "res_outline", {
			outline = true, outlineWidth = 2, outlineWeight = 2,
		}),
		parent = holder,
	}
	
	label:BringToFront()
	holder:SetVisibility(false)
	
	local show = false
	local flash = false
	local text = strings.resbar_no_storage
	local blinkValue = 0
	
	local externalFunctions = {}
	
	function externalFunctions.SetText(newText)
		if newText then
			text = newText
		end
		if flash then
			label:SetCaption(text_red .. text)
		else
			label:SetCaption(text)
		end
	end
	
	function externalFunctions.Show(newShow)
		if show == newShow then
			return
		end
		show = newShow
		holder:SetVisibility(show)
		if barHolder then
			barHolder:SetVisibility(not show)
		end
	end
	
	function externalFunctions.SetFlash(newFlash)
		if flash == newFlash then
			return
		end
		flash = newFlash
		externalFunctions.SetText()
		
		if not flash then
			line.borderColor = col_line
			line:Invalidate()
		end
	end
	
	function externalFunctions.UpdateFlash(blinkIndex)
		if not flash then
			return
		end
		local blink_alpha
		if blinkIndex%12 < 6 then
			blink_alpha = (blinkIndex%12)*0.20
		else
			blink_alpha = (11 - blinkIndex%12)*0.20
		end
		
		line.borderColor = Mix(col_line, col_expense, blink_alpha)
		line:Invalidate()
	end
	
	return externalFunctions
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
-- Extra Panels

local function GetExtraPanel(name, extraData)
	local show = true
	local compact = false

	extraData.labelCount = extraData.labelCount or 1
	extraData.minWidth = extraData.minWidth or 100
	
	local extraWindow = Chili.Window:New{
		backgroundColor = {0, 0, 0, 0},
		color = {0, 0, 0, 0},
		parent = Chili.Screen0,
		dockable = true,
		name = name .. "_extraWindow",
		padding = {0,0,0,0},
		x = 150,
		y = 150,
		clientWidth  = extraData.minWidth,
		clientHeight = 37 + 35*extraData.labelCount,
		minWidth  = extraData.minWidth,
		minHeight = 72,
		draggable = false,
		resizable = false,
		tweakDraggable = true,
		tweakResizable = true,
		minimizable = false,
		dockableSavePositionOnly = true,
	}
	local holderPanel = Chili.Panel:New{
		classname = "main_window_small_tall",
		parent = extraWindow,
		padding = {0,0,0,0},
		y      = 0,
		x      = 0,
		right  = 0,
		bottom = 0,
		dockable = false;
		draggable = false,
		resizable = false,
	}
	
	local title = Chili.Label:New{
		x      = "5%",
		y      = 10,
		width  = "90%",
		height = 20,
		caption = extraData.title,
		valign = "center",
		align  = "center",
		autosize = false,
		parent = holderPanel
	}
	
	local labels = {}
	for i = 1, extraData.labelCount do
		labels[i] = Chili.Label:New{
			x      = "10%",
			y      = i*35 - 5,
			right  = extraData.labelRight or "10%",
			height = 30,
			caption = "0.0",
			valign = "center",
			align  = "center",
			autosize = false,
			parent = holderPanel,
			objectOverrideFont = WG.GetSpecialFont(options.extraFontSize.value, "res_outline", {
				outline = true, outlineWidth = 2, outlineWeight = 2,
			}),
		}
	end
	
	local externalFunctions = {}
	
	function externalFunctions.SetText(newText, labelIndex)
		if show then
			labelIndex = labelIndex or 1
			labels[labelIndex]:SetCaption(newText)
		end
	end
	
	function externalFunctions.Show(newShow)
		if show == newShow then
			return
		end
		show = newShow
		holderPanel:SetVisibility(show)
		if show and extraData.onShow then
			extraData.onShow()
		end
	end
	
	function externalFunctions.SetTempHide(shouldHide, windHide)
		if not holderPanel then
			return
		end
		if shouldHide then
			if name ~= 'wind' or windHide then
				holderPanel:SetVisibility(false)
				return
			end
		end
		holderPanel:SetVisibility(show)
	end

	function externalFunctions.UpdateCompact(wantCompact)
		if compact ~= wantCompact then
				compact = wantCompact
				title:SetCaption(compact and '' or extraData.title)
				ChangeWindowClass(holderPanel, compact and "panel" or "main_window_small_tall")
				if compact then
					holderPanel.backgroundColor = {0,0,0,0}
				end
				extraData.symbol = compact and symbols[name] or ''
		end
	end

	function externalFunctions.UpdateFontSize(size)
		for i, label in ipairs(labels) do
			label.objectOverrideFont = WG.GetSpecialFont(size, "res_outline", {
				outline = true, outlineWidth = 2, outlineWeight = 2,
			})
			label.font = label.objectOverrideFont
			label:Invalidate()
		end
	end

	if options.compact.value then
		externalFunctions.UpdateCompact(true)
	end
	return externalFunctions
end

function DoExtraToggle(name, value)
	if not extraPanels[name] then
		return
	end
	local extraData = extraPanels[name]
	if value and not extraData.window then
		extraData.window = GetExtraPanel(name, extraData)
		if extraData.onShow then
			extraData.onShow()
		end
	end
	if extraData.window then
		extraData.window.Show(value)
	end
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local externalFunctions = {}

function externalFunctions.SetEconomyPanelVisibility(newVisibility, dispose)
	externalForceHide = not newVisibility
	if dispose then
		local x,y,w,h = DestroyWindow()
		if newVisibility then
			CreateWindow(x,y,w,h)
		end
	else
		window:SetVisibility(newVisibility)
	end
	UpdateExtraPanelHide(not newVisibility)
end

function externalFunctions.SetFlashEnabled(newEnabled)
	-- Probably used in tutorial missions
	flashModeEnabled = newEnabled
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

function widget:Shutdown()
	if window then
		window:Dispose()
	end
	WG.ShutdownTranslation(GetInfo().name)
end

local time = 0
function widget:Update(dt)

	UpdateBlink(dt)
	UpdateWindowOpacity()
	UpdateReserveSentTimer(dt)
	if forceUpdate then
		widget:GameFrame(TEAM_SLOWUPDATE_RATE)
		forceUpdate = false
	end
end

function widget:Initialize()
	Chili = WG.Chili

	if (not Chili) then
		widgetHandler:RemoveWidget()
		return
	end
	
	WG.EconomyPanel = externalFunctions

	WG.InitializeTranslation (languageChanged, GetInfo().name)
	--widgetHandler:RegisterGlobal("MexEnergyEvent", MexEnergyEvent)
		--widgetHandler:RegisterGlobal("ReserveState", ReserveState)
	--widgetHandler:RegisterGlobal("SendWindProduction", SendWindProduction)
	--widgetHandler:RegisterGlobal("PriorityStats", PriorityStats)

	Spring.SendCommands("resbar 0")
	option_colourBlindUpdate()
	option_recreateWindow()
	if select(3, Spring.GetGameSpeed()) and Spring.GetGameFrame() > 0 then -- force update when game is paused and user reload the widget in midgame
		forceUpdate = true
	end
end

function CreateWindow(oldX, oldY, oldW, oldH)
	local function SetReserveByMouse(self, x, y, mouse, metal)
		local a,c,m,s = spGetModKeyState()
		if not c then
			return
		end
		
		local width = (self.width - self.padding[1] - self.padding[3])
		
		if width > 0 then
			local reserve = x/width
			if mouse ~= 1 then
				UpdateReserveBars(true, true, reserve)
			elseif metal then
				UpdateReserveBars(true, false, reserve)
			else
				UpdateReserveBars(false, true, reserve)
			end
		end
	end
	
	local screenWidth,screenHeight = Spring.GetViewGeometry()
	local mouseDownOnReserve = false
	
	--// Some (only some) Configuration for shared values
	local subWindowWidth = '50%'
	local screenHorizCentre = screenWidth / 2
	local economyPanelWidth = math.min(660,screenWidth-10)

	--// WINDOW
	window = Chili.Window:New{
		backgroundColor = {0, 0, 0, 0},
		noFont = true,
		color = {0, 0, 0, 0},
		parent = Chili.Screen0,
		dockable = true,
		name="EconomyPanelDefaultTwo",
		padding = {0,-1,0,0},
		-- right = "50%",
		x = oldX or (screenHorizCentre - economyPanelWidth/2),
		y = oldY or 0,
		clientWidth  = oldW or economyPanelWidth,
		clientHeight = oldH or 116,
		minHeight = 100,
		draggable = false,
		resizable = false,
		tweakDraggable = true,
		tweakResizable = true,
		minimizable = false,
		
		OnMouseDown={ function(self) --OnClick don't work here, probably because its children can steal click
			local alt, ctrl, meta, shift = Spring.GetModKeyState()
			if not meta then return false end
			WG.crude.OpenPath(options_path)
			WG.crude.ShowMenu()
			return true
		end },
	}
	
	metalWarningPanel = GetWarningPanel(window, "3%", "52%", "53%", "15%", strings.metal_excess_warning)
	energyWarningPanel = GetWarningPanel(window, "53%", "52%", "3%", "15%", strings.energy_stall_warning)
	
	window_main_display = Chili.Panel:New{
		backgroundColor = {0, 0, 0, 0},
		parent = window,
		name = "Main Display",
		padding = {0,0,0,0},
		y      = 0,
		x      = 0,
		right  = 0,
		bottom = "50%",
		dockable = false;
		draggable = false,
		resizable = false,
		
		OnMouseDown={ function(self) --OnClick don't work here, probably because its children can steal click
			local alt, ctrl, meta, shift = Spring.GetModKeyState()
			if not meta then return false end
			WG.crude.OpenPath(options_path)
			WG.crude.ShowMenu()
			return true
		end },
	}
	
	--// Panel configuration
	local imageX          = "1%"
	local imageY          = "10%"
	local imageWidth      = "17%"
	local imageHeight     = "80%"
	
	local storageX        = "18%"
	local incomeX         = "44%"
	local incomeXsub      = "63%"
	local pullX           = "70%"
	local pullXsub        = "89%"
	local textY           = "47%"
	local textYsub1       = "46%"
	local textYsub2       = "58%"
	local textYsub3       = "69%"
	local textWidth       = "26%"
	local textWidthMedium = "19%"
	local textWidthSmall  = "12%"
	local textHeight      = "45%"
	local textHeightSmall = "24%"
	local barX            = "17%"
	local barY            = "10%"
	local barRight        = "4%"
	local barHeight       = "38%"
	
	--// METAL
	
	window_metal = Chili.Panel:New{
		classname = fancySkinLeft,
		parent = window_main_display,
		name = "Metal",
		y      = 0,
		x      = 0,
		width  = subWindowWidth,
		bottom = 0,
		backgroundColor = {1,1,1,options.opacity.value},
		dockable = false;
		draggable = false,
		resizable = false,
		
		OnMouseDown={ function(self) --OnClick don't work here, probably because its children can steal click
			local alt, ctrl, meta, shift = Spring.GetModKeyState()
			if not meta then return false end
			WG.crude.OpenPath(options_path)
			WG.crude.ShowMenu()
			return true
		end },
	}

	image_metal = Chili.Image:New{
		parent = window_metal,
		x      = imageX,
		y      = imageY,
		width  = imageWidth,
		height = imageHeight,
		keepAspect = true,
		file   = 'LuaUI/Images/ibeam.png',
	}
	
	lbl_storage_metal = Chili.Label:New{
		parent = window_metal,
		x      = storageX,
		y      = textY,
		height = textHeight,
		width  = textWidth,
		valign = "center",
		align  = "left",
		caption = "0",
		autosize = false,
		objectOverrideFont = WG.GetSpecialFont(options.fontSize.value, "res_grey", {
			outline = true, color = {.8,.8,.8,.9}, outlineWidth = 2, outlineWeight = 2.
		}),
	}
	
	lbl_income_metal = Chili.Label:New{
		parent = window_metal,
		x      = incomeX,
		y      = textY,
		height = textHeight,
		width  = textWidthMedium,
		caption = positiveColourStr.."+0.0",
		valign = "center",
		align  = "left",
		autosize = false,
		objectOverrideFont = WG.GetSpecialFont(options.fontSize.value, "res_outline", {
			outline = true, outlineWidth = 2, outlineWeight = 2,
		}),
	}

	lbl_income_reclaim = Chili.Label:New{
		parent = window_metal,
		parent = window_metal,
		x      = incomeXsub,
		y      = textYsub1,
		height = textHeightSmall,
		width  = textWidthSmall,
		caption = metalColourStr.."0.0",
		valign = "center",
		align  = "left",
		autosize = false,
		tooltip = 'Reclaim income',
		objectOverrideFont = WG.GetSpecialFont(options.fontSize.value *2/3, "res_outline", {
			outline = true, outlineWidth = 2, outlineWeight = 2,
		}),
	}

	lbl_income_overdrive = Chili.Label:New{
		parent = window_metal,
		parent = window_metal,
		x      = incomeXsub,
		y      = textYsub3,
		height = textHeightSmall,
		width  = textWidthSmall,
		caption = energyColourStr.."0.0",
		valign = "center",
		align  = "left",
		autosize = false,
		tooltip = 'Overdrive income',
		objectOverrideFont = WG.GetSpecialFont(options.fontSize.value *2/3, "res_outline", {
			outline = true, outlineWidth = 2, outlineWeight = 2,
		}),
	}

	lbl_expense_metal = Chili.Label:New{
		parent = window_metal,
		x      = pullX,
		y      = textY,
		height = textHeight,
		width  = textWidthMedium,
		caption = negativeColourStr.."-0.0",
		valign = "center",
		align  = "left",
		autosize = false,
		objectOverrideFont = WG.GetSpecialFont(options.fontSize.value, "res_outline", {
			outline = true, outlineWidth = 2, outlineWeight = 2,
		}),
	}
	
	lbl_expense_waste = Chili.Label:New{
		parent = window_metal,
		parent = window_metal,
		x      = pullXsub,
		y      = textYsub1,
		height = textHeightSmall,
		width  = textWidthSmall,
		caption = negativeColourStr.."0.0",
		valign = "center",
		align  = "left",
		autosize = false,
		tooltip = 'Wasted metal',
		objectOverrideFont = WG.GetSpecialFont(options.fontSize.value *2/3, "res_outline", {
			outline = true, outlineWidth = 2, outlineWeight = 2,
		}),
	}

	lbl_expense_team_waste = Chili.Label:New{
		parent = window_metal,
		parent = window_metal,
		x      = pullXsub,
		y      = textYsub3,
		height = textHeightSmall,
		width  = textWidthSmall,
		caption = negativeColourStr.."0.0",
		valign = "center",
		align  = "left",
		autosize = false,
		tooltip = 'Wasted team metal',
		objectOverrideFont = WG.GetSpecialFont(options.fontSize.value *2/3, "res_outline", {
			outline = true, outlineWidth = 2, outlineWeight = 2,
		}),
	}


	local metalBarHolder = Chili.Control:New{
		x      = barX,
		y      = barY,
		right  = barRight,
		height = barHeight,
		padding = {0,0,0,0},
		parent = window_metal,
	}
	
	bar_reserve_metal = Chili.Multiprogressbar:New{
		parent = metalBarHolder,
		name = "MetalReserveBar",
		orientation = "horizontal",
		x = 0,
		y = 0,
		right = 0,
		bottom = 0,
		value  = 0,
		min = 0,
		max = 1,
		noSkin = true,
		font   = {color = {.8,.8,.8,.95}, outlineColor = {0,0,0,0.7}, },
		bars = {
			{
				color1 = col_reserve,
				color2 = col_reserve,
				percent = 0,
				texture = 'LuaUI/Images/whiteStripes.png', -- texture file name
				s = 1, -- tex coords
				t = 1,
				tileSize = 16, --  if set then main axis texture coord = width / tileSize
			},
		}
	}
	
	bar_metal = Chili.Progressbar:New{
		parent = metalBarHolder,
		color  = col_metal,
		orientation = "horizontal",
		x = 0,
		y = 0,
		right = 0,
		bottom = 0,
		value  = 0,
		fontShadow = false,
		fontOffset = -2,
		font = {
			size = 20,
			color = {.8,.8,.8,.95},
			outline = true,
			outlineWidth = 2,
			outlineWeight = 2
		},
		OnMouseDown = {function(self, x, y, mouse)
			mouseDownOnReserve = mouse
			if not widgetHandler:InTweakMode() then
				SetReserveByMouse(self, x, y, mouseDownOnReserve, true)
			end
			return (not widgetHandler:InTweakMode())
		end},	-- this is needed for OnMouseUp to work
		OnMouseUp = {function(self, x, y, mouse)
			if widgetHandler:InTweakMode() or not mouseDownOnReserve then
				return
			end
			SetReserveByMouse(self, x, y, mouseDownOnReserve, true)
			mouseDownOnReserve = false
		end},
		OnMouseMove = {function(self, x, y, mouse)
			if widgetHandler:InTweakMode() or not mouseDownOnReserve then
				return
			end
			SetReserveByMouse(self, x, y, mouseDownOnReserve, true)
		end},
	}
	
	metalNoStorage = GetNoStorageWarning(window_metal, barX, barY, barRight, barHeight, metalBarHolder)
	
	--// ENERGY

	window_energy = Chili.Panel:New{
		classname = fancySkinRight,
		parent = window_main_display,
		name = "Energy",
		y      = 0,
		x      = '50%',
		width  = subWindowWidth,
		bottom = 0,
		backgroundColor = {1,1,1,options.opacity.value},
		dockable = false;
		draggable = false,
		resizable = false,
		
		OnMouseDown={ function(self) --OnClick don't work here, probably because its children can steal click
			local alt, ctrl, meta, shift = Spring.GetModKeyState()
			if not meta then return false end
			WG.crude.OpenPath(options_path)
			WG.crude.ShowMenu()
			return true
		end },
	}
	
	image_energy = Chili.Image:New{
		parent = window_energy,
		x      = imageX,
		y      = imageY,
		width  = imageWidth,
		height = imageHeight,
		keepAspect = true,
		file   = 'LuaUI/Images/energy.png',
	}
	
	lbl_storage_energy = Chili.Label:New{
		parent = window_energy,
		x      = storageX,
		y      = textY,
		height = textHeight,
		width  = textWidth,
		valign = "center",
		align  = "left",
		caption = "0",
		autosize = false,
		objectOverrideFont = WG.GetSpecialFont(options.fontSize.value, "res_grey", {
			outline = true, color = {.8,.8,.8,.9}, outlineWidth = 2, outlineWeight = 2.
		}),
	}
	
	lbl_income_energy = Chili.Label:New{
		parent = window_energy,
		x      = incomeX,
		y      = textY,
		height = textHeight,
		width  = textWidth,
		caption = positiveColourStr.."+0.0",
		valign = "center",
		align  = "left",
		autosize = false,
		objectOverrideFont = WG.GetSpecialFont(options.fontSize.value, "res_outline", {
			outline = true, outlineWidth = 2, outlineWeight = 2,
		}),
	}
	
	lbl_expense_energy = Chili.Label:New{
		parent = window_energy,
		x      = pullX,
		y      = textY,
		height = textHeight,
		width  = textWidth,
		caption = negativeColourStr.."-0.0",
		valign = "center",
		align  = "left",
		autosize = false,
		objectOverrideFont = WG.GetSpecialFont(options.fontSize.value, "res_outline", {
			outline = true, outlineWidth = 2, outlineWeight = 2,
		}),
	}
	
	local energyBarHolder = Chili.Control:New{
		x      = barX,
		y      = barY,
		right  = barRight,
		height = barHeight,
		padding = {0,0,0,0},
		parent = window_energy,
	}
	
	bar_reserve_energy = Chili.Multiprogressbar:New{
		parent = energyBarHolder,
		name = "EnergyReserveBar",
		orientation = "horizontal",
		value  = 0,
		x = 0,
		y = 0,
		right = 0,
		bottom = 0,
		min = 0,
		max = 1,
		noSkin = true,
		font   = {color = {.8,.8,.8,.95}, outlineColor = {0,0,0,0.7}, },
		bars = {
			{
				color1 = col_reserve,
				color2 = col_reserve,
				percent = 0,
				texture = 'LuaUI/Images/whiteStripes.png', -- texture file name
				s = 1, -- tex coords
				t = 1,
				tileSize = 16, --  if set then main axis texture coord = width / tileSize
			},
		}
	}
	
	bar_overlay_energy = Chili.Progressbar:New{
		name = 'bar overlay energy',
		parent = energyBarHolder,
		orientation = "horizontal",
		value  = 100,
		color  = {0,0,0,0},
		x = 0,
		y = 0,
		right = 0,
		bottom = 0,
		noSkin = true,
		fontShadow = false,
		fontOffset = -2,
		font   = {
			size = 20,
			color = {.8,.8,.8,.95},
			outline = true,
			outlineWidth = 2,
			outlineWeight = 2
		},
	}
		
	bar_energy = Chili.Progressbar:New{
		parent = energyBarHolder,
		color  = col_energy,
		value  = 0,
		orientation = "horizontal",
		x = 0,
		y = 0,
		right = 0,
		bottom = 0,
		fontShadow = false,
		OnMouseDown = {function(self, x, y, mouse)
			mouseDownOnReserve = mouse
			if not widgetHandler:InTweakMode() then
				SetReserveByMouse(self, x, y, mouseDownOnReserve, false)
			end
			return (not widgetHandler:InTweakMode())
		end},	-- this is needed for OnMouseUp to work
		OnMouseUp = {function(self, x, y, mouse)
			if widgetHandler:InTweakMode() or not mouseDownOnReserve then
				return
			end
			SetReserveByMouse(self, x, y, mouseDownOnReserve, false)
			mouseDownOnReserve = false
		end},
		OnMouseMove = {function(self, x, y, mouse)
			if widgetHandler:InTweakMode() or not mouseDownOnReserve then
				return
			end
			SetReserveByMouse(self, x, y, mouseDownOnReserve, false)
		end},
	}

	energyNoStorage = GetNoStorageWarning(window_energy, barX, barY, barRight, barHeight, energyBarHolder)
	
	-- Activate tooltips for lables and bars, they do not have them in default chili
	function image_metal:HitTest(x,y) return self end
	function bar_metal:HitTest(x,y) return self	end
	function image_energy:HitTest(x,y) return self end
	function bar_energy:HitTest(x,y) return self end
	function lbl_storage_energy:HitTest(x,y) return self end
	function lbl_storage_metal:HitTest(x,y) return self end
	function lbl_income_energy:HitTest(x,y) return self end
	function lbl_income_metal:HitTest(x,y) return self end
	function lbl_income_reclaim:HitTest(x,y) return self end
	function lbl_income_overdrive:HitTest(x,y) return self end
	function lbl_expense_energy:HitTest(x,y) return self end
	function lbl_expense_metal:HitTest(x,y) return self end
	function lbl_expense_waste:HitTest(x,y) return self end
	function lbl_expense_team_waste:HitTest(x,y) return self end

	-- set translatable strings
	languageChanged ()

	-- Initial Wind
	UpdateWindPanel()

	-- update the flow string font settings
	local opt_flowstr = options.flowAsArrows
	opt_flowstr.OnChange(opt_flowstr)
end

function DestroyWindow()
	if window then
		local x,y,w,h = window.x, window.y, window.width, window.height
		window:Dispose()
		window = nil
		return x,y,w,h
	end
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
