function widget:GetInfo()
	return {
		name = "BuildSquare GL4 for Hel-K",
		desc = "GL4 custom build placement grid rendering via DrawBuildSquare callin",
		author = "RecoilEngine contributors customized by Helwor",
		date = "2026",
		license = "GNU GPL, v2 or later",
		layer = 999,
		enabled = false,
		handler = true,
	}
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
-- Localized API

local glGetEngineUniformBufferDef     = gl.GetEngineUniformBufferDef
local glCreateShader                  = gl.CreateShader
local glDeleteShader                  = gl.DeleteShader
local glUseShader                     = gl.UseShader
local glGetShaderLog                  = gl.GetShaderLog
local glGetUniformLocation            = gl.GetUniformLocation
local glUniform                       = gl.Uniform
local glGetVBO                        = gl.GetVBO
local glGetVAO                        = gl.GetVAO
local glPushAttrib                    = gl.PushAttrib
local glPopAttrib                     = gl.PopAttrib
local glTexture                       = gl.Texture
local glColor                         = gl.Color
local glDepthTest                     = gl.DepthTest
local glBlending                      = gl.Blending
local glBlending                      = gl.Blending
local glUniform                       = gl.Uniform
local glLineStipple                   = gl.LineStipple
local glLineWidth                     = gl.LineWidth

local spGetGameFrame                  = Spring.GetGameFrame
local spSetEngineBuildSquareRendering = Spring.SetEngineBuildSquareRendering
local spGetGroundBlocked              = Spring.GetGroundBlocked
local spGetGroundHeight               = Spring.GetGroundHeight
local spGetBuildFacing                = Spring.GetBuildFacing
local spGetMouseState                 = Spring.GetMouseState

local GL_ARRAY_BUFFER         = GL.ARRAY_BUFFER
local GL_ELEMENT_ARRAY_BUFFER = GL.ELEMENT_ARRAY_BUFFER
local GL_TRIANGLES            = GL.TRIANGLES
local GL_FLOAT                = GL.FLOAT
local GL_UNSIGNED_SHORT       = GL.UNSIGNED_SHORT

local floor = math.floor
local abs = math.abs

local UnitDefs = UnitDefs
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
-- Configuration

local SQUARE_SIZE = 8

local STATUS_BLOCKED = 0
local STATUS_OCCUPIED = 1
local STATUS_RECLAIMABLE = 2
local STATUS_OPEN = 3

local CELL_INSET = 0 -- useless

local STATUS_COLORS = {
	[STATUS_BLOCKED]     = { 1.0, 0.1, 0.1, 0.5 },
	[STATUS_OCCUPIED]    = { 1.0, 0.9, 0.0, 0.5 },
	[STATUS_RECLAIMABLE] = { 0.0, 0.7, 1.0, 0.5 },
	[STATUS_OPEN]        = { 0.0, 1.0, 0.1, 0.5 },
}

local HEIGHT_OFFSET = 0.5

local LINE_WIDTH = 1.5

local ATTRIB_MASK = GL.LINE_BIT + GL.DEPTH_BUFFER_BIT + GL.COLOR_BUFFER_BIT + GL.CURRENT_BIT
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
-- State

local shaderProgram = nil
local shaderObj = nil
local quadVBO = nil
local quadIndexVBO = nil
local instanceVBO = nil
local vao = nil
local heightmapTexLoc = nil
local running = false
local engineGridHidden = false

local MAX_CELLS = 4096
local LINE_MODE = true

local info

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
-- Shader sources

