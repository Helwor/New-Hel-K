-- mod version externalize the function to  draw units range WG.DrawUnitTypeRanges
-- if not Game.modName:find('^Zero-K') then
-- 	-- Echo(" is ", (VFS.LoadFile(LUAUI_DIRNAME .. 'Widgets/unit_show_selected_range.lua', VFS.ZIP) or ''):sub(1, 100))
-- 	VFS.Include(LUAUI_DIRNAME .. 'Widgets/unit_show_selected_range.lua', widget, VFS.ZIP)
-- 	return
-- end
function widget:GetInfo() return {
	name    = "Show selected unit range",
	author  = "very_bad_soldier / versus666, Helwor implement Ballistic Calc",
	date    = "October 21, 2007 / September 08, 2010",
	license = "GNU GPL v2",
	layer   = -1, -- draw after gui_defense_range.lua
	enabled = true,
} end


local Echo = Spring.Echo

local spGetSelUnitsSorted		= Spring.GetSelectedUnitsSorted
local spGetUnitViewPosition		= Spring.GetUnitViewPosition
local spGetUnitRulesParam   	= Spring.GetUnitRulesParam
local spGetUnitWeaponState  	= Spring.GetUnitWeaponState
local spIsGUIHidden 			= Spring.IsGUIHidden
local spGetSelectedUnitsCount 	= Spring.GetSelectedUnitsCount
local spGetUnitPosition			= Spring.GetUnitPosition

local glColor            = gl.Color
local glLineWidth        = gl.LineWidth
local glDrawGroundCircle = gl.DrawGroundCircle
local glVertex           = gl.Vertex
local glCallList         = gl.CallList
local glDeleteList       = gl.DeleteList

local diag = math.diag
local max = math.max

local myPlayerID = Spring.GetMyPlayerID()
local myTeamID = Spring.GetMyTeamID()
local CalcBallisticCircle 		= VFS.Include("LuaUI/Utilities/engine_range_circles.lua")
local MAX_SELECTION = 300
local max_selection = 40
local max_selection_ballistic = 40
local RenderRangeGL4
local use_ballistic = true
local use_engine = false
local render_choice = 'ballistic_shader'
local EMPTY_TABLE = {}
local dbg = false
local force_update = false
local helk_path = 'Hel-K/' .. widget:GetInfo().name
local weapRanges
local lineWidth = 1.2

local buildRangeColor = {0, 0.75, 0, 0.35}
local buildRanges = {}
for defID, def in pairs(UnitDefs) do
	if def.canAssist and def.buildDistance then
		buildRanges[defID] = def.buildDistance
	end
end

options_path = 'Settings/Interface/Defence and Cloak Ranges'
options = {}
options_order = {
	'showselectedunitrange',
	'max_selection',
	'render_choice',
	'max_selection_ballistic',
	'dbg',
}


options.showselectedunitrange = {
	name = 'Show selected unit(s) range(s)',
	type = 'bool',
	value = false,
	OnChange = function (self)
		if self.value then
			widgetHandler:UpdateCallIn("DrawWorldPreUnit")
			widgetHandler:UpdateCallIn("CommandsChanged")
			widget:CommandsChanged()
		else
			widgetHandler:RemoveCallIn("DrawWorldPreUnit")
			widgetHandler:RemoveCallIn("CommandsChanged")
		end
	end,
}
options.max_selection = {
	type = 'number',
	name = 'Max Selection',
	desc = 'Max selection under which we allow drawing of ranges',
	min = 0, max = MAX_SELECTION+1, step = 1,
	value = max_selection,
	update_on_the_fly = true,
	tooltipFunction = function(self)
		if self.value == MAX_SELECTION+1 then
			return 'unlimited'
		else
			return tostring(self.value)
		end
	end,
	OnChange = function(self)
		if self.value == MAX_SELECTION+1 then
			max_selection = math.huge
		else	
			max_selection = self.value
		end
		if widget.CommandsChanged then
			widget:CommandsChanged()
		end
	end,
	path = helk_path,
}
options.render_choice = {
	name = 'Range Display',
	type = 'radioButton',
	value = render_choice,
	items = {
		{key = 'ballistic_shader', name = 'Ballistic by Shader',  desc = 'SUPER FAST, most accurate (few bug)'},
		{key = 'engine',           name = 'Engine',               desc = 'Slow, accurate in most case'},
		{key = 'ballistic',        name = 'Ballistic',            desc = 'SUPER SLOW, most accurate, must be limited to a certain number'},
		{key = 'basic',            name = 'Basic',                desc = 'Slow, only accurate on flat'},

	},
	alwaysOnChange = true,
	OnChange = function (self)
		render_choice = self.value
		RenderRangeGL4 = WG.RenderRangeGL4
		if render_choice == 'ballistic_shader' and not RenderRangeGL4 then
			render_choice = 'ballistic'
		end
		force_update = true
		if widget.CommandsChanged then
			widget:CommandsChanged()
		end
	end,
	path = helk_path,	
}


