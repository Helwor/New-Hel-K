function widget:GetInfo()
	return {
	name      = "Clip Shot",
	desc      = "Replace the F12 screenshot to implement clipping",
	author    = "Helwor",
	date      = "Dec 2026",
	license   = "GNU GPL, v2 or later",
	layer     = -math.huge,
	enabled   = true,
	handler   = true,
	}
end
local DITHER    = true   -- false = fichiers plus petits, dégradés plus marqués
local MAXREC_MS = 15000  -- Max Gif time
local FRAME_MS  = 66     -- Frame interval in ms

options_path = 'Hel-K/'..widget.GetInfo().name
options = {
	set_clipboard = {
		name = 'Copy file path in Clipboard',
		type = 'bool',
		desc = 'Get the file path ready to get pasted',
		value = false,
	},
	low_quality_gif = { -- don't seem to change much
		name = 'Low Quality Gif',
		type = 'bool',
		value = not DITHER,
		OnChange = function(self)
			DITHER = not self.value
		end
	},
	max_gif_time = { -- don't seem to change much
		name = 'Max Gif Time',
		type = 'number',
		value = MAXREC_MS / 1000,
		min = 5, max = 30, step = 1,
		OnChange = function(self)
			MAXREC_MS = self.value * 1000
		end
	},
	gif_interval = { -- don't seem to change much
		name = 'Gif Interval (ms)',
		type = 'number',
		value = FRAME_MS,
		min = 33, max = 200, step = 1,
		OnChange = function(self)
			FRAME_MS = self.value
		end
	},
}

local sig = '['..widget.GetInfo().name..']: '
local interface = false
local humanHK = false
local title = '✂ CLIP SHOT MODE ✂'
local text = 'Select zone with Mouse Left'
	..'\nHold Alt for animated gif'
	..'\nOr hold Shift to take multiple shot'
	..'\nPush again %s to take full Screen Shot'
local pendingAction
local fulltext, vsx, vsy
local done, doneTime = false, 0
local gifName
local pending = {}
local ESCAPE = KEYSYMS.ESCAPE
local rec = false
local gl = gl

local spGetModKeyState = Spring.GetModKeyState

-------- Gif Making

local floor, char, byte, unpack = math.floor, string.char, string.byte, unpack
local min, max = math.min, math.max
local spGetTimer, spDiffTimers = Spring.GetTimer, Spring.DiffTimers
local BUDGET_MS = 6      -- temps max d'encodage par frame de jeu (à ajuster)
local FLIP      = false  -- mettre true si le GIF sort à l'envers

-- Tables de quantification 3-3-2 (256 couleurs). Les valeurs hors 0..255 sont écrêtées.
local Rt, Gt, Bt = {}, {}, {}
for v = -48, 303 do
	local c = min(255, max(0, v))
	Rt[v] = floor(c*7/255 + 0.5) * 32
	Gt[v] = floor(c*7/255 + 0.5) * 4
	Bt[v] = floor(c*3/255 + 0.5)
end
-- Matrice de Bayer 4x4 : décale chaque pixel selon sa position pour adoucir les bandes
local bayer = {0,8,2,10, 12,4,14,6, 3,11,1,9, 15,7,13,5}
local dRG, dB = {}, {}
for i = 1, 16 do
	local m = bayer[i] - 7.5
	dRG[i] = DITHER and floor(m*2.4) or 0
	dB[i]  = DITHER and floor(m*5.6) or 0
end
local pow2 = {}
for i = 0, 31 do pow2[i] = 2^i end

local encoder, sliceStart
local function MaybeYield()
	if spDiffTimers(spGetTimer(), sliceStart, true) > BUDGET_MS then
		coroutine.yield()
	end
end

local function u16(s, p) local a, b = byte(s, p, p+1); return a + b*256 end
local function u32(s, p) local a, b, c, d = byte(s, p, p+3); return a + b*256 + c*65536 + d*16777216 end
local function s32(s, p) local v = u32(s, p); if v >= 2147483648 then v = v - 4294967296 end return v end

-- Lit un BMP et remplit px[] d'indices de palette (ligne du haut en premier)
local function Quantize(s, px)
	local off, w, h, bpp = u32(s, 11) + 1, s32(s, 19), s32(s, 23), u16(s, 29)
	local topdown = h < 0
	if topdown then h = -h end
	local bpx = bpp / 8
	local stride = floor((w*bpp + 31) / 32) * 4
	local n = 0
	for row = 0, h-1 do
		local fileRow = (topdown ~= FLIP) and row or (h-1-row)
		local p = off + fileRow*stride
		local by = (row % 4) * 4
		for x = 0, w-1 do
			local b, g, r = byte(s, p, p+2)
			p = p + bpx
			local m = x % 4 + by + 1
			n = n + 1
			px[n] = Rt[r + dRG[m]] + Gt[g + dRG[m]] + Bt[b + dB[m]]
		end
		MaybeYield()
	end
	return w, h
