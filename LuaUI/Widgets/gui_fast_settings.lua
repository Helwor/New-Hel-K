function widget:GetInfo()
	return {
		name      = "Fast Settings",
		desc      = "Add handy graphic settings in Option Menu",
		author    = "Helwor",
		date      = "Jan 2023",
		license   = "GNU GPL, v2 or later",
		layer     = 1003, -- after COFC
		handler   = true,
		enabled   = true,
	}
end
local requirements = {
	value = {
		['WG.Cam'] = {'Requires api_view_changed.lua and running'},
	},
	exists = {
		[WIDGET_DIRNAME .. 'gui_epicmenu.lua'] = {VFS.RAW, nil, true},
		[WIDGET_DIRNAME .. 'camera_cofc.lua'] = {VFS.RAW},
	}
}
-- April 2025 use now .linkOption instead of dirty workaround

local Echo = Spring.Echo

local spGetConfigInt = Spring.GetConfigInt
local spSetConfigInt = Spring.SetConfigInt
local spGetConfigFloat = Spring.GetConfigFloat
local spSetConfigFloat = Spring.SetConfigFloat
local spGetCameraState = Spring.GetCameraState
local spSetCameraState = Spring.SetCameraState
local spSendCommands = Spring.SendCommands
local spGetGroundHeight = Spring.GetGroundHeight
local spOrigGetViewGeometry = Spring.Orig.GetViewGeometry
local spTraceScreenRay = Spring.TraceScreenRay
local spForceTesselationUpdate = Spring.ForceTesselationUpdate

local diag = math.diag
local tan = math.tan
local PI = math.pi
local HALFPI = PI/2
local RADperDEGREE = PI/180

local COFCName = 'Combo Overhead/Free Camera (experimental)'
local Cam = WG.Cam
local COFC
local wiredMap = false

options = {}
local options = options -- avoid little freeze  when accessing global options?

local function SafeTrace(x,y)
	local type,pos = spTraceScreenRay(x,y,true,false,true,true)
	if not pos then
		return
	end
	if type == 'sky' then
		for i = 1,3 do
			table.remove(pos, 1)
		end
	end
	return pos
end

local AdaptDist -- adapt distance from cam pos to center view when changing FOV, in order to not feel the change of distance
do
	-- local spGetCameraFOV = Spring.GetCameraFOV

	-- cs.relHeight = height
	-- height = height * (45/cs.fov)
	-- if cs.mode == 4 then
	--     local dist = height - cs.height
	--     cs.px = cs.px + dist * -cs.dx
	--     cs.py = cs.py + dist * -cs.dy
	--     cs.pz = cs.pz + dist * -cs.dz
	-- end
	-- cs.height = height


	AdaptDist = function(cs, newFov)
		cs = cs or spGetCameraState()

		-- cs.px,cs.py,cs.pz = Spring.GetCameraPosition()
		-- local oldx, oldy, oldz = cs.px, cs.py, cs.pz
		if cs.mode == 1 then
			-- ez
			cs.height = cs.height * cs.fov / newFov
		elseif cs.mode ~= 0 then
			local vsx, vsy = spOrigGetViewGeometry()
			local pos =  SafeTrace(vsx/2,vsy/2-1)
			if not pos then
				return
			end
			local dist = diag(cs.px - pos[1], cs.py - pos[2], cs.pz - pos[3])
			-- ensure cs got the correct direction -- (COFC might be the culprit here)
			cs.dx,cs.dy,cs.dz = 
				(pos[1]-cs.px) / dist,
				(pos[2]-cs.py) / dist,
				(pos[3]-cs.pz) / dist
			--
			local newdist = dist  * cs.fov / newFov
			-- Echo("dist is ", dist, newdist)
			-- set the new cam pos
			cs.px = pos[1] + newdist * -cs.dx
			cs.py = pos[2] + newdist * -cs.dy
			cs.pz = pos[3] + newdist * -cs.dz
		end
		cs.fov = newFov
		-- Echo(oldy, '=>>', cs.py)

		return cs
	end
end

