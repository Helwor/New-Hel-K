function widget:GetInfo()
	return {
	name      = "Clear AOE",
	desc      = "Show Area of Effect as sphere",
	author    = "Helwor",
	date      = "Dec 2026",
	license   = "GNU GPL, v2 or later",
	layer     = 0,
	handler   = true,
	enabled   = false,
	}
end
local gl = gl
local glu = gl.Utilities
local Spring = Spring
-- fire color 

local intensity = 0.15
local emission = {1,1,1}
local diffuse = { 1, 1, 1, intensity}

local mat = {
	ambient  = emission,
	diffuse  = diffuse,
	emission = emission,
	specular = { 0, 0, 0 },
	shininess = 20,
}
local matColor = {
	ambient = emission,
	emission = emission,
}
local colors = {
	ice = {
		{0.05, 0.7, 0.9, 1.0}, -- sphere emission and ambient (alpha doesnt matter)
		{0.15, 0.3, 0.8, 1.0}  -- imprint emission and ambient (alpha doesnt matter)
	},
	fire = {
		{1, 0.6, 0.0, 1.0},
		{1.0, 0.0, 0.0, 1.0}
	},
	slow = {
		{0.9, 0.0, 0.9, 1.0},
		{0.8, 0.1, 0.8, 1.0}
	},
}
for defID, def in pairs(WeaponDefs) do
	if def.customParams.area_damage then
		local desc = def.description:lower()
		if desc:find('black hole') or desc:find('stun') or desc:find('freeze') then
			colors[defID] = colors.ice
		elseif desc:lower():find('slow') or def.customParams.area_damage_is_slow == '1' then
			colors[defID] = colors.slow
		end
	end
end

local currentFrame = -1
local counts = {
	total = 0,
	[colors.fire] = 0,
	[colors.ice]  = 0,
	[colors.slow] = 0,
}
local aoes = {
	[colors.fire] = {},
	[colors.ice] = {},
	[colors.slow] = {},
}

local initialized = false
local tempShow1, tempShow2, tempShow3
local ATTRIB_MASK = GL.CURRENT_BIT + GL.DEPTH_BUFFER_BIT + GL.LIGHTING_BIT + GL.STENCIL_BUFFER_BIT + GL.COLOR_BUFFER_BIT

local function Demo()
	if initialized then
		if tempShow1 then
			aoes[colors.fire][tempShow1] = nil
			tempShow1 = nil
			aoes[colors.ice][tempShow2] = nil
			tempShow2 = nil
			aoes[colors.slow][tempShow3] = nil
			tempShow3 = nil
		end
		local vsx, vsy = Spring.Orig.GetViewSizes()
		local x, y, z = f.UniTraceScreenRay(vsx/2, vsy/2, false, false, 0, 0, true)
		if x then
			local objs
			for i, set in ipairs({{'fire', -48, 0}, {'ice', 48, 0}, {'slow', 0, 48}}) do
				local col, offX, offZ = unpack(set)
				local x, z = x + offX, z + offZ
				local colorSet = colors[col]
				local aoe = {x = x, y = Spring.GetGroundHeight(x, z), z = z, radius = 48, time = 4, color = colorSet}
				if i == 1 then
					tempShow1 = aoe
				elseif i == 2 then
					tempShow2 = aoe
				else
					tempShow3 = aoe
				end
				aoes[colorSet][aoe] = 1e12
				counts[colorSet] = counts[colorSet] + 1
				counts.total = counts.total + 1
			end

			widgetHandler:UpdateWidgetCallIn('Update', widget)
		end
	end
end

options_order = {'intensity'}
options_path = 'Hel-K/'..widget.GetInfo().name
options = {
	intensity = {
		name = 'Intensity',
		type = 'number',
		value = intensity,
		update_on_the_fly = true,
		min = 0.02, max = 0.6, step = 0.01,
		OnChange = function(self)
			intensity = self.value
			diffuse[4] = intensity
			Demo()
		end
	},
}

