function widget:GetInfo() return {
	name    = "API Range Renderer GL4",
	author  = "Helwor",
	date    = "Mar 2026",
	license = "GNU GPL v2",
	layer   = -10000, -- draw after unit_show_selected_range.lua and gui_defense_range.lua
	api     = true,
	enabled = true,
	handler = true,
} end

local service = {}
local cache = {}
local function update() end
local function updateall() end


local negative_mix = 0.0
local contrast = 0.11
local glow = 0.10
local correction = 'all'

local screenTex, vsx, vsy, vpx, vpy
local rangeShader


local clamp = math.clamp
local floor = math.floor
local modf  = math.modf
local max   = math.max

local glLineWidth = gl.LineWidth

local GL_LINE_STRIP = GL.LINE_STRIP


local DEFAULT_LINE_WIDTH = 1.5


local layout = {
	{id = 1, name = "pos_range", size = 4},
	{id = 2, name = "wParams", size = 4},
	{id = 3, name = "color", size = 4},
	{id = 4, name = "isCannon", size = 1},
}

local luaShaderDir = "LuaUI/Widgets/Include/"
local LuaShader = VFS.Include(luaShaderDir .. "LuaShader.lua")
VFS.Include(luaShaderDir .. "instancevbotable.lua")
local shaderSourceCache = {
	shaderName = 'Range Renderer GL4',
	vssrcpath = "LuaUI/Widgets/Shaders/range_renderer_gl4.vert.glsl",
	fssrcpath = "LuaUI/Widgets/Shaders/range_renderer_gl4.frag.glsl",
	shaderConfig = {},
	uniformInt = { heightmapTex = 0, screenTex = 1 },
	uniformFloat = {
		viewPos = {0, 0},
		contrast = contrast,
		glow = glow,
		negative_mix = negative_mix,
		-- lineAlphaUniform = 1,
		-- cannonmode = 0,
		-- fadeDistOffset = 0,
		-- drawMode = 0,
		-- selBuilderCount = 1.0,
		-- selUnitCount = 1.0,
	},
}
options_path = 'Hel-K/' .. widget:GetInfo().name
options = {}

-- options.negative_mix = {
-- 	name = 'Negative color',
-- 	type = 'number',
-- 	value = negative_mix,
-- 	min = 0, max = 1, step = 0.01,
-- 	update_on_the_fly = true,
-- 	OnChange = function(self)
-- 		negative_mix = self.value
-- 		-- updateall()
-- 	end,
-- }

options.glowy = {
	name = 'Glowy colors',
	desc  ='additive blending',
	type = 'number',
	min = 0, max = 1, step = 0.01,
	update_on_the_fly = true,
	OnChange = function(self)
		glow = self.value
		-- updateall()
	end,
}

options.contrast = {
	name = 'Minimum contrast',
	type = 'number',
	value = contrast,
	min = 0, max = 1, step = 0.01,
	update_on_the_fly = true,
	OnChange = function(self)
		contrast = self.value
		-- updateall()
	end,
}

options.correction = {
	name = 'Correction Type',
	type = 'radioButton',
	value = correction,
	items = {
		{key = 'glowy', name = 'Glowy'},
		{key = 'contrast', name = 'Contrast'},
		-- {key = 'negative', name = 'Negative'},
		{key = 'all', name = 'All'},
		{key = 'none', name = 'None'},
	},
	OnChange = function(self)
		correction = self.value
		-- updateall()
	end

}
-- options.freeze = {
-- 	name = 'Freeze ranges (test)',
-- 	type = 'bool',
-- 	value = false,
-- 	OnChange = function(self)
-- 		WG.freezeRanges = self.value
-- 	end
-- }



local function goodbye(reason)
	Spring.Echo('['..widget.GetInfo().name .. '] ' .. ' exiting with reason: ' .. reason)
	widgetHandler:RemoveWidget(widget)
end