local AdaptDetail = function(thisvalue, fov)
	if not options.adapt_detail.value then
		return thisvalue
	end
	local ratio = 45 / fov
	local fovPow = options.fovpow.value
	-- relvalue = thisvalue * ratio ^fovPow
	return thisvalue * ratio^fovPow
end

local GetDistTarget = function()
	local cs = spGetCameraState()
	local dist,relDist
	-- cs.px,cs.py,cs.pz = Spring.GetCameraPosition()
	if cs.mode == 4 then
		local vsx, vsy = spOrigGetViewGeometry()
		local pos =  SafeTrace(vsx/2,vsy/2-1)
		if not pos then
			return
		end
		dist = ((cs.px-pos[1])^2 + (cs.py-pos[2])^2 + (cs.pz-pos[3])^2)^0.5
	else
		-- ez
		dist = cs.height
	end
	relDist = dist * cs.fov / 45
	return dist, relDist
end

local function AdjustCOFCfov(value)
	if not COFC then
		return
	end
	local COFCfov = COFC.options.fov
	if COFCfov.value~=value then
		COFCfov.value = value
		COFCfov:OnChange()
	else
		-- Echo('COFC has already been set this value')
	end
end


local cnt = 0
local spGetCameraVectors = Spring.GetCameraVectors
local spGetCameraFOV = Spring.GetCameraFOV
local spGetTimer = Spring.GetTimer
local spDiffTimers = Spring.DiffTimers





local baseDistIcon = spGetConfigInt("UnitIconDist", 130) -- base before applying the fov (45 by default)
--------------------------------------------------------------------------------
----------------------------Configuration---------------------------------------

local DetectAndRefreshPanel

local function GetFovFactor(fov)
	local currentFOVhalfRad = (fov/2) * RADperDEGREE
	local fovFactor = tan(currentFOVhalfRad) * (45 / fov)
	return fovFactor
end



options_path = ''
options_order = { 
	--'testnumber',
	'lbl_collapse',
	'mapshading',
	'decals',
	'draw_sky',
	'water',
	'dist_icon',
	'ghost_dim',
	'feature_dist',
	'fovpow',
	'fov',
	'fov_preset',
	'map_drawer',
	'adapt_detail',
	'switch_wire',
	'map_detail',
	'shadows',
	'gccontrol',
	'gctimemult',
	'gcloadmult',
	'hardware_cursor',
	'maxzoomout' ,
	'maxzoomout_alt',
}
local always_hidden_options = { -- internal options
	['switch_wire'] = true,
	['adapt_detail'] = true,
	['fovpow'] = true,
	['map_drawer'] = true,
}

local inactive_options = { -- inactive, they are not dynamic and should be set in the lobby
	['gccontrol'] = true, -- not 100% sure it's not dynamic
	['gctimemult'] = true, -- not 100% sure it's not dynamic
	['gcloadmult'] = true, -- not 100% sure it's not dynamic
	['min_draw_fps'] = true,
	['min_sim_draw_balance'] = true,
	['fov_preset'] = true, -- made for Skel
}

local i = 1
local name = options_order[i]
while name do
	if inactive_options[name] then
		table.remove(options_order, i)
	else
		i = i + 1
	end
	name = options_order[i]
end

options.lbl_collapse = {
	type = 'label',
	name = 'Fast Settings...',
	value = true,
	OnChange = function(self)
		-- self.value = not self.value
		local collapsed = self.value
		for _, key in ipairs(options_order) do
			if key ~= self.key and not always_hidden_options[key] then
				options[key].hidden = collapsed
			end
		end
		-- self.value = not self.value
		self.name = 'Fast Settings' .. (collapsed and '...' or '')
	end,
	desc = 'click me to collaspe/develop',
	clickable = true,
}
options.mapshading = {
	name = 'Map Shading',
	type = 'bool',
	value = spGetConfigInt('AdvMapShading', 1),
	OnChange = function(self)
		Spring.SendCommands('AdvMapShading ' .. (self.value and 1 or 0))
		spGetConfigInt('AdvMapShading', self.value and 1 or 0)
	end,
	hidden = true, -- collapsable
	alwaysOnChange = true,
}

