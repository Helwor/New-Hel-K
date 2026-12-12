local description_extra = ''
function widget:GetInfo()
	return {
		name    = "Hel-K Launcher",
		desc    = "Inject Hel-K system before other widgets load, file name must start with -" .. description_extra,
		author  = "Helwor",
		date    = "2026",
		license = "GNU GPL v2 or later",
		layer   = -1e36, -- currently layer does matter only for the callins order, but maybe in the future, a preloading of the getinfo will order the loading of widgets
		-- alwaysStart = true,
		enabled = true,
		handler = true,
	}
end
local Echo = Spring.Echo

local sig = '['..widget.GetInfo().name..']: '
local initialized = false
options_path = widget.GetInfo().name
options = {
	active = {
		name = 'Active',
		desc = 'Toggling will reload immediately LuaUI'..description_extra,
		type = 'bool',
		value = true,
		OnChange = function(self)
			if initialized then
				Spring.SendCommands('luaui reload')
			end
		end
	},

}

local function Warn(msg)
	description_extra = description_extra .. '\n' .. msg
	if not options.warn then
		options.warn = {
			name = '[WARNING]',
			type = 'text',
			value = '',
		}
	end
	options.warn.value = options.warn.value..msg..'\n'
	Echo(msg)
end


function widget:Update()
	initialized = true
	widgetHandler:RemoveWidgetCallIn('Update', widget)
end


local CONFIG_FILENAME    = LUAUI_DIRNAME .. 'Config/ZK_data.lua'
if VFS.FileExists(CONFIG_FILENAME) then 
	local cadata = VFS.Include(CONFIG_FILENAME)
	local epicConf = cadata and cadata['EPIC Menu'] and cadata['EPIC Menu'].config
	if epicConf and options.active then
		local key = 'epic_' .. widget.GetInfo().name:gsub(' ', '_') .. '_active'
		if epicConf[key] == false then
			Warn(sig..'User disabled Hel-K, installation cancelled.')
			return
		end
	end
end

if WG.utilFuncs then
	Echo(sig .. 'Hel-K is already installed at '..tostring(HELK_DIR)..'.')
	widget.status = 'Hel-K Detected at ' .. tostring(HELK_DIR) .. ' and successfully installed.'
	return
end
---------------------
VFS.FileExists = VFS.oriFileExists or VFS.FileExists
VFS.LoadFile   = VFS.oriLoadFile   or VFS.LoadFile
VFS.Include    = VFS.oriInclude    or VFS.Include

---------------------
-- Check if user have disabled it




local function IsZKGame()
	local matching = function(v)
		return v:lower():find('zk')
			or v:lower():find('zero%-k')
			or v:lower():find('zerok')
	end
	local modinfo
	if VFS.FileExists('modinfo.lua', VFS.ZIP) then
		local ok, res = pcall(VFS.Include, 'modinfo.lua', {}, VFS.ZIP)
		modinfo = ok and type(res) == 'table' and res
	end
	if modinfo then
		Echo('[GAME MOD]:')
		for k, v in pairs(modinfo) do
			Echo('\t'..tostring(k).. ' = ' .. tostring(v))
		end
		local keys = {
			name = true,
			shortname = true,
			game = true,
			shortgame = true,
			depend = true
		}
		for key, v in pairs(modinfo) do
			if type(key) == 'string' and keys[key:lower()] then
				if type(v) == 'table' then
					for i, v in pairs(v) do
						if type(v) == 'string' and matching(v) then
							return key ..  ' = ' .. v
						end
					end
				elseif type(v) == 'string' and matching(v) then
					return key ..  ' = ' .. v
				end
			end
		end
	end
	local legal = VFS.FileExists('legal.txt', VFS.ZIP) and VFS.LoadFile('legal.txt', VFS.ZIP)
	return legal and legal:find('Zero%-K') and 'legal.txt'
end

local okreason = IsZKGame()
if not okreason then
	Warn(sig .. 'No Zerok-K game detected. Installation aborted (see infolog.txt).')    
	return true
else
	Echo(sig .. 'Zero-K based game detected (' .. okreason .. '). Proceeding install...')
end

