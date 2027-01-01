function widget:GetInfo()
	return {
		name      = "Defense Range Zero-K",
		desc      = "Displays range of defenses (enemy and ally)",
		author    = "very_bad_soldier / versus666, partial rewrite and improvement Helwor",
		date      = "October 21, 2007 / September 08, 2010",
		license   = "GNU GPL v2",
		layer     = 0,
		enabled   = true
	}
end

-- Technicalities
VFS.Include(LUAUI_DIRNAME ..'/Widgets/Include/weap_ranges.lua')
local GROUND = 1
local AIR    = 2
local ANTI   = 3
local MIXED  = 4
local SHIELD = 5
local RADAR  = 6

local CYLINDER_HEIGHTMOD = { heightMod = 0, }
local SPHERE_HEIGHTMOD = { heightMod = 1, }
local REDRAW_TIME = 0.1 -- Time in seconds to batch redraws within

local defences = {}

local ballistic_shader = true
local makeLists = false
local needRedraw = false
local inGPU = {}
local AddStaticRangeGL4
local RemoveStaticRangeGL4
local initialized = false
local helk_path = 'Hel-K/' .. widget:GetInfo().name


-- Config

local alphaValue = 0.35

local unitConfig = {}
for unitName, conf in pairs({
	staticantinuke = {
		class = ANTI,
		color = { 1, 1, 1 },
		colorInBuild = { 0.4, 0.6, 0.8 },
		lineWidth = 3,
	},
	turretemp = {
		color = {0, 0.4, 0.8},
		class = GROUND,
		lineWidth = 1.5
	},
	turretriot = {
		color = {1, 0.54, 0},
		class = GROUND,
		lineWidth = 1.1
	},
	turretgauss = {
		color = {1, 0, 0},
		class = GROUND,
		lineWidth = 1.25
	},
	mahlazer = {
		color = {1, 1, 0},
		class = GROUND,
		lineWidth = 3,
	},
	turretantiheavy = {
		color = {0.7, 0.9, 0},
		class = GROUND,
		lineWidth = 2.2,
	},
	tacnuke = {
		color = {1, 0.4, 0},
		class = GROUND,
		lineWidth = 1.5,
	},
	turretaafar = {
		color = {0, 0.75, 0.65},
		lineWidth = 1.7,
		class = AIR,
	},
	turretmissile = {
		color = {1, 0.6, 0},
		-- color2 = {0, 1, 0},
		class = MIXED,
	},
	turretlaser = {
		color = {1, 0, 0},
		class = GROUND,
	},
	turretheavylaser = {
		color = {1, 0.2, 0.0},
		class = GROUND,
		lineWidth = 1.6,
	},
	turretheavy = {
		color = {0.8, 0.5, 0},
		class = GROUND,
		lineWidth = 2.0,
	},
	turretaalaser = {
		color = {0, 0.8, 0.2},
		class = AIR,
		lineWidth = 1.3,
	},
	turretaaflak = {
		color = {0, 0.43, 0.57},
		class = AIR,
		lineWidth = 1.5,
	},
	turretaaheavy = {
		color = {0, 1, 1},
		class = AIR,
		lineWidth = 2.5,
	},
	turretaaclose = {
		color = {0, 0.5, 1},
		lineWidth = 1.4,
		class = AIR,
	},
	staticarty = {
		color = {1, 0.13, 0},
		class = GROUND,
		lineWidth = 2.2,
	},
	staticheavyarty = {
		color = {1, 0.1, 0},
		class = GROUND,
		lineWidth = 2
	},
	turrettorp = {
		color = {1, 0, 0},
		class = GROUND,
		lineWidth = 1.2,
	},
	turretimpulse = {
		color = {1, 0, 1},
		class = GROUND,
		turretimpulse = 1.3,
	},
	staticshield = {
		color = {0, 0, 1},
		class = SHIELD,
		linewidth = 1.5,
	},
	staticradar = {
		color = {0.5, 0.4, 0.5},
		lineWidth = 1.5,
		class = RADAR,
	},
	staticheavyradar = {
		color = {0, 0.8, 0},
		lineWidth = 3,
		class = RADAR,
	},
}) do
	local unitDef = UnitDefNames[unitName]
	local weaponDef
	if conf.class ~= RADAR then
		weaponDef = WeaponDefs[unitDef.weapons[1].weaponDef]
	end

	if conf.class == ANTI then
		conf.weaponDef = CYLINDER_HEIGHTMOD
		conf.radius = weaponDef.customParams.nuke_coverage
	elseif conf.class == RADAR then
		conf.weaponDef = CYLINDER_HEIGHTMOD
		conf.radius = unitDef.radarDistance
	elseif conf.class == SHIELD then
		conf.weaponDef = SPHERE_HEIGHTMOD
		conf.radius = weaponDef.shieldRadius
	else
		conf.weaponDef = weaponDef
		conf.radius = weaponDef.range
	end

	if not conf.lineWidth then
		conf.lineWidth = 1.0
	end
	conf.radius = tonumber(conf.radius)
	conf.color[4] = alphaValue
	if conf.colorInBuild then
		conf.colorInBuild[4] = alphaValue
	end
	local rangeInfo = WG.weapRanges[unitDef.id]
	if rangeInfo then
		conf.offY1 = rangeInfo.offY1
		if rangeInfo[2] and rangeInfo[2] ~= conf.radius then
			conf.radius2 = rangeInfo[2]
			conf.color2 = {0.7, 0.3, 0.0, alphaValue}
			conf.colorInBuild2 = conf.colorInBuild and {0.7, 0.3, 0.0, alphaValue} or nil
			conf.offY2 = rangeInfo.offY2 or 0
			conf.weaponDef2 = rangeInfo.weaponDef2
		end
	else
		conf.offY1 = 0
	end

	conf.unitDefID = unitDef.id
	unitConfig[unitDef.id] = conf
