-- Call-In Installer for Hel-K (Zero-K widget patch)
-- author: Helwor
-- date: Dec 2026
-- license: GNU GPL, v2 or later

local Echo = Spring.Echo
local sig = '[Hel-K]: '
local this = 'Call-In Installer'

----- Helpers
local function r_iter(tbl, key)
	if (key <= 1) then
		return nil
	end
	-- next idx, next val
	return (key - 1), tbl[key - 1]
end

local function r_ipairs(tbl)
	return r_iter, tbl, (1 + #tbl)
end

local function GetRealHandler()
	if widgetHandler.LoadWidget then
		return widgetHandler
	else
		local i, n = 0, true
		local v
		while n do
			i=i+1
			n,v=debug.getupvalue(widgetHandler.RemoveCallIn, i)
			if n == 'self' and type(v)=='table' and v.LoadWidget then
				return v
			end
		end
	end
end

local function GetUpvalue(func, name)
	local i, n = 0, true
	local v
	while n do
		i=i+1
		n, v = debug.getupvalue(func, i)
		if n == name then
			return v
		end
	end
end

local function writevararg(...)
	return table.concat({...}, ', ')
end

----

local _G = getfenv(newproxy)
if not _G then
	Echo(sig .. 'FAILED TO IMPLEMENT ' .. this .. ' -> COULDN\'T GET _G')
	return false
end

local wh = GetRealHandler()
if not wh then
	Echo(sig .. 'FAILED TO IMPLEMENT ' .. this .. ' -> NO REAL WIDGETHANDLER FOUND')
	return false
end
widgetHandler = wh
local flexCallInMap = GetUpvalue(widgetHandler.UpdateCallIn, 'flexCallInMap')
local reverseCallInMap = GetUpvalue(widgetHandler.UpdateWidgetCallIn, 'reverseCallInMap')
local callInLists = GetUpvalue(widgetHandler.UpdateCallIns, 'callInLists')
local tracy = _G.tracy

if not (flexCallInMap and callInLists and reverseCallInMap and tracy) then
	Echo(sig .. 'FAILED TO IMPLEMENT ' .. this .. ' -> MISSING UPVALUE: flexCallInMap', flexCallInMap, 'callInLists', callInLists, 'reverseCallInMap', reverseCallInMap, 'tracy', tracy)
	return false
end
local engineCallInList = Script.GetCallInList()
local function CreateCallInFunction(ciName, iter, isController, ...)
	local code = [[
		-- ]]..ciName..[[(]]..writevararg(...)..[[)
		local tracy, iter, isController = tracy, iter, isController
		return function(]]..writevararg('self', ...)..[[)
			tracy.ZoneBeginN("W:]]..ciName..[[")
			local ret
			for _, w in iter(self[']]..ciName..[[List']) do
				tracy.ZoneBeginN("W:]]..ciName..[[:" .. w.whInfo.name)
				ret =  w:]]..ciName..[[(]]..writevararg(...)..[[)
				tracy.ZoneEnd()
				if isController and ret then
					break
				end
			end
			tracy.ZoneEnd()
			if isController then
				return ret
			end
		end
	]]
	local chunk = assert(loadstring(code))
	setfenv(chunk, {iter = iter, tracy = tracy, isController = isController})
	local func = chunk()
	setfenv(func, {})
	return func
end

local function InstallCallIn(ciName, reverse, isController, ...)
	local subsig = '['..this..']: '
	if widgetHandler[ciName .. 'List'] and widgetHandler[ciName] then
		Echo(subsig .. ciName .. ' CallIn already implemented.')
		return
	end
	local callin = engineCallInList[ciName]
	if not callin then
		Echo(subsig .. '[WARN] The CallIn ' .. ciName .. ' doesn\'t seem to exists.')
	end
	local iter
	if reverse then
		reverseCallInMap[ciName] = true
		iter = r_ipairs
	else
		flexCallInMap[ciName] = true
		iter = ipairs
	end
	local found = false
	for i, name in ipairs(callInLists) do
		if name == ciName then
			found = true
			break
		end
	end
	if not found then
		table.insert(callInLists, ciName)
	end
	widgetHandler[ciName .. 'List'] = {}
	isController = isController or callin and callin.controller
	widgetHandler[ciName] = CreateCallInFunction(ciName, iter, isController, ...)
	local typeCI = (callin and (callin.unsynced and 'Uns' or 'S')..'ynced ') or 'Custom '
	Echo(subsig .. 'Successfully installed '.. typeCI .. (isController and '(controller) ' or '') .. ciName ..'('..writevararg(...)..')')
end

Echo(sig .. 'Successfully implemented ' .. this)

WG.InstallCallIn = InstallCallIn

return InstallCallIn