options.decals = {
	name = 'Draw Decals',
	type = 'bool',
	desc = 'Ground decals, foot prints etc, removing it help fps',
	value = spGetConfigInt('GroundDecals', 1),
	OnChange = function(self)
		Spring.SendCommands('GroundDecals ' .. (self.value and 1 or 0))
		spGetConfigInt('GroundDecals', self.value and 1 or 0)
	end,
	alwaysOnChange = true,
	hidden = true, -- collapsable
}

options.draw_sky = {
	name = 'Draw Sky',
	desc = 'Disable to improve fps',
	type = 'bool',
	value = true,
	OnChange = function(self)
		Spring.SendCommands('DrawSky ' .. (self.value and 1 or 0))
	end,
	hidden = true, -- collapsable	
}

options.water = {
	name = 'Water Rendering',
	desc = 'Impact fps, corresponding engine command is /water [0-4]',
	type = 'number',
	min = 0, max = 4, step = 1,
	value = spGetConfigInt('Water', 0),
	OnChange = function(self)
		Spring.SendCommands('Water ' .. self.value)
		spSetConfigInt('Water', self.value)
	end,
	alwaysOnChange = true,
	tooltipFunction = function(self)
		return self.value == 0 and "Basic"
			or self.value == 1 and "Reflective"
			or self.value == 2 and "Dynamic"
			or self.value == 3 and "Reflective & Refractive"
			or self.value == 4 and "Bump-mapped"
	end,
	hidden = true, -- collapsable	
}


options.dist_icon = {
		name = 'Icon Distance',
		desc = 'how far the units must be from your point of view to become icon',
		type = "number",
		value = baseDistIcon,
		min = 1,
		max = 250,
		step = 1,
		simpleMode = true,
		everyMode = true,
		tooltipFunction = function(self)
			-- Echo('Tooltip Func Dist Icon')
			local fov = spGetCameraState().fov
			baseDistIcon = self.value
			local newDistIcon = baseDistIcon * 45/fov
			spSetConfigInt('UnitIconDist', newDistIcon)
			spSendCommands('disticon '..newDistIcon)

			return self.value
		end,
		OnChange = function(self)
			-- Echo('On Change Dist Icon')
			-- local fov = Spring.GetCameraFOV()
			local fov = spGetCameraState().fov
			baseDistIcon = self.value
			local newDistIcon = baseDistIcon * 45/fov
			spSetConfigInt('UnitIconDist', newDistIcon)
			spSendCommands('disticon '..newDistIcon)
		end,
		hidden = true, -- collapsable
	}

options.feature_dist = {
		name = 'Feature Distance',
		desc = 'How far are features drawn',
		type = "number",
		value = 3000,
		min = 0,
		max = 50000,
		step = 50,
		noHotkey = true,
		update_on_the_fly = true,
		OnChange = function(self)
			-- spSendCommands('FeatureDrawDistance ' .. self.value)
			-- spSendCommands('FeatureFadeDistance ' .. self.value/3)
			spSetConfigInt('FeatureDrawDistance', self.value)
			spSetConfigInt('FeatureFadeDistance', self.value/2)
			-- return self.value
		end,
		-- tooltip_format = '%.2f'
		hidden = true, -- collapsable
	}

options.map_detail = {
		name = 'Map Detail',
		desc = 'How well is defined the map mesh',
		type = "number",
		value = 50,
		min = 0,
		max = 200,
		step = 1,
		-- update_on_the_fly = true,
		tooltipFunction = function(self)
			-- Echo('Tooltip Func Map Detail')
			if not wiredMap and self.state.hovered then
				spSendCommands('WireMap') 
				wiredMap = true
			end
			local thisvalue = AdaptDetail(self.value, spGetCameraState().fov)
			if options.map_drawer.value ~= 2 then
				thisvalue = thisvalue/(self.max/7)
			end

			-- Echo("options.adapt_detail is ", options.adapt_detail.value)
			-- Echo('TOOLTIP SET GROUND DETAIL',thisvalue)
			spSendCommands('GroundDetail ' ..thisvalue)
			-- spSetConfigInt('GroundDetail ', relvalue)
			return math.round(self.value)
		end,
		OnChange = function(self)
			-- Echo('On Change Map Detail')
			if wiredMap then
				spSendCommands('WireMap') 
				wiredMap = false
			end

			local thisvalue = AdaptDetail(self.value, spGetCameraState().fov)
			if options.map_drawer.value ~= 2 then
				thisvalue = thisvalue/(self.max/7)
			end

			-- Echo('SET GROUND DETAIL',thisvalue,'('.. self.value .. ')', spGetCameraState().fov)
			spSendCommands('GroundDetail ' .. thisvalue)
			spSetConfigInt('GroundDetail ', thisvalue)
		end,
		noHotkey = true,
		hidden = true, -- collapsable
	}