end

-- Compression LZW au format GIF, écrite en sous-blocs de 255 octets
local function LZW(px, n, out)
	local buf, bn, cur, nb = {}, 0, 0, 0
	local function put(code, width)
		cur = cur + code * pow2[nb]
		nb = nb + width
		while nb >= 8 do
			bn = bn + 1
			buf[bn] = cur % 256
			cur = floor(cur / 256)
			nb = nb - 8
			if bn == 255 then out:write(char(255, unpack(buf, 1, 255))); bn = 0 end
		end
	end
	local CLEAR, EOI = 256, 257
	local dict, nextCode, width = {}, 258, 9
	put(CLEAR, width)
	local prefix = px[1]
	for i = 2, n do
		local c = px[i]
		local key = prefix*256 + c
		local code = dict[key]
		if code then
			prefix = code
		else
			put(prefix, width)
			dict[key] = nextCode
			nextCode = nextCode + 1
			if nextCode > pow2[width] and width < 12 then width = width + 1 end
			if nextCode >= 4096 then
				put(CLEAR, width)
				dict, nextCode, width = {}, 258, 9
			end
			prefix = c
		end
		if i % 4096 == 0 then MaybeYield() end
	end
	put(prefix, width)
	nextCode = nextCode + 1 -- le décodeur ajoute une entrée à ce moment, ce qui peut élargir le code
	if nextCode > pow2[width] and width < 12 then width = width + 1 end
	put(EOI, width)
	if nb > 0 then bn = bn + 1; buf[bn] = cur % 256 end
	if bn > 0 then out:write(char(bn, unpack(buf, 1, bn))) end
	out:write(char(0)) -- fin des sous-blocs
end