local function CreateScreenTex()
	if screenTex then
		gl.DeleteTexture(screenTex)
	end
	screenTex = gl.CreateTexture(vsx, vsy, {min_filter = GL.NEAREST, mag_filter = GL.NEAREST})
end

local function MakeShader()
	rangeShader = LuaShader.CheckShaderUpdates(shaderSourceCache, 0)
	if not rangeShader then
		goodbye("Failed to compile rangeShader GL4 ")
		return false
	end
	return true
end
local function NewInstance(divs)
	local vbo, numVerts = makeCircleVBO(divs + 1, 1)
	local instance = makeInstanceVBOTable(layout, 2000, "RangeRenderer_" .. divs)
	local vao = makeVAOandAttach(vbo, instance.instanceVBO)
	instance.VAO = vao
	instance.numVertices = numVerts
	instance.VBO = vbo
	instance.live = {}
	instance.keep = {}
	return instance
end

local GAME_GRAVITY = Game.gravity / (Game.gameSpeed^2)

local function SetWeaponParams(wDef, range)
	local wType, wName, heightMod = wDef.type, wDef.name, wDef.heightMod
	local projectilespeed = wDef.projectilespeed
	if wType == "LaserCannon" then
	    range = max(1.0, floor(range / projectilespeed)) * projectilespeed
	elseif wName and wType == 'Cannon' and (wName:find('blast') or wName:find('_death$') or wName:find('_emp$')) then -- for outlaw 
		wType = 'StarburstLauncher'
	end
	if wType == 'Shield' or wType == 'StarburstLauncher' then 
		heightMod = 1
	end
	return range,
		wType == 'Cannon' and 1 or 0,
		heightMod,
		projectilespeed,
		wDef.myGravity or GAME_GRAVITY,
		wDef.heightBoostFactor or -1
end

local function SetNegativeMix(r, g, b, a)
	local n = negative_mix
	-- result = (1 - n) * color + n * (1 - screen)
	return (1 - n) * r + n, (1 - n) * g + n, (1 - n) * b + n, n
end

local instances = {}
local function GetInstance(range, lineWidth)
	local divs = clamp(floor((range^0.5 * 4) / 30) * 30, 30, 200)
	local key = divs .. ':' .. lineWidth
	local instance = instances[key]
	if not instance then
		instance = NewInstance(divs)
		instance.lineWidth = lineWidth
		instances[key] = instance
	end
	return instance
end


local temp = newproxy(true)

getmetatable(temp).__gc = function(self)
	if self == temp then
		-- Echo('master proxy collected')
		return
	else
		local id = cache[self]
		 -- Echo('collected', self, 'id?', id, os.clock())
		if id then
			service[id] = nil
		end
	end
end

setmetatable(
	cache,
	{
		__mode = 'kv',
		__newindex = function(self, id ,cached)
			-- Echo('set new cache', id, cached)
			local cleaner = newproxy(temp)
			cached.cleaner = cleaner
			rawset(self, cleaner, id)
			rawset(self, id, cached)
		end

	}
)
local count = 0
local spGetTimer, spDiffTimers = Spring.GetTimerMicros, Spring.DiffTimers
local calltime, drawtime = 0, 0

local lookup = {} -- lookup[unitID][range] = obj
local weakValues = {__mode = 'v'}