options.max_selection_ballistic = {
	type = 'number',
	name = 'Max Selection Ballistic',
	desc = 'Max of units under which we calculate ballistic range.\n(if the option Use Ballistic Range is set)',
	min = 0, max = 301, step = 1,
	value = max_selection_ballistic,
	update_on_the_fly = true,
	tooltipFunction = function(self)
		if self.value == 301 then
			return 'unlimited'
		else
			return tostring(self.value)
		end
	end,
	OnChange = function(self)
		if self.value == 301 then
			max_selection_ballistic = math.huge
		else	
			max_selection_ballistic = self.value
		end
		if widget.CommandsChanged then
			widget:CommandsChanged()
		end
	end,
	path = helk_path,
}

options.dbg = {
	name = 'Debug Ranges',
	type = 'bool',
	value = dbg,
	OnChange = function(self)
		dbg = self.value
	end,
	path = helk_path,
	dev = true,
}

local commDefIDs = WG.commDefIDs or {}
WG.commDefIDs = WG.commDefIDs or (function()
	for unitDefID, unitDef in pairs(UnitDefs) do
		if unitDef.customParams.dynamic_comm then
			commDefIDs[unitDefID] = true
		end
	end
	return commDefIDs
end)()
VFS.Include(LUAUI_DIRNAME ..'/Widgets/Include/weap_ranges.lua')

local function TranslateOffY(bx, by, bz, mx, my, mz, offY)
	local dx = mx - bx
	local dy = my - by
	local dz = mz - bz
	local invDist = 1.0 / diag(dx, dy, dz)
	return bx + offY * (invDist * dx), by + offY * (invDist * dy), bz + offY * (invDist * dz)
end

local rawset, type = rawset, type

local default_meta = {
	__index = function(self, strengthIdx)
		local base = self.base
		local t = {1 - strengthIdx / 5, base[2], base[3], base[4]}
		rawset(self, strengthIdx, t)
		return t
	end
}

local strength_meta = {
	__index = function(self, strengthIdx)
		local base = self.base
		local strength = 1 - strengthIdx / 5
		local t = {
			max(base[1] * strength, 0),
			max(base[2] * strength, 0),
			max(base[3] - strength, 0),
			max(base[4] or 0.35, 0),
		}
		rawset(self, strengthIdx, t)
		return t
	end
}

local colorCache = setmetatable({}, {
	__mode = 'k',
	__index = function(self, key)
		local t
		if type(key) == 'boolean' then
			t = setmetatable({base = {0, key and 0.5 or 0, 0, 0.5}}, default_meta)
		else
			t = setmetatable({base = {unpack(key)}}, strength_meta)
		end
		rawset(self, key, t)
		return t
	end
})

local function GetColor(strengthIdx, color, ballistic)
	if color then
		return colorCache[color][strengthIdx]
	end
	return colorCache[not not ballistic][strengthIdx]
end

local function CircleVerts(verts)
	for i = 1, #verts do
		glVertex(verts[i])
	end
	glVertex(verts[1])
end

local lists, templist
do
	lists = setmetatable({}, {__mode = 'k'})
	templist = newproxy(true)
	getmetatable(templist).__gc = function(self)
		if self == templist then
			-- Echo('master proxy collected')
			return
		else
			 local key = lists[self]
			 if key then
			 	-- Echo("delete list... ", key,  lists[key] )
			 	glDeleteList(lists[key] or 0)
			 	lists[key] = nil
			 -- else
			 -- 	Echo('proxy collected, list already deleted via shutdown')
			 end

		end
	end
	getmetatable(templist).__newindex = function(self, key ,list)
		-- Echo('set temp list',key, list)
		lists[key] = list
		lists[self] = key
	end
