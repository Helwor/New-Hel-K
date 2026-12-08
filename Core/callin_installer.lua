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

local function CreateCallInFunction(ciName, iter, isBlocking, ...)
	local code = [[
		-- ]]..ciName..[[(]]..writevararg(...)..[[)
		local tracy, iter, isBlocking = tracy, iter, isBlocking
		return function(]]..writevararg('self', ...)..[[)
			tracy.ZoneBeginN("W:]]..ciName..[[")
			local ret
			for _, w in iter(self[']]..ciName..[[List']) do
				tracy.ZoneBeginN("W:]]..ciName..[[:" .. w.whInfo.name)
				ret =  w:]]..ciName..[[(]]..writevararg(...)..[[)
				tracy.ZoneEnd()
				if isBlocking and ret then
					break
				end
			end
			tracy.ZoneEnd()
			if isBlocking then
				return ret
			end
		end
	]]
	local chunk = assert(loadstring(code))
	setfenv(chunk, {iter = iter, tracy = tracy, isBlocking = isBlocking})
	local func = chunk()
	setfenv(func, {})
	return func
end

local function InstallCallIn(ciName, reverse, isBlocking, ...)
	local subsig = '['..this..']: '
	if widgetHandler[ciName .. 'List'] and widgetHandler[ciName] then
		Echo(subsig .. ciName .. ' CallIn already implemented.')
		return
	end
	local iter
	if reverse then
		reverseCallInMap[ciName] = true
		iter = r_ipairs
	else
		flexCallInMap[ciName] = true
		iter = ipairs
	end
	table.insert(callInLists, ciName)
	widgetHandler[ciName .. 'List'] = {}
	widgetHandler[ciName] = CreateCallInFunction(ciName, iter, isBlocking, ...)
	Echo(subsig .. 'Successfully installed '.. ciName ..'('..writevararg(...)..')')
end

Echo(sig .. 'Successfully implemented ' .. this)

WG.InstallCallIn = InstallCallIn

return InstallCallIn

