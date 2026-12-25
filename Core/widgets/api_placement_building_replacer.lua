function widget:GetInfo()
	return {
		name      = "API Placement building Replacer",
		desc      = "Replace building placement of the engine for rescaled models and modified placement position"
					.."\nService via WG.ReplaceBuildingPlacement(defID, teamID, facing, engPosX, engPosY, engPosZ,  px, py, pz, scale)",
		author    = "Helwor",
		version   = "v1",
		date      = "nov 2026",
		license   = "GNU GPL, v2 or later",
		layer     = 998, -- after DrawTerra2 (rendering callins are reversed)
		enabled   = true,
	}
end
-- TODO: Make Custom grid to prevent it masking the model
local debugging = false
local sig = '['..widget:GetInfo().name..']: '

local spGetActiveCommand = Spring.GetActiveCommand
local spGetBuildFacing   = Spring.GetBuildFacing
local spGetMouseState    = Spring.GetMouseState
local spGetMyTeamID      = Spring.GetMyTeamID
local spTraceScreenRay   = Spring.TraceScreenRay
local spGetGroundHeight  = Spring.GetGroundHeight
local spDiffTimers       = Spring.DiffTimers
local spGetTimer         = Spring.GetTimer

local glDepthTest     = gl.DepthTest
local glPushMatrix    = gl.PushMatrix
local glTranslate     = gl.Translate
local glScale         = gl.Scale
local glPopMatrix     = gl.PopMatrix
local glColor         = gl.Color
local glCreateList    = gl.CreateList
local glDeleteList    = gl.DeleteList
local glCallList      = gl.CallList
local glUnitShape     = gl.UnitShape
local glPolygonOffset = gl.PolygonOffset
local glRotate        = gl.Rotate
local glDepthMask     = gl.DepthMask
local glPolygonMode   = gl.PolygonMode
local glDepthTest     = gl.DepthTest
local glPushAttrib    = gl.PushAttrib
local glPopAttrib     = gl.PopAttrib

local GL_LEQUAL         = GL.LEQUAL
local GL_ALWAYS         = GL.ALWAYS
local GL_FRONT_AND_BACK = GL.FRONT_AND_BACK
local GL_FILL           = GL.FILL

local floor = math.floor
local abs   = math.abs
local clamp = math.clamp
local huge  = math.huge
local max   = math.max
local min   = math.min

local clock = os.clock

local UnitDefs = UnitDefs

local rawdraw = false
local autotest = 10

options_path = 'Hel-K/'..widget:GetInfo().name
options = {
	rawdraw = {
		name = 'Don\'t use Call List',
		type = 'bool',
		value = rawdraw,
		OnChange = function(self)
			rawdraw = self.value
		end
	}
}

local myPlayerID = Spring.GetMyPlayerID()
local drawList
local leftClick
local defID, teamID, facing, engPosX, engPosY, engPosZ, px, py, pz, scale, gy -- memorize current params to lessen work
local mexDefID = (UnitDefNames['staticmex'] or {id = -1}).id
local geoDefID = (UnitDefNames['energygeo'] or {id = -1}).id
local mapSizeX, mapSizeZ = Game.mapSizeX, Game.mapSizeZ


local ATTRIB_MASK = GL.COLOR_BUFFER_BIT + GL.DEPTH_BUFFER_BIT + GL.POLYGON_BIT + GL.CURRENT_BIT

local new = false

local info

local rescaleUnitDefIDs = {}
local offsetUnitDefIDs = {}
for i = 1, #UnitDefs do
	local scale = tonumber(UnitDefs[i].customParams.model_rescale)
	local offset = tonumber(UnitDefs[i].customParams.model_zoffset)
	if scale and scale ~= 1 and scale > 0 then
		rescaleUnitDefIDs[i] = scale
	end
	if offset and offset ~= 0 then
		offsetUnitDefIDs[i] = offset
	end
end

local function ComputeBuildHeight(defID, x , z)
	local def = UnitDefs[defID]
    if not (def.isImmobile and def.levelGround ~= false) then
        local h = spGetGroundHeight(x, z)
        return def.floatOnWater and max(h, 0) or h
    end
    local dif = def.maxHeightDif or huge
    local mx, mz = mapSizeX / 8, mapSizeZ / 8
    local px = floor((x - 4) / 8)
    local pz = floor((z - 4) / 8)
    local x1 = clamp(px, 0, mx)
    local z1 = clamp(pz, 0, mz)
    local x2 = clamp(x1 + 1, 0, mx)
    local z2 = clamp(z1 + 1, 0, mz)
    local sum, n = 0, 0
    local minH, maxH = -huge, huge
    for xi = x1, x2 do
        for zi = z1, z2 do
            local h = spGetGroundHeight(xi * 8, zi * 8)
            sum, n = sum + h, n + 1
            minH = max(minH, h - dif)
            maxH = min(maxH, h + dif)
        end
    end
    local avg = sum / n
    if avg < minH and minH < maxH then avg = minH + 0.01 end
    if avg > maxH and maxH > minH then avg = maxH - 0.01 end
    if avg < 0 and def.floatOnWater then avg = -(def.waterline or 0) end
    return avg