end
local function KeyMemo(prefix)
	return setmetatable({}, {__index = function(self, i)
		local key = prefix .. i
		rawset(self, i, key)
		return key
	end})
end
local weaponDefKey, offYKey = KeyMemo('weaponDef'), KeyMemo('offY')


local Debug
do
	local wType, heightMod, projectilespeed, myGravity, wName, heightBoostFactor
	local lastTime = os.clock()
	function Debug(defID, rangeInfo, range, idx, bx, bz, by, my, ay)
		local def = UnitDefs[defID]
		local aimposoffset = def.customParams.aimposoffset
		local wDef = rangeInfo['weaponDef'..idx]
		local now = os.clock()
		if now - lastTime > 3 
			or wType ~= wDef.type or heightMod ~= wDef.heightMod or projectilespeed ~= wDef.projectilespeed
			or myGravity ~= wDef.myGravity or wName ~= wDef.name or heightBoostFactor ~= (wDef.heightBoostFactor or -1)
		then
			lastTime = now
			wType, heightMod, projectilespeed, myGravity, wName, heightBoostFactor = wDef.type, wDef.heightMod, wDef.projectilespeed, wDef.myGravity, wDef.name, wDef.heightBoostFactor or -1
			Echo("name ".. tostring(wName),"range " .. tostring(range), "type ".. tostring(wType), "heightMod " .. tostring(heightMod), "projSpeed " .. tostring(projectilespeed), "gravity " .. tostring(myGravity), "heightBoost " .. tostring(heightBoostFactor),
			'\nground', math.round(Spring.GetGroundHeight(bx, bz)),"model.midy " .. math.round(def.model.midy),  "aimposoffset ".. tostring(aimposoffset),'unit y:', math.round(by) ..' (+'..math.round(my-by)..' + '..math.round(ay-my)..' => '..math.round(ay-by)..')', 'own offY '.. math.round(rangeInfo["offY"..idx]))
		end
	end
end


local function DrawRangeCircle(unitID, x, y, z, i, range, rangeInfo, strengthIdx, color, rawcolor, lineWidth, use_ballistic, noYoff, debugMe)
	if not rangeInfo then
		glColor(color)
		glDrawGroundCircle(x, y, z, range, 40)
		return
	end

	local static = rangeInfo.static
	local usecache = static and (not use_ballistic or render_choice ~= 'ballistic_shader') and not dbg

	if not (color and rawcolor) then
		color = GetColor(i, color, use_ballistic)
	end

	local wDef = rangeInfo[weaponDefKey[i]]
	if not noYoff then
		y = y + rangeInfo[offYKey[i]]
	end

	if usecache then
		local cached = lists[unitID .. '-' .. i .. (use_ballistic and 'b' or '')]
		-- Echo('branch cached, choice', render_choice)
		glColor(color)
		if not cached then
			cached = gl.CreateList(
				function()
					if use_ballistic then
						local vertices = (WG.CalcBallisticCircle or CalcBallisticCircle)(x, y, z, range, rangeInfo['weaponDef' .. i])
						gl.BeginEnd(GL.LINE_STRIP, CircleVerts, vertices)
					else
						glDrawGroundCircle(x, y, z, range, 40)
					end
				end
			)
			newproxy(templist)[unitID .. '-' .. i .. (use_ballistic and 'b' or '')] = cached
		end
		glCallList(cached)
		return
	else
		if use_ballistic then
			local allow = not rangeInfo.hasWaterWeapon or rangeInfo.hasOnlyWaterWeapon or wDef.waterWeapon == (y < 0)
			if not allow then
				return
			end
			if render_choice == 'ballistic_shader' then
				-- Echo('debugMe:',noYoff, unitID, x, y  + (noYoff and 0 or rangeInfo['offY' .. i]) , z, range, rangeInfo['weaponDef' .. i], GetRangeColor(strengthIdx, color, use_ballistic))
				RenderRangeGL4(unitID, x, y, z, range, wDef, static, color, lineWidth, force_update)
				-- Echo('branch ballistic_shader, choice', render_choice)
			elseif render_choice == 'engine' then
				-- Echo('branch engine, choice', render_choice)
				glColor(color)
				glDrawGroundCircle(x, y, z, range, 40, 0, wDef.myGravity, wDef.id)
			else
				-- Echo('branch ballistic, choice', render_choice)
				local vertices = (WG.CalcBallisticCircle or CalcBallisticCircle)(x, y, z, range, wDef)
				glColor(color)
				gl.BeginEnd(GL.LINE_STRIP, CircleVerts, vertices)
			end
		else
			-- Echo('branch basic, choice', render_choice)
			glColor(color)
			glDrawGroundCircle(x, y, z, range, 40)
		end
	end