end

local unitDefIDRemap = {
	[UnitDefNames["staticmissilesilo"].id] = UnitDefNames["tacnuke"].id,
	[UnitDefNames["tacnuke"].id] = -1,
}

-- speedups
local gl = gl
local GL_LINE_STRIP         = GL.LINE_STRIP
local glBeginEnd            = gl.BeginEnd
local glCallList            = gl.CallList
local glColor               = gl.Color
local glCreateList          = gl.CreateList
local glDeleteList          = gl.DeleteList
local glLineWidth           = gl.LineWidth
local glVertex              = gl.Vertex
local spGetPositionLosState = Spring.GetPositionLosState
local spGetUnitDefID        = Spring.GetUnitDefID
local spGetUnitPosition     = Spring.GetUnitPosition
local spIsGUIHidden 		= Spring.IsGUIHidden

local CalcBallisticCircle = VFS.Include("LuaUI/Utilities/engine_range_circles.lua")

local RedoUnitList

-- globals

local spectating = Spring.GetSpectatingState()
local myPlayerID = Spring.GetLocalPlayerID()

local byDefID = setmetatable({}, {__index = function(self, k) local t = {} rawset(self, k, t) return t end})
local defenseRangeDrawList
local countDraw = 0
local relistID

-- Chili buttonry
local checkboxes = {}
local pics = {}
local global_command_button

-- EPIC options

options_path = 'Settings/Interface/Defence and Cloak Ranges'

local function OnOptChange(self)
	local cb = checkboxes[self.key]
	if cb then
		cb.checked = self.value
		cb.state.checked = self.value
		cb:Invalidate()
	end
	RedoUnitList()
end