local RecursionSearchByLevel
do
	local spGetTimer = Spring.GetTimer
	local spDiffTimers = Spring.DiffTimers
	local SubDirs = VFS.SubDirs
	local FileExists = VFS.oriFileExists or VFS.FileExists

	function RecursionSearchByLevel(file, mode, dir, checkfunc, max, maxtime, ignore)
		if not checkfunc then
			checkfunc = function(dir, file)
				return FileExists(dir .. file)
			end
		end
		dir = dir or ''
		max = max or 8
		maxtime = maxtime or 6
		ignore = ignore or {}

		if checkfunc(dir, file) then
			return dir, 0, 0, 0, false, false
		end
		if max == 0 then
			return false, 0, 0, 0, true, false
		end
		local at = 1
		local checked = 0
		local timer = spGetTimer()
		local function Elapsed()
			return spDiffTimers(spGetTimer(), timer)
		end
		local current_subdirs = SubDirs(dir, '*', mode)
		while at <= max do
			for i, subdir in ipairs(current_subdirs) do
				checked = checked + 1
				if checkfunc(subdir, file) then
					return subdir, checked, at, Elapsed(), false, false
				end
				if i % 50 == 0 and Elapsed() > maxtime then
					return false, checked, at, Elapsed(), false, true
				end
			end

			if Elapsed() > maxtime then
				return false, checked, at, Elapsed(), false, true
			end

			if at == max then
				return false, checked, at, Elapsed(), true, false
			end

			local belowLevel, b = {}, 0
			if at < max then
				for i, subdir in ipairs(current_subdirs) do
					if not ignore[subdir:match('[^/]+/$')] then
						for i, below_dir in ipairs(SubDirs(subdir, '*', mode)) do
							b = b + 1
							belowLevel[b] = below_dir
						end
					end
					if i % 50 == 0 and Elapsed() > maxtime then
						return false, checked, at, Elapsed(), false, true
					end
				end
			end
			if b == 0 then
				return false, checked, at, Elapsed(), true, false
			end
			at = at + 1
			current_subdirs = belowLevel
		end
	end
end


local ENTRY_POINT = 'helk_core.lua'
local CORE_SUB_DIR = 'Core/'
local VERIF_FILE = 'lib_funcs.lua'
local START_SEARCH_DIR = ''
local max_recursion = 6
local FileExists = VFS.FileExists

local VFS_RAW = VFS.RAW
local function IsHelk(dir, file)
	if FileExists(dir .. file, VFS_RAW) then
		local strdir = (dir == '' and 'root of game install' or dir)
		if FileExists(dir .. CORE_SUB_DIR .. VERIF_FILE, VFS_RAW) then
			Echo(sig .. 'Found Hel-K entry point ' .. file .. ' at ' .. strdir)
			return true
		else
			Echo(sig .. '[WARN] Found Hel-K entry point ' .. file .. ' at ' .. strdir, 'but its ' .. CORE_SUB_DIR .. ' folder doesn\'t exists or doesn\'t contains ' .. VERIF_FILE)
		end
	end
end

local ignore = {
	['pool/'] = true,
	['cache/'] = true,
	['packages/'] = true,
	['rapid/'] = true,
	['engine/'] = true,
}

Echo(sig .. 'Searching for Hel-K entry point in directories ...')
----
local HELK_DIR, checked, level, time, levelout, timeout = RecursionSearchByLevel(ENTRY_POINT, VFS.RAW, START_SEARCH_DIR, IsHelk, max_recursion, 4, ignore)
----
if HELK_DIR then
	Echo(sig.. checked .. ' directories have been checked in ' .. time ..  ' seconds.')
	local location = (HELK_DIR == '' and 'game install root' or HELK_DIR)
	if HELK_DIR == '' or HELK_DIR == 'LuaUI/' or HELK_DIR == 'LuaUI/Widgets/' then
	    Warn(sig .. '[FATAL] Hel-K folder found as ' ..  location ..' but must live in its own dedicated folder, not in the game folders themselves. ')
	    return
	end
	Echo(sig .. 'Hel-K location set to ' .. HELK_DIR)
else
	if levelout then
		Warn(sig .. '[FATAL] Search has checked ' .. checked .. ' directories ' .. level .. ' levels deep and found nothing!')
	elseif timeout then
		Warn(sig..'[FATAL] Recursion search taking too long: '.. totaltime.. '. Search stopped at level ' .. level .. ' with ' .. checked .. 'directories checked.')
	end
	Warn(sig..'[FATAL] Make sure you placed your Hel-K folder not too deep in your game install (max depth search: '..max_recursion ..')')
	return
end

_G = getfenv(newproxy)
_G.HELK_DIR = HELK_DIR
_G.CORE_SUB_DIR = CORE_SUB_DIR
-- VFS.Include(HELK_DIR .. ENTRY_POINT, nil, VFS.RAW_FIRST)
local success, err = pcall(VFS.Include, HELK_DIR .. ENTRY_POINT, getfenv(), VFS.RAW_FIRST)
if not success then
	Warn(sig..'[FATAL] Hel-K Core Failed to install (old replay?): '..tostring(err))
	return
end

widget.status = 'Hel-K Detected at ' .. HELK_DIR .. ' and successfully installed.'