options.ghost_dim = {
	name = 'Ghost Icon Dimming',
	desc = 'Spring Setting: darken ghost building icons\nApplied on Minimap or with mode IconsAsUI enabled (/IconsAsUI 1)\nSee widget "Far Icon Scale"\nValue of 0 deactivate Ghost building icons',
	type = "number",
	update_on_the_fly = true,
	value = spGetConfigFloat('UnitGhostIconsDimming', 0.8),
	min = 0, max = 1, step = 0.01,
	OnChange = function(self)
		spSetConfigFloat('UnitGhostIconsDimming', self.value)
	end,
	noHotkey = true,
	hidden = true, -- collapsable
}

options.shadows = {
		name = 'Shadows',
		-- must be updated/update into the code, must adapt to FOV change
		desc = 'Set shadows',
		type = 'number',
		min = 0, max = 4, step = 1,
		value = 1,
		update_on_the_fly = true,
		tooltipFunction = function(self)
			-- -- for reference
			-- local m = self.value%8
			-- local state = 
			--     self.value == 0 and 'none' or
			--     m < 2 and 'all' or --(1)
			--     (m < 4) and 'unit shadow' or --(2-3)
			--     (m < 6) and 'terrain shadow' or --(4-5)
			--     (m < 8) and 'model lighting only' -- (6-7)
			-- --
			local v = self.value
			local state =
				v == 0 and 'disabled' or
				v == 1 and 'model lighting only' or
				v == 2 and 'unit shadow' or 
				v == 3 and 'terrain shadow' or
				v == 4 and 'all shadows'

			return state
		end,
		OnChange = function(self)
			local v = self.value
			local param =
				v == 0 and 0 or 
				v == 1 and 6 or --(6 or 7)
				v == 2 and 2 or --(2 or 3)
				v == 3 and 4 or --(4 or 5)
				v == 4 and 1
			spSendCommands('Shadows ' .. param)
			spSetConfigInt('Shadows', param)
		end,
		hidden = true, -- collapsable
	}

options.fov = {
		name = 'Field Of View',
		type = "number",
		value = Spring.GetCameraFOV(),
		min = 10,
		max = 100,
		step = 1,
		simpleMode = true,
		everyMode = true,
		linkOption = {'Settings/Camera/COFC Controls', COFCName .. 'fov'},
		tooltipFunction = function(self)
			-- Echo('Tooltip FOV')
			local cs = spGetCameraState()
			-- Echo('setting FOV',self.value)
			if cs.fov~=self.value then
				cs = AdaptDist(cs, self.value)
				cs.fov = self.value
				spSetCameraState(cs, 0)
			end
			local newDistIcon = baseDistIcon * 45/cs.fov
			spSetConfigInt('UnitIconDist', newDistIcon)
			-- spSendCommands('disticon '..newDistIcon)
			-- the quality vary depending on camera height and camera height vary depending on FOV, so we adjust
			options.map_detail:OnChange()

			return self.value
		end,
		OnChange = function(self)
			-- Echo('On Change FOV')
			local cs = spGetCameraState()
			if cs.fov~=self.value then
				cs = AdaptDist(cs, self.value)
				cs.fov = self.value
				spSetCameraState(cs, 0)
				local newDistIcon = baseDistIcon * 45/cs.fov
				spSetConfigInt('UnitIconDist', newDistIcon)
				spSendCommands('disticon '..newDistIcon)
			end
			options.map_detail:OnChange()
			options.dist_icon:OnChange()
			AdjustCOFCfov(self.value)
		end,
		hidden = true
	}