options = {
	label = { type = 'label', name = 'Defence Ranges' },
	allyground = {
		name = 'Show Ally Ground Defence',
		type = 'bool',
		value = false,
	},
	allyair = {
		name = 'Show Ally Air Defence',
		type = 'bool',
		value = false,
	},
	allynuke = {
		name = 'Show Ally Nuke Defence',
		type = 'bool',
		value = true,
	},
	enemyground = {
		name = 'Show Enemy Ground Defence',
		type = 'bool',
		value = true,
	},
	enemyair = {
		name = 'Show Enemy Air Defence',
		type = 'bool',
		value = true,
	},
	enemynuke = {
		name = 'Show Enemy Nuke Defence',
		type = 'bool',
		value = true,
	},
	enemyshield = {
		name = 'Show Enemy Shields',
		type = 'bool',
		value = true,
	},
	enemyradar = {
		name = 'Show Enemy Radar Coverage',
		type = 'bool',
		value = false,
	},
	specground = {
		name = 'Show Ground Defence as Spectator',
		type = 'bool',
		value = false,
	},
	specair = {
		name = 'Show Air Defence as Spectator',
		type = 'bool',
		value = false,
	},
	specnuke = {
		name = 'Show Nuke Defence as Spectator',
		type = 'bool',
		value = true,
	},
}
for name, opt in pairs(options) do
	if name ~= 'label' then
		opt.OnChange = OnOptChange
	end
end

options.use_shader = {
	name = 'Use Ballistic Shader',
	type = 'bool',
	value = ballistic_shader,
	alwaysOnChange = true,
	OnChange = function(self)
		AddStaticRangeGL4 = WG.AddStaticRangeGL4
		RemoveStaticRangeGL4 = WG.RemoveStaticRangeGL4
		ballistic_shader = AddStaticRangeGL4 and self.value
		makeLists = not ballistic_shader
		Echo("AddStaticRangeGL4:", AddStaticRangeGL4, "ballistic_shader:", ballistic_shader)

		needRedraw = 0
		if not ballistic_shader then
			if AddStaticRangeGL4 then
				for unitID, conf in pairs(inGPU) do
					RemoveStaticRangeGL4(unitID, conf.radius)
					if conf.radius2 then
						RemoveStaticRangeGL4(unitID, conf.radius2)
					end
				end
			end
			inGPU = {}
		end
		for unitID, def in pairs(defences) do
			if def.drawList then
				gl.DeleteList(def.drawList)
				def.drawList = nil
			end
		end
	end,
	path = helk_path
}

options_order = {
	'label',
	'allyground',
	'allyair',
	'allynuke',
	'enemyground',
	'enemyair',
	'enemynuke',
	'enemyshield',
	'specground',
	'specair',
	'specnuke',
	'use_shader',
}

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local function BuildVertexList(verts)
	local count = #verts
	for i = 1, count do
		glVertex(verts[i])
	end
	glVertex(verts[1])
end

local function CreateDrawList(configData, inBuild, x, y, z)
	local color = inBuild and configData.colorInBuild or configData.color
	glLineWidth(configData.lineWidth)
	glColor(color)
	glBeginEnd(GL_LINE_STRIP, BuildVertexList, CalcBallisticCircle(x, y + configData.offY1, z, configData.radius, configData.weaponDef))
	if configData.radius2 then
		glColor(configData.color2)
		glBeginEnd(GL_LINE_STRIP, BuildVertexList, CalcBallisticCircle(x, y + configData.offY2, z, configData.radius2, configData.weaponDef2))
	end
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local defNeedingLosChecks = {}
local defNeedingBuildingChecks = {}

local function RemoveUnit(unitID)
	defNeedingLosChecks[unitID] = nil
	defNeedingBuildingChecks[unitID] = nil
	local def = defences[unitID]
	if not def then return end
	if def.drawList then
		glDeleteList(def.drawList)
	end
	if inGPU[unitID] then
		if RemoveStaticRangeGL4 then
			local conf = inGPU[unitID]
			RemoveStaticRangeGL4(unitID, conf.radius)
			if conf.radius2 then
				RemoveStaticRangeGL4(unitID, conf.radius2)
			end
		end
		inGPU[unitID] = nil
	end
	local defID = def.unitDefID
	defences[unitID] = nil
	byDefID[defID][unitID] = nil
	if not next(byDefID[defID]) then
		byDefID[defID] = nil
	end
end