end

local lastdefID, lastx, lastz, lasty
local function GetBuildHeight(defID, x, z)
	local time = clock()
	if lastdefID == defID and lastx == x and lastz == z and time - (lasttime or 0) < 1 then
		return lasty
	end
	local y = ComputeBuildHeight(defID, x, z)
    lastdefID, lastx, lasty, lastz, lasttime = defID, x, y, z, time
    return y
end

local function Draw(defID, teamID, facing, engPosX, engPosY, engPosZ,  px, py, pz, scale, gy)
	-- simpler, no stencil
	glPushAttrib(ATTRIB_MASK)
	-- if gy and abs(py - gy) > 7 then
	-- 	glDepthTest(GL_ALWAYS)
	-- else
	-- 	glDepthTest(GL_LEQUAL)
	-- end
	glDepthTest(GL_LEQUAL)
	glPushMatrix()
	glTranslate(px, py, pz)
	if facing ~= 0 then
		glRotate((facing or 0) * 90, 0, 1, 0)
	end
	if scale ~= 1 then
		glScale(scale, scale, scale)
	end
	glColor(1,1,1,1)
	glUnitShape(defID, teamID, false, true, false)
	glPopMatrix()
	if engPosX and defID ~= mexDefID and defID ~= geoDefID then
		glColor(0,0,0,0)
		glDepthMask(true)
		glPushMatrix()
		glTranslate(engPosX, engPosY, engPosZ)
		if facing ~= 0 then
			glRotate((facing or 0) * 90, 0, 1, 0)
		end
		---- old using box
		-- local model = UnitDefs[defID].model
		-- gl.Utilities.DrawMyBox(model.minx - 1 , model.miny - 1  , model.minz - 1 , model.maxx + 1 , model.maxy + 1 , model.maxz + 1 )
		---- better with model using polygon offset
		glPolygonOffset(-1, -1)
		glPolygonMode(GL_FRONT_AND_BACK, GL_FILL)
		glUnitShape(defID, teamID, true, true, true)
		glPopMatrix()
	end
	glPopAttrib()

	-------------
end

local function GetPlacementCoords(defID, x, y, z, facing)
	local offFacing = (facing == 1 or facing == 3)
	
	local def = UnitDefs[defID]
	local footX = def.xsize/2
	local footZ = def.zsize/2
	
	if offFacing then
		footX, footZ = footZ, footX
	end
	
	local oddX = (footX%2)*8
	local oddZ = (footZ%2)*8
	
	local pointX = floor((x + 8 - oddX)/16)*16 + oddX
	local pointZ = floor((z + 8 - oddZ)/16)*16 + oddZ
	local pointY = spGetGroundHeight(pointX, pointZ)
	if def.floatOnWater and pointY < 0 then
		pointY = 0
	end
	return pointX, pointY, pointZ
end

local function ReplaceBuildingPlacement(_defID, _teamID, _facing, _engPosX, _engPosY, _engPosZ,  _px, _py, _pz, _scale, _gy)
	_teamID = _teamID or 0
	_facing = _facing or 0
	_scale  = _scale or 1
	if defID ~= _defID
		or px      ~= _px
		or py      ~= _py
		or pz      ~= _pz
		or engPosX ~= _engPosX
		or engPosY ~= _engPosY
		or engPosZ ~= _engPosZ
		or teamID  ~= _teamID
		or facing  ~= _facing
		or scale   ~= _scale
		or gy      ~= _gy
	then
		defID, teamID, facing, engPosX, engPosY, engPosZ,  px, py, pz, scale, gy
		= _defID, _teamID, _facing, _engPosX, _engPosY, _engPosZ,  _px, _py, _pz, _scale, _gy
		new = true
		-- NOTE: creating draw list from update bug, at some zoom the ghost opacify, works correctly when making in DrawWorld()
	end
end