end

local function GetRangeInfoIndex(rangeInfo, weap)
	for idx in ipairs(rangeInfo) do
		if rangeInfo['weaponNum'..idx] == weap then
			return idx
		end
	end
end

local GetRealWeaponPos
do
	local spGetUnitPieceMap = Spring.GetUnitPieceMap
	local spGetUnitPiecePosition = Spring.GetUnitPiecePosition
	local spGetUnitVectors = Spring.GetUnitVectors
	local function GetPieceAbsolutePosition(id, px, py, pz)
		local bx,by,bz = spGetUnitPosition(id)
		local front,top,right = spGetUnitVectors(id)
		return  bx + front[1]*pz + top[1]*py + right[1]*px,
				by + front[2]*pz + top[2]*py + right[2]*px,
				bz + front[3]*pz + top[3]*py + right[3]*px
	end
	function GetRealWeaponPos(unitID, aimPiece)
		local pieceID = spGetUnitPieceMap(unitID)[aimPiece]
		if pieceID then
			return GetPieceAbsolutePosition(unitID, spGetUnitPiecePosition(unitID, pieceID))
		end
	end
end
local knownUnits = setmetatable({},{__mode = 'v'})
local reused = 0

local function DrawComRanges(defID, units, color, rawcolor, lineWidth, isEnemy, use_ballistic, buildDistance, buildRangeColor)
	for i, unitID in ipairs(units) do
		local bx, by, bz, mx, my, mz, ax, ay, az = spGetUnitPosition(unitID, true , true)
		if bx then
			local known = knownUnits[unitID]
			local rangeInfo, idx1, range1, idx2, range2
			if not known then
				rangeInfo = weapRanges[defID]
				weap1 = spGetUnitRulesParam(unitID, "comm_weapon_num_1")
				range1 =  weap1 and spGetUnitWeaponState(unitID, weap1, "range")
				idx1 = weap1 and GetRangeInfoIndex(rangeInfo, weap1)
				weap2 = spGetUnitRulesParam(unitID, "comm_weapon_num_2")
				range2 = weap2 and spGetUnitWeaponState(unitID, weap2, "range")
				idx2 = weap2 and GetRangeInfoIndex(rangeInfo, weap2)
				known = {
					rangeInfo,
					idx1,
					range1,
					idx2,
					range2,
				}
				knownUnits[unitID] = known
			else
				reused = reused + 1
				rangeInfo, idx1, range1, idx2, range2 = known[1], known[2], known[3], known[4], known[5]
			end

			if rangeInfo and range1 then
				if idx1 then
					if dbg then
						Debug(defID, rangeInfo, range1, idx1, bx, bz, by, my, ay)
						-- purely aimPoint from GetUnitPosition in black
						DrawRangeCircle(unitID, ax, ay, az, idx1, range1, rangeInfo, 1, COLORS.black, rawcolor, lineWidth, use_ballistic, true)
						for idx1, range1 in ipairs(rangeInfo) do
							-- orange, get real position of aim pieces of every weapons, aim pieces being pre gathered and hard written
							local wx, wy, wz = GetRealWeaponPos(unitID, rangeInfo['aimFromModel' .. idx1])
							if wx then
								DrawRangeCircle(unitID, wx, wy, wz, idx1, range1, rangeInfo, 1, COLORS.orange, rawcolor, lineWidth, use_ballistic, true)
							end
						end
					end
					if use_ballistic and diag(mx - bx, mz - bz) > 2.05  then -- cheap way to detect unit being inclined (bu aim point x,z can also be offset naturally without the unit beeing inclined)
						ax, ay, az = TranslateOffY(bx, by, bz, mx, my, mz, rangeInfo['offY'..idx1])
						DrawRangeCircle(unitID, ax, ay, az, idx1, range1, rangeInfo, 1, color, rawcolor, lineWidth, use_ballistic, true)
					else
						DrawRangeCircle(unitID, bx, by, bz, idx1, range1, rangeInfo, 1, color, rawcolor, lineWidth, use_ballistic)
					end
				end
				if idx2 and not dbg then
					DrawRangeCircle(unitID, bx, by, bz, idx2, range2, rangeInfo, 2, color, rawcolor, lineWidth, use_ballistic)
				end
			end
			if buildDistance and buildDistance > 32 then
				DrawRangeCircle(unitID, bx, by, bz, 1, buildDistance, false, 2, buildRangeColor, rawcolor, lineWidth, false, true)
			end
		end
	end