local function UnitDetected(unitID, unitDefID, isAlly, alwaysUpdate)
	if not unitDefID then
		return
	end
	if unitDefIDRemap[unitDefID] then
		unitDefID = unitDefIDRemap[unitDefID]
		if unitDefID == -1 then
			return
		end
	end
	local conf = unitConfig[unitDefID]
	if not conf then
		return
	end
	local _,_,inBuild = Spring.GetUnitIsStunned(unitID)

	local def = defences[unitID]
	local inBuildChanged
	if def then
		inBuildChanged = inBuild ~= def.inBuild
		if not alwaysUpdate and not conf.colorInBuild or not inBuildChanged then
			return
		end
		RemoveUnit(unitID)
	end
	local x, y, z = spGetUnitPosition(unitID)
	def = {
		drawList = not ballistic_shader and glCreateList(CreateDrawList, conf, inBuild, x, y, z),
		x = x, y = y, z = z,
		inBuild = inBuild,
		isAlly = isAlly,
		unitDefID = unitDefID,
	}
	if ballistic_shader and (inBuildChanged or not inGPU[unitID]) then
		AddStaticRangeGL4(unitID, x, y + conf.offY1, z, conf.radius, conf.weaponDef, inBuild and conf.colorInBuild or conf.color, conf.lineWidth)
		if conf.radius2 then
			AddStaticRangeGL4(unitID, x, y + conf.offY2, z, conf.radius2, conf.weaponDef2, inBuild and conf.colorInBuild2 or conf.color2, conf.lineWidth)
		end
		inGPU[unitID] = conf
	end
	defences[unitID] = def
	byDefID[unitDefID][unitID] = def
	if (not isAlly) and inBuild and conf.colorInBuild then
		defNeedingBuildingChecks[unitID] = true
	end
	needRedraw = needRedraw or REDRAW_TIME
end

RedoUnitList = function()
	local options = options
	for _, def in pairs(unitConfig) do
		if def.class == GROUND then
			def.wantedAlly = options.allyground.value
			def.wantedEnemy = options.enemyground.value
			def.wantedSpec = options.specground.value
		elseif def.class == AIR then
			def.wantedAlly = options.allyair.value
			def.wantedEnemy = options.enemyair.value
			def.wantedSpec = options.specair.value
		elseif def.class == MIXED then
			def.wantedAlly = options.allyground.value or options.allyair.value
			def.wantedEnemy = options.enemyground.value or options.enemyair.value
			def.wantedSpec = options.specground.value or options.specair.value
		elseif def.class == ANTI then
			def.wantedAlly = options.allynuke.value
			def.wantedEnemy = options.enemynuke.value
			def.wantedSpec = options.specnuke.value
		elseif def.class == RADAR then
			def.wantedAlly = false
			def.wantedEnemy = options.enemyradar.value
			def.wantedSpec = false
		elseif def.class == SHIELD then
			def.wantedAlly = false
			def.wantedEnemy = options.enemyshield.value
			def.wantedSpec = false
		end
	end

	needRedraw = needRedraw or REDRAW_TIME
end

function widget:UnitFinished(unitID, unitDefID, unitTeam)
	UnitDetected(unitID, unitDefID, true)
end

function widget:UnitCreated(unitID, unitDefID, unitTeam)
	UnitDetected(unitID, unitDefID, true)
end

function widget:UnitGiven(unitID, unitDefID)
	widget:UnitDestroyed(unitID, unitDefID)
	widget:UnitCreated(unitID, unitDefID)
end

function widget:UnitTaken(unitID, unitDefID)
	widget:UnitDestroyed(unitID, unitDefID)
	widget:UnitCreated(unitID, unitDefID)
end

function widget:UnitDestroyed(unitID)
	local def = defences[unitID]
	if not def then
		return
	end

	RemoveUnit(unitID)
	needRedraw = needRedraw or REDRAW_TIME
end

function widget:UnitEnteredLos(unitID, unitTeam)
	local def = defences[unitID]
	if def then
		-- if this is defence we knew about, we don't need to poll the position for los anymore
		defNeedingLosChecks[unitID] = nil
	end
	UnitDetected(unitID, Spring.GetUnitDefID(unitID), false)
end