function widget:Update()
	local defID = select(2, spGetActiveCommand())
	if (defID or 0) < 0 then
		defID = -defID
		local def = UnitDefs[defID]
		local mx, my = spGetMouseState()
		if mx then
			leftClick = select(3, spGetMouseState())
			local scale = rescaleUnitDefIDs[defID]
			local offset = false and offsetUnitDefIDs[defID] -- I don't understand, but the offset is not needed, it's already taken into account
			local facing = spGetBuildFacing()
			local placementHeight = WG.placementHeight or WG.buildingPlacementHeight or 0
			local placementX, placementY, placementZ = WG.placementX, WG.placementY, WG.placementZ
			local engPosX, engPosY, engPosZ
			if not leftClick then
				local throughWater = not def.floatOnWater
				local kind, pos = spTraceScreenRay(mx, my, true, true, true, throughWater) -- mx, my, onlyCoords, useMinimap, includeSky, throughWater
				if kind == "sky" then
					if throughWater or pos[4] < 0 or pos[4] > mapSizeX or pos[6] < 0 or pos[6] > mapSizeZ then
						pos = false
					else
						pos[1], pos[2], pos[3] = pos[4], pos[5], pos[6]
					end
				end
				if pos then
					engPosX, engPosY, engPosZ = GetPlacementCoords(defID, pos[1], pos[2], pos[3], facing, placementHeight)
					engPosY = GetBuildHeight(defID, engPosX, engPosZ)
				end
			end
			local needed = (engPosX or placementX) and (scale or offset or placementHeight ~= 0)
				or placementX and (engPosX ~= placementX or engPosY ~= placementY or engPosZ ~= placementZ) -- hel-k user
			if debugging then				
				local test = ((engPosX or placementX) and (scale or offset or placementHeight ~= 0) and 'A' or '')
					.. (engPosX and 'E' or '')
					.. (placementX and (engPosX ~= placementX or engPosY ~= placementY or engPosZ ~= placementZ) and 'P' or '')
				Echo('test ' .. test .. ' needed ' .. tostring(needed), 'X',engPosX, placementX, 'Y', engPosY, placementY, 'Z', engPosZ, placementZ,'\n',"kind:"..tostring(kind), unpack(pos or {}))
			end
			if needed then
			
				offset = offset or 0
				local px, py, pz = placementX or engPosX, (placementY or engPosY + placementHeight) + offset, placementZ or engPosZ
				local gy = spGetGroundHeight(px, pz)
				ReplaceBuildingPlacement(defID, myTeamID, facing, engPosX, engPosY, engPosZ,  px, py, pz, scale, gy)
				info.ghostReplaced = true
				info.ghostResized = scale ~= 1
				return
			end
		end
	end
	new = false
	if px then
		if drawList then
			glDeleteList(drawList)
			drawList = nil
		end
		info.ghostReplaced = false
		info.ghostResized = false
		px = nil -- nil the upvalue from widget local, prevent case where next replacement is exactly the same as the last one and drawList is not remade
	end
end

function widget:DrawBuildSquare(defID, x, z)
	if px then
		if select(3, spGetMouseState()) then
			local y = spGetGroundHeight(x, z)
			glPushMatrix()
			glTranslate(x - px, y - py, z - pz)
			if rawdraw then
				Draw(defID, teamID, facing, engPosX, engPosY, engPosZ,  px, py, pz, scale, gy)
			else
				glCallList(drawList)
			end
			glPopMatrix()
		else
			if rawdraw then
				Draw(defID, teamID, facing, engPosX, engPosY, engPosZ,  px, py, pz, scale, gy)
			else
				glCallList(drawList)
			end
		end
	end
end

function widget:DrawWorld()
	if new then
		if drawList then
			glDeleteList(drawList)
		end
		if not rawdraw then
			if autotest > 0 then
				autotest = autotest - 1
				local timer = spGetTimer()
				drawList = glCreateList(Draw, defID, teamID, facing, engPosX, engPosY, engPosZ,  px, py, pz, scale, gy)
				if spDiffTimers(spGetTimer(), timer) > 0.025 then
					Echo(sig .. 'Draw list creation may cause lagging, going in raw draw mode')
					options.rawdraw.value = true
					options.rawdraw:OnChange()
					glDeleteList(drawList)
					drawList = nil
				end
			else
				drawList = glCreateList(Draw, defID, teamID, facing, engPosX, engPosY, engPosZ,  px, py, pz, scale, gy)
			end
		end
		new = false
	end
	if px and not engPosX then
		if rawdraw then
			Draw(defID, teamID, facing, engPosX, engPosY, engPosZ,  px, py, pz, scale, gy)
		else
			glCallList(drawList)
		end
	end
end

function widget:PlayerChanged(playerID)
	if playerID == myPlayerID then
		myTeamID = spGetMyTeamID()
	end
end