local vsSrc = [[
#version 420
#extension GL_ARB_uniform_buffer_object : require
#extension GL_ARB_shading_language_420pack: require

layout (location = 0) in vec2 a_cornerPos;
layout (location = 1) in vec4 a_cellData;
layout (location = 2) in vec4 a_color;

//__ENGINEUNIFORMBUFFERDEFS__

out vec4 v_color;
flat out float v_status;
out vec2 v_uv;

uniform sampler2D heightmapTex;
uniform float heightOffset;
uniform float cellInset;
uniform float centerGroundY;

vec2 heightmapUVatWorldPos(vec2 worldpos) {
	vec2 inverseMapSize = vec2(1.0) / mapSize.xy;
	vec2 heightmaptexel = vec2(8.0, 8.0);
	worldpos += vec2(-8.0, -8.0) * (worldpos * inverseMapSize) + vec2(4.0, 4.0);
	vec2 uvhm = clamp(worldpos, heightmaptexel, mapSize.xy - heightmaptexel);
	return uvhm * inverseMapSize;
}

float wy = centerGroundY;
void main() {
	vec2 insetCorner = a_cornerPos; //+ vec2(cellInset);
	float wx = a_cellData.x + insetCorner.x;
	float wz = a_cellData.y + insetCorner.y;
	// vec2 uvhm = heightmapUVatWorldPos(vec2(wx, wz));
	// float wy = textureLod(heightmapTex, uvhm, 0.0).x + heightOffset;
	v_color = a_color;
	v_status = a_cellData.z;
	v_uv = a_cornerPos / 8.0;
	gl_Position = cameraViewProj * vec4(wx, wy, wz, 1.0);
}
]]

local fsSrc = [[
#version 420
#extension GL_ARB_uniform_buffer_object : require
#extension GL_ARB_shading_language_420pack: require

//__ENGINEUNIFORMBUFFERDEFS__

in vec4 v_color;
flat in float v_status;
in vec2 v_uv;
out vec4 fragColor;
// uniform float lineWidth;  // épaisseur du trait, en unités monde
// uniform float fillAlpha;  // 0 = centre vide, 0.15 = léger remplissage

void main() {
	// vec2 d = min(v_uv, 1.0 - v_uv) * 8.0;  // distance au bord, en unités monde
	// float edge = min(d.x, d.y);
	// float aa = fwidth(edge);               // adoucit le trait (anti-aliasing)
	// float line = 1.0 - smoothstep(lineWidth - aa, lineWidth, edge);
	// fragColor = vec4(v_color.rgb, mix(v_color.a * fillAlpha, v_color.a, line));
	fragColor = v_color;
}
]]

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
-- Initialization / cleanup

local function goodbye(reason)
	Spring.Echo("BuildSquare GL4 Example widget exiting: " .. reason)
	widgetHandler:RemoveWidget(widget)
end

local function initGL4Resources()
	local uboMatDefs = glGetEngineUniformBufferDef(0)
	local uboParamDefs = glGetEngineUniformBufferDef(1)
	local uboDefs = uboMatDefs .. "\n" .. uboParamDefs

	local vsProcessed = vsSrc:gsub("//__ENGINEUNIFORMBUFFERDEFS__", uboDefs)
	local fsProcessed = fsSrc:gsub("//__ENGINEUNIFORMBUFFERDEFS__", uboDefs)

	local shaderID, programID = glCreateShader({
		vertex = vsProcessed,
		fragment = fsProcessed,
		uniformInt = {
			heightmapTex = 0,
		},
		uniformFloat = {
			heightOffset = HEIGHT_OFFSET,
			cellInset = CELL_INSET,
			centerGroundY = 0,
			--lineWidth = 1,
			--fillAlpha = 0,
		},
	})

	if not shaderID then
		goodbye("Failed to compile shader: " .. (glGetShaderLog() or "unknown error"))
		return false
	end

	shaderProgram = shaderID
	shaderObj = programID
	heightmapTexLoc = glGetUniformLocation(shaderID, "heightmapTex")
	centerGroundYLoc = glGetUniformLocation(shaderID, "centerGroundY")
	local quadVerts = {
		0.0, 0.0,
		SQUARE_SIZE, 0.0,
		SQUARE_SIZE, SQUARE_SIZE,
		0.0, SQUARE_SIZE,
	}

	quadVBO = glGetVBO(GL_ARRAY_BUFFER, false)
	quadVBO:Define(4, {
		{ id = 0, name = "a_cornerPos", size = 2 },
	})
	quadVBO:Upload(quadVerts)
	if LINE_MODE then
		quadIndices = {
			0, 1,  -- bottom
			1, 2,  -- right
			2, 3,  -- top
			3, 0,  -- left
		}
	else
		quadIndices = { 0, 1, 2, 0, 2, 3 }
	end
	quadIndexVBO = glGetVBO(GL_ELEMENT_ARRAY_BUFFER, false)
	if LINE_MODE then
		quadIndexVBO:Define(8, GL_UNSIGNED_SHORT)
	else
		quadIndexVBO:Define(6, GL_UNSIGNED_SHORT)
	end
	quadIndexVBO:Upload(quadIndices)

	instanceVBO = glGetVBO(GL_ARRAY_BUFFER, true)
	instanceVBO:Define(MAX_CELLS, {
		{ id = 1, name = "a_cellData", size = 4 },
		{ id = 2, name = "a_color",    size = 4 },
	})

	vao = glGetVAO()
	vao:AttachVertexBuffer(quadVBO)
	vao:AttachInstanceBuffer(instanceVBO)
	vao:AttachIndexBuffer(quadIndexVBO)

	return true