function widget:UnitLeftLos(unitID, unitTeam)
	local def = defences[unitID]
	if def then
		-- slow poll this defence's position to see if the position entered los, but the unit didn't, meaning it was destroyed out of los
		defNeedingLosChecks[unitID] = true
		-- we invoke UnitDetected on UnitEnteredLos anyway, and if it is still incomplete then, it'll be re-added to defNeedingBuildingChecks
		defNeedingBuildingChecks[unitID] = nil
	end
end


local redrawCall = 0
local function RedrawDrawRanges(viaShader)
	countDraw = 0
	redrawCall = redrawCall + 1
	if viaShader then
		local toDraw = {}
		for defID, units in pairs(byDefID) do
			local conf = unitConfig[defID]
			if not spectating or conf.wantedSpec then
				for unitID, def in pairs(units) do
					local loaded = inGPU[unitID]
					if spectating or (def.isAlly and conf.wantedAlly) or (not def.isAlly and conf.wantedEnemy)
					then
						toDraw[unitID] = true
						if not loaded then
							local x, y, z = spGetUnitPosition(unitID)
							AddStaticRangeGL4(unitID, x, y + conf.offY1, z, conf.radius, conf.weaponDef, def.inBuild and conf.colorInBuild or conf.color, conf.lineWidth)
							inGPU[unitID] = conf
							if conf.radius2 then
								AddStaticRangeGL4(unitID, x, y + conf.offY2, z, conf.radius2, conf.weaponDef2, def.inBuild and conf.colorInBuild2 or conf.color2, conf.lineWidth)
							end
						end
					end
				end
			end
		end
		for unitID, conf in pairs(inGPU) do
			if not toDraw[unitID] then
				RemoveStaticRangeGL4(unitID, conf.radius)
				if conf.radius2 then
					RemoveStaticRangeGL4(unitID, conf.radius2)
				end
				inGPU[unitID] = nil
			end
		end

	else
		for unitID, def in pairs(defences) do
			local conf = unitConfig[def.unitDefID]
			if spectating and conf.wantedSpec
				or not spectating and ((def.isAlly and conf.wantedAlly) or (not def.isAlly and conf.wantedEnemy))
			then
				countDraw = countDraw + 1
				if def.drawList then
					glCallList(def.drawList)
				end
			end
		end
	end
end

local function Relist()
	for unitID, def in pairs(defences) do
		if def.drawList then
			glDeleteList(def.drawList)
			def.drawList = nil
		end
		local configData = unitConfig[def.unitDefID]
		if spectating and configData.wantedSpec
			or not spectating and ((def.isAlly and configData.wantedAlly) or (not def.isAlly and configData.wantedEnemy))
		then
			def.drawList = glCreateList(CreateDrawList, unitConfig[def.unitDefID], def.inBuild, def.x, def.y, def.z)
		end
	end
end