options.fov_preset =  {
	type = 'radioButton',
	name = 'Fov Preset',
	value = '45',
	items = {
		{key = '15', name = '15°'},
		{key = '30', name = '30°'},
		{key = '45', name = '45°'},
		{key = '60', name = '60°'},
		{key = '75', name = '75°'},
		{key = '90', name = '90°'},
	},
	OnChange = function(self)
		options.fov.value = tonumber(self.value)
		-- options.fov:tooltipFunction()
		options.fov:OnChange()
	end,
	hidden = true,
	noSave = true,

}

options.maxzoomout = {
		name = 'Max Zoom Out',
		-- must be updated/update into the code, must adapt to FOV change
		-- desc = '% of the average h/w map fitting screen',
		desc = '% of the map fitting screen',
		type = 'number',
		min = 0.5, max = 3, step = 0.01,
		value = 1,
		tooltipFunction = function(self)
			-- FIX EPIC MENU it doesn't show 2 digits when above 1
			return ('%d%%'):format(self.value*100)
		end,
		-- alwaysOnChange = true,
		linkOption = {'Settings/Camera/COFC Controls', COFCName .. 'maxzoomout'},
		hidden = true, -- collapsable
	}
options.maxzoomout_alt = {
		name = 'Max Zoom Out Alt',
		-- must be updated/update into the code, must adapt to FOV change
		desc = '% of the average h/w map fitting screen if Alt is held',
		type = 'number',
		min = 0.5, max = 3, step = 0.01,
		value = 1,
		tooltipFunction = function(self)
			-- FIX EPIC MENU it doesn't show 2 digits when above 1
			return ('%d%%'):format(self.value*100)
		end,
		OnChange = function(self)
		end,
		linkOption = {'Settings/Camera/COFC Controls', COFCName .. 'maxzoomout_alt'},
		hidden = true, -- collapsable
	}

options.hardware_cursor = {
	name = 'Hardware Cursor',
	-- must be updated/update into the code, must adapt to FOV change
	desc = 'Use OS cursor reactivity',
	type = 'bool',
	value = spGetConfigInt("DrawSky", 1) == 1,
	OnChange = function(self)
		Spring.SendCommands('HardwareCursor ' .. (self.value and 1 or 0))
		spSetConfigInt('HardwareCursor', self.value and 1 or 0)
	end,
	alwaysOnChange = true, -- work around to force it, for some reason you have to reapply it every game to keep it active (maybe chobby resets it).
	hidden = true, -- collapsable	
}
--- Always hidden options
options.fovpow = { -- hidden option, dont touch or retain the best value before
		name = 'FOV Power',
		desc = 'Exponent to correct the FOV ratio applied to map detail',
		type = "number",
		value = 0.85, -- what I recommend
		min = 0.25,
		max = 1.5,
		step = 0.01,
		noHotkey = true,
		update_on_the_fly = true,
		OnChange = function(self)
			if options.adapt_detail.value then
				options.map_detail:OnChange()
			end
		end,
		hidden = true,
		-- tooltip_format = '%.2f'
	}


options.map_drawer = { -- hidden option, dont need to change it all the other are less interesting
		name = 'Map Mesh Drawer',
		desc = 'Choose your way of processing map mesh',
		type = "radioButton",
		value = 2,
		items = {
			{key = 0,        name='GCM'},
			-- {key = 1,        name='HLOD'},
			{key = 2,        name='ROAM'},
		},
		OnChange = function(self)
			spSendCommands('MapMeshDrawer ' .. self.value)
			spSetConfigInt('MapMeshDrawer', self.value)
			options.map_detail:OnChange()
			-- local newDistIcon = 255 - cs.fov * 2
			-- local newDistIcon = 165 * 45/cs.fov
		end,
		noHotkey = true,
		hidden = true,
	}
options.adapt_detail = {
		name = 'Adapt Detail by FOV',
		desc = 'Adapt detail depending on FOV',
		type = 'bool',
		value = true,
		hidden = true,
	}
