-- Author Helwor
-- license GNU GPL v2 or later
local sig = '[Hel-K Core]: '
Echo = Spring.Echo

_G = getfenv(newproxy)
local HELK_DIR = _G.HELK_DIR
local CORE_SUB_DIR = _G.CORE_SUB_DIR
if not HELK_DIR then
	Echo(sig .. '[FATAL] Cannot find HELK_DIR in global ! Verify how the -helk_launcher.lua access global _G.')
	return
end

local WIDGETS_DIR = "LuaUI/Widgets/"
local UTILITIES_DIR = "LuaUI/Utilities/"
local HELK_CORE_DIR = HELK_DIR .. CORE_SUB_DIR

local apiOrder = {
	'api_on_widget_state.lua',
	'api_view_changed.lua',
	'api_unit_data.lua',
	'api_unit_handler.lua',
	'api_visible_units.lua',
	'api_command_tracker.lua',
	'api_click_handler.lua',
	'api_selection_handler.lua',
	'api_clamp_mouse_to_world.lua',
	'api_my_font.lua',
	'api_code_handler.lua',
	'api_log_handler.lua',
	'api_my_zones.lua',
	'api_load_ai.lua',
	'addon_chili.lua',
	'api_draw_utils.lua',
	'api_range_renderer_gl4.lua',
	'api_ground_decal_drawer.lua',
	'api_placement_building_replacer.lua',
	'api_keybind_changed.lua',
	'api_get_icon_world_mid.lua',
}

local importantWidgets = {
	'gui_epicmenu.lua',
	'api_chili.lua',
	'gui_chili_selections_and_cursortip.lua',
	'api_preselection.lua',
	'api_chili_widgetselector.lua',
	'api_shared_functions.lua',
	'gui_chili_integral_menu.lua',
	'camera_cofc.lua',
	'unit_healthbars.lua',
}

local includes = {
	'aim_from_pieces.lua',
	'aim_from_pieces_2.lua',
	'aim_from_poses.lua',
	'api_debug_tools.lua',
	'prefab_window.lua',
	'weap_ranges.lua',
	'win_table_editer.lua',
}

--- some helpers
local function GetRealHandler()
	if widgetHandler.LoadWidget then
		return widgetHandler
	else
		local i, n = 0, true
		while n do
			i = i + 1
			n, v = debug.getupvalue(widgetHandler.RemoveCallIn, i)
			if n == 'self' and type(v) == 'table' and v.LoadWidget then
				return v
			end
		end
	end
end
local function GetLocal(func, searchname)
	local i = 1
	local found
	while i < 15 do
		i = i + 1
		if (debug.getinfo(i,'f') or {}).func == func then
			found = i
			break
		end
	end
	if not found then
		return
	end
	local j, name, value = 0, true, nil 
	while name do
		j = j + 1
		name, value = debug.getlocal(found, j)
		if name == searchname then
			return value, j
		end
	end
end

local function GetUpvalue(func, searchname)
	local j, name, value = 0, true, nil 
	while name do
		j = j + 1
		name, value = debug.getupvalue(func, j)
		if name == searchname then
			return value, j
		end
	end
end

local function GetUpvalueInStack(func, searchname)
	local i = 1
	local found
	while i < 15 do
		i = i + 1
		if (debug.getinfo(i,'f') or {}).func == func then
			found = i
			break
		end
	end
	if not found then
		return
	end
	return GetUpvalue(func, searchname)
end

local copy = function(t) local t2 = {} for k,v in pairs(t) do t2[k] = v end return t2 end
-------

realHandler = GetRealHandler()
if not realHandler then
	Echo(sig .. 'FAILED TO INSTALL, Couldn\'t get realHandler')
	return
end

local widgetFiles = GetLocal(realHandler.Initialize, 'widgetFiles')
if not widgetFiles then
	Echo(sig .. 'FAILED TO INSTALL, Couldn\'t retrieve widgetFiles')
	return
end

local source = debug.getinfo(4).source -- 1 = core, 2 = VFS.Include, 3 = pcall, 4 = launcher
local this_widget_file = source:match('[/\\]([^/\\]+%.lua)$')

if not this_widget_file then
	Echo(sig .. 'FAILED TO RUN, bad source: ' .. tostring(source))
	return
end

local this_widget_pat = this_widget_file:gsub('%.', '%%.') .. '$'
local this_widget_index

for i=1, #widgetFiles do
	if widgetFiles[i]:find(this_widget_pat) then
		this_widget_index = i
		break
	end
end
if not this_widget_index then
	Echo(sig .. 'FAILED TO RUN, launcher not found in the widget list')
	return