end

local function freeGL4Resources()
	if vao then
		vao:Delete()
		vao = nil
	end
	if instanceVBO then
		instanceVBO:Delete()
		instanceVBO = nil
	end
	if quadIndexVBO then
		quadIndexVBO:Delete()
		quadIndexVBO = nil
	end
	if quadVBO then
		quadVBO:Delete()
		quadVBO = nil
	end
	if shaderProgram then
		glDeleteShader(shaderProgram)
		shaderProgram = nil
		shaderObj = nil
	end
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
-- Widget callbacks

-- function widget:Update()
-- 	if running then
-- 		if not engineGridHidden then
-- 			if (select(2, Spring.GetActiveCommand()) or 0) < 0 then
-- 				spSetEngineBuildSquareRendering(false)
-- 				engineGridHidden = true
-- 			end
-- 		elseif (select(2, Spring.GetActiveCommand()) or 0) >= 0 then
-- 			spSetEngineBuildSquareRendering(true)
-- 			engineGridHidden = false
-- 			running = false
-- 		end
-- 	end
-- end

local lastx, lastz, lastDefID, lastFacing, lastKeepStatuses
local leftClick = false
local instanceData = {}

local function Draw(defID, _x, _z, facing, statuses)
	-- if WG.DrawTerra.working then
	-- 	Echo('working')
	-- 	return
	-- else
	-- 	Echo('not working')
	-- end
	-- Echo('depth test à l\'entrée', gl.GetFixedState('depth'))
	-- Echo('running', math.round(os.clock()))
	-- Echo('BuildSquare', defID, x, z, facing, statuses, math.round(os.clock()))
	x = not leftClick and (WG.placementX or WG.buildingPlacementX) or _x
	z = not leftClick and (WG.placementZ or WG.buildingPlacementZ) or _z
	local ud = UnitDefs[defID]
	if not ud then
		return
	end
	local _y = spGetGroundHeight(x, z)
	local y = not leftClick and (WG.placementY or WG.buildingPlacementY) or _y
	local keepStatuses = statuses and leftClick or not info.moved and (
			info.needTerra and not info.handledByDrawTerra and abs(_y - y) < 10
			-- or not info.needTerra and info.ghostReplaced
		)
	-- if y ~= y and WG.DrawTerra.working

	local xsize = ((facing % 2) == 0) and ud.xsize or ud.zsize
	local zsize = ((facing % 2) == 1) and ud.xsize or ud.zsize
	local numCells = xsize * zsize
	if numCells <= 0 or numCells > MAX_CELLS then
		return
	end

	if x ~= lastx or z ~= lastz or lastDefID ~= defID or facing ~= lastFacing or keepStatuses ~= lastKeepStatuses then
		lastx, lastz = x, z
		lastDefID = defID
		lastFacing = facing
		lastKeepStatuses = keepStatuses

		local sx = floor(x / SQUARE_SIZE) - floor(xsize / 2)
		local sz = floor(z / SQUARE_SIZE) - floor(zsize / 2)
		for i = 1, #instanceData do
			instanceData[i] = nil
		end
		local i = 0
		for zi = 0, zsize - 1 do
			for xi = 0, xsize - 1 do

				local wx = (sx + xi) * SQUARE_SIZE
				local wz = (sz + zi) * SQUARE_SIZE
				local status = STATUS_OPEN
				if keepStatuses then
					local cellIdx = zi * xsize + xi
					status = statuses[cellIdx + 1] or 0
				end
				local color = STATUS_COLORS[status] or STATUS_COLORS[STATUS_BLOCKED]
				i = i + 1; instanceData[i] = wx
				i = i + 1; instanceData[i] = wz
				i = i + 1; instanceData[i] = status
				i = i + 1; instanceData[i] = 0.0

				i = i + 1; instanceData[i] = color[1]
				i = i + 1; instanceData[i] = color[2]
				i = i + 1; instanceData[i] = color[3]
				i = i + 1; instanceData[i] = color[4]
			end
		end
	end
	instanceVBO:Upload(instanceData)
	glPushAttrib(ATTRIB_MASK)
	glDepthTest(false)
	glTexture(0, "$heightmap")

	glColor(1,1,1,1)
	glDepthTest(false)
	glBlending(true)
	glBlending(GL.SRC_ALPHA, GL.ONE_MINUS_SRC_ALPHA)

	glUseShader(shaderProgram)
	glUniform(centerGroundYLoc, y)
	if LINE_MODE then
		glLineStipple(false)
		glLineWidth(LINE_WIDTH)
		vao:DrawElements(GL.LINES, 8, 0, numCells)
	else
		vao:DrawElements(GL.TRIANGLES, 6, 0, numCells)
	end
	glUseShader(0)

	glTexture(0, false)
	glPopAttrib()