function update(self, x, y, z, static, force_update, color, lineWidth, deadUpdate)
	local instance = self.instance

	local id = self.id
	local new = not instance.instanceIDtoIndex[id] --self.new
	local cached = cache[id]
	local update = new or force_update
	if not cached or force_update then
		count = count + 1
		local range, isCannon, heightMod, speed2d, gravity, heightBoost = SetWeaponParams(self.wDef, self.range)
		local r, g, b, a = unpack(color)
		-- if correction == 'negative' then
		-- 	r,g,b,a = SetNegativeMix(r, g, b, a)
		-- elseif correction == 'glowy' then
		-- 	a = a * glow
		-- end
		cached = {
			x, y, z, range,
			heightMod, speed2d, gravity, heightBoost,
			r, g, b, a,
			isCannon,
			cleaner = cached and cached.cleaner,
		}
		cache[id] = cached
		update = true
	end

	if color ~= self.color or force_update then
		self.color = color
		local r, g, b, a = unpack(color)
		-- if correction == 'negative' then
		-- 	r,g,b,a = SetNegativeMix(r, g, b, a)
		-- elseif correction == 'glowy' then
		-- 	a = a * glow
		-- end
		cached[9], cached[10], cached[11], cached[12] = r, g, b, a
		update = true
	end
	if (not static or force_update) and (cached[1] ~= x or cached[2] ~= y or cached[3] ~= z) then
		cached[1], cached[2], cached[3] = x, y, z
		update = true
	end
	if update then
		upcount = (upcount or 0) + 1
		pushElementInstance(
			instance,
			cached,
			id,
			not new,
			true
		)
	end
	if not deadUpdate then
		instance.live[id] = true
	end
	instance.keep[id] = cached
end

function updateall()
	for strID, obj in pairs(service) do
		local cached = cache[strID]
		update(obj, cached[1], cached[2], cached[3], false, true, obj.color, obj.lineWidth, true)
	end
end

local function NewObject(id, x, y, z, range, wDef, static, color, lineWidth)
	local obj = 
		{
			wDef = wDef,
			static = static,
			range = range,
			instance = GetInstance(range, lineWidth or DEFAULT_LINE_WIDTH),
			id = id,
			color = color,
			x, y, z = x, y, z,
		}
	service[id] = obj
	return obj
end


function widget:Initialize()

	if not MakeShader() then
		return
	end

	vsx, vsy, vpx, vpy = Spring.Orig.GetViewGeometry()

	CreateScreenTex()


	function WG.RenderRangeGL4(unitID, x, y, z, range, wDef, static, color, lineWidth, force_update)
		-- local t0 = spGetTimer()

		local id = unitID .. '-' --[[.. wDef.id .. '-']] .. range -- refuse same range since negative color would cancel it
		local obj = service[id]
		if not obj then
			obj = NewObject(id, x, y, z, range, wDef, static, color, lineWidth)
		end
		update(obj, x, y, z, static, force_update, color, lineWidth)
		-- calltime = calltime + spDiffTimers(spGetTimer(), t0)
	end
	function WG.AddStaticRangeGL4(key, x, y, z, range, wDef, color, lineWidth)
		local id = 'S' .. key .. '-' .. range -- own namespace, never swept by live circles
		local obj = service[id] or NewObject(id, x, y, z, range, wDef, true, color, lineWidth)
		update(obj, x, y, z, false, false, color, lineWidth, true) -- last true: no sweep
	end

	function WG.RemoveStaticRangeGL4(key, range)
		local id = 'S' .. key .. '-' .. range
		local obj = service[id]
		if not obj then
			return
		end
		local instance = obj.instance
		if instance.instanceIDtoIndex[id] then
			popElementInstance(instance, id, true)
		end
		instance.keep[id] = nil
	end
end

function widget:ViewResize()
	vsx, vsy, vpx, vpy = Spring.Orig.GetViewGeometry()
end