end

------------------------
------- NO LOCAL WIDGET WORK AROUND Verify ourself local widgets due to cawidgets.lua not respecting it
------------------------

local localWidgetsFirst = false
local localWidgets = false

local CONFIG_FILENAME    = LUAUI_DIRNAME .. 'Config/ZK_data.lua'
if VFS.FileExists(CONFIG_FILENAME) then 
	local cadata = VFS.Include(CONFIG_FILENAME)
	if cadata and cadata["Local Widgets Config"] then
		localWidgetsFirst = cadata["Local Widgets Config"].useLocalWidgetsFirst
		localWidgets = cadata["Local Widgets Config"].useLocalWidgets
	end
end

local wantedVFSMODE, wantedVFSNAME
wantedVFSNAME = localWidgetsFirst and "RAW_FIRST"
wantedVFSNAME = wantedVFSNAME or localWidgets and "ZIP_FIRST"
wantedVFSNAME = wantedVFSNAME or "ZIP"
if wantedVFSNAME == "ZIP_FIRST" then
	Echo(sig .. 'WARN: wanted VFSMODE forced to VFS.RAW_FIRST instead of ZIP_FIRST, as it is needed for Hel-K to run correctly')
	wantedVFSNAME = "RAW_FIRST"
end
wantedVFSMODE = VFS[wantedVFSNAME]
-- verify the current VFS used by cawidgets.lua
local VFSMODE, upv_index = GetUpvalueInStack(realHandler.Initialize, 'VFSMODE')
if not VFSMODE then
	Echo(sig .. 'ERROR: Couldn\'t find the current VFSMODE!')
	if not localWidgets then
		Echo(sig .. 'ERROR: User set local widgets to NOT be loaded but we cannot change it, HEL-K WILL BE LOADED ANYWAY')
	end
elseif VFSMODE ~= wantedVFSMODE then
	debug.setupvalue(realHandler.Initialize, upv_index, wantedVFSMODE)
	VFSMODE = GetUpvalueInStack(realHandler.Initialize, 'VFSMODE')
	if VFSMODE == wantedVFSMODE then
		Echo(sig .. 'VFSMODE correctly set to ' .. wantedVFSNAME)
	else
		local modeName
		for k, v in pairs(VFS) do
			if v == VFSMODE then
				modeName = k
			end
		end
		Echo(sig .. 'ERROR: Couldn\'t change the current VFSMODE, staying on ' .. modeName)
	end
end

if VFSMODE == VFS.ZIP then
	Echo(sig .. 'User doesn\'t want local widgets, aborting installation process')
	-- removing the local files that shouldnt be in the list
	local i = this_widget_index + 1 
	local filename = widgetFiles[i]
	local count = 0
	while filename do
		if not VFS.FileExists(filename, VFS.ZIP) then
			count = count + 1
			table.remove(widgetFiles, i)
		else
			i = i + 1
		end
		filename = widgetFiles[i]
	end
	Echo(sig .. 'Removed '.. count ..' purely local widgets from the to-be-loaded widget list.')
	Echo(sig .. 'Replacing function VFS.Include to prevent accidentally loading annex local files')
	VFS.oriInclude = VFS.oriInclude or VFS.Include
	VFS.Include = function(filename, env, mode, ...)
		-- if not mode then
		-- 	mode = VFS.ZIP
		-- end
		local i_stack
		if not env then
			i_stack = 3 -- 3+ in stack where 1 is pcall env, and 2 is here
			local success
			while not env and i_stack < 50 do
				success, env = pcall(getfenv, i_stack)
				if success then
					break
				else 
					env = nil
				end
				i_stack = i_stack + 1
			end
		else
			i_stack = 'custom env' 
		end
		local absfile = filename:gsub('\\', '/')
		if mode == VFS.RAW_FIRST and VFS.FileExists(filename, VFS.ZIP) and (absfile:find(WIDGETS_DIR) or absfile:find(UTILITIES_DIR)) then
			-- Echo('mode changed for ', filename, env, mode, 'env stack #', i_stack, ...)
			mode = VFS.ZIP
		else
			-- Echo('normal include ', filename, env, mode, 'env stack #', i_stack, ...)
		end
		return VFS.oriInclude(filename, env, mode, ...)
	end
	Echo(sig .. 'Installation process cancelled by user choice.')
	return
end

--------------------------------------
-------- HEL-K INSTALLATION ----------
--------------------------------------