local function WriteHeader(out, w, h)
	out:write('GIF89a', char(w%256, floor(w/256), h%256, floor(h/256), 0xF7, 0, 0))
	local pal = {}
	for i = 0, 255 do
		local r3, g3, b2 = floor(i/32), floor(i/4) % 8, i % 4
		pal[#pal+1] = char(floor(r3*255/7 + 0.5), floor(g3*255/7 + 0.5), floor(b2*255/3 + 0.5))
	end
	out:write(table.concat(pal))
	out:write(char(0x21, 0xFF, 0x0B), 'NETSCAPE2.0', char(3, 1, 0, 0, 0)) -- boucle infinie
end

local function WriteFrame(out, px, w, h, delay)
	out:write(char(0x21, 0xF9, 0x04, 0x04, delay%256, floor(delay/256), 0, 0))
	out:write(char(0x2C, 0, 0, 0, 0, w%256, floor(w/256), h%256, floor(h/256), 0))
	out:write(char(8))
	LZW(px, w*h, out)
end

local function EncodeJob(frames, gifName)
	local out = io.open(gifName, 'wb')
	if not out then Echo(sig .. 'cannot open', gifName); return end
	local px, headerDone = {}, false
	for i = 1, #frames do
		local fr = frames[i]
		local s, tries = nil, 0
		repeat -- au cas où l'écriture du BMP ne serait pas terminée
			local f = io.open(fr.name, 'rb')
			if f then s = f:read('*a'); f:close() end
			if not s or #s < 54 then s = nil; tries = tries + 1; coroutine.yield() end
		until s or tries > 120
		if s then
			local w, h = Quantize(s, px)
			if not headerDone then WriteHeader(out, w, h); headerDone = true end
			local nextT = frames[i+1] and frames[i+1].t or (fr.t + FRAME_MS)
			local delay = math.max(2, floor((nextT - fr.t) / 10 + 0.5)) -- centièmes de seconde
			WriteFrame(out, px, w, h, delay)
			os.remove(fr.name)
		else
			Echo(sig .. 'frame missing', fr.name)
		end
	end
	out:write(char(0x3B))
	out:close()
	Echo(sig .. 'GIF saved:', gifName)
end

------------------

local function ClipInterface()
	if not interface then
		interface = {
			mstart = false,
			mend = false,
		}
	end
end
local function Stamp()
	return os.date('%Y-%m-%d_%H-%M-%S')
end

local function SaveOnClipboard(name)
	if options.set_clipboard.value then
		local fullpath = VFS.GetFileAbsolutePath(name)
		if fullpath then
			Spring.SetClipboard(fullpath)
		end
	end
end

local function StartRec(x, y, w, h)
	rec = {x = x, y = y, w = w, h = h, t0 = spGetTimer(),  last = false, frames = {}, f = 0}
	Echo(sig .. 'Start Recording:', x, y, w, h)
end

local function StopRec()
	local frames = rec.frames
	Echo(sig .. 'Rec stopped', rec.last, 'frames in', #rec.frames)
	rec = false
	gifName = 'screenshots/clip_' .. Stamp() .. '.gif'
	Echo(sig..'Start Encoding '..gifName)
	encoder = coroutine.create(function() EncodeJob(frames, gifName) end)
	interface = false
end

local function UpdateJob()
	sliceStart = spGetTimer()
	local ok, err = coroutine.resume(encoder)
	if not ok then
		Echo(sig .. 'encoder error:', err)
		encoder = nil
	elseif coroutine.status(encoder) == 'dead' then
		encoder = nil
		done = 'Gif Saved !\n' .. gifName
		Echo(sig .. done)
		doneTime = os.clock() + 2
		if options.set_clipboard.value then
			SaveOnClipboard(gifName)
		end
		gifName = false
	end
end


local function ProcessClip()
	local x, y, x2, y2 = interface.mstart[1], interface.mstart[2], interface.mend[1], interface.mend[2]
	if x2 < x then x, x2 = x2, x end
	if y2 < y then y, y2 = y2, y end
	local w, h = x2 - x, y2 - y
	if w <= 0 or h <= 0 then
		return
	end
	local alt, ctrl, meta, shift = spGetModKeyState()
	if alt then
		StartRec(x, y, w, h)
	else
		pending[#pending + 1] = {x, y, w, h, Stamp()}
		Echo(sig .. 'Process Clip', x, y, w, h)
		if shift then
			interface.mstart, interface.mend = false, false
		else
			interface = false
		end
	end
end

local function SavePending()
	Spring.CreateDir('screenshots')
	local ext = modePng and 'png' or 'jpg'
	local used = {}
	for i = 1, #pending do
		local r = pending[i]
		local base = 'screenshots/clip_' .. r[5]
		local name = base .. '-000.' .. ext

		local n = 0
		while used[name] or VFS.FileExists(name, VFS.RAW) do -- garde-fou contre les doublons
			n = n + 1
			name = ('%s-%03d.%s'):format(base, n, ext)
		end
		used[name] = true
		gl.SaveImage(r[1], r[2], r[3], r[4], name, {yflip = true})
		Echo(sig .. 'Clip Saved:', name)
		SaveOnClipboard(name)
		done = 'Clip Saved !\n' .. name
		doneTime = os.clock() + 2
	end
	pending = {}
end


local function IsActionTriggered(action, key, mods)
	local hk = action.boundWith:lower()
	local alt, ctrl, shift = not not hk:find('al?t?%s-%+'), not not hk:find('ct?r?l?%s-%+'), not not hk:find('s?h?i?f?t?%s-%+')
	if not humanHK then
		humanHK = string.format('%s%s%s%s', KEYCODES[key], shift and 'Shift' or '', ctrl and 'Ctrl' or '', alt and 'Alt + ' or '')
	end
	if mods.alt == alt and mods.ctrl == ctrl and mods.shift == shift then
		return true
	end

end

function widget:KeyAction(press, key, mods, isRepeat, scanCode, actions)
	if actions[1] and actions[1].command == 'screenshot' then
		if IsActionTriggered(actions[1], key, mods) then
			if press then
				if rec then
					return true
				end
				if pendingAction then
					return true
				end
				if interface then
					if isRepeat and interface.mstart then
						return true -- sélection en cours : on ignore les répétitions
					end
					interface = false
					pendingAction = {action = actions[1], wait = 2}
					return true
				end
				if not isRepeat then
					modePng = actions[1].extra == 'png'
					ClipInterface()
					return true
				end
				return false
			elseif not press then
				if interface then
					if rec then
						StopRec()
						return true
					end
					return true
				elseif pendingAction then
					return true
				end
			end
		end
	end
end

function widget:KeyPress(key, mods, isRepeat)
	if interface and key == ESCAPE then
		if rec then
			StopRec()
		else
			interface = false
		end
		return true
	end
end

function widget:MousePress(mx, my, button)
	if rec then
		return
	end
	if button == 3 then
		if interface then
			if interface.mstart then
				interface.mstart = false
				interface.mend = false
				return true
			end
		end
	end
	if button ~= 1 then
		return
	end
	if interface then
		if not interface.mstart then
			interface.mstart = {mx, my}
			interface.mend = false
			return true
		end
		Echo(sig .. 'something gone wrong, left clicked while having already interface')
		return
	end
end

function widget:MouseMove(mx, my, dx, dy, button)
	if not interface then
		return
	end
	if button ~= 1 then
		return
	end
	local mend = interface.mend
	if not mend then
		mend = {}
		interface.mend = mend
	end
	mend[1], mend[2] = mx, my
end



function widget:MouseRelease(mx, my, button)
	if button ~= 1 then
		return -1
	end
	if not interface then
		return -1 
	end
	if rec then
		return -1
	end
	if interface.mstart then
		if interface.mend then
			ProcessClip()
		else
			interface.mstart = false
		end
	end
	return -1
end

function widget:Update()
	if pendingAction then
		pendingAction.wait = pendingAction.wait - 1
		if pendingAction.wait == 0 then
			Spring.SendCommands(pendingAction.action.command .. ' ' .. (pendingAction.action.extra or ''))
			pendingAction = false
		end
	end
	if encoder then
		UpdateJob()
	end
end


function widget:DrawScreen()
	if interface then
		if rec then
			local x, y, w, h = rec.x, rec.y, rec.w, rec.h
			x, y, w, h = x - 1, y - 1, w + 2, h + 2
			gl.Color(1,0,0,1)
			gl.LineWidth(1.5)
			gl.BeginEnd(GL.LINE_STRIP,
				function()
					gl.Vertex(x, y, 0)
					gl.Vertex(x+w, y, 0)
					gl.Vertex(x+w, y+h, 0)
					gl.Vertex(x, y+h, 0)
					gl.Vertex(x, y, 0)
				end
			)
			gl.LineWidth(1)
			gl.Color(1,1,1,1)
			return
		end
		if not pending[1] then

			if interface.mstart and interface.mend then
				local alt = spGetModKeyState()
				if alt then
					gl.Color(1, 0, 0, 1)
				else
					gl.Color(1,1,1,1)
				end
				local x, y, x2, y2 = interface.mstart[1], interface.mstart[2], interface.mend[1], interface.mend[2]
				if x2 < x then
					x, x2 = x2, x
				end
				if y2 < y then
					y, y2 = y2, y
				end
				gl.LineWidth(1)
				gl.BeginEnd(GL.LINE_STRIP,
					function()
						gl.Vertex(x, y, 0)
						gl.Vertex(x2, y, 0)
						gl.Vertex(x2, y2, 0)
						gl.Vertex(x, y2, 0)
						gl.Vertex(x, y, 0)
					end
				)
				gl.LineWidth(1)
				return
			else

				gl.Color(1,1,1,0.8)
				if not fulltext then
					fulltext = text:format(humanHK)
				end
				gl.Text(title, vsx/2, vsy/2 + 25, 25, 'cno')
				gl.Text(fulltext, vsx/2, vsy/2, 20, 'cno')
			end
			gl.Color(1,1,1,1)
		end
	end
	if done and not pending[1] and not pendingAction then
		if os.clock() < doneTime then
			gl.Color(1,1,1,0.8)

			gl.Text(done:sub(1, done:find('\n')-1), vsx/2, vsy*1/4, 20, 'cno')
			gl.Text(done:sub(done:find('\n')+1), vsx/2, vsy*1/4 - 20, 20, 'cno')
			gl.Color(1,1,1,1)
			return
		else
			done = false
		end
	end

end

function widget:DrawScreenPost()
	if rec then
		local t = floor(spDiffTimers(spGetTimer(), rec.t0, true))
		if not rec.last or t - rec.last >= FRAME_MS then
			rec.last = t
			local name = ('screenshots/_giftmp_%04d.bmp'):format(#rec.frames + 1)
			gl.SaveImage(rec.x, rec.y, rec.w, rec.h, name, {yflip = true})
			rec.f = rec.f + 1
			rec.frames[rec.f] = {name = name, t = t}
		end
		if t > MAXREC_MS then StopRec() end
		return
	end
	if pending[1] then
		SavePending()
	end
end

function widget:ViewResize()
	vsx, vsy = Spring.Orig.GetViewSizes()
end

function widget:Initialize()
	vsx, vsy = Spring.Orig.GetViewSizes()
end

f.DebugWidget(widget)