function widget:DrawWorldPreUnit()
	-- local t0 = spGetTimer()
	gl.PushAttrib(GL.COLOR_BUFFER_BIT)
	gl.CopyToTexture(screenTex, 0, 0, vpx, vpy, vsx, vsy)
	gl.Texture(0, '$heightmap')
	gl.Texture(1, screenTex) -- replaces '$minimap'
	rangeShader:Activate()
	rangeShader:SetUniform('viewPos', vpx, vpy)
	gl.LineWidth(DEFAULT_LINE_WIDTH)
	lastLineWidth = DEFAULT_LINE_WIDTH
	gl.DepthTest(false)
	-- gl.Blending(GL.ONE_MINUS_DST_COLOR, GL.ZERO) -- darken on same color => yellow on yellow become black
	-- gl.Blending(GL.ONE_MINUS_DST_COLOR, GL.ONE_MINUS_SRC_ALPHA) -- same but softer
	-- gl.Blending(false) 
	-- gl.BlendEquation(GL.FUNC_ADD or 0x8006) -- restore
	-- gl.Blending(GL.ONE_MINUS_SRC_ALPHA, GL.SRC_ALPHA)
	-- gl.Blending(GL.ONE, GL.ONE_MINUS_SRC_ALPHA)

	-- gl.Blending(GL.DST_COLOR, GL.SRC_ALPHA)
	-- gl.Blending(GL.ONE, GL.ONE)
		-- gl.Blending(GL.ONE, GL.SRC_ALPHA)
		-- gl.Blending(GL.ONE, GL.ZERO)
	-- if correction == 'negative' then
	-- 	gl.BlendEquation(GL.FUNC_SUBTRACT or 0x800A) -- source * Fs - screen * Fd
	-- 	-- gl.Blending(GL.DST_COLOR, GL.SRC_ALPHA)
	-- 	-- gl.Blending(GL.DST_COLOR, GL.SRC_ALPHA)
	-- 	-- gl.Blending(GL.ONE, GL.SRC_ALPHA)
	-- 	gl.Blending(GL.SRC_COLOR, GL.ONE)
	-- elseif correction == 'glowy' then
	-- 	-- gl.Blending(GL.SRC_ALPHA, GL.ONE)
	-- 	gl.Blending(GL.SRC_ALPHA, GL.ONE) -- color * alpha + ground
	-- end
	local contrast = (correction == 'contrast' or correction == 'all') and contrast or 0
	local glow = (correction == 'glowy' or correction == 'all') and glow or 0
	local negative_mix = (correction == 'negative' or correction == 'all') and negative_mix or 0
	-- gl.Blending(contrast == 0 and glow == 0 and negative_mix == 0)

	rangeShader:SetUniform('contrast', contrast)
	rangeShader:SetUniform('glow', glow)
	rangeShader:SetUniform('negative_mix', negative_mix)
	-- Echo(g)
	for _, instance in pairs(instances) do
		-- update gpu
		local live = instance.live
		for id, alive in pairs(live) do
			if not alive then
				popElementInstance(instance, id, true)
				live[id] = nil
				instance.keep[id] = nil
			else
				live[id] = false
			end
		end
		if instance.dirty then
			uploadAllElements(instance)
		end

		local lineWidth = instance.lineWidth or DEFAULT_LINE_WIDTH

		if lastLineWidth ~= lineWidth then
			glLineWidth(lineWidth)
			lastLineWidth = lineWidth
		end
		instance:draw(GL_LINE_STRIP)
	end
	-- gl.BlendEquation(GL.FUNC_ADD or 0x8006) -- restore
	rangeShader:Deactivate()
	gl.PopAttrib()
	glLineWidth(1)
	gl.Texture(0, false)
	gl.Texture(1, false)
	gl.DepthTest(true)
	-- drawtime = (drawtime or 0) + spDiffTimers(spGetTimer(), t0)

end


function widget:Shutdown()
	if screenTex then
		gl.DeleteTexture(screenTex)
		screenTex = nil
	end
	for _, instance in pairs(instances) do
		instance.VBO:Delete() -- not covered by the method instance:Delete()
		instance:Delete()
	end
	if rangeShader then
		rangeShader:Delete()
	end
	for k,v in pairs(cache) do
		cache[k] = nil
	end
	WG.RenderRangeGL4 = nil
	WG.AddStaticRangeGL4 = nil
	WG.RemoveStaticRangeGL4 = nil
end