end

local function DrawComRangesPairs(defID, units, color, rawcolor, lineWidth, isEnemy, use_ballistic, buildDistance, buildRangeColor)
	for unitID in pairs(units) do
		local bx, by, bz, mx, my, mz, ax, ay, az = spGetUnitPosition(unitID, true , true)
		if bx then
			local known = knownUnits[unitID]
			local rangeInfo, idx1, range1, idx2, range2
			if not known then
				rangeInfo = weapRanges[defID]
				weap1 = spGetUnitRulesParam(unitID, "comm_weapon_num_1")
				range1 =  weap1 and spGetUnitWeaponState(unitID, weap1, "range")
				idx1 = weap1 and GetRangeInfoIndex(rangeInfo, weap1)
				weap2 = spGetUnitRulesParam(unitID, "comm_weapon_num_2")
				range2 = weap2 and spGetUnitWeaponState(unitID, weap2, "range")
				idx2 = weap2 and GetRangeInfoIndex(rangeInfo, weap2)
				known = {
					rangeInfo,
					idx1,
					range1,
					idx2,
					range2,
				}
				knownUnits[unitID] = known
			else
				reused = reused + 1
				rangeInfo, idx1, range1, idx2, range2 = known[1], known[2], known[3], known[4], known[5]
			end

			if rangeInfo and range1 then
				if idx1 then
					if dbg then
						Debug(defID, rangeInfo, range1, idx1, bx, bz, by, my, ay)
						-- purely aimPoint from GetUnitPosition in black
						DrawRangeCircle(unitID, ax, ay, az, idx1, range1, rangeInfo, 1, COLORS.black, rawcolor, lineWidth, use_ballistic, true)
						for idx1, range1 in ipairs(rangeInfo) do
							-- orange, get real position of aim pieces of every weapons, aim pieces being pre gathered and hard written
							local wx, wy, wz = GetRealWeaponPos(unitID, rangeInfo['aimFromModel' .. idx1])
							if wx then
								DrawRangeCircle(unitID, wx, wy, wz, idx1, range1, rangeInfo, 1, COLORS.orange, rawcolor, lineWidth, use_ballistic, true)
							end
						end
					end
					if use_ballistic and diag(mx - bx, mz - bz) > 2.05  then -- cheap way to detect unit being inclined (bu aim point x,z can also be offset naturally without the unit beeing inclined)
						ax, ay, az = TranslateOffY(bx, by, bz, mx, my, mz, rangeInfo['offY'..idx1])
						DrawRangeCircle(unitID, ax, ay, az, idx1, range1, rangeInfo, 1, color, rawcolor, lineWidth, use_ballistic, true)
					else
						DrawRangeCircle(unitID, bx, by, bz, idx1, range1, rangeInfo, 1, color, rawcolor, lineWidth, use_ballistic)
					end
				end
				if idx2 and not dbg then
					DrawRangeCircle(unitID, bx, by, bz, idx2, range2, rangeInfo, 2, color, rawcolor, lineWidth, use_ballistic)
				end
			end
			if buildDistance and buildDistance > 32 then
				DrawRangeCircle(unitID, bx, by, bz, 1, buildDistance, false, 2, buildRangeColor, rawcolor, lineWidth, false, true)
			end
		end
	end
end