local function SetupChiliStuff()
	local Chili = WG.Chili
	local Window = Chili.Window
	local Image = Chili.Image
	local Checkbox = Chili.Checkbox

	local mainWindow = Window:New{
		classname = "main_window_small_tall",
		name      = 'DefenseRangesWindow',
		x         =  50,
		y         = 150,
		width     = 130,
		height    = 168,
		padding = {12, 12, 12, 12},
		dockable  = true,
		dockableSavePositionOnly = true,
		draggable = true,
		resizable = false,
		tweakResizable = false,
		parent = WG.Chili.Screen0,
	}

	pics.ground = Image:New { x = 0, y = 24*1, file = 'LuaUI/Images/defense_ranges/ground.png' }
	pics.air    = Image:New { x = 0, y = 24*2, file = 'LuaUI/Images/defense_ranges/air.png'    }
	pics.nuke   = Image:New { x = 0, y = 24*3, file = 'LuaUI/Images/defense_ranges/nuke.png'   }
	pics.shield = Image:New { x = 0, y = 24*4, file = 'LuaUI/Images/defense_ranges/shield.png' }
	pics.radar  = Image:New { x = 0, y = 24*5, file = 'LuaUI/Images/defense_ranges/radar.png'  }

	pics.ally  = Image:New { x = 24*1, y = 0, file = 'LuaUI/Images/defense_ranges/defense_ally.png'  }
	pics.enemy = Image:New { x = 24*2, y = 0, file = 'LuaUI/Images/defense_ranges/defense_enemy.png' }
	pics.spec  = Image:New { x = 24*3, y = 0, file = 'LuaUI/Images/dynamic_comm_menu/eye.png'        }

	for key, pic in pairs(pics) do
		pic.width = 24
		pic.height = 24
		mainWindow:AddChild(pic)
	end

	checkboxes.allyground  = Checkbox:New { x = 26, y = 28, noFont = true}
	checkboxes.enemyground = Checkbox:New { x = 50, y = 28, noFont = true}
	checkboxes.specground  = Checkbox:New { x = 74, y = 28, noFont = true}
	checkboxes.allyair     = Checkbox:New { x = 26, y = 52, noFont = true}
	checkboxes.enemyair    = Checkbox:New { x = 50, y = 52, noFont = true}
	checkboxes.specair     = Checkbox:New { x = 74, y = 52, noFont = true}
	checkboxes.allynuke    = Checkbox:New { x = 26, y = 76, noFont = true}
	checkboxes.enemynuke   = Checkbox:New { x = 50, y = 76, noFont = true}
	checkboxes.specnuke    = Checkbox:New { x = 74, y = 76, noFont = true}
	-- no allyshield
	checkboxes.enemyshield = Checkbox:New { x = 50, y = 100, noFont = true}
	-- no specshield
	-- no allyradar
	checkboxes.enemyradar  = Checkbox:New { x = 50, y = 124, noFont = true}
	-- no specradar

	local function OnCheckboxChangeFunc(self)
		-- called *before* the 'checked' value is swapped, hence negation everywhere
		local opt = options[self.key]
		local er = opt.epic_reference
		if er then
			er.checked = not self.checked
			er.state.checked = not self.checked
			er:Invalidate()
		end
		opt.value = not self.checked
		RedoUnitList()
	end
	local OnCheckboxChange = { OnCheckboxChangeFunc }

	for key, checkbox in pairs(checkboxes) do
		local opt = options[key]
		checkbox.width = 16
		checkbox.key = key
		checkbox.checked = opt.value
		checkbox.state.checked = checkbox.checked
		checkbox.tooltip = opt.name
		checkbox.caption = ""
		checkbox.OnChange = OnCheckboxChange
		checkbox:Invalidate()
		mainWindow:AddChild(checkbox)
	end

	mainWindow:SetVisibility(false)

	local GCB = WG.GlobalCommandBar
	if GCB then
		local function ToggleWindow()
			if mainWindow then
				mainWindow:SetVisibility(not mainWindow.visible)
			end
		end
		if WG.global_button_defenses_ranges then
			global_command_button = WG.global_button_defenses_ranges
			global_command_button.OnClick = {ToggleWindow}
			global_command_button:Show()
		else
			global_command_button = GCB.AddCommand("LuaUI/Images/defense_ranges/defense_colors.png", "Defence Ranges", ToggleWindow)
			WG.global_button_defenses_ranges = global_command_button
		end
	end
end

local function DoFullUnitReload()
	for unitID,def in pairs(defences) do
		RemoveUnit(unitID)
	end
	local myAllyTeam = Spring.GetMyAllyTeamID()
	local units = Spring.GetAllUnits()
	for i = 1, #units do
		local unitID = units[i]
		local unitAllyTeam = Spring.GetUnitAllyTeam(unitID)
		UnitDetected(unitID, Spring.GetUnitDefID(unitID), unitAllyTeam == myAllyTeam, true)
	end
end


local function Init()
	widget:PlayerChanged(Spring.GetMyPlayerID())
	SetupChiliStuff()

	RedoUnitList()

	DoFullUnitReload()
	initialized = true
end



local time = 0
function widget:Update(dt)
	if not initialized then
		Init()
	end
	time = time + dt
	if needRedraw then
		needRedraw = needRedraw - dt
		if needRedraw < 0 then
			if not ballistic_shader then
				if makeLists then
					Relist()
					makeLists = false
				end
				if defenseRangeDrawList then
					glDeleteList(defenseRangeDrawList)
					defenseRangeDrawList = nil
				end
				defenseRangeDrawList = glCreateList(RedrawDrawRanges)
			else
				RedrawDrawRanges(true)
			end
			needRedraw = false
		end
	end