options.switch_wire = {
		name = 'Switch Wire On Change',
		desc = 'Enable Wire Map when changing map detail.',
		type = 'bool',
		value = true,
		hidden = true,
	}
--------------- inactive options, probably not dynamic
options.gccontrol = {
		name = 'GC Control',
		desc = 'Garbage Collector rate 1/frame (0) or 30/sec (1)',
		type = "number",
		value = 0,
		min = 0,
		max = 1,
		step = 1,
		simpleMode = true,
		everyMode = true,
		tooltipFunction = function(self)
			return (self.value == 0 and '1/frame' or '30/sec')
		end,
		OnChange = function(self)
			-- spSetConfigInt('LuaGCControl', self.value)
			spSendCommands('LuaGCControl '..self.value)
		end,
		hidden = true, -- don't seems to change anything
	}
options.gctimemult = {
		name = 'GC Time Mult',
		desc = 'Time Mult Between Cycle',
		type = "number",
		value = spGetConfigFloat('LuaGarbageCollectionRunTimeMult'),
		min = 1,
		max = 5,
		step = 0.1,
		simpleMode = true,
		everyMode = true,
		-- springsetting = 'LuaGarbageCollectionRunTimeMult',
		-- tooltipFunction = function(self)
		-- 	return (self.value == 0 and '1/frame' or '30/sec')
		-- end,
		OnChange = function(self)
			spSetConfigFloat('LuaGarbageCollectionRunTimeMult', self.value)
			spSendCommands('LuaGarbageCollectionRunTimeMult '.. self.value)
		end,
		hidden = true,
	}
options.gcloadmult = {
		name = 'GC Load Mult',
		desc = 'Memory threshold multiplier that will trigger Garbage Collection',
		type = "number",
		value = spGetConfigFloat('LuaGarbageCollectionMemLoadMult'),
		min = 1,
		max = 10,
		step = 0.1,
		simpleMode = true,
		everyMode = true,
		-- springsetting = 'LuaGarbageCollectionMemLoadMult',
		-- tooltipFunction = function(self)
		-- 	return (self.value == 0 and '1/frame' or '30/sec')
		-- end,
		OnChange = function(self)
			spSetConfigFloat('LuaGarbageCollectionMemLoadMult', self.value)
			spSendCommands('LuaGarbageCollectionMemLoadMult '.. self.value)
		end,
		hidden = true,
	}
options.min_draw_fps = {

		name = 'Min FPS during Catch Up',
		desc = 'This option will apply next game',
		type = "number",
		value = 5,
		min = 2,
		max = 50,
		step = 1,
		simpleMode = true,
		everyMode = true,
		OnChange = function(self)
			Spring.SendCommands('mindrawfps ' .. self.value)
			spSetConfigInt('MinDrawFPS', self.value)
		end,
		hidden = true,
}
options.min_sim_draw_balance = {

		name = 'Min Sim/Draw Balance',
		desc = 'This option will apply next time Spring is loaded',
		type = "number",
		value = 0.25,
		min = 0.1,
		max = 0.9,
		step = 0.05,
		simpleMode = true,
		everyMode = true,
		OnChange = function(self)
			spSetConfigInt('MinSimDrawBalance', self.value)
			spSetConfigFloat('MinSimDrawBalance', self.value)
		end,
		hidden = true,
}

---------

local origCOFCFovOnChange

do
	local function GetPanel(options_path) -- 

		if options_path =='' then
			options_path = 'INGAME MENU'
		end
		for _,elem in pairs(WG.Chili.Screen0.children) do
			if  type(elem)     == 'table'
			and elem.classname == "main_window_tall"
			and elem.caption   == options_path
			then
				local scrollpanel,scrollPosY
				for key,v in pairs(elem.children) do
					if type(key)=='table' and key.name:match('scrollpanel') then
						scrollpanel=key
						break
					end
				end
				if scrollpanel then 
					scrollPosY = scrollpanel.scrollPosY
				end
				return elem,scrollpanel,scrollPosY
			end
		end
	end
	DetectAndRefreshPanel = function(optons_path)
		local panel,_,scrollY = GetPanel(options_path)
		if panel then
			WG.crude.OpenPath(options_path)
			if scrollY and scrollY~=0 then
				local _,scrollpanel = GetPanel(options_path)
				scrollpanel.scrollPosY=scrollY -- scrolling back
			end
		end
	end