end

function widget:Update()
	leftClick = select(3, spGetMouseState())
end

function widget:DrawBuildSquare(defID, _x, _z, facing, statuses)
	local enable = info.ghostReplaced or not leftClick and (info.moved or info.needTerra and not info.handledByDrawTerra)
	if info.ghostReplaced or not leftClick and (info.moved or info.needTerra and not info.handledByDrawTerra) then

		Draw(defID, _x, _z, facing, statuses)
	end
end

function widget:DrawWorld()
	-- Echo("info.moved:"..tostring(info.moved)..", info.engPosX:"..tostring(info.engPosX))
	if info.engPosX then -- handled during DrawBuildSquare
		return
	end
	if info.ghostReplaced or not leftClick and (info.moved or info.needTerra and not info.handledByDrawTerra) then
		local defID = select(2, Spring.GetActiveCommand()) or 0
		if defID < 0 then
			Draw(-defID, info.x, info.z, spGetBuildFacing())
		end
	end
end



function widget:Initialize()
	WG.placementInfo = WG.placementInfo or {}
	info = WG.placementInfo
	info.canCustomGrid = true
	if not glCreateShader then
		goodbye("Shaders not supported")
		return
	end
	if not initGL4Resources() then
		return
	end
	if not spSetEngineBuildSquareRendering then
		goodbye("cannot remove the engine grid, spSetEngineBuildSquareRendering doesn'\t exists.")
	end
	if not widgetHandler.DrawBuildSquare then
		goodbye("CallIn widgetHandler.DrawBuildSquare doesn'\t exists.")
	end

end

function widget:Shutdown()
	freeGL4Resources()
	if spSetEngineBuildSquareRendering then
		spSetEngineBuildSquareRendering(true)
	end
	info.canCustomGrid = false
end

f.DebugWidget(widget)