end

function widget:GameFrame(n)
	if countDraw > 0 then -- in case ground has moved
		local def
		relistID, def = next(defences, relistID)
		while def and not def.drawList do relistID, def = next(defences, relistID) end
		if def then
			glDeleteList(def.drawList)
			def.drawList = glCreateList(CreateDrawList, unitConfig[def.unitDefID], def.inBuild, def.x, def.y, def.z)
		end
	end
	if (n % 30) ~= 0 then
		return
	end

	for unitID in pairs(defNeedingBuildingChecks) do
		local unitDefID = spGetUnitDefID(unitID)
		if unitDefID then
			UnitDetected(unitID, unitDefID, false)
		end
	end

	for unitID in pairs(defNeedingLosChecks) do -- TODO: rarely updated but constantly iterated, consider IndexableArray
		if not spGetUnitDefID(unitID) then
			local def = defences[unitID]
			local _, inLos = spGetPositionLosState(def.x, def.y, def.z)
			if inLos then
				RemoveUnit(unitID)
				needRedraw = needRedraw or REDRAW_TIME
			end
		end
	end
end

local myTeam = Spring.GetMyTeamID()
local fullView = false
function widget:PlayerChanged(playerID)
	if myPlayerID ~= playerID then
		return
	end

	local newMyTeam = Spring.GetMyTeamID()
	local newSpectating, newFullView = Spring.GetSpectatingState()
	-- we can avoid a lot of expensive recalulation if we're only moving from spectating one team under fullview to another
	if fullView ~= newFullView or (not fullView and myTeam ~= newMyTeam) then
		if fullView then
			widgetHandler:RemoveCallIn('GameFrame')
			-- we now know everything, but callins for entering radar/los won't trigger in this transition.
		else
			widgetHandler:UpdateCallIn('GameFrame')
			-- we don't know everything anymore, and callins for leaving radar/los won't trigger in this transition.
		end
		-- callins for units entering radar/los won't trigger during team/spectator change
		-- so we could miss incomplete or completed units suddenly appearing in los,
		-- or fail to mark units suddenly leaving los/radar for loschecks.
		DoFullUnitReload()
		fullView = newFullView
	end
	myTeam = newMyTeam
	if spectating ~= newSpectating then
		spectating = newSpectating
		needRedraw = needRedraw or REDRAW_TIME
	end
end

function widget:DrawWorldPreUnit()
	if spIsGUIHidden() then
		return
	end
	gl.DepthTest(false)
	gl.Blending(GL.SRC_ALPHA, GL.ONE_MINUS_SRC_ALPHA)
	local calllist = false
	if not ballistic_shader then
		if defenseRangeDrawList then
			-- glCallList(defenseRangeDrawList)
			calllist = true
		end
	end
	gl.DepthTest(true)
	glColor(1, 1, 1, 1)
	glLineWidth(1.0)
end

function WidgetInitNotify(w, name, loading)
	if name:find('Range') then
		local _AddStaticRangeGL4 = WG.AddStaticRangeGL4
		if _AddStaticRangeGL4 ~= AddStaticRangeGL4 then
			options.use_shader:OnChange()
		end
	end
end

WidgetRemoveNotify = WidgetInitNotify

function widget:Shutdown()
	for unitID,def in pairs(defences) do
		if def.drawList then
			glDeleteList(def.drawList)
		end
	end
	if RemoveStaticRangeGL4 then
		for unitID, conf in pairs(inGPU) do
			RemoveStaticRangeGL4(unitID, conf.radius)
			if conf.radius2 then
				RemoveStaticRangeGL4(unitID, conf.radius2)
			end
		end
		inGPU = {}
	end
	if defenseRangeDrawList then
		glDeleteList(defenseRangeDrawList)
	end
	if global_command_button then
		global_command_button:SetVisibility(false)
	end
end

f.DebugWidget(widget)