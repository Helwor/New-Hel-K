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
local colorSphere  = {1, 0.7, 0.0, 0.5}
local colorInprint = {0.8, 0.3, 0.0, 0.2}

local intensity = 0.15
local mat = {
	ambient  = { 0, 0, 0 },
	diffuse  = {0, 0, 0, intensity},
	emission = colorSphere,
	specular = { 0,0,0 },
	shininess = 20,
}
local currentFrame = -1
local useSphere = true
local aoes = {}

local ATTRIB_MASK = GL.CURRENT_BIT + GL.DEPTH_BUFFER_BIT + GL.LIGHTING_BIT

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
			mat.diffuse[4] = intensity
		end
	}
}


local colors = {}


for defID, def in pairs(WeaponDefs) do
	if def.customParams.area_damage then
		local desc = def.description:lower()
		if desc:find('black hole') or desc:find('stun') or desc:find('freeze') then
			colors[defID] = {
				{0.05, 0.7, 0.9, 0.6},
				{0.15, 0.3, 0.8, 0.5}
			}
		elseif desc:lower():find('slow') or def.customParams.area_damage_is_slow == '1' then
			colors[defID] = {
				{0.9, 0.0, 0.9, 0.6},
				{0.8, 0.1, 0.8, 0.5}
			}
		end
	end
end

local matEmission = {emission = {0,0,0,0}}
local matEmissionInprint = { emission = {0,0,0,0}}


local function DrawAOEs(pass, cloakeds, poses)
	gl.PushAttrib(ATTRIB_MASK)
	gl.BlendFuncSeparate(GL.SRC_ALPHA, GL.ONE, GL.ONE_MINUS_SRC_ALPHA, GL.ONE_MINUS_DST_ALPHA)

	gl.Lighting(true)
	gl.ShadeModel(GL.FLAT)
	gl.Material(mat)
	glu.StartMergingVolumes()
	local currentColor1, currentColor2
	for aoe, endFrame in pairs(aoes) do
		if currentFrame >= endFrame then
			aoes[aoe] = nil
		else
			local color1 = aoe.color1 or colorSphere
			if color1 ~= currentColor1 then
				currentColor1 = color1
				local d = matEmission.emission
				d[1], d[2], d[3], d[4] = color1[1], color1[2], color1[3], color1[4]
				gl.Material(matEmission)
			end
			glu.DrawSimpleSphere(aoe.x, aoe.y, aoe.z, aoe.radius)
		end
	end
	glu.EndMergingVolumes()
	local count = 0 
	for aoe, endFrame in pairs(aoes) do
		count = count + 1
		local color2 = aoe.color2 or colorInprint
		if color2 ~= currentColor2 then
			currentColor2 = color2
			local d = matEmissionInprint.emission
			d[1], d[2], d[3], d[4] = color2[1], color2[2], color2[3], color2[4]
			gl.Material(matEmissionInprint)
		end

		glu.DrawMergedSphereInprint(aoe.x, aoe.y, aoe.z, aoe.radius)
	end
	gl.PopAttrib()
end

function widget:VisibleAreaDamage(x, y, z, radius, endFrame, weaponDefID, strength)
	local obj = {x = x, y = y, z = z, radius = radius }
	local colorWeap = colors[weaponDefID]
	if colorWeap then
		obj.color1, obj.color2 = colorWeap[1], colorWeap[2]
	end
	aoes[obj] = endFrame
end

function widget:GameFrame(f)
	currentFrame = f
end

function widget:DrawWorldPreUnit()
	if Spring.IsGUIHidden() then
		return
	end
	if next(aoes) then
		DrawAOEs()
	end
end
f.DebugWidget(widget)