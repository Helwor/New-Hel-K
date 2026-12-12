include("keysym.lua")

function widget:GetInfo()
	return {
		name      = "Blast Radius",
		desc      = "Displays death blast radius of selected units (hold Space+X) and while placing buildings (hold Space)",
		author    = "very_bad_soldier",
		date      = "April 7, 2009",
		license   = "GNU GPL v2",
		layer     = 0,
		enabled   = true
	}
end

--These can be modified if needed
local blastCircleDivs = 64
local blastLineWidth = 2.0
local blastAlphaValue = 0.5

--------------------------------------------------------------------------------
local blastColor = { 1.0, 0.0, 0.0 }

local expCycleDir = false
local expCycleTime = 0.5

-------------------------------------------------------------------------------

local udefTab				= UnitDefs
local weapNamTab			= WeaponDefNames
local weapTab				= WeaponDefs
local Units
local Visibles

local spGetActiveCommand 	= Spring.GetActiveCommand
local spGetKeyState         = Spring.GetKeyState
local spGetModKeyState      = Spring.GetModKeyState
local spGetSelectedUnits    = Spring.GetSelectedUnits
local spGetUnitDefID        = Spring.GetUnitDefID
local spGetUnitPosition     = Spring.GetUnitPosition
local spGetGameSeconds      = Spring.GetGameSeconds
local spGetActiveCmdDesc 	= Spring.GetActiveCmdDesc
local spGetMouseState       = Spring.GetMouseState
local spTraceScreenRay      = Spring.TraceScreenRay
local spEcho                = Spring.Echo
local spGetBuildFacing	    = Spring.GetBuildFacing
local spPos2BuildPos        = Spring.Pos2BuildPos
local spGetGroundHeight     = Spring.GetGroundHeight

local glColor               = gl.Color
local glLineStipple         = gl.LineStipple
local glLineWidth           = gl.LineWidth
local glTexture             = gl.Texture
local glDrawGroundCircle    = gl.DrawGroundCircle
local glPopMatrix           = gl.PopMatrix
local glPushMatrix          = gl.PushMatrix
local glTranslate           = gl.Translate
local glBillboard           = gl.Billboard
local glText                = gl.Text

local max					= math.max
local min					= math.min
local sqrt					= math.sqrt
local lower                 = string.lower
local floor                 = math.floor
local clamp                 = math.clamp
-----------------------------------------------------------------------------------
local alwaysDisplay = {
	[UnitDefNames.energyfusion.id] = true,
	[UnitDefNames.energysingu.id] = true,
	[UnitDefNames.staticcon.id] = true,
	[UnitDefNames.staticnuke.id] = true,
	[UnitDefNames.energygeo.id] = true,
}

-----------------------------------------------------------------------------------
local alwaysShow = false
options_path = 'Hel-K/' .. widget.GetInfo().name
options = {
	alwaysShow = {
		name = 'Always Show useful blast radiuses',
		desc = 'Show useful and effective blast radius (up to 66% damage)',
		type = 'bool',
		OnChange = function(self)
			alwaysShow = self.value
		end
	}
}

local cache = {}
local function GetStats(unitDefID)
	local cached = cache[unitDefID]
	if cached then
		return unpack(cached)
	end
	local tonumber = tonumber
	local udef = udefTab[unitDefID]
	local morphdef = udef.customParams.morphto and UnitDefNames[udef.customParams.morphto]
	local baseExplosionDef = weapNamTab[lower(udef["deathExplosion"])]
	local morphExplosionDef = morphdef and weapNamTab[lower(morphdef["deathExplosion"])]
	local blast1, blast2, damage1, damage2, text1, text2, edge1, edge2
	if baseExplosionDef then
		blast1 = tonumber(baseExplosionDef.damageAreaOfEffect)
		damage1 = floor(baseExplosionDef.customParams.stats_damage)
		edge1 = tonumber(baseExplosionDef.edgeEffectiveness)
		text1 = "Damage: " .. damage1
		if baseExplosionDef.paralyzer then
			text1 = text1 .. " (EMP)"
		end
	end
	if morphExplosionDef and morphExplosionDef.id ~= baseExplosionDef.id then

		blast2 = tonumber(morphExplosionDef.damageAreaOfEffect)
		damage2 = floor(morphExplosionDef.customParams.stats_damage)
		edge2 = tonumber(baseExplosionDef.edgeEffectiveness)
		text2 = "Damage (upgraded): " .. damage2
		if morphExplosionDef.paralyzer then
			text2 = text2 .. " (EMP)"
		end
	end
	cached = {
		blast1 or blast2, damage1 or damage2, text1 or text2, edge1 or edge2,
		blast1 and blast2, damage1 and damage2, text1 and text2, edge1 and edge2
	}
	cache[unitDefID] = cached
	return unpack(cached)
end

function DrawWorldPreUnit()
	if alwaysShow and WG.Cam.relDist < 5000 then
		glLineStipple(true)
		glLineWidth(blastLineWidth)
		for unitID, unit in pairs(Visibles.not_iconsMap) do
			DrawUnitBlastRadius( unitID, 0.3,  Units[unitID], true)
		end
		glColor(1, 1, 1, 1)
		glLineWidth(1)
		glLineStipple(false)
	end
