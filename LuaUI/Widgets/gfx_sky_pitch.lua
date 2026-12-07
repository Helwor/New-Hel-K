function widget:GetInfo()
    return {
        name      = "Sky Pitch",
        desc      = "Allow user to see more of the sky background without pitching the camera\nPitch option to adjust on a per map basis",
        author    = "Helwor",
        date      = "Dec 2026",
        license   = "GNU GPL, v2 or later",
        layer = 0, 
        enabled = true,
    }
end
local factor = 0.70    -- pitch factor config option

local spGetCameraDirection = Spring.GetCameraDirection
local spSetAtmosphere      = Spring.SetAtmosphere

local abs   = math.abs
local asin  = math.asin
local clamp = math.clamp
local sqrt  = math.sqrt

options_path = 'Hel-K/' .. widget.GetInfo().name
options = {
    [Game.mapName..'_pitch_factor'] = {
        name = 'Pitch Factor',
        value = factor,
        type = 'number',
        update_on_the_fly = true,
        min = 0, max = 1, step = 0.01,
        OnChange = function(self)
            factor = self.value
        end
    } 
}

local lastAngle

local skyAngle = { 0, 1, 0, 0 }
local skyParams = { skyAxisAngle = skyAngle }

function widget:Update()
    if factor == 0 then
        return
    end
    local dx, dy, dz = spGetCameraDirection()
    local pitch = asin(clamp(dy, -1, 1))  -- radians, <0 when looking down
    if pitch > 0 then
        return
    end
    local angle = pitch * factor
    if lastAngle and abs(angle - lastAngle) < 0.001 then return end
    lastAngle = angle
    local len = sqrt(dx*dx + dz*dz)
    if len < 1e-4 then return end
    local fx, fz = dx/len, dz/len
    local rx, rz = -fz, fx                 -- right axis horizontal
    skyAngle[1], skyAngle[2], skyAngle[3], skyAngle[4] = rx, 0, rz, angle
    spSetAtmosphere(skyParams)
end

function widget:Shutdown()
    skyAngle[1], skyAngle[2], skyAngle[3], skyAngle[4] = 0, 1, 0, 0
    spSetAtmosphere(skyParams)
end