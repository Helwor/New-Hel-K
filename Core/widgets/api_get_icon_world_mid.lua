function widget:GetInfo()
	return {
		name      = 'API Get Icon WorldMid',
		desc      = 'callin for click/release of mouse',
		author    = 'Helwor',
		date      = 'Winter, 2021',
		license   = 'GNU GPL, v2 or later',
		layer     = -10e36, 
		enabled   = true,
		handler   = true,
		api       = true,
	}
end

local spGetConfigInt = Spring.GetConfigInt

local UnitDefs = UnitDefs

local cx, cy, cz
local maxFixedScale
local iconsAsUI
local realIconsAsUI
local GetIconWorldMid 
local fovRatio
local Cam, camPos, camVecs
do
	local iconTypes = VFS.Include(LUAUI_DIRNAME .. 'Configs/icontypes.lua')
	local sqrt, diag, min, max = math.sqrt, math.diag, math.min, math.max
	local spGetGroundHeight = Spring.GetGroundHeight
	local RADIUS_SCALE = 30
	local iconCache = {}
	local dummy_def = {iconType = 'default'}
	local function IconWorldMid(x, y, z, size)
		if realIconsAsUI then
			return y
		end
		local dx, dy, dz = x - cx, y - cy, z - cz
		local scale
		if iconsAsUI then
			local depth = (dx*fx + dy*fy + dz*fz) * fovRatio
			depth = min(20000, depth)
			scale = size * 0.004 * depth * maxFixedScale
		else
			local dist = min(8000, diag(dx, dy, dz) * fovRatio)
			scale = size * 0.4 * sqrt(dist)
		end
		y = max(y, spGetGroundHeight(x, z) + scale)
		return y
	end
	function GetIconWorldMid(defID, x, y, z)
		local cache = iconCache[defID or -1]
		if not cache then
			cache = {}
			local def = defID and UnitDefs[defID] or dummy_def
			local name = def.iconType or 'default'
			local icon = iconTypes[name]
			cache.size = icon.size
			cache.radarSize = size
			if icon.radiusAdjust then
				cache.radarSize = icon.size * (def.radius or RADIUS_SCALE) / RADIUS_SCALE
			else
				cache.radarSize = icon.size
			end
			iconCache[defID] = cache
		end

		return IconWorldMid(x, y, z, cache.radarSize)
	end
end

function widget:Update()
	iconsAsUI = spGetConfigInt("UnitIconsAsUI", 0) == 1
	maxFixedScale = iconsAsUI and spGetConfigInt("UnitIconsScale", 1) or 1
	realIconsAsUI = iconsAsUI and not WG.UnitDefIconsChanged -- witness the widget radar icon gl4 is not present
	cx, cy, cz = camPos[1], camPos[2], camPos[3]
	fx, fy, fz = unpack(camVecs.forward)
	fovRatio = Cam.fov / 45
end

function widget:Initialize()
	WG.GetIconWorldMid = GetIconWorldMid
	Cam = WG.Cam
	camPos = Cam.pos
	camVecs = Cam.vecs
end

function widget:Shutdown()
	WG.GetIconWorldMid = nil
end