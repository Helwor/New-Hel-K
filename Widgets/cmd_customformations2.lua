do -- Hel-K: stand down on games without the files this widget needs
	local gameCheck = VFS.Include("LuaUI/Widgets/Include/helk_core/game_check.lua", nil, VFS.RAW_FIRST)
	local skip = gameCheck and gameCheck.Widget("LuaUI/Widgets/cmd_customformations2.lua", gameCheck.ZK)
	if skip then return unpack(skip, 1, skip.n) end
end

function widget:GetInfo()
	return {
		name      = "CustomFormations2",
		desc      = "Dragged commands follow the wobbly line instead of treating it as a line segment",
		author    = "Niobium, modified by Skasi", -- Based on 'Custom Formations' by jK and gunblob
		version   = "v3.4", -- With modified dot drawing from v4.3
		date      = "Mar, 2010",
		license   = "GNU GPL, v2 or later",
		layer     = 1000000,
		enabled   = true,
		handler   = true,
	}
end

local Echo = Spring.Echo 
VFS.Include("LuaRules/Configs/customcmds.h.lua")

local opt = {
	singleSlowCtrl = true,
	reorderGroups = true,
	singlePointTolerance = 10,
	shiftAttackTrailShootToward = false,
	altShootOnce = true,
	forceAlg = 'disabled',
	savePackets = false,
	batchSize = 50,
	useOrderArrayToUnitArray = true,
}
local order = {
	'singleSlowCtrl',
	'reorderGroups',
	'singlePointTolerance',
	'shiftAttackTrailShootToward',
	'altShootOnce',
	'forceAlg',
	'savePackets',
	'batchSize',
	'useOrderArrayToUnitArray',
}

local GetMiniMapFlipped = Spring.Utilities.IsMinimapFlipped

local formationRank = {}
local defaultRank = {}


local formationRankCmdDesc = {
	id      = CMD_FORMATION_RANK,
	type    = CMDTYPE.ICON_MODE,
	name    = 'formation Rank',
	action  = 'formation_rank',
	tooltip = 'Formation rank: units of lower rank line up in front of units of higher rank.',
	params  = {0, 'Lowest', 'Low', 'Medium', 'High'}
}

--------------------------------------------------------------------------------
-- Epic Menu Options
--------------------------------------------------------------------------------
local overrideCmdSingleUnit = {
	[CMD.GUARD] = true,
}
local helKPath = 'Hel-K/' .. widget:GetInfo().name
options_path = 'Settings/Interface/Line Formations'
options_order = { 'spreadtypes','ignorespreadsize', 'rank_gap', 'drawmode_v2',
	 'linewidth', 'dotsize', 'overrideGuard','RMBLineFormation',
 }
 for i, name in ipairs(order) do
	for optname in pairs(opt) do
		if name == optname then
			table.insert(options_order, optname)
		end
	end