end

function widget:DrawWorld()
	glLineStipple(true)
	glLineWidth(blastLineWidth)

	DrawBuildMenuBlastRange()
	
	--hardcoded: meta + X
	local keyPressed = spGetKeyState( KEYSYMS.X )
	local alt,ctrl,meta,shift = spGetModKeyState()
		
	if (meta and keyPressed) then
		DrawBlastRadiusSelectedUnits()
	end


	glColor(1, 1, 1, 1)
	glLineWidth(1)
	glLineStipple(false)
end


function widget:Update(timediff)
	--cycle red/yellow
	local addValueExp = timediff/ expCycleTime

	if ( blastColor[2] >= 1.0 ) then
		expCycleDir = false
	elseif ( blastColor[2] <= 0.0 ) then
		expCycleDir = true
	end

	if ( expCycleDir == false) then
		blastColor[2] = blastColor[2] - addValueExp
		blastColor[2] = max( 0.0, blastColor[2] )
	else
		blastColor[2] = blastColor[2] + addValueExp
		blastColor[2] = min( 1.0, blastColor[2] )
	end
end

function widget:Initialize()
	Visibles = WG.Visibles
	Units = WG.Cam.Units
end

local function DrawRadiusOnUnit(centerX, height, centerZ, blastRadius, text, invert)
	local g = blastColor[2]
	if invert then
		g = 1 - g
	end
	glColor( blastColor[1], g, blastColor[3], blastAlphaValue)

	--draw static ground circle
	glDrawGroundCircle(centerX, 0, centerZ, blastRadius, blastCircleDivs )
	glPushMatrix()
	if text then
		glTranslate(centerX , height, centerZ)
		glTranslate(-blastRadius / 2, 0, blastRadius / 2 )
		glBillboard()
		glText(text, 0.0, 0.0, sqrt(blastRadius), "cn")
		glPopMatrix()
	end
end



function DrawBuildMenuBlastRange()
	--check if valid command
	local idx, cmd_id, cmd_type, cmd_name = spGetActiveCommand()
	
	if (not cmd_id) then return end
	
	--check if META is pressed
	local alt,ctrl,meta,shift = spGetModKeyState()
		
	if ( not meta ) and not (alwaysDisplay[-cmd_id]) then --and keyPressed) then
		return
	end
	
	--check if build command
	local cmdDesc = spGetActiveCmdDesc( idx )
	
	if ( cmdDesc["type"] ~= 20 ) then
		--quit here if not a build command
		return
	end
	
	local unitDefID = -cmd_id
	local blast1, damage1, text1, edge1, blast2, damage2, text2, edge2 = GetStats(unitDefID)
	if not blast1 then
		return
	end
	local mx, my = spGetMouseState()
	local _, coords = spTraceScreenRay(mx, my, true, true)
	
	if not coords then return end
		
	local centerX = coords[1]
	local centerZ = coords[3]
		
	centerX, _, centerZ = spPos2BuildPos( unitDefID, centerX, 0, centerZ, spGetBuildFacing() )
	local height = spGetGroundHeight(centerX,centerZ)
	if blast1 then
		DrawRadiusOnUnit(centerX, height, centerZ, blast1, text1, false)
	end
	if blast2 then
		DrawRadiusOnUnit(centerX, height, centerZ, blast2, text2, true)
	end
end

function DrawUnitBlastRadius( unitID, mulAlpha, unit, valuable)
	local unitDefID = unit and unit.defID or spGetUnitDefID(unitID)
	if not unitDefID then
		return
	end
	local blastRadius, damage, text, edge = GetStats(unitDefID)

	blastRadius = min(blastRadius, (blastRadius * (1 + edge)) * 0.66)

	if not blastRadius then
		return
	end
	if valuable and (blastRadius < 32 or damage < 150) then
		return
	end

	if unit then
		x, y, z = unit:GetPos(0)
	else
		x, y, z = spGetUnitPosition(unitID)
	end
	if not x then
		return 
	end
	local height = spGetGroundHeight(x, z)
	mulAlpha = mulAlpha or 1
	if mulAlpha < 1 then
		mulAlpha = clamp(mulAlpha + (0.8 - mulAlpha) * damage / 10000,mulAlpha,  0.8)
	end
	glColor(blastColor[1], blastColor[2], blastColor[3], blastAlphaValue * mulAlpha)
	glDrawGroundCircle(x, y, z, blastRadius, blastCircleDivs)
	-- if not valuable then
		glPushMatrix()
		glTranslate(x - blastRadius / 2, height, z + blastRadius / 2)
		glBillboard()
		glText(text, 0.0, 0.0, sqrt(blastRadius) , "cn")
		glPopMatrix()
	-- end
end

function DrawBlastRadiusSelectedUnits()
	local units = spGetSelectedUnits()
	for i,unitID in ipairs(units) do
		DrawUnitBlastRadius( unitID )
	end
end