-- ENGINE BUG : as of Feb 2026. The unit start aiming its weapon when the target is in reach of the weapon, the problem is that when it start aiming, the weapon move and then can become of reach.
-- which results in a back and forth loop movement of the weapons
-- Fix would be to test from the weapon's position when it's ready to shoot and not its current position
-- this rare case is particularily visible with the detriment
local function DrawUnitsRanges(defID, units, color, rawcolor, lineWidth, use_ballistic, buildDistance, buildRangeColor)
	local rangeInfo = weapRanges[defID]
	if rangeInfo then
		for _, unitID in ipairs(units) do
			local bx, by, bz, mx, my, mz, ax, ay, az = spGetUnitPosition(unitID, true , true)
			if bx then
				for idx, range in ipairs(rangeInfo) do
					local weap = rangeInfo['weaponNum' .. idx]
					if dbg then
						Debug(defID, rangeInfo, range, idx, bx, bz, by, my, ay)
						-- purely aimPoint from GetUnitPosition
						DrawRangeCircle(unitID, ax, ay, az, idx, range, rangeInfo, 1, COLORS.black, rawcolor, lineWidth, use_ballistic, true)
						for idx, range in ipairs(rangeInfo) do
							-- orange, get real position of aim pieces of every weapons, aim pieces being gathered and hard written
							local wx, wy, wz = GetRealWeaponPos(unitID, rangeInfo['aimFromModel' .. idx])
							if wx then
								DrawRangeCircle(unitID, wx, wy, wz, idx, range, rangeInfo, 1, COLORS.orange, rawcolor, lineWidth, use_ballistic, true)
							end
						end
					end
					if use_ballistic and diag(mx - bx, mz - bz) > 2.05  then -- imperfect but cheaper, unit is inclined (but aim point x,z can also be offset naturally without the unit beeing inclined)
						ax, ay, az = TranslateOffY(bx, by, bz, mx, my, mz, rangeInfo['offY'..idx])
						DrawRangeCircle(unitID, ax, ay, az, idx, range, rangeInfo, idx, color, rawcolor, lineWidth, use_ballistic, true)
					else
						DrawRangeCircle(unitID, bx, by, bz, idx, range, rangeInfo, idx, color, rawcolor, lineWidth, use_ballistic, false)
					end
					if dbg then -- that's enough of a spam, let's show only the first weapon
						break
					end
				end
				if buildDistance and buildDistance > 32 then
					DrawRangeCircle(unitID, bx, by, bz, 1, buildDistance, false, 2, buildRangeColor, rawcolor, lineWidth, false, true)
				end
			end
		end
	end
end

local function DrawUnitsRangesPairs(defID, units, color, rawcolor, lineWidth, use_ballistic, buildDistance, buildRangeColor)
	local rangeInfo = weapRanges[defID]
	if rangeInfo then
		for unitID in pairs(units) do
			local bx, by, bz, mx, my, mz, ax, ay, az = spGetUnitPosition(unitID, true , true)
			if bx then
				for idx, range in ipairs(rangeInfo) do
					-- local weap = rangeInfo['weaponNum' .. idx]
					if dbg then
						Debug(defID, rangeInfo, range, idx, bx, bz, by, my, ay)
						-- purely aimPoint from GetUnitPosition
						DrawRangeCircle(unitID, ax, ay, az, idx, range, rangeInfo, 1, COLORS.black, rawcolor, lineWidth, use_ballistic, true)
						for idx, range in ipairs(rangeInfo) do
							-- orange, get real position of aim pieces of every weapons, aim pieces being gathered and hard written
							local wx, wy, wz = GetRealWeaponPos(unitID, rangeInfo['aimFromModel' .. idx])
							if wx then
								DrawRangeCircle(unitID, wx, wy, wz, idx, range, rangeInfo, 1, COLORS.orange, rawcolor, lineWidth, use_ballistic, true)
							end
						end
					end
					if use_ballistic and diag(mx - bx, mz - bz) > 2.05  then -- imperfect but cheaper, unit is inclined (but aim point x,z can also be offset naturally without the unit beeing inclined)
						ax, ay, az = TranslateOffY(bx, by, bz, mx, my, mz, rangeInfo['offY'..idx])
						DrawRangeCircle(unitID, ax, ay, az, idx, range, rangeInfo, idx, color, rawcolor, lineWidth, use_ballistic, true)
					else
						DrawRangeCircle(unitID, bx, by, bz, idx, range, rangeInfo, idx, color, rawcolor, lineWidth, use_ballistic, false)
					end
					if dbg then -- already treated all weapons
						break
					end
				end
				if buildDistance and buildDistance > 32 then
					DrawRangeCircle(unitID, bx, by, bz, 1, buildDistance, false, 2, buildRangeColor, rawcolor, lineWidth, false, true)
				end
			end
		end
	end