local helk_widgets = VFS.DirList(HELK_DIR .. WIDGETS_DIR, '*.lua', VFS.RAW)
if not (helk_widgets and helk_widgets[1]) then
	Echo(sig .. '[ERROR] No widgets found in ' .. HELK_DIR .. WIDGETS_DIR .. '. Installation aborted.')
	return
end

------ inject original hel-k widgets and replace vanillas filepath for their hel-k version in the to-be-loaded list

local existsInList = {}
for i, filepath in ipairs(widgetFiles) do
	existsInList[filepath] = i
end

local preflen = HELK_DIR:len()
local newHelk = {}
local nReplaced = 0
for _, realpath in ipairs(helk_widgets) do
	realpath = (realpath:gsub('\\', '/'))
	if realpath:sub(1, preflen) ~= HELK_DIR then
		Echo(sig .. 'WARN ! Unexpected path from DirList: ' .. realpath, 'file won\'t be loaded')
	else
		local idx = existsInList[realpath:sub(preflen + 1)]
		if not realpath:find(this_widget_pat) then
			if idx then
				if idx > this_widget_index then
					-- Echo(sig .. 'Local widget ' .. widgetFiles[idx] .. ' will be replaced by the Hel-K Version')
					nReplaced = nReplaced + 1
					widgetFiles[idx] = realpath       -- modded vanilla
				else
					Echo(sig .. 'WARN ! Local widget ' .. widgetFiles[idx] .. ' has already been loaded and WON\'T be replaced by Hel-K version')
				end
			else
				newHelk[#newHelk + 1] = realpath  -- own helk widget
			end
		end
	end
end
Echo(sig .. 'total widgets replaced with Hel-K version: ' .. nReplaced)

local toAdd = {}
local i = this_widget_index + 1
local filepath = widgetFiles[i]
while filepath do
	toAdd[#toAdd + 1] = filepath
	widgetFiles[i] = nil
	i = i + 1
	filepath = widgetFiles[i]
end

for i, filepath in ipairs(newHelk) do
	toAdd[#toAdd + 1] = filepath
end

local function SortKey(path)
	if path:sub(1, preflen) == HELK_DIR then
		path = path:sub(preflen + 1)
	end
	return path:lower()
end
table.sort(toAdd, function(a, b) return SortKey(a) < SortKey(b) end)


for i = 1, #toAdd do
	widgetFiles[i + this_widget_index] = toAdd[i]
end

-----------------------------------

local oriFileExists = VFS.oriFileExists or VFS.FileExists
local oriLoadFile   = VFS.oriLoadFile   or VFS.LoadFile
local oriInclude    = VFS.oriInclude    or VFS.Include

VFS.oriFileExists, VFS.oriLoadFile, VFS.oriInclude = oriFileExists, oriLoadFile, oriInclude

local function Redirect(filepath, mode)
	if type(filepath) ~= 'string' then return filepath, mode end
	local m = mode
	if m == nil then m = VFS.RAW_FIRST end
	if m ~= VFS.RAW and m ~= VFS.RAW_FIRST then return filepath, mode end
	local p = (filepath:gsub('\\', '/'))
	if p:sub(1, #HELK_DIR) == HELK_DIR then return filepath, mode end
	local hp = HELK_DIR .. p
	if oriFileExists(hp, VFS.RAW) then return hp, VFS.RAW end
	return filepath, mode
end

VFS.FileExists = function(f, mode, ...) local p, m = Redirect(f, mode); return oriFileExists(p, m, ...) end
VFS.LoadFile   = function(f, mode, ...) local p, m = Redirect(f, mode); return oriLoadFile(p, m, ...) end

VFS.Include = function(filepath, env, mode, ...)
	if not mode then
		mode = VFS.RAW_FIRST
	end
	local i_stack
	if not env then
		i_stack = 3 -- 3+ in stack where 1 is pcall env, and 2 is here
		local success
		while not env and i_stack < 50 do
			success, env = pcall(getfenv, i_stack)
			if success then
				break
			else 
				env = nil
			end
			i_stack = i_stack + 1
		end
	else
		i_stack = 'custom env' 
	end
	filepath = filepath:gsub('\\', '/')
	-- if filepath:find('core.lua') then
	-- 	Echo('Include asked:',filepath, 'checks', (mode == VFS.RAW_FIRST or mode == VFS.RAW), 'exists in helk', oriFileExists(HELK_DIR .. filepath, VFS.RAW), 'DEF_MODE', VFS.DEF_MODE, 'mode', mode)
	-- 	Echo(f.GetCalledLine(3))
	-- 	Echo(f.GetCalledLine(4))
	-- 	Echo(f.GetCalledLine(5))
	-- end
	if (mode == VFS.RAW_FIRST or mode == VFS.RAW) and oriFileExists(HELK_DIR .. filepath, VFS.RAW) then
		-- Echo('loading helk version of ', filepath, env, mode, 'env stack #', i_stack, ...)
		filepath = HELK_DIR .. filepath
	else
		-- Echo('normal include ', filepath, env, mode, 'env stack #', i_stack, ...)
	end
	return oriInclude(filepath, env, mode, ...)
end

Echo(sig .. 'VFS.FileExists, VFS.LoadFile, VFS.Include have been wrapped to access Hel-K files')

-------------------------------------------


Echo(sig .. 'Installing at ' .. tostring(this_widget_file) .. '\'s loading...')

oriInclude(HELK_CORE_DIR .. "def_shortcuts.lua")
oriInclude(HELK_CORE_DIR .. "sign_order.lua")
oriInclude(HELK_CORE_DIR .. "addon_handler_register_global_multi.lua")
oriInclude(HELK_CORE_DIR .. "addon_handler_cmd_insertwidget.lua")
oriInclude(HELK_CORE_DIR .. "addon_handler_sleep_wake.lua")
oriInclude(HELK_CORE_DIR .. "addon_handler_console_catcher.lua")
oriInclude(HELK_CORE_DIR .. "addon_handler_pong.lua")

local InstallCallIn = oriInclude(HELK_CORE_DIR .. "callin_installer.lua")
InstallCallIn('DrawBuildSquare', true, false, 'defID', 'x', 'z', 'facing', 'statuses')
InstallCallIn('UpdateTimeOffset', false, true, 'timeOffset', 'drawSimRatio', 'presentedUpdateSecs')
InstallCallIn('UnitArrivedAtGoal', false, false, 'unitID', 'defID', 'teamID')
-- InstallCallIn('UnitMoveFailed', false, false, 'unitID', 'defID', 'teamID') -- ALREADY IN CAWIDGETS BUT DOENT WORK IN UNSYNCED AND REQUIRE Script.SetWatchUnit() VERY VERY SAD
InstallCallIn('GameFramePost', false, false, 'frameNum')

if not realHandler.actionHandler.HaveChatAction then realHandler.actionHandler.HaveChatAction = function() return true end end
InstallCallIn('GotChatMsg', false, false, 'msg', 'playerID')

InstallCallIn('KeyBindingsChanged', false, false)
InstallCallIn('TextEditing', false, true, 'stringUtf8', 'start', 'length') -- NOT WORKING AS EXPECTED (VERY SAD) BUT PUT IT ANYWAY
InstallCallIn('CameraRotationChanged', false, false, 'rotx', 'roty', 'rotz')
InstallCallIn('CameraPositionChanged', false, false, 'camx', 'camy', 'camz')
InstallCallIn('MiniMapRotationChanged', false, false, 'newRot', 'oldRot')
InstallCallIn('MiniMapStateChanged', false, false, 'isMinimized', 'isMaximized', 'isSlaved') -- DONT SEEMS TO WORK (at least not with /minimap min 1 test)
InstallCallIn('MiniMapGeometryChanged', false, false, 'x', 'y', 'width', 'height', 'oldX', 'oldY', 'oldWidth', 'oldHeight')
InstallCallIn('ActiveCommandChanged', false, false, 'cmdID', 'cmdType')
InstallCallIn('DrawUnit', true, true, 'unitID', 'drawMode') -- NOT WORKING (?) -- SAYS DEPRECATED (SAD)
InstallCallIn('NanoParticleUpdate', true, false, 'events', 'eventCount', 'gameFrame') -- WORK BUT MIGHT NEED Spring setting NanoParticlesGL4 = 1
InstallCallIn('VisibleAreaDamage', false, false, 'x', 'y', 'z', 'radius', 'endFrame', 'weaponDefID', 'strength')
InstallCallIn('DownloadStarted', false, false, 'id')
InstallCallIn('DownloadProgress', false, false, 'id', 'downloaded', 'total')
InstallCallIn('DownloadFinished', false, false, 'id')
InstallCallIn('DownloadFailed', false, false, 'id', 'errorid')

--- Install ActionHandler callins
local actionHandler = realHandler.actionHandler
if actionHandler then
	-- tricky installation for TryAction()
	local upvKeyAction = GetUpvalue(actionHandler.KeyAction, 'KeyAction')
	local upvTextAction = GetUpvalue(actionHandler.TextAction, 'TextAction')
	if upvKeyAction or upvTextAction then
		local oriTryAction1, oriTryAction2, iup1, iup2
		if upvKeyAction then
			oriTryAction1, iup1 = GetUpvalue(upvKeyAction, 'TryAction')
		end
		if upvTextAction then
			oriTryAction2, iup2 = GetUpvalue(upvTextAction, 'TryAction')
		end
		if oriTryAction1 or oriTryAction2 then
			local oriTryAction = oriTryAction1 or oriTryAction2

			InstallCallIn('TryAction', false, true, 'actionMap', 'cmd', 'optLine', 'optWords', 'isRepeat', 'release')

			local function TryAction(actionMap, cmd, optLine, optWords, isRepeat, release)
				if Script.LuaUI('TryAction') and Script.LuaUI.TryAction(actionMap, cmd, optLine, optWords, isRepeat, release) then
					return true
				end
				return oriTryAction(actionMap, cmd, optLine, optWords, isRepeat, release)
			end

			if oriTryAction1 then
				debug.setupvalue(upvKeyAction, iup1, TryAction)
			end
			if oriTryAction2 then
				debug.setupvalue(upvTextAction, iup2, TryAction)
			end
		end
	end
	---
	for callin, params in pairs({
			KeyAction = {true, 'press', 'key', 'mods', 'isRepeat', 'scanCode', 'actions'},
			TextAction = {true, 'line', '_'},
			AddAction = {false, 'addon', 'cmd', 'func', 'data', 'types', '_'},
			RemoveAction = {false, 'addon', 'cmd', 'types', '_'},
			RemoveWidgetActions = {false, 'addon', '_'},
		}) do
		if actionHandler[callin] then
			actionHandler['ori'..callin] = actionHandler[callin]
			InstallCallIn(callin, false, unpack(params))
			actionHandler[callin] = function(self, ...)
				if Script.LuaUI(callin) and Script.LuaUI[callin](...) and params[1] then
					return true
				end
				actionHandler['ori'..callin](self, ...)
			end
		end
	end
end
----

oriInclude(HELK_CORE_DIR .. "keycodes.lua")
oriInclude(HELK_CORE_DIR .. "lib_funcs.lua", copy(getfenv()) )
f = WG.utilFuncs

oriInclude(HELK_CORE_DIR .. "addon_gl.lua")



local function GetLuaFileName(file)
	local s, e = file:find('[/\\][^/\\]+%.lua$')
	return file:sub(s+1, e)
end

local off = 1

for i, filename in ipairs(apiOrder) do
	local file = HELK_CORE_DIR .. "widgets/" .. filename
	if oriFileExists(file) then
		table.insert(widgetFiles, this_widget_index + off, file)
		Echo(sig .. 'Inserted widget ' .. filename .. ' at #' .. this_widget_index + off)
		off = off + 1
	else
		Echo(sig .. 'WARN IMPORTANT API MISSING: ' .. file)
	end
end

if this_widget_index > 1 then
	-- TODO Find how to unload local widgets that Hel-K need to replace
	local unsortedWidgets = GetLocal(realHandler.Initialize, 'unsortedWidgets')
	if not unsortedWidgets then
		Echo(sig .. 'WARN Couldn\'t retrieve unsortedWidgets to treat loaded widgets!')
	else
		local function IsLocalVersionLoaded(file)
			local filename = GetLuaFileName(file)
			for i, w in ipairs(unsortedWidgets) do
				if not w.whInfo.fromZip and GetLuaFileName(w.whInfo.filename) == filename then
					return true
				end
			end
		end
		Echo(sig .. 'There have already been ' .. (this_widget_index - 1) .. ' widgets loaded before this one, reinserting the failed local ones')
		for i = 1, this_widget_index-1 do
			local file = widgetFiles[i]
			if oriFileExists(file, VFS.RAW) and not IsLocalVersionLoaded(file) then
				if GetLuaFileName(file) ~= this_widget_file then
					local index = this_widget_index + off
					Echo('Local widget ' .. GetLuaFileName(file) .. ' seemingly crashed before Hel-K, reinserting it at #' .. index)
					table.insert(widgetFiles, index, file)
					off = off + 1
				end
			end
		end
	end
end

for i, filename in ipairs(includes) do
	local file = HELK_DIR .. WIDGETS_DIR .. "Include/" .. filename
	if not oriFileExists(file, VFS.RAW) then
		Echo(sig .. 'MISSING FILE: ' .. file)
	end
end
for i, filename in ipairs(importantWidgets) do
	local file = HELK_DIR .. WIDGETS_DIR .. filename
	if not oriFileExists(file, VFS.RAW) then
		Echo(sig .. 'IMPORTANT FILE MISSING: ' .. file)
	end
end





Echo(sig .. 'Main Installation finished.')