end
local LinkOptions, UnlinkOptions
do
	local backups = {}
	LinkOptions = function(option1,option2)
		local oriOnChange1 = option1.OnChange
		local oriOnChange2 = option2.OnChange
		backups[option1] = oriOnChange1
		backups[option2] = oriOnChange2

		option1.OnChange = function(self)
			if option2.value~=self.value then
				option2.value = self.value
				if oriOnChange2 then
					oriOnChange2(option2)
				end
			end
			return oriOnChange1 and oriOnChange1(self)
		end

		option2.OnChange = function(self)
			if option1.value~=self.value then
				option1.value = self.value
				if oriOnChange1 then
					oriOnChange1(option1)
				end
			end
			return oriOnChange2 and oriOnChange2(self)
		end
	end
	UnlinkOptions = function(option1,option2)
		option1.OnChange = backups[option1]
		backups[option1] = nil
		option2.OnChange = backups[option2]
		backups[option2] = nil

	end
end

function WidgetInitNotify(w,name,preloading)
	if preloading then
		return
	end
	-- if name == COFCName then
	--     widget:Initialize()
	--     options.fov:OnChange()

	-- end
end
local upd = 0
function widget:Update(dt)
	upd = upd + 1
	if upd == 5 then
		options.water:OnChange()
		widgetHandler:RemoveWidgetCallIn('Update', widget)
	end
end

function WidgetRemoveNotify(w,name,preloading)
	-- if COFC and name == COFCName then
	--     -- Echo('COFC is getting removed',COFC.options.maxzoomout)
	--     UnlinkOptions(COFC.options.maxzoomout,options.maxzoomout)
	--     UnlinkOptions(COFC.options.maxzoomout,options.maxzoomout_alt)
	--     COFC = nil
	--     origCOFCFovOnChange = nil
	--     options.fov:OnChange()
	--     options.maxzoomout.hidden = true
	--     options.maxzoomout_alt.hidden = true
	--     -- DetectAndRefreshPanel(options_path)
	-- end
end
function widget:Initialize()
	if not widget:Requires(requirements) then
		return
	end
	Cam = WG.Cam
	origCOFCFovOnChange = nil
	COFC = widgetHandler:FindWidget(COFCName)
	local COFCfov = COFC and COFC.options.fov
	-- if COFCfov then
	--     origCOFCFovOnChange = COFCfov.OnChange
	--     COFCfov.OnChange = function(self)
	--         if self.value~=options.fov.value then
	--             options.fov.value = self.value
	--             -- Echo('triggering FOV change from COFC',self.value)
	--             options.fov:OnChange()
	--         end
	--         return origCOFCFovOnChange(self)
	--     end

	--     LinkOptions(COFC.options.maxzoomout,options.maxzoomout)
	--     LinkOptions(COFC.options.maxzoomout_alt,options.maxzoomout_alt)
		
	-- else
		
	--     options.maxzoomout.hidden = true
	--     options.maxzoomout_alt.hidden = true
	-- end
	-- DetectAndRefreshPanel(options_path)
	-- if WG.MyClicks then
	--     WG.MyClicks.callbacks.AfterMouseWheel = WG.MyClicks.callbacks.AfterMouseWheel or {}
	--     WG.MyClicks.callbacks.AfterMouseWheel[widget:GetInfo().name]=AfterMouseWheel
	-- end
end
function widget:Shutdown()
	-- if origCOFCFovOnChange then
	--     local COFC = widgetHandler:FindWidget(COFCName)
	--     if COFC then
	--         COFC.options.fov.OnChange = origCOFCFovOnChange
	--         UnlinkOptions(COFC.options.maxzoomout,options.maxzoomout)
	--         UnlinkOptions(COFC.options.maxzoomout_alt,options.maxzoomout_alt)
	--     end
	-- end
	-- if WG.MyClicks then
	--     WG.MyClicks.callbacks.AfterMouseWheel[widget:GetInfo().name]=nil
	-- end
end