end


local function DrawUnitTypeRanges(defID, units, use_ballistic, color, rawcolor, lineWidth, isEnemy, keyTable)
	local buildDistance = buildRanges[defID]
	if lineWidth then
		glLineWidth(lineWidth)
	end
	if keyTable then
		if commDefIDs[defID] then -- Dynamic comm have different ranges and different weapons activated
			DrawComRangesPairs(defID, units, color, rawcolor, lineWidth, isEnemy, use_ballistic, buildDistance, buildRangeColor)
		else
			DrawUnitsRangesPairs(defID, units, color, rawcolor, lineWidth, use_ballistic, buildDistance, buildRangeColor)
		end
	else
		if commDefIDs[defID] then -- Dynamic comm have different ranges and different weapons activated
			DrawComRanges(defID, units, color, rawcolor, lineWidth, isEnemy, use_ballistic, buildDistance, buildRangeColor)
		else
			DrawUnitsRanges(defID, units, color, rawcolor, lineWidth, use_ballistic, buildDistance, buildRangeColor)
		end
	end
	if lineWidth then
		glLineWidth(1)
	end
end

-- local to = 0
-- function widget:Update(dt)
-- 	to = to + dt
-- 	if to >= 100 then
-- 		Echo('reused', reused,'size of known',table.size(knownUnits))
-- 		to = 0
-- 	end
-- end


local selUnits, selCount

function widget:CommandsChanged()
	force_update = true
	selCount = spGetSelectedUnitsCount()
	if selCount <= max_selection then
		selUnits = WG.selectionDefID or spGetSelUnitsSorted()
	else
		selUnits = EMPTY_TABLE
	end
	lineWidth = math.max(0.5, 1.2 - Spring.GetSelectedUnitsCount() / 400)
end

function widget:PlayerChanged(playerID)
	if playerID == myPlayerID then
		local newTeamID = Spring.GetMyTeamID()
		if newTeamID ~= myTeamID then
			myTeamID = newTeamID
			force_update = true
		end
	end
end
function widget:DrawWorldPreUnit()
	if spIsGUIHidden() or not next(selUnits) then
		return
	end

	gl.DepthTest(false)
	glLineWidth(lineWidth)
	gl.Blending(GL.SRC_ALPHA, GL.ONE_MINUS_SRC_ALPHA)
	local use_ballistic = render_choice == 'engine' or render_choice:find('ballistic')
	if options.showselectedunitrange.value then
		for defID, units in pairs(selUnits) do
			DrawUnitTypeRanges(defID, units, use_ballistic --[[and selCount <= max_selection_ballistic]], nil, false, lineWidth)
		end
	end
	gl.DepthTest(true)
	glLineWidth(1.0)
	glColor(1, 1, 1, 1)
	force_update = false
end

function WidgetInitNotify(w, name, loading)
	if name:find('Range') then
		local _RenderRangeGL4 = WG.RenderRangeGL4
		if RenderRangeGL4 ~= _RenderRangeGL4 then
			options.render_choice:OnChange()
		end
	end
end

WidgetRemoveNotify = WidgetInitNotify


function widget:Initialize()
	widgetHandler:RemoveCallIn("DrawWorldPreUnit")
	widgetHandler:RemoveCallIn("CommandsChanged")
	WG.DrawUnitTypeRanges = DrawUnitTypeRanges
	weapRanges = WG.weapRanges
	RenderRangeGL4 = WG.RenderRangeGL4
end

function widget:Shutdown()
	WG.DrawUnitTypeRanges = nil
	for k, list in pairs(lists) do -- don't wait for auto collection
		if tonumber(list) then
			gl.DeleteList(list)
		end
		lists[k] = nil
	end
	templist = nil
end

if f then
	f.DebugWidget(widget)
end