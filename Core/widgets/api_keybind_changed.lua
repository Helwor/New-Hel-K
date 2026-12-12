function widget:GetInfo()
	return {
		name      = "API KeyBind Changed",
		desc      = "Install Homemade Call-In KeyBindChanged(commandName, hotkey, isRemoved, command)", -- I would say even EPIC !
		author    = "Helwor",
		date      = "Dec 2026", --2014-05-3
		license   = "GNU GPL, v2 or later",
		layer     = -10e36,
		handler   = true,
		enabled   = true,
		alwaysStart = true,
	}
end

local function GetCurrentHotkeys()
	local commands = {}
	for k,v in pairs(Spring.GetKeyBindings()) do
		local cmd = commands[v.command]
		if not cmd then
			cmd = v
			cmd.hotkeys = {}
			commands[v.command] = cmd
		end
		if v.boundWith then
			cmd.hotkeys[v.boundWith] = true
		end
	end
	return commands
end
local currentHotkeys = GetCurrentHotkeys()

function widget:KeyBindingsChanged() -- widget:KeyBindingsChanged() can be triggered a billion time, we wait the sequence to end
	updateKeyBinding = true
end
function widget:Update()
	if not updateKeyBinding then
		return
	end
	updateKeyBinding = false
	local newHotkeys = GetCurrentHotkeys()
	if Script.LuaUI('KeyBindChanged') then
		local changedall = {}
		for name, cmd in pairs(newHotkeys) do
			local old = currentHotkeys[name]
			local changed
			if not old then
				changed = {added = cmd.hotkeys, removed = {}}
			else
				for hk in pairs(cmd.hotkeys) do
					if not old.hotkeys[hk] then
						if not changed then changed = {added = {}, removed = {}} end
						changed.added[hk] = true
					end
				end
				for hk in pairs(old.hotkeys) do
					if not cmd.hotkeys[hk] then
						if not changed then changed = {added = {}, removed = {}} end
						changed.removed[hk] = true
					end
				end
			end
			if changed then
				changedall[name] = changed
			end
		end
		for name, cmd in pairs(currentHotkeys) do
			local changed
			if not newHotkeys[name] then
				changed = {added = {}, removed = cmd.hotkeys}
			end
			if changed then
				changedall[name] = changed
			end
		end
		for name, changed in pairs(changedall) do

			-- Echo('Command ' .. name .. ' Hotkey changed: ')
			for hk in pairs(changed.removed) do
				-- Echo('\t\t removed '..readHotkey(hk))
				Script.LuaUI.KeyBindChanged(name, hk, true, currentHotkeys[name])
			end
			for hk in pairs(changed.added) do
				-- Echo('\t\t added '..readHotkey(hk))
				Script.LuaUI.KeyBindChanged(name, hk, false, newHotkeys[name])
			end
		end
	end
	currentHotkeys = newHotkeys
end

WG.InstallCallIn('KeyBindChanged', false, false, 'commandName', 'hotkey', 'isRemoved', 'command')