function widget:Initialize()
	WG.ReplaceBuildingPlacement = ReplaceBuildingPlacement
	WG.placementInfo = WG.placementInfo or {}
	info = WG.placementInfo
	info.canReplaceGhost = true
	info.ghostReplaced = false
	info.ghostResized = false
	myTeamID = spGetMyTeamID()
end

function widget:Shutdown()
	WG.ReplaceBuildingPlacement = nil
	info.canReplaceGhost = false
	info.ghostReplaced = false
	info.ghostResized = false
	if drawList then
		glDeleteList(drawList)
	end
end

f.DebugWidget(widget)



--[[
local function ReplaceBuildingPlacementOLD(defID, teamID, facing, engPosX, engPosY, engPosZ,  px, py, pz, scale)
	teamID = teamID or 0
	facing = facing or 0
	scale = scale or 1

	glDepthTest(true)
	glColor(1,1,1,1)
	-- gl.Blending(GL.SRC_ALPHA, GL.ONE)
	-- gl.Blending(GL.ONE, GL.ONE) 
	-- gl.Blending(GL.ONE, GL.ZERO)
	-- gl.Blending(GL.SRC_ALPHA, GL.ONE_MINUS_SRC_ALPHA) 
	-------------
	-- it's a bit circumvoluted but I didnt find an easier way to suppress the engine build ghost to replace it with mine
	-- First we mark the stencil with the build shape while respecting the depth
	gl.Clear(GL.STENCIL_BUFFER_BIT, 0)
	gl.StencilTest(true)
	gl.StencilOp(GL.KEEP, GL.KEEP, GL.INCR)
	gl.StencilFunc(GL.EQUAL, 0, 1)
	gl.ColorMask(false, false, false, true)
	if engPosX then
		glPushMatrix()
		glTranslate(engPosX, engPosY, engPosZ)
		gl.Rotate((facing or 0) * 90, 0, 1, 0)
		gl.UnitShape(defID, teamID, true, true, true)
		glPopMatrix()
	end

	-- then we draw aswell our scaled/shifted model to mark also the stencil with it
	glPushMatrix()
	glTranslate(px, py, pz)
	gl.Rotate((facing or 0) * 90, 0, 1, 0)
	glScale(scale, scale, scale)
	gl.UnitShape(defID, teamID, true, true, true)
	glPopMatrix()
	-------------
	-- then we temporary stop the stencil test to make a box just a little larger than the model to avoid z fighting
	-- that box will become 'solid' through gl.DepthMask, that way the engine build will not be drawn because greater than the new depth we create*
	-- new and better: instead of box, making a larger model to envelop it with polygon offset
	gl.StencilTest(false)

	gl.DepthMask(true)

	if engPosX then
		glPushMatrix()
		glTranslate(engPosX, engPosY, engPosZ)
		gl.Rotate((facing or 0) * 90, 0, 1, 0)
		---- old using box
		-- local model = UnitDefs[defID].model
		-- gl.Utilities.DrawMyBox(model.minx - 1 , model.miny - 1  , model.minz - 1 , model.maxx + 1 , model.maxy + 1 , model.maxz + 1 )
		---- better with model using polygon offset
		gl.PolygonOffset(-1, -1)
		gl.PolygonMode(GL.FRONT_AND_BACK, GL.FILL)
		gl.UnitShape(defID, teamID, true, true, true)
		gl.PolygonOffset(false)
		glPopMatrix()
	end

	gl.DepthMask(false)
	-------------
	-- finally we take back our stencil test to draw our resized/shifted ghost, the ghost won't respect the depth so it will be drawn despite our solid box
	-- but it will have to respect our stencil, which is respecting the original ground depth, so our ghost will not appear through the terrain
	gl.StencilTest(true)
	gl.DepthTest(GL.ALWAYS)
	gl.StencilOp(GL.KEEP, GL.KEEP, GL.KEEP)
	gl.ColorMask(true, true, true, true)
	gl.StencilFunc(GL.EQUAL, 1, 1)
	
	-- ghost
	glPushMatrix()
	glTranslate(px, py, pz)
	gl.Rotate((facing or 0) * 90, 0, 1, 0)
	glScale(scale, scale, scale)
	gl.UnitShape(defID, teamID, false, true, false)
	glPopMatrix()
	------------- done
	gl.StencilTest(false)
	gl.DepthTest(GL.LEQUAL)


	gl.Blending(GL.SRC_ALPHA, GL.ONE_MINUS_SRC_ALPHA) -- 
	gl.Clear(GL.STENCIL_BUFFER_BIT, 0)
	glDepthTest(false)
	glColor(1, 1, 1, 1)
end
--]]