end
options = {
	spreadtypes = {
		name = "Evenly spread unit types along lines",
		type = 'radioButton',
		value = 'move',
		items={
			{key='never', name='Disabled', desc='Units spread themselves along the line minimising order distance without any regard for unit type clumping.'},
			{key='move', name='For movement orders', desc='As below, excluding commands that do not cause units to walk to the line (such as Force Fire).'},
			{key='all', name='For all orders', desc='Units of the same type recieve orders spread evenly along the line. Order distance is still minimised within each type.'},
		},
	},
	ignorespreadsize = {
		name = 'Merge spread group size',
		desc = "Groups of unit types of this size and smaller are merged into the largest group when spreading unit types evenly along the line.",
		type = 'number',
		value = 1,
		min = 0, max = 50, step=1,
	},
	rank_gap = {
		name = 'Formation rank spacing',
		desc = "The gap between front and back formations. All units start at the same formation rank by default. Enable Formation Rank in Settings/Interface/Commands or edit Formation Rank in Settings/Unit Behaviour/Default States.",
		type = 'number',
		value = 100,
		min = 20, max = 250, step=5,
	},
	drawmode_v2 = {
		name = 'Draw mode',
		-- desc is not supported here :(
		-- desc = 'Change the formation display. Formations are drawn by moving the mouse while the mouse button is pressed. Supported commands are Move, Fight, Patrol, Manual attacks, Jump and with the ALT key held down Attack, Set target and Unload.'
		-- (new) players might not even know about custom formations, so ultimately this should probably be displayed above these options
		type = 'radioButton',
		value = 'both',
		items={
			{key='lines', name='Lines only', desc='Draw stippled lines along the drawn formation'},
			{key='dots', name='Dots only', desc='Draw dots at command locations'},
			{key='both', name='Draw both', desc='Draw lines and dots'},
		},
		noHotkey = true,
	},

	linewidth = {
		name = 'Width of lines',
		type = 'number',
		value = 2,
		min = 1, max = 2, step=1,
		-- For some reason drawing lines fails for numbers higher than 2.
	},

	dotsize = {
		name = 'Size of dots',
		type = 'number',
		value = 1,
		min = 0.5, max = 2, step=0.1,
	},
	overrideGuard = {
		name = "Override Guard on single unit",
		desc = "When enabled, dragging a short line on a unit will give move commands rather than a guard command.",
		type = "bool",
		value = true,
		path = 'Settings/Interface/Commands',
		OnChange = function (self)
			if self.value then
				overrideCmdSingleUnit = {
					[CMD.GUARD] = true,
				}
			else
				overrideCmdSingleUnit = {}
			end
		end,
	},
	RMBLineFormation = {
		name = "RMB can issue line formation",
		desc = "When enabled you can also issue the line formation command with dragging rmb, clicking rmb without moving still cancels.",
		type = "bool",
		value = false,
		path = 'Settings/Interface/Commands',
	},
}
options.reorderGroups = {
	type = 'bool',
	name = 'Reorder spread groups',
	desc = 'Reorder groups by closest unit of each group to the first node (avoiding cross walk in small number, if possible)',
	value = opt.reorderGroups,
	OnChange = function(self)
		opt.reorderGroups = self.value
	end,
	path = helKPath,

}

options.singlePointTolerance = {
	name = "Mouse Leeway",
	desc = "How sensible it is to distinguish between line formation and single point",
	type = "number",
	min = 1, max = 30, step = 1,
	value = opt.singlePointTolerance,
	OnChange = function(self)
		opt.singlePointTolerance = self.value
	end,
	path = helKPath,
}
-- local BOMBER_SHOOT_ONCE = false
-- local WIDOW_SHOOT_ONCE = false

options.shiftAttackTrailShootToward = {
	name = "Shift + Attack Trail => Shoot Toward",
	type = "bool",
	value = opt.shiftAttackTrailShootToward,
	OnChange = function(self)
		opt.shiftAttackTrailShootToward = self.value
	end,
	path = helKPath,
}

options.altShootOnce = {
	name = "Attack trail => Shoot Once",
	type = "bool",
	value = opt.altShootOnce,
	OnChange = function(self)
		opt.altShootOnce = self.value
	end,
	path = helKPath,
}

options.singleSlowCtrl = {
	name = "Ctrl slow single selected unit",
	type = "bool",
	value = opt.singleSlowCtrl,
	OnChange = function(self)
		opt.singleSlowCtrl = self.value
	end,
	path = helKPath,

}
options.forceAlg = {
	name = 'Force Algorythm',
	desc = 'Hungarian method is used by default unless the work takes too long, this option is for testing with a fixed desired algorythm',
	type = 'radioButton',
	value = 'disabled',
	items = {
		{key = 'disabled', name = 'Disabled'},
		{key = 'hungarian', name = 'Hungarian'},
		{key = 'noX', name = 'No X'},
	},
	OnChange = function(self)
		opt.forceAlg = self.value
	end,
	path = helKPath,
	dev = true,

}


options.savePackets = {
	name = 'Bandwidth savings',
	desc = 'use a more compacted way to order units moves',
	type = 'bool',
	value = opt.savePackets,
	OnChange = function(self)
		opt[self.key] = self.value
	end,
	path = helKPath,
	children = {'batchSize', 'useOrderArrayToUnitArray'},
}

options.batchSize = {
	name = 'Order Batch Size',
	desc = 'if Bandwidth savings is enabled, order units per small batch this size',
	type = 'number',
	value = opt.batchSize,
	min = 5, step = 5, max = 300,
	OnChange = function(self)
		opt[self.key] = self.value
	end,
	path = helKPath,
	parents = {'savePackets'},
}
options.useOrderArrayToUnitArray = {
	name = 'Use OrderArrayToUnitArray',
	desc = 'use a more compacted way to order units moves',
	type = 'bool',
	value = opt.useOrderArrayToUnitArray,
	OnChange = function(self)
		opt[self.key] = self.value
	end,
	path = helKPath,
	parents = {'savePackets'},
}

-- options.bomber_shootOnce = {
-- 	name = "Bomber shoot once at ground",
-- 	type = "bool",
-- 	value = BOMBER_SHOOT_ONCE,
-- 	OnChange = function(self)
-- 		BOMBER_SHOOT_ONCE = self.value
-- 	end,
-- 	path = helKPath,
-- }

-- options.widow_shootOnce = {
-- 	name = "Widow shoot once",
-- 	type = "bool",
-- 	value = WIDOW_SHOOT_ONCE,
-- 	OnChange = function(self)
-- 		WIDOW_SHOOT_ONCE = self.value
-- 	end,
-- 	path = helKPath,
-- }





local CMD_MANUALFIRE = CMD.MANUALFIRE
--------------------------------------------------------------------------------
-- User Configurable Constants
--------------------------------------------------------------------------------
-- Minimum spacing between commands (Squared) when drawing a path for a single unit, must be >16*16 (Or orders overlap and cancel)
local minPathSpacingSqDefault = 50 * 50
local spacingByCmd = {
	[CMD_MANUALFIRE] = 25*25,
	[CMD_AIR_MANUALFIRE] = 25*25,
}

-- Minimum line length to cause formation move instead of single-click-style order
local minFormationLength = 20
local clickTime = os.clock()
-- How long should algorithms take. (~0.1 gives visible stutter, default: 0.05)
local maxHngTime = 0.05 -- Desired maximum time for hungarian algorithm
local maxNoXTime = 0.05 -- Strict maximum time for backup algorithm

local defaultHungarianUnits = 20 -- Need a baseline to start from when no config data saved
local minHungarianUnits     = 10 -- If we kept reducing maxUnits it can get to a point where it can never increase, so we enforce minimums on the algorithms.
local unitIncreaseThresh    = 0.85 -- We only increase maxUnits if the units are great enough for time to be meaningful

local SMALL_FORMATION_THRESHOLD = 8 -- For guard override.

-- Alpha loss per second after releasing mouse
local lineFadeRate = 2.0

local selectionChanged = true



-- What commands are eligible for custom formations
local formationCmds = {
	[CMD.MOVE] = true,
	[CMD_RAW_MOVE] = true,
	[CMD.FIGHT] = true,
	[CMD.ATTACK] = true,
	[CMD_MANUALFIRE] = true,
	[CMD_AIR_MANUALFIRE] = true,
	[CMD.PATROL] = true,
	[CMD.UNLOAD_UNIT] = true,
	[CMD_JUMP] = true, -- jump
	[CMD_PLACE_BEACON] = true, -- teleport beacon
	[CMD_UNIT_SET_TARGET] = true, -- settarget
	[CMD_UNIT_SET_TARGET_CIRCLE] = true, -- settarget
}

-- Commands that tell units to move to a point
local movementCmds = {
	[CMD.MOVE] = true,
	[CMD_RAW_MOVE] = true,
	[CMD.FIGHT] = true,
	[CMD.PATROL] = true,
	[CMD.UNLOAD_UNIT] = true,
	[CMD_JUMP] = true, -- jump
	[CMD_PLACE_BEACON] = true, -- teleport beacon
}

-- What commands require alt to be held (Must also appear in formationCmds)
local requiresAlt = {
	[CMD.ATTACK] = true,
	[CMD_MANUALFIRE] = true,
	[CMD_AIR_MANUALFIRE] = true,
	[CMD.UNLOAD_UNIT] = true,
	[CMD_UNIT_SET_TARGET] = true, -- settarget
	[CMD_UNIT_SET_TARGET_CIRCLE] = true, -- settarget
	-- [CMD_JUMP] = true,
}

local noPathable = { -- dont make a path for those command when there is only one unit selected
	[CMD_JUMP] = true,
	-- [CMD.ATTACK] = true,
	-- [CMD_MANUALFIRE] = true,
	[CMD.UNLOAD_UNIT] = true,
}
local cancelNoPathable = { -- cancel totally when noPathable
	[CMD_JUMP] = true,
}
-- Context-based default commands that can be overridden (i.e. guard when mouseover unit)
-- If the mouse remains on the same target for both Press/Release then the formation is ignored and original command is issued.
-- Normal logic will follow after override, i.e. must be a formationCmd to get formation, alt must be held if requiresAlt, etc.
local overrideCmds = {
	[CMD.GUARD] = CMD_RAW_MOVE,
	[CMD_WAIT_AT_BEACON] = CMD_RAW_MOVE,
}

-- What commands are issued at a position or unit/feature ID (Only used by GetUnitPosition)
local positionCmds  =  {
	[CMD.MOVE] = true,        [CMD_RAW_MOVE] = true,    [CMD_RAW_BUILD] = true,  [CMD.ATTACK] = true,     [CMD.RECLAIM] = true,      [CMD.RESTORE] = true,
	[CMD.PATROL] = true,      [CMD.CAPTURE] = true,     [CMD.FIGHT] = true,      [CMD_MANUALFIRE] = true, [CMD_JUMP] = true,         [CMD.RESURRECT] = true,
	[CMD.UNLOAD_UNIT] = true, [CMD.UNLOAD_UNITS] = true,[CMD.LOAD_UNITS] = true, [CMD.GUARD] = true,      [CMD.AREA_ATTACK]  =  true,
	[CMD_AIR_MANUALFIRE] = true,

}

local acquiredTarget


-- from -SelectionAPI.lua
local selectionDefID
local mySelection
local commandMap
local hasImmobile = false
local hasWidow = false
local hasPuppy = false
local hasLobster = false
local hasImpaler = false
local hasBomber = false
local throughWater
-- from -HasViewChanged.lua
local Units
local orderTable = {}
local ownNotify = false
--
local auto_table_mt = {
	__index = function(self, key)
		local t = {}
		rawset(self, key, t)
		return t
	end
}

--------------------------------------------------------------------------------
-- Globals
--------------------------------------------------------------------------------
local maxHungarianUnits = defaultHungarianUnits -- Also set when loading config
local TrailHandler = { -- Formation nodes API
	trails = {},
	drawing = 0
}
function TrailHandler:AddRawPos(pos) end -- Add raw pos, update self array and self.dists
function TrailHandler:GetInterpNodes(number, offset, subIndex) end -- get interpolated nodes from raw poses, given number or nodes to place, update self.interpNodes array
function TrailHandler:MatchUnitsToNodes(units, subnodes, arePositions, x, z, meta, shift, insertPositions) end -- units array or positions array, use self.interpolated or subnodes, when subnodes is given, self.order is not cleared, to get orders {unitID or posIndex, nodeIndex}, additional x, z, shift, meta to shift when needed to have order position instead of unit position (insert and shift inset), insertPositions is a given empty table to be filled by insertPos in case of shift + meta
-- used internally
function TrailHandler:DrawFormationLines(vertFunction, lineStipple) end
function TrailHandler:DrawFormationDots(zoomY, nodes) end -- give cam Distance from gound, use self.interpolated or specified nodes
function TrailHandler:MatchCF2UnitsToNodes(x, z, meta, shift, insertPositions) end -- insertPositions is a given empty table to be filled by insertPos in case of shift + meta
-----
function TrailHandler:Process(pos, units, arePositions) -- for simple and easy trail making TrailHandler:Process(newRawpos, units, arePositions)
	if self:AddRawPos(pos) then
		if self[2] then
			self:GetInterpNodes(#units, arePositions)
			self:MatchUnitsToNodes(units, false, arePositions)
			self:StartDrawing()
		end
	end
end

function TrailHandler:New(key)
	local nodes = self.trails[key]
	if nodes then
		nodes:Clear()
	else
		nodes = {
			dists = {}, -- distance from node 1 to node i
			interpolated = {},
			subInterpolated = setmetatable({}, auto_table_mt),
			order = {},
			drawing = false,
			fadeout = false,
			cmd = false,
			alpha = 1,
			lastNodeScreenTravel = 0, -- Measure of distance mouse has moved, used to unjag lines drawn in minimap
			totalScreenTravel = 0,
			lineLength = 0,
			update = false,
		}
		self.trails[key] = nodes
	end
	setmetatable(nodes, {__index = TrailHandler})
	return nodes
end
function TrailHandler:StartDrawing()
	if not self.drawing then
		self.drawing = true
		TrailHandler.drawing = TrailHandler.drawing + 1
		if TrailHandler.drawing > 0 then
			widgetHandler:UpdateWidgetCallIn("DrawInMiniMap", self)
			widgetHandler:UpdateWidgetCallIn("DrawWorld", self)
		end
	end
end
function TrailHandler:StopDrawing()
	if self.drawing then
		self.drawing = false
		TrailHandler.drawing = TrailHandler.drawing - 1
		if TrailHandler.drawing <= 0 then
			widgetHandler:RemoveWidgetCallIn("DrawInMiniMap", self)
			widgetHandler:RemoveWidgetCallIn("DrawWorld", self)
		end
	end
end

function TrailHandler:Clear()
	if self == TrailHandler then
		for k, nodes in pairs(self.trails) do
			nodes:Clear()
		end
	else
		self:StopDrawing()
		self.fadeout = false
		self.cmd = false
		self.alpha = 1
		self.lastNodeScreenTravel = 0
		self.totalScreenTravel = 0
		self.lineLength = 0
		self.update = false
		for i in ipairs(self) do
			self[i] = nil
		end
		local dists = self.dists
		for i in ipairs(dists) do
			dists[i] = nil
		end
		local interpolated = self.interpolated
		for i in ipairs(interpolated) do
			interpolated[i] = nil
		end
		local subInterpolated = self.subInterpolated
		for i in pairs(subInterpolated) do
			subInterpolated[i] = nil
		end
		local order = self.order
		for i in pairs(order) do
			order[i] = nil
		end
	end
end

local cf2Nodes = TrailHandler:New('cf2')



local pathCandidate = false -- True if we should start a path on mouse move
local draggingPath = false -- True if we are dragging a path for unit(s) to follow
local singlePoint = false
local lastPathPos = nil -- The last point added to the path, used for min-distance check

local overriddenCmd = nil -- The command we ignored in favor of move
local overriddenTarget = nil -- The target (for params) we ignored

local tweakedCmd = false
local usingCmd = nil -- The command to execute across the line
local usingRMB = false -- If the command is the default it uses right click, otherwise it is active and uses left click
local usingContextCommand = false -- Whether the command is a right-click context command.
local inMinimap = false -- Is the line being drawn in the minimap
local endShift = false -- True to reset command when shift is released
local endAlt = false
local MiniMapFullProxy = (Spring.GetConfigInt("MiniMapFullProxy", 0) == 1)



--------------------------------------------------------------------------------
-- Speedups
--------------------------------------------------------------------------------
local GL_LINE_STRIP = GL.LINE_STRIP
local glVertex = gl.Vertex
local glLineStipple = gl.LineStipple
local glLineWidth = gl.LineWidth
local glColor = gl.Color
local glBeginEnd = gl.BeginEnd
local glPushMatrix = gl.PushMatrix
local glPopMatrix = gl.PopMatrix
local glScale = gl.Scale
local glTranslate = gl.Translate
local glLoadIdentity = gl.LoadIdentity

local spGetActiveCommand = Spring.GetActiveCommand
local spSetActiveCommand = Spring.SetActiveCommand
local spGetDefaultCommand = Spring.GetDefaultCommand
local spFindUnitCmdDesc = Spring.FindUnitCmdDesc
local spGetSelectedUnitsSorted = Spring.GetSelectedUnitsSorted
local spGetModKeyState = Spring.GetModKeyState
local spGetInvertQueueKey = Spring.GetInvertQueueKey
local spIsAboveMiniMap = Spring.IsAboveMiniMap
local spGetSelectedUnitsCount = Spring.GetSelectedUnitsCount
local spGetSelectedUnits = Spring.GetSelectedUnits
local spGetUnitDefID = Spring.GetUnitDefID
local spGiveOrder = Spring.GiveOrder
local spGetUnitIsTransporting = Spring.GetUnitIsTransporting
local spGetUnitCommands = Spring.GetUnitCommands
local spGetUnitPosition = Spring.GetUnitPosition
local spGetGroundHeight = Spring.GetGroundHeight
local spGetFeaturePosition = Spring.GetFeaturePosition
local spGiveOrderToUnit = Spring.GiveOrderToUnit
local spGetUnitHeight = Spring.GetUnitHeight
local spGetCameraPosition = Spring.GetCameraPosition
local spGetViewGeometry = Spring.GetViewGeometry
local spTraceScreenRay = Spring.TraceScreenRay
local spGiveOrderArrayToUnitArray = Spring.GiveOrderArrayToUnitArray

local spGetMyTeamID	= Spring.GetMyTeamID
local spAreTeamsAllied = Spring.AreTeamsAllied
local spIsUnitAllied = Spring.IsUnitAllied
local spGetUnitTeam	= Spring.GetUnitTeam

local table_new = table.new

local mapSizeX, mapSizeZ = Game.mapSizeX, Game.mapSizeZ
local maxUnits = Game.maxUnits

local osclock 	= os.clock
local tsort 	= table.sort
local floor 	= math.floor
local ceil 		= math.ceil
local sqrt 		= math.sqrt
local sin 		= math.sin
local cos 		= math.cos
local max 		= math.max
local huge 		= math.huge
local pi2 		= 2*math.pi
local halfpi	= math.pi/2
local diag      = math.diag
local atan2    = math.atan2

local CMD_INSERT 		= CMD.INSERT
local CMD_MOVE 			= CMD.MOVE
local CMD_ATTACK 		= CMD.ATTACK
local CMD_UNLOADUNIT 	= CMD.UNLOAD_UNIT
local CMD_UNLOADUNITS 	= CMD.UNLOAD_UNITS
local CMD_OPT_ALT 		= CMD.OPT_ALT
local CMD_OPT_CTRL 		= CMD.OPT_CTRL
local CMD_OPT_META 		= CMD.OPT_META
local CMD_OPT_SHIFT 	= CMD.OPT_SHIFT
local CMD_OPT_RIGHT 	= CMD.OPT_RIGHT

local CMD_SET_WANTED_MAX_SPEED 		= CMD.SET_WANTED_MAX_SPEED
local REMOVED_SET_WANTED_MAX_SPEED 	= not CMD.SET_WANTED_MAX_SPEED

local keyShift = 304
local keyAlt = 308
local filledCircleOutFading = {} --Table of display lists keyed by cmdID

local myPlayerID = Spring.GetMyPlayerID()
local myTeamID = spGetMyTeamID()

--------------------------------------------------------------------------------
-- Helper Functions
--------------------------------------------------------------------------------


local function copy(t)
	local c = {}
	for i, v in ipairs(t) do
		c[i] = v
	end
	return c
end

local function clear(t)
	for k in pairs(t) do
		t[k] = nil
	end
end

local function CulledTraceScreenRay(mx, my, coords, minimap, throughWater)
	local targetType, params = spTraceScreenRay(mx, my, coords, minimap,nil,throughWater)
	if targetType == "ground" then
		params[4], params[5], params[6] = nil, nil, nil
		return targetType, params
	end
	return targetType, params
end

local function GetModKeys()
	local alt, ctrl, meta, shift = spGetModKeyState()
	if spGetInvertQueueKey() then -- Shift inversion
		shift = not shift
	end
	return alt, ctrl, meta, shift
end




local function SetColor(cmdID, alpha)
	if     cmdID == CMD_MOVE or cmdID == CMD_RAW_MOVE then glColor(0.5, 1.0, 0.5, alpha) -- Green
	elseif cmdID == CMD_ATTACK                 then glColor(1.0, 0.2, 0.2, alpha) -- Red
	elseif cmdID == CMD_MANUALFIRE             then glColor(1.0, 1.0, 1.0, alpha) -- White
	elseif cmdID == CMD_JUMP                   then glColor(0.2, 1.0, 0.2, alpha) -- Deeper Green
	elseif cmdID == CMD_AIR_MANUALFIRE         then glColor(1.0, 1.0, 1.0, alpha) -- White
	elseif cmdID == CMD_UNLOADUNIT             then glColor(1.0, 1.0, 0.0, alpha) -- Yellow
	elseif cmdID == CMD_UNIT_SET_TARGET        then glColor(1.0, 0.75, 0.0, alpha) -- Orange
	elseif cmdID == CMD_UNIT_SET_TARGET_CIRCLE then glColor(1.0, 0.75, 0.0, alpha) -- Orange
	else                                            glColor(0.5, 0.5, 1.0, alpha) -- Blue
	end
end

local function CanUnitExecute(uID, cmdID, cheating)

	if cmdID == CMD_UNLOADUNIT then
		local transporting = spGetUnitIsTransporting(uID)
		return (transporting and transporting[1])
	end
	if cheating and not spIsUnitAllied(uID) or spFindUnitCmdDesc(uID, cmdID) then
		return true
	end
end

local function GetExecutingUnits(cmdID)

	local units, n = {}, 0
	local typeCount
	if cmdID == CMD_UNLOADUNIT then
		local selUnits = WG.selection or spGetSelectedUnits()
		for i = 1, #selUnits do
			local uID = selUnits[i]
			if CanUnitExecute(uID, cmdID) then
				n = n + 1
				units[n] = uID
			end
		end
		units = {units}
	else
		typeCount = 0
		local selTypes = WG.selectionDefID or spGetSelectedUnitsSorted()
		local cheating = Spring.IsCheatingEnabled()
		for defID, u in pairs(selTypes) do
			if CanUnitExecute(u[1], cmdID, cheating) then
				units[defID] = u
				typeCount = typeCount + 1
			end
		end
	end
	return units, typeCount
end


local function merge(T,defIDs)
	local n = 0
	for _, units in pairs(defIDs) do
		for i = 1, #units do
			n = n + 1
			T[n] = units[i]
		end
	end
	return T
end
local function GetFormationRanks(mUnits, cmdID)
	if not movementCmds[cmdID] then
		return {merge({}, mUnits)}
	end
	if cf2Nodes.totalScreenTravel > 40 then
		local singleInEachType = true
		for defID, u in pairs(mUnits) do
			if u[2] then
				singleInEachType = false
				break
			end
		end
		if singleInEachType then
			return {merge({}, mUnits)}
		end
	end
	local ranks = {}
	for defID, u in pairs(mUnits) do
		for i, id in ipairs(u) do
			local unitRank = formationRank[id] or (defaultRank[defID]) or 2
			local rank = ranks[unitRank]
			if not rank then
				rank = {}
				ranks[unitRank] = rank
			end
			rank[#rank + 1] = id
		end
	end
	return ranks
end

local spGetFeaturePosition = Spring.GetFeaturePosition
local function GetOrderPos(cmdID, params)
	local len = #params
	local x, y, z
	if len == 3 then
		x, y, z = unpack(params)
	elseif len == 5 or len == 1 then
		local id = params[1]
		if id > maxUnits then
			x, y, z = spGetFeaturePosition(id - maxUnits)
		else
			x, y, z = spGetUnitPosition(id)
		end
	elseif len == 4 then
		local id = params[1]
		if id > maxUnits then
			x, y, z = spGetFeaturePosition(id - maxUnits)
		else
			x, y, z = spGetUnitPosition(id)
		end
		if not x then
			x, y, z = params[1], params[2], params[3]
		end
	end
	return x, y, z
end
-- local function GetUnitFinalPosition(uID)
-- 	local cmds = spGetUnitCommands(uID, -1)
-- 	if not cmds then
-- 		return
-- 	end
-- 	local ux, uy, uz = spGetUnitPosition(uID)
-- 	for i = #cmds, 1, -1 do

-- 		local cmd = cmds[i]
-- 		if (cmd.id < 0) or positionCmds[cmd.id] then

-- 			local params = cmd.params
-- 			if params[3] then
-- 				return params[1], params[2], params[3]
-- 			else
-- 				if not params[2] then

-- 					local pID = params[1]
-- 					local px, py, pz

-- 					if pID > maxUnits then
-- 						px, py, pz = spGetFeaturePosition(pID - maxUnits)
-- 					else
-- 						px, py, pz = spGetUnitPosition(pID)
-- 					end

-- 					if px then
-- 						return px, py, pz
-- 					end
-- 				end
-- 			end
-- 		end
-- 	end
-- 	return ux, uy, uz
-- end

local function GetUnitFinalPosition(unitID, queue)
	local len = #(queue or {})
	for i = len, 1, -1 do
		local order = queue[i]
		local x, y, z = GetOrderPos(order.id, order.params)
		if x then
			return x, y, z
		end
	end
	return spGetUnitPosition(unitID)
end


local function FindInsertPosInUnitQueue(X, Z, unitID, queue)
	local pos
	local insertPos = 0
	local start = 0
	local diag = diag
	local pos = {
		[0] = {i = 0, spGetUnitPosition(unitID)}
	}
	if not queue[1] then
		return pos[0], nil, 0
	end
	for i, order in ipairs(queue or {}) do
		local x, y, z = GetOrderPos(order.id, order.params)
		if x then
			pos[#pos + 1] = {i = i, x, y, z}
			-- Echo('good', i, unpack(order.params))
		else
			-- Echo('noop', i, unpack(order.params))
		end
	end
	if not pos[1] then
		return pos[0], nil, 0
	end


		-- Echo('unit #'.. (conRef or unitID) ..' pos ref:',unitPosX, unitPosZ)
	local bestDist = math.huge
	-- getting insert point that add the least distance
	local insertPos = 0
	local new_next -- we don't need to recalculate 'this_new' as it is the previous 'new_next'
	for i = start, #pos do 
		-- Echo('iter',i, pos.n)
		local this, next = pos[i], pos[i+1]
		local thisX, thisZ = this[1], this[3]
		if not next or thisX ~= next[1] or thisZ ~= next[3] then -- to gain some cpu we don't consider order that have same poses than its next (happening mostly when terraforming)
			local this_new = new_next or diag(thisX - X, thisZ - Z)
			local this_next
			if next then
				local nextX, nextZ = next[1], next[3]
				this_next = diag(nextX - thisX, nextZ - thisZ)
				new_next = diag(X - nextX, Z - nextZ)
			else
				this_next, new_next = 0, 0
			end
			-- Echo(i,this[1],next and next[1] or 0,this[2])
			
			local newDist = this_new + new_next - this_next
			-- Echo('i', i,'=', this_new, new_next, this_next, 'dist', newDist)
			if newDist <= bestDist then 
				bestDist = newDist
				insertPos = i
			end
		end
	end
	local p = pos[insertPos]
	return p, queue[p.i], p.i
end

local function GetStartPositions(units, x, z, meta, shift, insertPositions)
	local positions = table_new(#units)
	if meta and shift then
		for i, unitID in ipairs(units) do
			local pos, _, insPos = FindInsertPosInUnitQueue(x, z, unitID, spGetUnitCommands(unitID, -1))
			if not pos[1] then
				pos[1], pos[2], pos[3] = {0, 0, 0}
			end
			positions[i] = pos
			if insertPositions then
				insertPositions[unitID] = insPos
			end
		end
	elseif shift then
		for i, unitID in ipairs(units) do
			positions[i] = {GetUnitFinalPosition(unitID, spGetUnitCommands(unitID, -1))}
		end
	else
		for i, unitID in ipairs(units) do
			local x, y, z = spGetUnitPosition(unitID)
			if not x then
				x, y, z = 0, 0, 0
			end
			positions[i] = {x, y, z}
		end
	end
	return positions
end



-- local function GetFormationRanks(mUnits, cmdID)
-- 	if not movementCmds[cmdID] then
-- 		return {mUnits}
-- 	end

-- 	local ranks = {}

-- 	for i = 1, #mUnits do
-- 		local unit = mUnits[i]
-- 		local unitDefID = Spring.GetUnitDefID(unit)
-- 		local unitRank = formationRank[unit] or (unitDefID and defaultRank[unitDefID]) or 2
-- 		if not ranks[unitRank] then
-- 			ranks[unitRank] = {}
-- 		end
-- 		local rank = ranks[unitRank]
-- 		rank[#rank + 1] = unit
-- 	end

-- 	return ranks
-- end
function TrailHandler:AddRawPos(pos)

	local px, pz = pos[1], pos[3]
	if px < 0 or pz < 0 or px > mapSizeX or pz > mapSizeZ then
		return false
	end

	local n = #self
	if n == 0 then
		self[1] = pos
		self.dists[1] = 0
	else
		local prevNode = self[n]
		local dx, dz = px - prevNode[1], pz - prevNode[3]
		local distSq = dx*dx + dz*dz
		if distSq == 0.0 then -- Don't add if duplicate
			return false
		end

		local dis = sqrt(distSq)

		self[n + 1] = pos
		self.dists[n + 1] = self.dists[n] + dis
		self.lineLength = self.lineLength + dis
	end

	self.lastNodeScreenTravel = 0
	self.update = true
	return true
end

function TrailHandler:ClearNodes()
	if self.interpolated[1] then
		clear(self.interpolated)
	end
	if self.subInterpolated[1] then
		clear(self.subInterpolated)
	end
	if next(self.order) then
		clear(self.order)
	end
end

function TrailHandler:GetInterpNodes(number, offset, subIndex)
	offset = offset or 0
	local unique = false
	if number == 1 then
		unique = true
		number = 3
	end
	local spacing = self.dists[#self] / (number - 1)

	local interpNodes

	if subIndex then
		interpNodes = self.subInterpolated[subIndex]
	else
		self:ClearNodes()
		interpNodes = self.interpolated
	end
	local sPos = self[1]
	local sX = sPos[1]
	local sZ = sPos[3]
	local sDist = 0

	local eIdx = 2
	local ePos = self[2]
	local eX = ePos[1]
	local eZ = ePos[3]
	local eDist = self.dists[2]

	local nA = 0
	if offset ~= 0 then
		nA = atan2(sX - eX, sZ - eZ) + halfpi
		sX = sX + sin(nA) * offset
		sZ = sZ + cos(nA) * offset
	end
	local sY = max(0, spGetGroundHeight(sX,sZ))

	interpNodes[1] = {sX, sY, sZ}


	for n = 1, unique and 1 or number - 2 do
		local reqDist = n * spacing
		while (reqDist > eDist) do

			sX = eX
			sZ = eZ
			sDist = eDist

			eIdx = eIdx + 1
			ePos = self[eIdx]
			eX = ePos[1]
			eZ = ePos[3]
			eDist = self.dists[eIdx]
			if offset ~= 0 then
				nA = atan2(sX - eX, sZ - eZ) + halfpi
			end
		end

		local nFrac = (reqDist - sDist) / (eDist - sDist)
		local nX = sX * (1 - nFrac) + eX * nFrac
		local nZ = sZ * (1 - nFrac) + eZ * nFrac
		if offset ~= 0 then
			nX = nX + sin(nA) * offset
			nZ = nZ + cos(nA) * offset
		end
		local nY = max(0, spGetGroundHeight(nX, nZ))
		interpNodes[n + 1] = {nX, nY, nZ}
	end

	ePos = self[#self]
	eX = ePos[1]
	eZ = ePos[3]
	if offset ~= 0 then
		nA = atan2(sX - eX, sZ - eZ) + halfpi
		eX = eX + sin(nA) * offset
		eZ = eZ + cos(nA) * offset
	end
	local eY = max(0, spGetGroundHeight(eX, eZ))
	if unique then
		table.remove(interpNodes, 1)
	else
		interpNodes[number] = {eX, eY, eZ}
	end

	if subIndex then
		local allInterp = self.interpolated
		local a = #allInterp

		for i = 1, unique and 1 or number do
			allInterp[a + i] = interpNodes[i]
		end
	end
	--DEBUG for i=1,number do Spring.Echo(interpNodes[i]) end

	return interpNodes
end

local function GetFormationNodes(ranks)
	local maxRank = nil
	local nodes = {}
	cf2Nodes:ClearNodes()
	for rank = 3, 0, -1 do
		local units = ranks[rank]
		if units then
			maxRank = maxRank or rank
			nodes[rank] = cf2Nodes:GetInterpNodes(#units, options.rank_gap.value * (maxRank - rank), rank)
		end
	end

	return nodes
end

local function GetCmdOpts(alt, ctrl, meta, shift, right)

	local opts = { alt=alt, ctrl=ctrl, meta=meta, shift=shift, right=right }
	local coded = 0
	if alt   then coded = coded + CMD_OPT_ALT   end
	if ctrl  then coded = coded + CMD_OPT_CTRL  end
	if meta  then coded = coded + CMD_OPT_META  end
	if shift then coded = coded + CMD_OPT_SHIFT end
	if right then coded = coded + CMD_OPT_RIGHT end
	-- Echo('alt', alt, 'ctrl',ctrl, 'meta',meta, 'shift',shift,'right', right)
	opts.coded = coded
	return opts
end
local function ReleaseBuffer(endBatch)
	local useOrderArrayToUnitArray = opt.useOrderArrayToUnitArray
	local i = 0
	local ids, orders
	if useOrderArrayToUnitArray then
		ids, orders = table_new(endBatch), table_new(endBatch)
	end
	for id, order in pairs(orderTable) do
		i = i + 1
		if useOrderArrayToUnitArray then
			ids[i] = id
			orders[i] = order
		else
			spGiveOrderToUnit(id, order[1], order[2], order[3])
		end	
		orderTable[id] = nil

		if endBatch and i == endBatch then
			break
		end
	end
	if useOrderArrayToUnitArray then
		spGiveOrderArrayToUnitArray(ids, orders, true)
	end

end

local function ClearAllDelayed()
	for id in pairs(orderTable) do
		orderTable[id] = nil
	end
end

local function GiveNotifyingOrder(cmdID, cmdParams, cmdOpts, targType)
	if not (cmdOpts.shift or cmdOpts.meta) then
		ClearAllDelayed()
	else
		ReleaseBuffer()
	end
	ownNotify = true
	if widgetHandler:CommandNotify(cmdID, cmdParams, cmdOpts) then
		ownNotify = false
		return
	end
	ownNotify = false
	spGiveOrder(cmdID, cmdParams, cmdOpts.coded)
end
local function GiveNonNotifyingOrder(cmdID, cmdParams, cmdOpts)
	spGiveOrder(cmdID, cmdParams, cmdOpts.coded)
end

local function GiveNotifyingOrderToUnit(uID, cmdID, cmdParams, cmdOpts, delayed, ids, orders, i)
	if widgetHandler:UnitCommandNotify(uID, cmdID, cmdParams, cmdOpts) then
		return
	end
	if delayed then
		delayed[uID] = {cmdID, cmdParams, cmdOpts.coded}
	elseif ids then
		ids[i], orders[i] = uID, {cmdID, cmdParams, cmdOpts.coded}
	else
		spGiveOrderToUnit(uID, cmdID, cmdParams, cmdOpts.coded)
	end
end

local function SendSetWantedMaxSpeed(alt, ctrl, meta, shift)
	-- Move Speed (Applicable to every order)
	local wantedSpeed = 99999 -- High enough to exceed all units speed, but not high enough to cause errors (i.e. vs math.huge)
	local speeds ={}
	if ctrl then
		local selUnits = WG.selection or spGetSelectedUnits()
		for i = 1, #selUnits do
			local ud = UnitDefs[spGetUnitDefID(selUnits[i])]
			local uSpeed = ud and ud.speed
			--if ud and (ud.customParams.level or ud.customParams.dynamic_comm) then
			--	uSpeed = uSpeed * (Spring.GetUnitRulesParam(selUnits[i], "upgradesSpeedMult") or 1)
			--end
			uSpeed = uSpeed * (Spring.GetUnitRulesParam(selUnits[i], "totalMoveSpeedChange") or 1)
			speeds[uSpeed] = true
			if uSpeed and uSpeed > 0 and uSpeed < wantedSpeed then
				wantedSpeed = uSpeed

			end
		end
		if not selUnits[2] and opt.singleSlowCtrl then
			wantedSpeed = wantedSpeed / 2
		end
	elseif REMOVED_SET_WANTED_MAX_SPEED then
		wantedSpeed = -1
	end

	-- Directly giving speed order appears to work perfectly, including with shifted orders ...
	-- ... But other widgets CMD.INSERT the speed order into the front (Posn 1) of the queue instead (which doesn't work with shifted orders)
	if REMOVED_SET_WANTED_MAX_SPEED then
		local units = WG.selection or spGetSelectedUnits()
		local param = {wantedSpeed}
		for i, unitID in ipairs(units) do -- avoid clogging
			spGiveOrderToUnit(unitID, CMD_WANTED_SPEED, param, 0)
		end
		-- Spring.GiveOrderToUnitArray(units, CMD_WANTED_SPEED, {wantedSpeed}, 0) -- give order to unit Array provoke a little halt
		-- -- Spring.GiveOrder(CMD_WANTED_SPEED, {wantedSpeed}, 0)
		-- -- Echo('set wanted speed to',wantedSpeed)
	else
		local speedOpts = GetCmdOpts(alt, ctrl, meta, shift, true)
		GiveNotifyingOrder(CMD_SET_WANTED_MAX_SPEED, {wantedSpeed / 30}, speedOpts)
	end
end
local function GetFormationGroups(cmdID, units)
	if options.spreadtypes.value == "never" or (options.spreadtypes.value == "move" and not movementCmds[cmdID]) then
		return {units}
	end

	local unitDefIDToGroup = {}
	local groups = {}

	for i = 1, #units do
		local unitDefID = spGetUnitDefID(units[i]) or 1
		if not unitDefIDToGroup[unitDefID] then
			groups[#groups + 1] = {}
			unitDefIDToGroup[unitDefID] = #groups
		end
		local myGroup = groups[unitDefIDToGroup[unitDefID]]
		myGroup[#myGroup + 1] = units[i]
	end
	local mergeGroupSize = options.ignorespreadsize.value
	if mergeGroupSize <= 0 then
		return groups
	end

	local largestGroupSize = false
	local largestGroupId = false
	local needMerge = false
	for i = 1, #groups do
		local size = #groups[i]
		if (not largestGroupSize) or (largestGroupSize < size) then
			largestGroupSize = size
			largestGroupId = i
		end
		needMerge = needMerge or (size <= mergeGroupSize)
	end

	if largestGroupSize <= mergeGroupSize then
		return {units}
	end
	if not needMerge then
		return groups
	end

	local newGroups = {}
	local largestGroup = groups[largestGroupId]
	newGroups[1] = largestGroup
	for i = 1, #groups do
		local size = #groups[i]
		if size <= mergeGroupSize then
			for j = 1, size do
				largestGroup[#largestGroup + 1] = groups[i][j]
			end
		elseif i ~= largestGroupId then
			newGroups[#newGroups + 1] = groups[i]
		end
	end

	return newGroups
end

--------------------------------------------------------------------------------
-- Mouse/keyboard Callins
--------------------------------------------------------------------------------

local function StopCommandAndRelinquishMouse()
	local ownerName = widgetHandler.mouseOwner and widgetHandler.mouseOwner.GetInfo and widgetHandler.mouseOwner.GetInfo()
	ownerName = ownerName and ownerName.name
	if ownerName == "CustomFormations2" then
		widgetHandler.mouseOwner = nil
	end
	-- Cancel the command
	cf2Nodes:Clear()
	-- Modkeys / command reset
	if not usingContextCommand then
		local alt, ctrl, meta, shift = GetModKeys()
		if shift then
			endShift = true -- Reset on release of shift
		elseif alt then
			endAlt = true
		else
			spSetActiveCommand(0) -- Reset immediately
		end
	end
end

local function TweakTarget(pos, mx, my, acquiredTarget, singleNode, alt, usingRMB)
	if hasLobster or usingCmd ~= CMD_MANUALFIRE and usingCmd ~= CMD_AIR_MANUALFIRE and (usingCmd ~= CMD_ATTACK or not singleNode) then
		return pos
	end
	if alt and not usingRMB and (usingCmd == CMD_ATTACK or usingCmd == CMD_MANUALFIRE) then
		return pos
	end
	if hasBomber and alt and usingCmd == CMD_ATTACK then
		return pos
	end
	if alt and (usingCmd == CMD_AIR_MANUALFIRE) then
		return pos
	end
	local dgun_check_fly = alt and usingRMB and (usingCmd == CMD_MANUALFIRE)
	local id
	local ezTarget = WG.EzTarget
	if ezTarget then
		local v = ezTarget.v
		id = acquiredTarget or v.moddedTarget
			-- or v.defaultTarget and not spAreTeamsAllied(myTeamID, spGetUnitTeam(v.defaultTarget)) and v.defaultTarget
	end
	if not id then
		local targType
		targType, id = CulledTraceScreenRay(mx, my, false, inMinimap, throughWater)
		--[[if targType == 'feature' then
			-- id = id + maxUnits
			-- Echo("Spring.GetFeaturePosition(id) is ", Spring.GetFeaturePosition(id))
			-- pos [1], pos[2], pos[3] = Spring.GetFeaturePosition(id)
			-- id = false
		else--]]if targType == 'unit' then
			if spAreTeamsAllied(myTeamID, spGetUnitTeam(id)) then
				id = false
			end
		else
			id = false
		end
	end
	if id then
		pos = {id}
	end

	return pos
end

local function TweakCommand(usingCmd, targType, alt, ctrl, meta, shift, forceShift, forceAlt, usingRMB, singleNode)
	local tweaked 
	-- if hasImmobile then
	-- 	return tweaked, usingCmd, alt, ctrl, meta, forceShift or shift
	-- end
	-- Echo("usingCmd,CMD_UNIT_SET_TARGET, CMD_UNIT_SET_TARGET_CIRCLE is ", usingCmd,CMD_UNIT_SET_TARGET, CMD_UNIT_SET_TARGET_CIRCLE)
	-- if (usingCmd == CMD_UNIT_SET_TARGET or usingCmd == CMD_UNIT_SET_TARGET_CIRCLE) 
	-- 	and targType=='ground' then
	-- 	Echo("shift,ctrl is ", shift,ctrl)
	-- end
	if (usingCmd == CMD_ATTACK) and not (ctrl or usingRMB) then
		--
		if shift and alt and opt.shiftAttackTrailShootToward and not singleNode
			and not (hasBomber or hasPuppy) 
			and (commandMap['Set Target'])
		then
			-- transform the command into a set target command
			usingCmd = CMD_UNIT_SET_TARGET
			ctrl = not hasImpaler -- mod a shoot toward command
			tweaked = true
		elseif opt.altShootOnce and not singleNode and pathCandidate
			or hasPuppy 
			-- or BOMBER_SHOOT_ONCE and hasBomber and targType == 'ground' 
		then
			-- shoot once mod if user draw a path of attack points, or using bomber on ground or widow
			ctrl = true -- make the alt+attack path use ctrl to trigger the 'shoot once' command along the line
		-- 	meta = true
		-- 	forceShift = true
			tweaked = true
		end
	elseif (usingCmd == CMD_UNIT_SET_TARGET or usingCmd == CMD_UNIT_SET_TARGET_CIRCLE) 
		and targType=='ground' and shift and not ctrl then

		ctrl = not hasImpaler -- make the path use ctrl to have a 'shoot toward' mod
		-- meta = true
		-- forceShift = true
		tweaked = true

	elseif (usingCmd == CMD_MANUALFIRE or usingCmd == CMD_AIR_MANUALFIRE) and pathCandidate then
		ctrl = false-- spam manual fire at different location following the mouse (suppress the shift)
		meta = false
		forceShift = false
		tweaked = true
	-- elseif hasPuppy then
	-- 	ctrl = true
	-- 	tweaked = true
	end
	-- Echo('tweaked',tweaked,'alt', forceAlt,'ctrl', ctrl,'meta', meta,'shift', forceShift)
	return tweaked, usingCmd, forceAlt, ctrl, meta, forceShift, usingRMB
end

local function SetOrder(targType, forceShift, forceAlt, usingRMB, pos, tweakTarget, mx, my, acquiredTarget, singleNode)
	local  alt, ctrl, meta, shift = GetModKeys()
	local tweaked
	tweaked, usingCmd,  alt, ctrl, meta, shift, usingRMB = TweakCommand(usingCmd, targType, alt, ctrl, meta, shift, forceShift, forceAlt, usingRMB)
	local cmdOpts = GetCmdOpts(alt, ctrl, meta, shift, usingRMB) -- using alt uses springs box formation, so we set it off always
	if tweakTarget then
		pos = TweakTarget(pos, mx, my, acquiredTarget, singleNode, alt, usingRMB)
	end
	return usingCmd, pos, cmdOpts
end

local lastp, lastm, lastr = 0, 0, 0
local lastop, lastom, lastor = {}, {}, {}
local clock = os.clock
local threshold = 0.001
local debugging = false 
local last = 'R'
local timer = Spring.GetTimer
local diff = Spring.DiffTimers
function widget:MousePress(mx, my, mButton, byEz)
	if debugging then
		local now = clock()
		
		-- if now - lastp <= threshold then
		-- 	Echo('P problem!, press and last press at the same time', now - lastm, now, f.GetCalledLine())
		-- 	Echo('P last', unpack(lastop))
		-- end

		-- if now - lastm <= threshold then
		-- 	Echo('P problem!, press same time with last move', now - lastm, now, f.GetCalledLine())
		-- 	Echo('P last', unpack(lastom))
		-- end

		-- if now - lastr <= threshold then
		-- 	Echo('P problem!, press and last release at the same time', now - lastm, now, f.GetCalledLine())
		-- 	Echo('P last', unpack(lastor))
		-- end
		lastp = now
		lastop = {'press', now, f.GetCalledLine()}
		if last == 'M' then
			Echo('P PROBLEM WRONG CLICK ORDER, LAST IS M RELEASE UNDETECTED?')
		end
		last = 'P'
	end
	-- Where did we click*
	-- Echo("mx,my is ", mx,my,byEz)
	acquiredTarget = false
	local selCount = spGetSelectedUnitsCount()
	if selCount == 0 then
		return false
	end
	if WG.ClampScreenPosToWorld then
		local _mx, _my = WG.ClampScreenPosToWorld(mx, my)
		if _mx then
			mx, my = _mx, _my
		end
	end
	inMinimap = spIsAboveMiniMap(mx, my)
	-- Echo("inMinimap, MiniMapFullProxy is ", inMinimap, MiniMapFullProxy)
	if inMinimap and not MiniMapFullProxy then
		return false
	end
	if (mButton == 1 or mButton == 3) and cf2Nodes[1] and not cf2Nodes.fadeout then
		-- already issuing command
		return true
	end
	clickTime = os.clock()
	cf2Nodes.totalScreenTravel = 0

	local nameDefCom
	-- Get command that would've been issued
	local _, activeCmdID,  _, namecom = spGetActiveCommand() 
	-- if namecom=='Attack' then
	-- 	Echo('namecom is Attack !',os.clock())
	-- end
	if activeCmdID then
		if mButton==3 and options.RMBLineFormation.value then
			usingCmd = activeCmdID
			usingContextCommand = false
		else
			if mButton ~= 1 then
				return false
			end

			usingCmd = activeCmdID
			usingContextCommand = false
		end
		usingRMB = (mButton == 3)
	else
		if mButton ~= 3 then
			return false
		end
		local EzTarget = WG.EzTarget
		acquiredTarget = EzTarget and EzTarget.v.acquiredTarget
		local _, defaultCmdID
		_, defaultCmdID, _, nameDefCom = spGetDefaultCommand()

		local ttype, tid
		if not defaultCmdID then
			local targType, targID = CulledTraceScreenRay(mx, my, false, false, throughWater)
			ttype, tid = targType, targID
			if targType then
				-- Echo("ttype, tid is ", ttype, tid)
				defaultCmdID = CMD_RAW_MOVE
			else
				-- if nameDefCom == 'Attack' then
				-- 	Echo('CF2 let the Area Attack pass ! 1')
				-- end
				-- Echo("ttype, tid is ", ttype, tid)
				return false
			end
		end

		local overrideCmdID = overrideCmds[defaultCmdID]
		if overrideCmdID then
			local targType, targID = CulledTraceScreenRay(mx, my, false, inMinimap)
			if targType == 'unit' then
				overriddenCmd = defaultCmdID
				overriddenTarget = targID
			elseif targType == 'feature' then
				overriddenCmd = defaultCmdID
				overriddenTarget = targID + maxUnits
			else
				-- We can't reversibly override a command if we can't get the original target, so we give up overriding it.
				-- if nameDefCom == 'Attack' then
				-- 	Echo('CF2 let the Area Attack pass ! 2')
				-- end

				return false
			end

			usingCmd = overrideCmdID
		else
			overriddenCmd = nil
			overriddenTarget = nil

			usingCmd = defaultCmdID
		end

		usingContextCommand = true
		usingRMB = true
	end
	if usingCmd == CMD_UNLOADUNITS then
		-- Without this, the unloads issued will use the area of the last area unload
		usingCmd = CMD_UNLOADUNIT
	elseif usingCmd == CMD_MOVE then
		-- work around to avoid the little halt caused by CMD_MOVE, (ie when moving through right click while pointing at a feature)
		usingCmd = CMD_RAW_MOVE
	end

	-- Is this command eligible for a custom formation ?
	local alt, ctrl, meta, shift = GetModKeys()
	-- If its not ( command elegible for formation AND ((alt is being held or the command doesnt require alt) or (using rmb as alt command and rmb is pressed)))
	if not (
		formationCmds[usingCmd] and (
			(alt or not requiresAlt[usingCmd])
			or mButton == 3 and options.RMBLineFormation.value and not usingContextCommand
		)
	) then
		SendSetWantedMaxSpeed() -- remove eventual speed limitation
		return false
	end

	-- Get clicked position
	local _, pos = CulledTraceScreenRay(mx, my, true, inMinimap, throughWater)
	if not pos then 
		return false
	end

	-- Setup formation node array
	cf2Nodes:Clear()
	if not cf2Nodes:AddRawPos(pos) then return false end
	cf2Nodes:StartDrawing()
	-- if selCount==1 and alt and mButton==3 and usingCmd == CMD_UNLOADUNIT then
	-- 	Echo('ok')
	-- 	StopCommandAndRelinquishMouse()
	-- 	return
	-- end
	singlePoint = selCount == 1 and noPathable[usingCmd]
	-- Is this line a path candidate (We don't do a path off an overridden command)
	pathCandidate = not singlePoint and not noPathable[usingCmd] and 
		not overriddenCmd and (
			selCount==1
			or (alt and not requiresAlt[usingCmd])
		)

	-- Echo("noPathable[usingCmd] is ", noPathable[usingCmd])

	-- if pathCandidate and selCount==1 and (noPathable[usingCmd] --[[or meta--]]) then
	-- 	-- pathCandidate = false
	-- 	-- -- if meta then
	-- 	-- -- 	-- test anti lag: as the pathing is not satifying with meta we don't use it
	-- 	-- -- 	-- local cmdOpts = GetCmdOpts(alt, ctrl, meta, shift, usingRMB) -- using alt uses springs box formation, so we set it off always
	-- 	-- -- 	-- GiveNotifyingOrder(usingCmd, pos, cmdOpts)
	-- 	-- -- 	-- SendSetWantedMaxSpeed(alt, ctrl, meta, shift)
	-- 	-- -- 	-- StopCommandAndRelinquishMouse()

			
	-- 	-- -- 	-- cf2Nodes:Clear()
	-- 	-- -- 	return true


	-- 	-- -- 	-- StopCommandAndRelinquishMouse()
	-- 	-- -- 	-- return false

	-- 	-- -- end
	-- 	if cancelNoPathable[usingCmd] then
	-- 		StopCommandAndRelinquishMouse()
	-- 		return false
	-- 	end
	-- end
	-- -- Echo('returned true')
	-- -- We handled the mouse press
	-- -- Echo('return true')
	return true
end

function widget:MouseMove(mx, my, dx, dy, mButton)
	if debugging then
		local now = clock()
		-- happens about everytime
		-- if now - lastp <= threshold then
		-- 	Echo('M Problem!, move and last press at the same time', now - lastm, now, f.GetCalledLine())
		-- 	Echo('last', unpack(lastop))
		-- end
		-- can happen
		-- if now - lastm <= threshold then
		-- 	Echo('M problem!, move same time with last move', now - lastm, now, f.GetCalledLine())
		-- 	Echo('last', unpack(lastom))
		-- end
		-- if now - lastr <= threshold then
		-- 	Echo('M Problem!, move and last release at the same time', now - lastm, now, f.GetCalledLine())
		-- 	Echo('last', unpack(lastor))
		-- end
		-- lastm = now
		-- lastom = {'move', now, f.GetCalledLine()}
		-- if last == 'M' and not cf2Nodes[1] then
		-- 	Echo('M PROBLEM WRONG CLICK ORDER, LAST IS M BUT NO NODES!')
		-- end
		last = 'M'
	end
	if WG.ClampScreenPosToWorld then
		local _mx, _my = WG.ClampScreenPosToWorld(mx, my)
		if _mx then
			mx, my = _mx, _my
		end
	end
	-- It is possible for MouseMove to fire after MouseRelease
	if not cf2Nodes[1] then
		return false
	end
	if singlePoint then
		return false
	end

	local screenTravel = diag(dx, dy)
	cf2Nodes.totalScreenTravel = cf2Nodes.totalScreenTravel + screenTravel
	cf2Nodes.lastNodeScreenTravel = cf2Nodes.lastNodeScreenTravel + screenTravel
	-- Minimap-specific checks
	if inMinimap then
		if (cf2Nodes.lastNodeScreenTravel < 2.5) or not spIsAboveMiniMap(mx, my) then
			return false
		end
	end

	-- Get clicked position
	local targType, pos = CulledTraceScreenRay(mx, my, true, inMinimap, throughWater)
	if not pos then return false end

	-- Add the new formation node
	if not cf2Nodes[2] and cf2Nodes.totalScreenTravel <= 4 or not cf2Nodes:AddRawPos(pos) then return false end
	-- Have we started drawing a line?
	local alt, ctrl, meta, shift = GetModKeys()
	if cf2Nodes[2] and not cf2Nodes[3] then
		-- We have enough nodes to start drawing now
		-- If the line is a path, start the units moving to this node
		if pathCandidate then
			local cmdOpts
			local forceShift, forceAlt = shift, false
			local tweakTarget = true
			local params
			usingCmd, params, cmdOpts = SetOrder(targType, forceShift, forceAlt, usingRMB, cf2Nodes[1], tweakTarget, mx, my, acquiredTarget, false)
			GiveNotifyingOrder(usingCmd, params, cmdOpts)

			draggingPath = true
			SendSetWantedMaxSpeed(alt, ctrl, meta, shift)
			lastPathPos = cf2Nodes[1]
		end
	else
		-- Are we dragging a path?

		if draggingPath then
			local dx, dz = pos[1] - lastPathPos[1], pos[3] - lastPathPos[3]
			local distSq = (dx*dx + dz*dz)
			local minTravel = (spacingByCmd[usingCmd] or minPathSpacingSqDefault)
			if distSq > minTravel then
				-- Echo("usingCmd, CMD_UNIT_SET_TARGET, targType is ", usingCmd, CMD_UNIT_SET_TARGET_CIRCLE, targType)
				local usingRMB = usingRMB
				local forceShift, forceAlt = true, false
				local cmdOpts
				local tweakTarget = true
				if cf2Nodes[4] then
					acquiredTarget = false
				end
				local params
				usingCmd, params, cmdOpts = SetOrder(targType, forceShift, forceAlt, usingRMB, pos, tweakTarget, mx, my, acquiredTarget, false)
				if meta then
					WG.CommandInsert(usingCmd, params, cmdOpts)
				else
					GiveNonNotifyingOrder(usingCmd, params, cmdOpts)
				end
				lastPathPos = pos
			end
		end
	end

	return false
end

local function ReorderGroupsToFirstNode(groups, interpNodes) -- reorder the groups so the closest unit of each group goes to the first nodes
	if not groups[2] then
		return
	end
	local groupLen = #groups
	local nodeLen = #interpNodes
	local closestGroups = {}
	local nx, ny, nz = unpack(interpNodes[1])
	local sortClosestGroups = function(groupA, groupB)
		return closestGroups[groupA] < closestGroups[groupB]
	end
	for g, group in ipairs(groups) do
		local minDist = math.huge
		for i, id in ipairs(group) do
			local x,y,z = spGetUnitPosition(id)
			if x then
				local dist = diag(x - nx, z - nz)
				if dist < minDist then
					minDist = dist
				end
			end
		end
		closestGroups[group] = minDist
	end
	table.sort(groups, sortClosestGroups)
end

function cf2Nodes:MatchCF2UnitsToNodes(x, z, meta, shift, insertPositions)
	local T = insertPositions
	local mUnits, typeCount = GetExecutingUnits(usingCmd)
	if next(mUnits) then
		local toReorder = opt.reorderGroups and typeCount and typeCount > table.size(mUnits)
		local ranks = GetFormationRanks(mUnits, usingCmd)
		local formationNodes = GetFormationNodes(ranks)
		for rank = 0, 3 do
			local units = ranks[rank]
			if units then
				local interpNodes = formationNodes[rank]
				local groups = GetFormationGroups(usingCmd, units)
				if toReorder then
					ReorderGroupsToFirstNode(groups, interpNodes)
				end
				-- Assign nodes to groups
				local groupNodes = {}
				for i = 1, #groups do
					groupNodes[i] = {}
				end
				-- Echo("#interpNodes is ", #interpNodes)
				for _, node in ipairs(interpNodes) do
					local index = false
					local minPos = false
					for i = 1, #groups do
						local len, nodelen = #groups[i], #groupNodes[i]
						if nodelen < len then
							local halfGap = len > 0 and 0.5/len or 0
							local nextPos = nodelen*(1 + halfGap) / (len + 1) + halfGap
							if (not minPos) or nextPos < minPos then
								minPos = nextPos
								index = i
							end
						end
					end
					if minPos then
						groupNodes[index][#groupNodes[index] + 1] = node
					end
				end

				-- Match units to nodes and issue orders
				
				for i = 1, #groups do
					cf2Nodes:MatchUnitsToNodes(groups[i], groupNodes[i], false, x, z, meta, shift, insertPositions)
				end
			end
		end
	end
end



function widget:MouseRelease(mx, my, mButton)
	if debugging then
		local now = clock()
		-- happens about everytime
		-- if now - lastm <= threshold then
		-- 	Echo('R problem!, release same time with last move', now - lastm, now, f.GetCalledLine())
		-- 	Echo('R last', unpack(lastom))
		-- end
		-- if now - lastp <= threshold then
		-- 	Echo('R Problem!, release and last press at the same time', now - lastm, now, f.GetCalledLine())
		-- 	Echo('R last', unpack(lastop))
		-- end

		-- if now - lastr <= threshold then
		-- 	Echo('R Problem!, release and last release at the same time', now - lastm, now, f.GetCalledLine())
		-- 	Echo('R last', unpack(lastor))
		-- end
		lastr = now
		lastor = {'release', now, f.GetCalledLine()}
		if last == 'M' and not cf2Nodes[1] then
			Echo('R PROBLEM WRONG CLICK ORDER, NO NODE BUT LAST IS M')
		elseif last == 'R' then
			Echo('R PROBLEM WRONG CLICK ORDER, TWO CONSECUTIVE RELEASES')
		end
		last = 'R'
	end
	local _pos
	if WG.ClampScreenPosToWorld then
		local _mx, _my
		_mx, _my, _pos = WG.ClampScreenPosToWorld(mx, my)
		if _mx then
			mx, my = _mx, _my
		end
	end
	-- Cancel command by pressing the other mouse button.
	if (usingRMB) ~= (mButton == 3) then
		StopCommandAndRelinquishMouse()
		return false
	end

	-- Cancel RMB line formations for selected commands if no formation has been drawn.
	if (not usingContextCommand) and usingRMB and options.RMBLineFormation.value and not cf2Nodes[2] then
		StopCommandAndRelinquishMouse()
		return false
	end
	-- It is possible for MouseRelease to fire after mouse release
	if not cf2Nodes[1] then
		return false
	end
	-- Modkeys / command reset
	local alt, ctrl, meta, shift = GetModKeys()
	if not usingContextCommand then
		if shift then
			endShift = true -- Reset on release of shift
		elseif alt then
			endAlt = true
		else
			spSetActiveCommand(0) -- Reset immediately
		end
	end
	-- Are we going to use the drawn formation?
	local usingFormation = true
	-- Override checking
	if overriddenCmd and (not overrideCmdSingleUnit[overriddenCmd] or not cf2Nodes[SMALL_FORMATION_THRESHOLD]) then
		local targetID
		local targType, targID = CulledTraceScreenRay(mx, my, false, inMinimap)
		if targType == 'unit' then
			targetID = targID
		elseif targType == 'feature' then
			targetID = targID + maxUnits
		end
		if targetID and targetID == overriddenTarget then
			local selectedUnits = WG.selection or spGetSelectedUnits()
			-- The overridden commands cannot be self-issued, so give a move command instead.
			if not (selectedUnits[1] == targetID and not selectedUnits[2]) then
				-- Signal that we are no longer using the drawn formation
				usingFormation = false
				-- Process the original command instead
				local cmdOpts = GetCmdOpts(alt, ctrl, meta, shift, usingContextCommand)
				GiveNotifyingOrder(overriddenCmd, {overriddenTarget}, cmdOpts)
			end
		end
	end
	if singlePoint then
		usingFormation = false
		local targType, pos = CulledTraceScreenRay(mx, my, true, inMinimap, throughWater)
		if not pos then
			pos = _pos
			targType = 'ground'
		end
		if pos then
			
			local alt, ctrl, meta, shift = GetModKeys()
		-- If the line is a path, start the units moving to this node
			local forceShift, forceAlt = shift, false
			local tweakTarget = true
			local cmdOpts
			usingCmd, pos, cmdOpts = SetOrder(targType, forceShift, forceAlt, usingContextCommand, pos, tweakTarget, mx, my, acquiredTarget, true)
			GiveNotifyingOrder(usingCmd, pos, cmdOpts)
		end
	end
	-- Using path? If so then we do nothing
	if draggingPath then
		draggingPath = false
	elseif usingFormation then
		-- Using formation? If so then it's time to calculate and issue orders.
			-- Echo('using formation', math.round(os.clock()))
		-- Add final position (Sometimes we don't get the last MouseMove before this MouseRelease)
		local targType, pos = CulledTraceScreenRay(mx, my, true, inMinimap, throughWater)
		if (not inMinimap) or spIsAboveMiniMap(mx, my) then
			if not pos then
				pos = _pos
				targType = 'ground'
			end
			if pos then
				cf2Nodes:AddRawPos(pos)
			else
				pos = cf2Nodes[#cf2Nodes]
				targType = 'ground'
			end
		end
		local clickLength = os.clock() - clickTime
		local mult = math.clamp(0.10 / (clickLength)  , 0.5, 4)
		local tolerance = opt.singlePointTolerance * mult 
		-- Echo("length: " .. clickLength, 'travel: ' .. cf2Nodes.totalScreenTravel,'base: '.. opt.singlePointTolerance,' mult: '.. mult ..' ===> '.. tolerance)
		local singleNode = cf2Nodes.dists[#cf2Nodes] < minFormationLength or cf2Nodes.totalScreenTravel < tolerance
		-- Get command options

		local cmdOpts = GetCmdOpts(alt, ctrl, meta, shift, usingContextCommand)
		do
			local  alt, ctrl, meta, shift, usingContextCommand = alt, ctrl, meta, shift, usingContextCommand
			local forceShift, forceAlt = shift, alt
			local tweaked
			tweaked, usingCmd,  alt, ctrl, meta, shift, usingContextCommand = TweakCommand(usingCmd, targType, alt, ctrl, meta, shift, forceShift, forceAlt, usingContextCommand, singleNode)
			if tweaked then
				cmdOpts = GetCmdOpts(alt, ctrl, meta,shift, usingContextCommand)
			end
		end
		if singleNode then

			-- We should check if any units are able to execute it,
			-- but the order is small enough network-wise that the tiny bug potential isn't worth it.
			local params = TweakTarget(cf2Nodes[1], mx, my, acquiredTarget, true, alt, usingRMB)
			GiveNotifyingOrder(usingCmd, params, cmdOpts)

		else
			-- Order is a formation
			-- Are any units able to execute it?
			local insertPositions = meta and shift and {}
			cf2Nodes:MatchCF2UnitsToNodes(pos[1], pos[3], meta, shift, insertPositions)

			local delayed
			local len = table.size(cf2Nodes.order)
			local batchSize = options.batchSize.value
			if shift or meta then
				ReleaseBuffer()
			elseif options.savePackets.value and len > batchSize then
				delayed = table_new(0, len)

			end
			local useOrderArrayToUnitArray = opt.useOrderArrayToUnitArray and delayed
			local ids, orders
			if useOrderArrayToUnitArray then
				ids, orders = table_new(len), table_new(len)
			end
			local i = 0
			if meta then
				local altOpts = meta and GetCmdOpts(true, false, false, false, false)
				for unitID, pos in pairs(cf2Nodes.order) do
					local insPos = 0
					if shift then
						insPos = insertPositions[unitID]
					end
					i = i + 1
					GiveNotifyingOrderToUnit(unitID, CMD_INSERT, {insPos, usingCmd, cmdOpts.coded, pos[1], pos[2], pos[3]}, altOpts, i > batchSize and delayed, ids, orders, i)
					if not delayed then
						orderTable[unitID] = nil
					end
				end
			else
				for unitID, pos in pairs(cf2Nodes.order) do
					i = i + 1
					GiveNotifyingOrderToUnit(unitID, usingCmd, pos, cmdOpts, i > batchSize and delayed, ids, orders, i)
					if not delayed then
						orderTable[unitID] = nil
					end
				end
			end
			if delayed then
				for unitID, order in pairs(delayed) do
					orderTable[unitID] = order
				end
			end
			if ids then
				spGiveOrderArrayToUnitArray(ids, orders, true)
			end
		end

		SendSetWantedMaxSpeed(alt, ctrl, meta, shift)
	end
	cf2Nodes.fadeout = true
	
	local owner = widgetHandler.mouseOwner and widgetHandler.mouseOwner.GetInfo and widgetHandler.mouseOwner.GetInfo()
	if owner and owner.name == "CustomFormations2" then
		widgetHandler.mouseOwner = nil
	end

	return true
end

function widget:KeyRelease(key)
	if (key == keyShift) and endShift or key == keyAlt and endAlt then
		spSetActiveCommand(0)
		endShift = false
		endAlt = false
	end
end

--------------------------------------------------------------------------------
-- Command Handling
--------------------------------------------------------------------------------
local rankCandidateDefID = {}
for defID, def in pairs(UnitDefs) do
	if def.canMove and not def.isFactory and not def.springCategories.fixedwing then
		rankCandidateDefID[defID] = true
	end
end

function widget:SelectionChanged()
	selectionChanged = true
end


function widget:CommandsChanged()
	if cf2Nodes[2] and not cf2Nodes.fadeout then
		cf2Nodes.update = true
	end
	for defID, units in pairs(WG.selectionDefID or spGetSelectedUnitsSorted()) do
		if rankCandidateDefID[defID] then
			local unitID = units[1]
			local rank = formationRank[unitID] or defaultRank[defID] or 2
			local customCommands = widgetHandler.customCommands
			formationRankCmdDesc.params[1] = rank
			table.insert(customCommands, formationRankCmdDesc)
			break
		end
	end
	if not selectionChanged then
		return
	end
	selectionChanged = false
	local mySelection = mySelection
	hasImmobile  = mySelection.hasImmobile
	hasBomber 	 = (mySelection.hasBomber or mySelection.hasBomb or mySelection.hasKrow)
	hasWidow 	 = mySelection.hasWidow
	hasImpaler 	 = mySelection.hasImpaler
	hasPuppy	 = mySelection.hasPuppy
	throughWater = mySelection.hasNoFloater
end


function widget:CommandNotify(id, params, options)

	if not ownNotify then
		if not (options.meta or options.shift) then
			ClearAllDelayed()
		else
			ReleaseBuffer()
		end
	end
	if id ~= CMD_FORMATION_RANK then
		return false
	end
	local newRank = params[1]
	if options.right then
		newRank = (newRank + 2)%4
	end
	local selectedUnits = WG.selection or spGetSelectedUnits()
	for i = 1, #selectedUnits do
		formationRank[selectedUnits[i]] = newRank
	end
	if WG.noises and selectedUnits[1] then
		WG.noises.PlayResponse(selectedUnits[1], CMD_SELECTION_RANK)
	end
	return true
end

--------------------------------------------------------------------------------
-- Drawing
--------------------------------------------------------------------------------

local function tVerts(verts)
	for i = 1, #verts do
		local v = verts[i]
		if v[1] and v[2] and v[3] then
			glVertex(v[1], v[2], v[3])
		end
	end
end

local function tVertsMinimap(verts)
	for i = 1, #verts do
		local v = verts[i]
		if v[1] and v[3] then
			glVertex(v[1], v[3], 1)
		end
	end
end

local function filledCircleVerts(cmd, cornerCount)
	SetColor(cmd, 1)
	glVertex(0,0,0)
	SetColor(cmd, 0)
	for t = 0, pi2, pi2 / cornerCount do
		glVertex(sin(t), 0, cos(t))
	end
end

-- local function DrawFilledCircle(pos, size, cornerCount)
-- 	glPushMatrix()
-- 	glTranslate(pos[1], pos[2], pos[3])
-- 	glScale(size, 1, size)
-- 	gl.CallList(filledCircleVerts)
-- 	glPopMatrix()
-- end

local function DrawFilledCircleOutFading(pos, size, list, cornerCount)
	glPushMatrix()
	glTranslate(pos[1], pos[2], pos[3])
	glScale(size, 1, size)
	gl.CallList(list)
	-- glBeginEnd(GL.TRIANGLE_FAN, function()
		-- glVertex(0,0,0)
		-- for t = 0, pi2, pi2 / cornerCount do
		-- 	glVertex(sin(t), 0, cos(t))
		-- end
	-- end)
	-- draw extra glow as base
	-- has hardly any effect but doubles gpuTime, so disabled for now
	-- glBeginEnd(GL.TRIANGLE_FAN, function()
		-- SetColor(usingCmd, 1/15)
		-- glVertex(0,0,0)
		-- SetColor(usingCmd, 0)
		-- local baseSize = size * 2.8
		-- for t = 0, pi2, pi2 / 8 do
			-- glVertex(sin(t) * baseSize, 0, cos(t) * baseSize)
		-- end
	-- end)
	glPopMatrix()
end

function TrailHandler:DrawFormationDots(zoomY, nodes)
	nodes = nodes or self.interpolated
	gl.PushAttrib( GL.ALL_ATTRIB_BITS )
	local dotSize = sqrt(zoomY*0.1)*options.dotsize.value
	local list = filledCircleOutFading[self.cmd] or filledCircleOutFading[0]
	for i = 1, #nodes do
		DrawFilledCircleOutFading(nodes[i], dotSize, list, 8)
	end
--[[
	local currentLength = 0
	local lengthPerUnit = self.lineLength / (unitCount-1)
	local lengthUnitNext = lengthPerUnit
	if (#cf2Nodes > 1) and (unitCount > 1) then
		SetColor(usingCmd, 1)
		if (#cf2Nodes > 2) then
			for i=1, #cf2Nodes-2 do -- first and last circle are drawn before and after the for loop
				local x = cf2Nodes[i][1]
				local y = cf2Nodes[i][3]
				local x2 = cf2Nodes[i+1][1]
				local y2 = cf2Nodes[i+1][3]
				local dx = x - x2
				local dy = y - y2
				local length = sqrt((dx*dx)+(dy*dy))
				while (currentLength + length >= lengthUnitNext) do
					local factor = (lengthUnitNext - currentLength) / length
					local factorPos =
						{cf2Nodes[i][1] + ((cf2Nodes[i+1][1] - cf2Nodes[i][1]) * factor),
						cf2Nodes[i][2] + ((cf2Nodes[i+1][2] - cf2Nodes[i][2]) * factor),
						cf2Nodes[i][3] + ((cf2Nodes[i+1][3] - cf2Nodes[i][3]) * factor)}
					DrawFilledCircleOutFading(factorPos, dotSize, 8)
					lengthUnitNext = lengthUnitNext + lengthPerUnit
				end
				currentLength = currentLength + length
			end
		end
		DrawFilledCircleOutFading(cf2Nodes[#cf2Nodes], dotSize, 8)
	end
--]]
	gl.PopAttrib( GL.ALL_ATTRIB_BITS )

end

function TrailHandler:DrawFormationLines(vertFunction, lineStipple)
	glLineStipple(lineStipple, 4095)
	glLineWidth(options.linewidth.value)

	if self[2] then
		SetColor(self.cmd or CMD_RAW_MOVE, self.alpha)
		glBeginEnd(GL_LINE_STRIP, vertFunction, self)
		glColor(1,1,1,1)
	end
	glLineWidth(1.0)
	glLineStipple(false)
end

local Xs, Ys = spGetViewGeometry()
Xs, Ys = Xs*0.5, Ys*0.5
function widget:ViewResize(viewSizeX, viewSizeY)
	Xs, Ys = spGetViewGeometry()
	Xs, Ys = Xs*0.5, Ys*0.5
end

function widget:DrawWorld()
	if TrailHandler.drawing > 0 then
		local at, p
		local onlyDrawingDots = options.drawmode_v2.value == "dots"
		local onlyDrawingLines = options.drawmode_v2.value == "lines"
		for key, nodes in pairs(TrailHandler.trails) do
			local isPath = false
			if nodes.drawing then
				if nodes == cf2Nodes then
					isPath = pathCandidate
					cf2Nodes.cmd = usingCmd
				end
				-- Draw lines when a path is drawn instead of a formation, OR when drawmode_v2 for formations is not "dots" only
				if not onlyDrawingDots or isPath then
					nodes:DrawFormationLines(tVerts, 2)
				end
				-- Draw dots when no path is drawn AND nodenumber is high enough AND drawmode_v2 for formations is not "lines" only AND command not canceled
				if not onlyDrawingLines and not isPath and nodes[2] and nodes.dists[2] > 0 then
					if not at then
						if WG.Cam.relDist then
							at = 'ground'
							zoomY = WG.Cam.relDist
						else
							local camX, camY, camZ = spGetCameraPosition()
							at, p = CulledTraceScreenRay(Xs,Ys,true,false,false)
							if at == "ground" then
								-- local dx, dy, dz = camX-p[1], camY-p[2], camZ-p[3]
								-- --zoomY = ((dx*dx + dy*dy + dz*dz)*0.01)^0.25	--tests show that sqrt(sqrt(x)) is faster than x^0.25
								-- zoomY = sqrt(dx*dx + dy*dy + dz*dz)
								zoomY = diag(camX-p[1], camY-p[2], camZ-p[3])
							else
								--zoomY = sqrt((camY - max(spGetGroundHeight(camX, camZ), 0))*0.1)
								zoomY = camY - max(spGetGroundHeight(camX, camZ), 0)
							end
						end
						if zoomY < 6 then
							zoomY = 6
						end
					end
					if not nodes.fadeout then
						if nodes == cf2Nodes then
							if cf2Nodes.update then
								local mUnits = GetExecutingUnits(usingCmd)
								local ranks = GetFormationRanks(mUnits, usingCmd)
								GetFormationNodes(ranks)
								cf2Nodes.update = false
							end
							nodes:DrawFormationDots(zoomY)
						else
							nodes:DrawFormationDots(zoomY)
						end
					end
				end
			end
		end
	end
end

function widget:DrawInMiniMap()
	if TrailHandler.drawing > 0 then
		glPushMatrix()
			glLoadIdentity()

			if GetMiniMapFlipped() then
				glTranslate(1, 0, 0)
				glScale(-1 / mapSizeX, 1 / mapSizeZ, 1)
			else
				glTranslate(0, 1, 0)
				glScale(1 / mapSizeX, -1 / mapSizeZ, 1)
			end
			for key, nodes in pairs(TrailHandler.trails) do
				if nodes.drawing then
					nodes:DrawFormationLines(tVertsMinimap, 1)
				end
			end
		glPopMatrix()
	end
end

function InitFilledCircle(cmdID)
	filledCircleOutFading[cmdID] = gl.CreateList(gl.BeginEnd, GL.TRIANGLE_FAN, filledCircleVerts, cmdID, 8)
end

local function SetFormationRank(unitID, newRank)
	formationRank[unitID] = newRank
end
function widget:PlayerChanged(playerID)
	if playerID ~= myPlayerID then
		return
	end
	myTeamID = spGetMyTeamID()
end
function widget:Initialize()
	-- filledCircle = gl.CreateList(gl.BeginEnd, GL.TRIANGLE_FAN, filledCircleVerts, 8)
	myPlayerID = Spring.GetMyPlayerID()
	widget:PlayerChanged(myPlayerID)
	InitFilledCircle(CMD_MOVE)
	InitFilledCircle(CMD_RAW_MOVE)
	InitFilledCircle(CMD_ATTACK)
	InitFilledCircle(CMD_MANUALFIRE)
	InitFilledCircle(CMD_AIR_MANUALFIRE)
	InitFilledCircle(CMD_UNLOADUNIT)
	InitFilledCircle(CMD_UNIT_SET_TARGET)
	InitFilledCircle(CMD_UNIT_SET_TARGET_CIRCLE)
	InitFilledCircle(CMD_JUMP)
	InitFilledCircle(0)
	WG.SetFormationRank = SetFormationRank

	local sig = '[' .. widget:GetInfo().name ..']:'
	local status
	if not WG.selection then
		status = 'Requires -SelectionAPI.lua'
	elseif not WG.Cam then
		status = 'Requires -HasViewChanged.lua'
	end
	if status then
		Echo(sig .. status)
		widgetHandler:RemoveWidget(widget)
		widget.status = status
		return
	end
	mySelection = WG.mySelection
	selectionDefID = WG.selectionDefID
	commandMap = WG.commandMap
	selectionChanged = true
	widget:CommandsChanged()
	Units = WG.Cam.Units
	WG.TrailHandler = TrailHandler
end

local uptime = 0
function widget:Update(deltaTime)
	uptime = uptime + deltaTime
	if uptime > 0.033 then
		uptime = 0
		if next(orderTable) then
			ReleaseBuffer(options.batchSize.value)
		end
	end

	if TrailHandler.drawing > 0 then
		for key, nodes in pairs(TrailHandler.trails) do
			if nodes.drawing then
				if nodes.fadeout then
					nodes.alpha = nodes.alpha - lineFadeRate * deltaTime
					if nodes.alpha <= 0 then
						nodes:Clear()
					end
				end
			end
		end
	end
end

function widget:Shutdown()
	WG.TrailHandler = nil
	for k, list in pairs(filledCircleOutFading) do
		gl.DeleteList(list)
	end
end

---------------------------------------------------------------------------------------------------------
-- Config
---------------------------------------------------------------------------------------------------------
function widget:GetConfigData() -- Saving
	return {
		['maxHungarianUnits'] = maxHungarianUnits,
	}
end
function widget:SetConfigData(data) -- Loading
	maxHungarianUnits = data['maxHungarianUnits'] or defaultHungarianUnits
end

---------------------------------------------------------------------------------------------------------
-- Matching Algorithms
---------------------------------------------------------------------------------------------------------

function TrailHandler:MatchUnitsToNodes(units, subnodes, arePositions, x, z, meta, shift, insertPositions)
	local nodes
	if subnodes then
		nodes = subnodes
	else
		clear(self.order)
		nodes = self.interpolated
	end
	local positions
	if arePositions then
		positions = units
	else 
		positions = GetStartPositions(units, x, z, meta, shift, insertPositions)
	end

	local new_order
	if (not units[2]) then
		new_order = {nodes[1]}
	elseif opt.forceAlg == 'noX' or opt.forceAlg == 'disabled' and units[maxHungarianUnits + 1] then
		new_order = GetOrdersNoX(nodes, positions)
	else
		new_order = GetOrdersHungarian(nodes, positions)
	end

	local order = self.order
	for idx, pos in pairs(new_order) do
		local unitID = units[idx]
		order[unitID] = pos
	end
	return order
end

local table_new = table_new
function GetOrdersNoX(nodes, units)

	-- Remember when we start
	-- This is for capping total time
	-- Note: We at least complete initial assignment
	local startTime = osclock()
	local diag, floor, sqrt = diag, floor, sqrt
	local count = #units
	---------------------------------------------------------------------------------------------------------
	-- Find initial assignments
	---------------------------------------------------------------------------------------------------------
	local unitSet = table_new(count)
	local fdist = -1
	local fm

	for u = 1, count do
		local pos = units[u]
		local ux, uz = pos[1], pos[3] or pos[2]
		unitSet[u] = {ux, u, uz, -1} -- Such that x/z are in same place as in nodes (So we can use same sort function)

		-- Work on finding furthest points (As we have ux/uz already)
		for i = u - 1, 1, -1 do

			local up = unitSet[i]
			local vx, vz = up[1], up[3]
			local dx, dz = vx - ux, vz - uz
			-- local dist = floor(sqrt(dx*dx + dz*dz) + 0.5)
			-- local dist = floor(diag(dx*dx + dz*dz) + 0.5)
			local dist = dx*dx + dz*dz

			if (dist > fdist) then
				fdist = dist
				fm = (vz - uz) / (vx - ux)
			end
		end
	end

	-- Maybe nodes are further apart than the units
	for i = 1, count - 1 do

		local node = nodes[i]
		local nx, nz = node[1], node[3]

		for j = i + 1, count do

			local nexNode = nodes[j]
			local mx, mz = nexNode[1], nexNode[3]
			local dx, dz = mx - nx, mz - nz
			local dist = dx*dx + dz*dz

			if (dist > fdist) then
				fdist = dist
				fm = (mz - nz) / (mx - nx)
			end
		end
	end

	local function sortFunc(a, b)
		-- y = mx + c
		-- c = y - mx
		-- c = y + x / m (For perp line)
		return (a[3] + a[1] / fm) < (b[3] + b[1] / fm)
	end

	tsort(unitSet, sortFunc)
	tsort(nodes, sortFunc)

	for u = 1, count do
		unitSet[u][4] = nodes[u]
	end

	---------------------------------------------------------------------------------------------------------
	-- Main part of algorithm
	---------------------------------------------------------------------------------------------------------

	-- M/C for each finished matching
	local Ms = {}
	local Cs = {}

	-- Stacks to hold finished and still-to-check units
	local stFin = {}
	local stFinCnt = 0
	local stChk = {}
	local stChkCnt = 0

	-- Add all units to check stack
	for u = 1, count do
		stChk[u] = u
	end
	stChkCnt = count

	-- Begin algorithm
	local rounds = 0
	local force = opt.forceAlg == 'noX'
	while ((stChkCnt > 0) and (force or osclock() - startTime < maxNoXTime)) do
		rounds = rounds + 1
		-- Get unit, extract position and matching node position
		local u = stChk[stChkCnt]
		local ud = unitSet[u]
		local ux, uz = ud[1], ud[3]
		local mn = ud[4]
		local nx, nz = mn[1], mn[3]

		-- Calculate M/C
		local Mu = (nz - uz) / (nx - ux)
		local Cu = uz - Mu * ux

		-- Check for clashes against finished matches
		local clashes = false

		for i = 1, stFinCnt do

			-- Get opposing unit and matching node position
			local f = stFin[i]
			local fd = unitSet[f]
			local fdx, fdz, tn = fd[1], fd[3], fd[4]

			-- Get collision point
			local ix = (Cs[f] - Cu) / (Mu - Ms[f])
			local iz = Mu * ix + Cu

			if ux == fdx and uz == fdz then
				-- skip or it will be endless
			elseif (ux - ix) * (ix - nx) > 0 and
				 (uz - iz) * (iz - nz) > 0 and
				 (fdx - ix) * (ix - tn[1]) > 0 and
				 (fdz - iz) * (iz - tn[3]) > 0 then

				-- Lines cross

				-- Swap matches, note this retains solution integrity
				ud[4] = tn
				fd[4] = mn

				-- Remove clashee from finished
				stFin[i] = stFin[stFinCnt]
				stFinCnt = stFinCnt - 1

				-- Add clashee to top of check stack
				stChkCnt = stChkCnt + 1
				stChk[stChkCnt] = f

				-- No need to check further
				clashes = true
				break
			end
		end

		if not clashes then

			-- Add checked unit to finished
			stFinCnt = stFinCnt + 1
			stFin[stFinCnt] = u

			-- Remove from to-check stack (Easily done, we know it was one on top)
			stChkCnt = stChkCnt - 1

			-- We can set the M/C now
			Ms[u] = Mu
			Cs[u] = Cu
		end
	end
	-- local time = osclock() - startTime
	-- Echo("delay is ", time, 'rounds', rounds, 'Per', ('%.3f'):format(time*1000/rounds))
	---------------------------------------------------------------------------------------------------------
	-- Return orders
	---------------------------------------------------------------------------------------------------------
	local orders = table_new(count)
	for i = 1, count do
		local unit = unitSet[i]
		orders[unit[2]] = unit[4]
	end
	return orders
end

function GetOrdersHungarian(nodes, units)
	-------------------------------------------------------------------------------------
	-------------------------------------------------------------------------------------
	-- (the following code is written by gunblob)
	--   this code finds the optimal solution (slow, but effective!)
	--   it uses the hungarian algorithm from http://www.public.iastate.edu/~ddoty/HungarianAlgorithm.html
	--   if this violates gpl license please let gunblob and me know
	-------------------------------------------------------------------------------------
	-------------------------------------------------------------------------------------
	local t = osclock()
	--------------------------------------------------------------------------------------------
	--------------------------------------------------------------------------------------------
	-- cache node<->unit distances

	-- local distances = distances
	-- clear(distances)
	local distances = table_new(count)
	local count = #units
	--for i = 1, count do distances[i] = {} end
	local diag, floor, sqrt = diag, floor, sqrt
	for i = 1, count do

		local uID = units[i]
		local ux, uz = uID[1], uID[3] or uID[2]

		local dists = table_new(count)
		distances[i] = dists
		for j = 1, count do
			local nodePos = nodes[j]
			local dx, dz = nodePos[1] - ux, nodePos[3] - uz
			dists[j] = floor(sqrt(dx*dx + dz*dz) + 0.5)
			-- dists[j] = floor(diag(dx, dz) + 0.5)
			 -- Integer distances = greatly improved algorithm speed
		end
	end

	--------------------------------------------------------------------------------------------
	--------------------------------------------------------------------------------------------
	-- find optimal solution and send orders
	local result = findHungarian(distances, count)

	--------------------------------------------------------------------------------------------
	--------------------------------------------------------------------------------------------
	-- determine needed time and optimize the maxUnits limit

	local delay = osclock() - t
	-- Echo("delay is ", delay)
	if delay > 5 or (delay > maxHngTime) and (maxHungarianUnits > minHungarianUnits) and (opt.forceAlg ~= 'hungarian') then

		-- Delay is greater than desired, we have to reduce units
		maxHungarianUnits = maxHungarianUnits - 1
	else
		-- Delay is less than desired, so thats OK
		-- To make judgements we need number of units to be close to max
		-- Because we are making predictions of time and we want them to be accurate
		if (units[maxHungarianUnits*unitIncreaseThresh + 1]) then

			-- This implementation of Hungarian algorithm is O(n3)
			-- Because we have less than maxUnits, but are altering maxUnits...
			-- We alter the time, to 'predict' time we would be getting at maxUnits
			-- We then recheck that against maxHngTime

			local nMult = maxHungarianUnits / #units

			if ((delay*nMult*nMult*nMult) < maxHngTime) then
				maxHungarianUnits = maxHungarianUnits + 1
			else
				if (maxHungarianUnits > minHungarianUnits) then
					maxHungarianUnits = maxHungarianUnits - 1
				end
			end
		end
	end

	-- Return orders
	local orders = table_new(count)
	for i = 1, count do
		local rPair = result[i]
		orders[rPair[1]] = nodes[rPair[2]]
	end

	return orders
end

function findHungarian(array, n)

	-- Vars
	local colcover = table_new(n)
	local rowcover = table_new(n)
	local starscol = table_new(n)
	local primescol = table_new(n)

	-- Initialization
	for i = 1, n do
		rowcover[i] = false
		colcover[i] = false
		starscol[i] = false
		primescol[i] = false
	end

	-- Subtract minimum from rows
	for i = 1, n do

		local aRow = array[i]
		local minVal = aRow[1]
		for j = 2, n do
			if aRow[j] < minVal then
				minVal = aRow[j]
			end
		end

		for j = 1, n do
			aRow[j] = aRow[j] - minVal
		end
	end

	-- Subtract minimum from columns
	for j = 1, n do

		local minVal = array[1][j]
		for i = 2, n do
			if array[i][j] < minVal then
				minVal = array[i][j]
			end
		end

		for i = 1, n do
			array[i][j] = array[i][j] - minVal
		end
	end

	-- Star zeroes
	for i = 1, n do
		local aRow = array[i]
		for j = 1, n do
			if (aRow[j] == 0) and not colcover[j] then
				colcover[j] = true
				starscol[i] = j
				break
			end
		end
	end

	-- Start solving system
	while true do

		-- Are we done ?
		local done = true
		for i = 1, n do
			if not colcover[i] then
				done = false
				break
			end
		end

		if done then
			local pairings = {}
			for i = 1, n do
				pairings[i] = {i, starscol[i]}
			end
			return pairings
		end

		-- Not done
		local r, c = stepPrimeZeroes(array, colcover, rowcover, n, starscol, primescol)
		stepFiveStar(colcover, rowcover, r, c, n, starscol, primescol)
	end
end
function doPrime(array, colcover, rowcover, n, starscol, r, c, rmax, primescol)

	primescol[r] = c

	local starCol = starscol[r]
	if starCol then

		rowcover[r] = true
		colcover[starCol] = false

		for i = 1, rmax do
			if not rowcover[i] and (array[i][starCol] == 0) then
				local rr, cc = doPrime(array, colcover, rowcover, n, starscol, i, starCol, rmax, primescol)
				if rr then
					return rr, cc
				end
			end
		end

		return
	else
		return r, c
	end
end
function stepPrimeZeroes(array, colcover, rowcover, n, starscol, primescol)

	-- Infinite loop
	while true do

		-- Find uncovered zeros and prime them
		for i = 1, n do
			if not rowcover[i] then
				local aRow = array[i]
				for j = 1, n do
					if (aRow[j] == 0) and not colcover[j] then
						local i, j = doPrime(array, colcover, rowcover, n, starscol, i, j, i-1, primescol)
						if i then
							return i, j
						end
						break -- this row is covered
					end
				end
			end
		end

		-- Find minimum uncovered
		local minVal = huge
		for i = 1, n do
			if not rowcover[i] then
				local aRow = array[i]
				for j = 1, n do
					if (aRow[j] < minVal) and not colcover[j] then
						minVal = aRow[j]
					end
				end
			end
		end

		-- There is the potential for minVal to be 0, very very rarely though. (Checking for it costs more than the +/- 0's)

		-- Covered rows = +
		-- Uncovered cols = -
		for i = 1, n do
			local aRow = array[i]
			if rowcover[i] then
				for j = 1, n do
					if colcover[j] then
						aRow[j] = aRow[j] + minVal
					end
				end
			else
				for j = 1, n do
					if not colcover[j] then
						aRow[j] = aRow[j] - minVal
					end
				end
			end
		end
	end
end
function stepFiveStar(colcover, rowcover, row, col, n, starscol, primescol)

	-- Star the initial prime
	primescol[row] = false
	starscol[row] = col
	local ignoreRow = row -- Ignore the star on this row when looking for next

	repeat
		local noFind = true

		for i = 1, n do

			if (starscol[i] == col) and (i ~= ignoreRow) then

				noFind = false

				-- Unstar the star
				-- Turn the prime on the same row into a star (And ignore this row (aka star) when searching for next star)

				local pcol = primescol[i]
				primescol[i] = false
				starscol[i] = pcol
				ignoreRow = i
				col = pcol

				break
			end
		end
	until noFind

	for i = 1, n do
		rowcover[i] = false
		colcover[i] = false
		primescol[i] = false
	end

	for i = 1, n do
		local scol = starscol[i]
		if scol then
			colcover[scol] = true
		end
	end
end

f.DebugWidget(widget)