for i, col in ipairs({'fire', 'ice', 'slow'}) do
	local optname = col..'_sphere'
	options[optname] = {
		name = 'Color ' .. col:sub(1, 1):upper()..col:sub(2)..' Sphere',
		type = 'colors',
		value = colors[col][1],
		update_on_the_fly = true,
		updateInPlace = true,
		OnChange = function(self) 
			Demo()
		end
	}
	options_order[#options_order + 1] = optname
	-----
	optname = col..'_imprint'
	options[optname] = {
		name = 'Color ' .. col:sub(1, 1):upper()..col:sub(2)..' Imprint',
		type = 'colors',
		value = colors[col][2],
		update_on_the_fly = true,
		updateInPlace = true,
		OnChange = function(self) 
			Demo()
		end
	}
	options_order[#options_order + 1] = optname
end




local function DrawAOEs()
	local type = type
	gl.PushAttrib(ATTRIB_MASK)
	gl.BlendFuncSeparate(GL.SRC_ALPHA, GL.ONE, GL.ONE_MINUS_SRC_ALPHA, GL.ONE_MINUS_DST_ALPHA)

	gl.Lighting(true)
	gl.ShadeModel(GL.FLAT)
	gl.Material(mat)
	for colorSet, objs in pairs(aoes) do
		if counts[colorSet] > 0 then
			glu.StartMergingVolumes()
			local color = colorSet[1]
			emission[1], emission[2], emission[3] = color[1], color[2], color[3]
			gl.Material(matColor)
			for aoe, endFrame in pairs(objs) do
				if endFrame <= currentFrame then
					counts.total = counts.total - 1
					counts[colorSet] = counts[colorSet] - 1
					objs[aoe] = nil
				else
					glu.DrawSimpleSphere(aoe.x, aoe.y, aoe.z, aoe.radius)
				end
			end
			glu.EndMergingVolumes()
		end
	end
	for colorSet, objs in pairs(aoes) do
		if counts[colorSet] > 0 then
			local color = colorSet[2]
			emission[1], emission[2], emission[3] = color[1], color[2], color[3]
			gl.Material(matColor)
			for aoe, endFrame in pairs(objs) do
				glu.DrawMergedSphereImprint(aoe.x, aoe.y, aoe.z, aoe.radius)
			end
		end
	end
	-- end
	gl.PopAttrib()
end

function widget:VisibleAreaDamage(x, y, z, radius, endFrame, weaponDefID, strength)
	local colorSet = colors[weaponDefID] or colors.fire
	local objs = aoes[colorSet]
	counts[colorSet] = counts[colorSet] + 1
	counts.total = counts.total + 1
	objs[{x = x, y = y, z = z, radius = radius}] = endFrame
end

function widget:GameFrame(f)
	currentFrame = f
end

function widget:Update(dt)
	if tempShow1 then 
		tempShow1.time = tempShow1.time - dt
		if tempShow1.time <= 0 then
			aoes[colors.fire][tempShow1] = nil
			tempShow1 = nil
			counts[colors.fire] = counts[colors.fire] - 1
			counts.total = counts.total - 1

			aoes[colors.ice][tempShow2] = nil
			counts[colors.ice] = counts[colors.ice] - 1
			counts.total = counts.total - 1
			tempShow2 = nil

			aoes[colors.slow][tempShow3] = nil
			counts[colors.slow] = counts[colors.slow] - 1
			counts.total = counts.total - 1
			tempShow3 = nil

			widgetHandler:RemoveWidgetCallIn('Update', widget)
		end
	end
	if not initialized then
		initialized = true
		widgetHandler:RemoveWidgetCallIn('Update', widget)
	end
end

function widget:DrawWorldPreUnit()
	if Spring.IsGUIHidden() then
		return
	end
	if counts.total > 0 then
		DrawAOEs()
	end
end
f.DebugWidget(widget)