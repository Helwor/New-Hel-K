
function widget:GetInfo()
	return {
		name      = "Hel-K Auto Updater",
		desc      = "For lazy lobs, do /helkupdate",
		author    = "Helwor",
		date      = "Dec 2026",
		license   = "GNU GPL, v2 or later",
		layer     = 0,
		enabled   = true,
		handler   = true,
	}
end
local debugging = false
local sig = '['..widget.GetInfo().name..']: '
local dl          -- current download
local conn        -- persistent connection kept between two downloads: {c = socket, host = ..., port = ...}
local DOMAIN = "hel-k.mygamesonline.org"
local ROOT = "/helk/"
local PORT = 80
local CONTENT_PATH = 'content/'
local TMP_DIR    = 'helk_temp/'
local MANIFEST_PATH = 'helk_manifest.txt'
local LAUNCHER_PATH = 'LuaUI/Widgets/-helk_launcher.lua'
local LAUNCHER_PATH_SRC = HELK_DIR..'-helk_launcher.lua'


   -- same list as the Python uploader
local EXTS = {lua = true, glsl = true, txt = true, png = true, jpg = true, jpeg = true, jpe = true, tif = true, tiff = true, bat = true, sh = true, md = true}
local EXTS_LF = {lua = true, glsl = true, txt = true, md = true, sh = true}   -- only these get CRLF -> LF
local NO_EXT_FILES = {LICENSE = true}

-- SSL to protect the server manifest
local PUBLIC_N = 'e39861d063590ca97df89c263f0d3124f191b617a3f837115bb59297885903a59aae9756d3b04dd232c483669037681beb4018f2f32b1829f78c7ebf557f872c1f0cf7e0ddda0ceb9ce4d4e18a975d9178b649c084ce976dfb1045f55c333b9cbbd846c5bf0bf7dd6e3e16f98e8f263606386cdd6de953f2229ed09580128daa05d75346c2ec0f604840c95d119e3ca725414f32d9ee1446c63420b81451520a13f42e7916ee6864355977115ae9b8f1a0e3adf7c525db44b222f730e7a44d328a8d322866c4b2450f372e6ed6f56bfd785f06c1325817cc675de14972c7a0e97c068e93afc6d34db1a783ef055651c88042243c6482ac6ff6e4356c35716fb1'
local SHA512_PREFIX = '3051300d060960864801650304020305000440'   -- PKCS#1 v1.5 DigestInfo header for SHA-512



local Spring, VFS, table, socket, gl, os, math, coroutine = Spring, VFS, table, socket, gl, os, math, coroutine

local CalculateHash = VFS.CalculateHash
local spCreateDir = Spring.CreateDir
local spGetTimer = Spring.GetTimer
local spDiffTimers = Spring.DiffTimers

local realVSX, realVSY = Spring.Orig.GetViewSizes()

local serverFiles = {}
local lastInstall = {}
local pending = {}
local queue = {}
local started = false
local failed = false 
local installing = false
local cleanInstall = false
local ownManifestIsLegacy = false
local co          -- coroutine for signature verification to avoid freeze
local cotime = 0
local serverManifest
local ownManifest

------- UI -------
local win
local LINE_HEIGHT = 20
local white, yellow, orange, green, blue, teal, brown, grey = COLORS.white, COLORS.yellow, COLORS.orange, COLORS.green, COLORS.blue, COLORS.teal, COLORS.brown, COLORS.grey
local lightgrey = COLORS.lightgrey or {0.7, 0.7, 0.7, 1}
local CHECKBOX_ALIGN = 'right'
local greyer, colorChar
local zeroes = {0,0,0,0}
local units = {'B','KB','MB','GB','TB'}
local maxUnits = #units
local Label
local Checkbox
local totalHeight = 0
------- DL Bar -------
local dlBarHeight = 12
local dlComp, dlTotal, dlProgress, dlCount, dlTotalCount = 0, 0, 0, 0, 0
local frame = {
	{v = {-0.5, -0.5, 0}},
	{v = {-0.5, 0.5, 0}},
	{v = {0.5, 0.5, 0}},
	{v = {0.5, -0.5, 0}},
	{v = {-0.5, -0.5, 0}},
}

local function Start() end
local function StartDownload() end
local function FileDownloaded() end
local function ProcessQueue() end
local function DisplayChoice() end
local function DeleteFiles() end
local function VerifySignature() end

options_path = 'Hel-K/'..widget:GetInfo().name
options = {
	update = {
		name = 'Update Hel-K',
		type = 'button',
		action = 'helkupdate',
		OnChange = function(self)
			if WG.UpdateHelk then
				WG.UpdateHelk()
			end
		end
	},
	force_update = {
		name = 'Clean Hel-K Reinstall',
		desc = 'Remove *completely* every non helk files (no renaming)\nYou still have the choice to uncheck files you want to keep.',
		type = 'button',
		action = 'helkupdateforce',
		OnChange = function(self)
			if WG.UpdateHelk then
				WG.UpdateHelk(true)
			end
		end
	}
}





local function reset()
	if win then
		win:Dispose()
		win = nil
	end
	if failed then
		Spring.Echo('> Hel-K Update failed, please read infolog or console (F8)')
	end
	queue = {}
	lastInstall = {}
	pending = {}
	serverFiles = {}
	serverManifest = nil
	cleanInstall = false
	ownManifest = nil
	ownManifestIsLegacy = false
	if dl and dl.c then dl.c:close() end
	if conn then conn.c:close(); conn = nil end
	dl = nil
	DeleteFiles()
	failed = false
	installing = false
	started = false
	dlComp, dlTotal, dlProgress, dlCount, dlTotalCount = 0, 0, 0, 0, 0 
	co = nil
	widgetHandler:RemoveWidgetCallIn('Update', widget)
	widgetHandler:RemoveWidgetCallIn('DrawScreen', widget)
end

local function Fail(msg, ...)
	Echo(sig..(msg or 'failed'), ...)
	failed = true
	reset()
end

-- Misc Helpers

local function coloredString(str, color)
	return colorChar[color] .. str ..  '\008'
end

local function Plural(n, unit)
	return n .. ' ' .. unit .. (n == 1 and '' or 's')
end

local function DateStr(ts)
	return os.date('%Y-%m-%d', ts)
end

local function AgeStr(ts)
	local diff = math.max(0, os.time() - ts)   -- clamp: the player's clock may be behind the uploader's
	if diff < 60 then return 'just now' end
	if diff < 3600 then return Plural(math.floor(diff / 60), 'minute')..' ago' end
	if diff < 86400 then return Plural(math.floor(diff / 3600), 'hour')..' ago' end
	if diff < 30 * 86400 then return Plural(math.floor(diff / 86400), 'day')..' ago' end
	return os.date('%Y-%m-%d', ts)             -- older than ~a month: show the exact date
end

local function SizeStr(size)
	for i = 1, maxUnits do
		local exp = 3*i
		if i == maxUnits or size < 10^exp then
			local fmt = i < 3 and '%d' or i < 4 and '%.1f' or '%.2f'
			return (fmt..'%s'):format(size / (10^(exp-3)), units[i])
		end
	end
end

local function DiffSizeStr(diff)
	local s = diff < 0 and '-' or '+'
	local absDiff = math.abs(diff)
	return s .. SizeStr(absDiff)
end

--- File Operations

local function EnsureDir(filepath)
	local dir = filepath:match("^(.*)/[^/]*$")   -- "helk_temp/widgets/x.lua" -> "helk_temp/widgets"
	if dir then spCreateDir(dir) end
end

local function IsSafePath(p)
	return not (p:find('..', 1, true) or p:find('^[/\\]') or p:find(':', 1, true))
end

local function ExtOf(path)       -- extension of the file NAME only ("dir.v2/LICENSE" has no extension)
	local name = path:match('([^/\\]+)$')
	return name:match('%.([^.]+)$'), name
end

local function Exists(p)
	local f = io.open(p, 'rb')
	if f then f:close() return true end
	return false
end

local function FreeName(path, tag)          -- path.backup1, path.backup2 ...
	local n = 1
	while Exists(path .. '.' .. tag .. n) do n = n + 1 end
	return path .. '.' .. tag .. n
end

function DeleteFiles()
	for _, file in ipairs(VFS.DirList(TMP_DIR, "*", VFS.RAW, true)) do
		os.remove(file)
	end
end

local function IsTracked(path)
	if path == HELK_DIR .. MANIFEST_PATH then return false end
	local name = path:match('([^/\\]+)$')            -- file name without its folders
	if NO_EXT_FILES[name] then return true end
	local ext = name:match('%.([^.]+)$')              -- text after the last dot, nil if there is none
	return ext ~= nil and EXTS[ext:lower()] == true
end


local function SyncLauncher()
	if debugging then return true end
	local f = io.open(LAUNCHER_PATH_SRC, 'rb')
	if not f then Echo(sig..'Launcher source missing') return false end
	local data = f:read('*a')
	f:close()
	f = io.open(LAUNCHER_PATH, 'rb')      -- copy in the game folder
	if f then
		local current = f:read('*a')
		f:close()
		if current == data then return true end
	end
	EnsureDir(LAUNCHER_PATH)
	f = io.open(LAUNCHER_PATH, 'wb')
	if not f then Echo(sig..'Cannot write launcher') return false end
	f:write(data)
	f:close()
	return true
end

local function InstallFile(rel, overwrite)
	if debugging then return true end
	local src, dst = TMP_DIR .. rel, HELK_DIR .. rel
	EnsureDir(dst)
	local bak
	if Exists(dst) then
		if overwrite then
			local ok, err = os.remove(dst)
			if not ok then Echo(sig..' deletion failed', rel, err) return false end
		else
			bak = FreeName(dst, 'backup')
			local ok, err = os.rename(dst, bak)
			if not ok then Echo(sig..'Backup failed', rel, err) return false end
		end
	end
	local ok, err = os.rename(src, dst)
	if not ok then
		Echo(sig..'Install failed', rel, err)
		if bak then os.rename(bak, dst) end   -- on remet l'ancien fichier en place
		return false
	end
	return true
end

local function RemoveFile(rel, norename)
	if debugging then return true end
	local dst = HELK_DIR .. rel
	if not Exists(dst) then return true end
	local ok, err
	if norename then
		ok, err = os.remove(dst)
	else
		ok, err = os.rename(dst, FreeName(dst, 'removed'))
	end
	if not ok then Echo(sig..'Removal failed', rel, err) return false end
	return true
end

local function Install()
	dlComp, dlTotal, dlProgress, dlCount, dlTotalCount = 0, 0, 0, 0, 0 
	installing = false
	local allOk = true
	for pendingType, t in pairs(pending) do
		if pendingType == 'toUpdate' or pendingType == 'custom' then
			for i, obj in pairs(t) do
				if not obj.validated then
					allOk = false 
				else
					if not InstallFile(obj.subpath, cleanInstall) then
						obj.failed = true
						allOk = false
					end
				end
			end
		elseif pendingType == 'toRemove' then
			for i, obj in pairs(t) do
				if not obj.validated then
					allOk = false 
				else
					if not RemoveFile(obj.subpath, cleanInstall) then
						obj.failed = true
						allOk = false
					end
				end
			end
		elseif pendingType == 'toAdd' then
			for i, obj in pairs(t) do
				if not InstallFile(obj.subpath, cleanInstall) then
					obj.failed = true
					allOk = false
				end
			end
		elseif pendingType == 'otherFiles' then
			for i, obj in pairs(t) do
				if obj.validated then
					if not RemoveFile(obj.subpath, cleanInstall) then
						obj.failed = true
					end
				end
			end
		elseif pendingType == 'backupFiles' then
			for i, obj in pairs(t) do
				if obj.validated then
					if not RemoveFile(obj.subpath, true) then
						obj.failed = true
					end
				end
			end
		end
	end
	SyncLauncher()
	if allOk then
		InstallFile(MANIFEST_PATH, true)
		Echo(sig..'All pending files validated, mirroring server manifest')
		Echo('> Hel-k has been updated, you can do /luaui reload')
	else
		Echo(sig..'Some files got invalidated or failed, making custom manifest')

		local lines = {}
		local function Keep(subpath, hash, size)
			if hash and size then
				lines[#lines+1] = ('%s\t%s\t%d'):format(subpath, hash, size)
			else
				lines[#lines+1] = ('%s'):format(subpath)
			end
		end

		for subpath, obj in pairs(pending.upToDate) do
			Keep(subpath, obj.hash, obj.size)
		end
		for _, kind in ipairs({'toAdd', 'toUpdate', 'custom'}) do
			for subpath, obj in pairs(pending[kind]) do
				local new, old = serverFiles[subpath], lastInstall[subpath]
				if obj.failed or not obj.validated then
					if old then
						Keep(subpath, old.hash, old.size)
					end
				else
					Keep(subpath, new.hash, new.size)
				end
			end
		end
		for subpath, obj in pairs(pending.toRemove) do
			local old = lastInstall[subpath]
			if obj.failed or not obj.validated then
				if old then
					Keep(subpath, old.hash, old.size)
				end
			end
		end

		if not debugging then
			table.sort(lines)
			local f = io.open(HELK_DIR .. MANIFEST_PATH, 'wb')
			if f then
				f:write(table.concat(lines, '\n'), '\n')
				f:close()
			end
		end
		Echo('> Hel-k has been updated, you can do /luaui reload')
	end
	reset()
end

local function Classify(L, S, I, noManifest)   -- L: local file, S: server file, I: installed record
	if L and S then -- case helk file
		if L.hash == S.hash then return 'upToDate' end
		if not I or I.legacy then
			local same_size = ((L.size == S.size) and '_samesize' or '')
			local subcat = noManifest and 'unknown_nomanifest' or (I and 'unknown_legacy' or 'unknown_unlisted')
			return 'toUpdate', subcat .. same_size
		end
		if L.hash == I.hash then return 'toUpdate', 'outdated' end
		if I.hash == S.hash then return 'custom', 'edited_uptodate' end
		return 'toUpdate', 'edited_outofdate'
	elseif L then -- case not helk file or not anymore
		if not I then
			if noManifest then return 'otherFiles', 'user_nomanifest' end
			return 'otherFiles', 'user'
		end
		if I.legacy then
			return 'toRemove', 'user_legacy'
		end
		return 'toRemove', L.hash == I.hash and 'outdated' or 'user_nomorehelk'
	elseif I then
		return 'toAdd', (not I.legacy and I.hash ~= S.hash) and 'missing_newer' or 'missing'
	end
	return 'toAdd', 'new'
end

local subcatWarning = {
	unknown_nomanifest          = '⚠ Maybe custom (no proper installation)',
	unknown_nomanifest_samesize = '⚠ Probable helk file (same size but no proper installation)',
	unknown_unlisted_samesize   = '⚠ Probable helk file (same size, not in manifest)',
	missing                     = '⚠ Missing (deleted?) - will be restored',
	missing_newer               = '⚠ Missing (deleted?) and a newer version exists - will be restored',
	unknown_legacy              = '⚠ Maybe custom (installed with old system)',
	unknown_legacy_samesize     = '⚠ Probable helk file (same size but installed with old system)',
	unknown_unlisted            = '⚠ Maybe custom (not in manifest, created manually?)',
	edited_uptodate             = '⚠ Customized after update',
	edited_outofdate            = '⚠ Customized but outdated',
	user_nomanifest             = '⚠ Maybe old helk file (no proper installation)',
	user_legacy                 = '⚠ Maybe User edited old helk file (installed with old system)',
	user_nomorehelk             = '⚠ User edited helk file no longer part of Hel-K'
}

local UNCHECKED = {edited_uptodate = true, user = true}   -- everything else starts checked

local function DecideFromManifest()
	local lmfile = io.open(HELK_DIR .. MANIFEST_PATH, 'rb')
	if lmfile then
		ownManifest = lmfile:read('*a')
		lmfile:close()
		if ownManifest then
			-- if serverManifest.hash == CalculateHash(ownManifest, 1) then
			-- 	Echo(sig .. 'Same manifest found, user is up to date')
			-- 	Echo('> Hel-K is Up to Date.')
			-- 	if not debugging then
			-- 		reset()
			-- 		return false
			-- 	end
			-- end
			for line in ownManifest:gmatch('[^\r\n]+') do
				if line:sub(1, 1) == '#' then
					-- ignore
				else
					local subpath, hash, size, stamp = line:match('^([^\t]+)\t([^\t]+)\t([^\t]+)\t?([^\t\r]*)')
					if subpath then
						lastInstall[subpath] = {subpath = subpath, hash = hash, size = tonumber(size), stamp = tonumber(stamp)}
					else
						ownManifestIsLegacy = true
						lastInstall[line] = {subpath = line, legacy = true}    -- ancien format
					end
				end
			end
		else
			Echo(HELK_DIR .. MANIFEST_PATH, 'exists but couldn\'t be read')
		end
	else
		Echo(sig..'User doesn\'t have ' .. MANIFEST_PATH)
	end
	dlTotal = 0
	dlTotalCount = 0
	for i, line in ipairs(string.split(serverManifest.data, '\n')) do
		local subpath, hash, size, stamp, zsize = line:match('^([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\t?([^\t\r]*)')
		if subpath  and IsSafePath(subpath) then
			serverFiles[subpath] = {subpath = subpath, hash = hash, size = tonumber(size), date = tonumber(stamp), zsize = tonumber(zsize)}
		end
	end

	local existingFiles = {}
	local helk_dir_len = HELK_DIR:len()
	local allExistingFiles = VFS.DirList(HELK_DIR, '*', VFS.RAW, true)
	for i, path in ipairs(allExistingFiles) do
		if not path:find('/%.git/') and IsTracked(path) then
			local f = io.open(path, 'rb')
			if f then
				local data = f:read('*a')
				f:close()
				local ext, name = ExtOf(path)
				if (ext and EXTS_LF[ext:lower()]) or NO_EXT_FILES[name] then    -- LICENSE is text too
					data = data:gsub('\r\n', '\n')
				end
				local size = #data

				local hash = CalculateHash(data, 1)
				local subpath = path:sub(helk_dir_len+1)
				existingFiles[subpath] = {subpath = subpath, hash = hash, size = size}
			else
				Echo(sig..'Warn, couldn\'t open file '..path, 'used in an editer?' )
			end
		end
	end

	local toAdd, toUpdate, custom, toRemove, upToDate, otherFiles, backupFiles = {}, {}, {}, {}, {}, {}, {}
	local categories = {toAdd = toAdd, toUpdate = toUpdate, custom = custom, toRemove = toRemove, upToDate = upToDate, otherFiles = otherFiles, backupFiles = backupFiles}

	if cleanInstall then
		for i, path in ipairs(allExistingFiles) do
			if path:find('%.backup%d+$') or path:find('%.removed%d+$') then
				local subpath = path:sub(helk_dir_len+1)
				backupFiles[subpath] = {subpath = subpath, validated = true}
			end
		end
	end
	---- Deciding
	for subpath, loc in pairs(existingFiles) do
		local srv = serverFiles[subpath]
		local installed = lastInstall[subpath]
		local cat, subcat = Classify(loc, srv, installed, not ownManifest)
		if srv then
			srv.diffSize = srv.size - loc.size
		end
		local obj = srv or loc
		obj.comment = subcatWarning[subcat]
		local unchecked = UNCHECKED[subcat] or cat == 'otherFiles' or cat == 'custom'
		obj.validated = cat ~= 'upToDate' and (cleanInstall or not unchecked)

		categories[cat][obj.subpath] = obj
	end
	for subpath, srv in pairs(serverFiles) do
		if not existingFiles[subpath] then
			local cat, subcat = Classify(nil, srv, lastInstall[subpath], not ownManifest)
			srv.comment   = subcatWarning[subcat]
			srv.validated = true
			categories[cat][subpath] = srv
		end
	end

	local updateNeeded = next(toAdd) or next(toUpdate) or next(toRemove)
	if updateNeeded or debugging or cleanInstall and (next(otherFiles) or next(backupFiles) or next(custom)) then
		DisplayChoice(toAdd, toUpdate, custom, toRemove, upToDate, otherFiles, backupFiles, updateNeeded)
		pending = categories
	else
		Echo(sig..'User is Up to date, mirroring manifest')
		Echo('> Hel-K is Up to Date.')
		InstallFile(MANIFEST_PATH, true)
		SyncLauncher()
		reset()
	end
end

---- Download Operations
local function UrlEncode(path)
	return (path:gsub("[^%w%-%._~/]", function(ch) return ('%%%02X'):format(ch:byte()) end))
end

local function StartConnection(d)
	d.t0 = spGetTimer(); d.tLast = d.t0
	d.sent, d.headBuf, d.headDone, d.bodyParts = false, nil, nil, nil
	if conn and conn.host == d.host and conn.port == d.port then
		d.c, d.reused = conn.c, true       -- already connected: the request can be sent at once
		conn = nil                         -- owned by the active download until it finishes
	else
		if conn then conn.c:close(); conn = nil end
		local c = socket.tcp()
		c:settimeout(0)
		c:connect(d.host, d.port)          -- nil, "timeout" in non blocking mode: normal
		d.c, d.reused = c, false
	end
end

local function Feed(d, data)
	local dlpart = 0
	if not d.headDone then
		d.headBuf = (d.headBuf or '') .. data
		local hdrEnd = d.headBuf:find('\r\n\r\n', 1, true)
		if not hdrEnd then return end
		local head = d.headBuf:sub(1, hdrEnd + 3):lower()
		d.status     = head:match('^http/%S+ (%d+)')
		d.contentLen = tonumber(head:match('content%-length:%s*(%d+)'))
		d.keepAlive  = d.contentLen ~= nil and head:find('connection:%s*keep%-alive') ~= nil
		d.headDone   = true
		local rest   = d.headBuf:sub(hdrEnd + 4)
		d.headBuf    = nil
		d.bodyParts, d.bodySize = {rest}, #rest
		dlpart = d.bodySize
	else
		d.bodyParts[#d.bodyParts + 1] = data
		dlpart = #data
		d.bodySize = d.bodySize + dlpart
	end
	if dlTotal > 0 and dlpart > 0 then
		dlComp = dlComp + dlpart
		dlProgress = math.min(1, dlComp / dlTotal)
	end
end

local function Complete(d)
	return d.headDone and d.contentLen ~= nil and d.bodySize >= d.contentLen
end

local function Retry(d)
	d.retried = true
	d.c:close()
	conn = nil                         -- forces a fresh connection
	StartConnection(d)
end

local function Finish(d, closed)
	local c = d.c
	if not d.headDone then             -- dead before any complete answer
		if d.reused and not d.retried then Retry(d) return end
		Fail('Connection closed before any response', d.path)
		return
	end
	if d.contentLen and d.bodySize < d.contentLen then
		Fail('Truncated response', d.path)
		return
	end
	if dlTotal > 0 then
		dlCount = dlCount + 1
	end
	local body = table.concat(d.bodyParts)
	d.bodyParts = nil
	if d.contentLen then body = body:sub(1, d.contentLen) end
	if d.keepAlive and not closed and d.bodySize == d.contentLen then
		conn = {c = c, host = d.host, port = d.port}     -- line stays open for the next file
	else
		c:close()
	end
	if d.status ~= '200' then
		Fail('Server file access failed, status:', d.status)
		return
	else
		d.data, d.size = body, #body
		if dlTotal > 0 then
			local str = ('Download Finished %s %s %s/%s %.2f%%'):format(d.subpath, SizeStr(d.size), SizeStr(dlComp), SizeStr(dlTotal), dlProgress*100)
			Echo(sig..str)
		else
			Echo(sig..'Download Finished', d.subpath, 'size', d.size)
		end
		-- for debugging keepalive and reused tested OK
		-- Echo(sig..'Download Finished', d.subpath, 'size', d.size, 'reused', tostring(d.reused), 'keepalive', tostring(d.keepAlive))
		if FileDownloaded(d) then
			ProcessQueue()
		end
	end
end

local function QueueDownload(obj)
	queue[#queue+1] = obj
	-- Echo(sig..'Queueing DL', obj.subpath, 'current queue:', #queue, 'current dl', dl and dl.subpath)
	if dl then
		return
	else
		dl = obj
		StartConnection(dl)
	end
end

function ProcessQueue()
	table.remove(queue, 1)
	dl = queue[1]
	if dl then
		StartConnection(dl)
	elseif installing then
		Echo(sig..'All files got downloaded, installing files...')
		Echo('> New Hel-K files got downloaded, installing files...')
		Install()
	end
end

local function StartDownload(host, port, path, subpath, outPath, zipped, compareHash, obj)
	local fullpath = UrlEncode(path .. subpath) .. (zipped and '.z' or '')
	local obj = {host = host, port = port,  path = fullpath, out = outPath, buf = {}, sent = false, progress = 0, subpath = subpath, zipped = zipped, compareHash = compareHash}
	QueueDownload(obj)
end

local function DownloadFile(path, subpath)
	StartDownload(DOMAIN, PORT, path, subpath, TMP_DIR .. subpath)
end

local function DownloadFiles()
	installing = true
	for subpath, obj in pairs(serverFiles) do
		if obj.validated or debugging then
			dlTotal = dlTotal + (obj.zsize or 0)
			dlTotalCount = dlTotalCount + 1
			StartDownload(DOMAIN, PORT, ROOT .. CONTENT_PATH, subpath, TMP_DIR .. subpath, true, obj.hash, obj)
		end
	end
	if #queue == 0 then
		Install()
		return
	end
	widgetHandler:UpdateWidgetCallIn('Update', widget)
	widgetHandler:UpdateWidgetCallIn('DrawScreen', widget)
end




function FileDownloaded(dl)
	if dl.zipped then
		dl.data = VFS.ZlibDecompress(dl.data)
		if not dl.data then Fail('Decompression failed', dl.subpath) return end
	end

	dl.hash = CalculateHash(dl.data, 1)
	if dl.compareHash and dl.hash ~= dl.compareHash then
		Fail('Downloaded file', dl.subpath, "doesn't have the correct hash!")
		return false
	end
	EnsureDir(dl.out)
	local mode, data = 'wb', dl.data
	local ext, name = ExtOf(dl.subpath)
	ext = ext and ext:lower()
	if (EXTS_LF[ext] or NO_EXT_FILES[name]) and ext ~= 'sh' and dl.subpath ~= MANIFEST_PATH then
		mode = 'w'                        -- text mode: \n becomes \r\n on Windows only
		data = data:gsub('\r\n', '\n')    -- prevents \r\r\n
	end
	local f = io.open(dl.out, mode)
	if not f then Fail('Cannot write', dl.out) return false end
	f:write(data) f:close()
	if dl.subpath == MANIFEST_PATH then
		if conn then conn.c:close(); conn = nil end
		local body, signature = dl.data:match('^(.*\n)#sig (%x+)%s*$')
		if not body then
			Fail('Manifest signature missing or invalid: update refused')
			return
		end
		dl.data = body
		serverManifest = dl
		co = coroutine.create(function() return VerifySignature(body, signature) end)
		widgetHandler:UpdateWidgetCallIn('Update', widget)
		return true
	end
	return true
end

function Start(clean)
	if dl or serverManifest then
		Echo('> Hel-K Update is already running.')	
		return
	end
	Echo('> Hel-K Update Started...')
	reset()
	if clean then
		cleanInstall = true
	end
	started = true
	widgetHandler:UpdateWidgetCallIn('Update', widget)
	DownloadFile(ROOT, MANIFEST_PATH)
end




---- Callins

function widget:Initialize()
	widgetHandler:RemoveWidgetCallIn('Update', widget)
	widgetHandler:RemoveWidgetCallIn('DrawScreen', widget)
	WG.UpdateHelk = Start
end

function widget:Shutdown()
	WG.UpdateHelk = nil
	reset()
end

function widget:Update(dt)
	if not started then
		return
	end
	if co then
		cotime = cotime + dt
		if cotime > 0.07 then
			cotime = 0
			local success, result = coroutine.resume(co)
			if coroutine.status(co) == 'dead' then
				co = nil
				widgetHandler:RemoveWidgetCallIn('Update', widget)
				if success and result then
					DecideFromManifest(serverManifest)
				else
					Fail('Manifest signature verification failed!',success, result)
					return
				end
				return
			end
		end
		return
	end
	if not dl then
		return
	end
	if spDiffTimers(spGetTimer(), dl.tLast) > 10 then    -- no connection / no data for 10 s
		if not dl.sent then
			Fail('Unable to connect, timed out', dl.host, dl.path)
		else
			Fail('Server stopped responding, timed out', dl.host, dl.path)
		end
		return
	end
	local c = dl.c
	if not dl.sent then
		local ready = dl.reused                      -- a reused line is already open
		if not ready then
			local _, w = socket.select(nil, {c}, 0)
			ready = w[1] ~= nil
		end
		if ready then
			local ok = c:send("GET " .. dl.path .. " HTTP/1.0\r\nHost: " .. dl.host .. "\r\nConnection: keep-alive\r\n\r\n")
			if not ok then
				if dl.reused and not dl.retried then Retry(dl) return end
				Fail('Send failed', dl.path)
				return
			end
			dl.sent = true
			dl.tLast = spGetTimer()
		end
		return
	end
	local s, err, partial = c:receive(65536)
	local data = s or partial
	if data and #data > 0 then
		dl.tLast = spGetTimer()
		Feed(dl, data)
	end
	if err == 'closed' or Complete(dl) then
		Finish(dl, err == 'closed')
	end
end

---- Draw DL Bar

function widget:ViewResize()
	realVSX, realVSY = Spring.Orig.GetViewSizes()
end

function widget:DrawScreen()
	if dl and dlTotal > 0 then
		-- draw bar
		gl.LineWidth(1)
		gl.PushMatrix()
		gl.Translate(realVSX/2, dlBarHeight/2, 0)
		gl.Scale(realVSX, dlBarHeight, 1)
		gl.Color(0.1,0.7,0,0.8)
		gl.Rect(-0.5, -0.5, -0.5 + dlProgress, 0.5)
		gl.Shape(GL.LINE_STRIP, frame)
		gl.LineWidth(1)
		gl.PopMatrix()
		gl.Color(1,1,1,1)
		local msg = ('Hel-K Download: %.1f%% %d/%d files  %s/%s'):format(dlProgress*100, dlCount, dlTotalCount, SizeStr(dlComp), SizeStr(dlTotal))
		gl.Text(msg, realVSX/2, dlBarHeight/2, 11, 'cvno')
	end
	gl.Color(1,1,1,1)
end




---- UI

greyer = setmetatable(
	{},
	{
		__index = function(self, color)
			local r, g, b, a = color[1], color[2], color[3], color[4]
			local gcolor = {r + (0.5-r) / 2, g + (0.5-g) / 2, b  + (0.5-b) / 2, a}
			rawset(self, color, gcolor)
			return gcolor
		end
	}
)
colorChar = setmetatable(
	{},
	{
		__index = function(self, color)
			local str = string.char(255, math.max(color[1]*255, 1), math.max(color[2]*255, 1), math.max(color[3]*255, 1))
			rawset(self, color, str)
			return str
		end
	}
)



local function MakeCaption(obj, color)
	local caption = obj.subpath
	local pathLen = caption:len() - obj.lname:len()
	caption = coloredString(caption:sub(math.min(pathLen, 1), pathLen), greyer[color]) .. caption:sub(pathLen + 1) .. '\008'
	return caption
end

local function AddChildExtras(ctrl, date, diffSize, comment)
	if diffSize then
		ctrl:AddChild(WG.Chili.Label:New{
			caption   = DiffSizeStr(diffSize),
			right     = ctrl.boxalign == 'right' and ctrl.boxsize or 0,
			valign = 'center',
			textColor = lightgrey,
			height    = LINE_HEIGHT,
		})
	end
	if date then
		ctrl:AddChild(WG.Chili.Label:New{
			caption   = AgeStr(date),
			right     = (ctrl.boxalign == 'right' and ctrl.boxsize or 0) + (diffSize and 45 or 0),
			textColor = lightgrey,
			height    = LINE_HEIGHT,
			valign = 'center',
		})
	end
	if comment then
		ctrl:AddChild(WG.Chili.Label:New{
			caption   = comment,
			-- right     = (ctrl.boxalign == 'right' and ctrl.boxsize or 0) + 150,
			x = '50%',
			textColor = lightgrey,
			height    = LINE_HEIGHT,
			valign = 'center',
		})
	end

end
local MakeWin
do
	local children, c = {}, 0
	local function AddTitle(caption, height, color, fontSize, checkAllArray)
		if not Label then Label = WG.Chili.Label end
		local ctrl = Label:New{
			caption = caption,
			align = 'center',
			valign = 'center',
			width = '100%',
			height = height,
			autoObeyLineHeight = false,
			autosize = false,
			fontSize = fontSize,
			padding   = zeroes,
			textColor = color,
			----
		}
		ctrl.font.autoOutlineColor = false
		if checkAllArray then
			ctrl:AddChild(WG.Chili.Button:New{
				-- caption   = '♻',
				caption   = '⏻',
				tooltip   = 'Toggle On/Off/Original',
				x         = CHECKBOX_ALIGN == 'left'  and 0 or nil,
				right     = CHECKBOX_ALIGN == 'right' and 0 or nil,
				y         = 2,
				width     = 25,
				height    = '100%',
				padding   = {0,5,0,0},
				fontSize  = 20,
				valign     = 'center',
				height    = 20,
				OnClick = {
					function(self) -- two or three ways toggle (On=>Off=>Ori)
						if checkAllArray[1] and checkAllArray[1].ctrl then
							local on = checkAllArray[1].ctrl.checked
							local mixed  = false
							for i, obj in ipairs(checkAllArray) do
								if obj.ctrl.checked ~= on then
									mixed = true
									break
								end
							end
							if mixed or not on then -- mixed or all off => all ori if oriCheck exists and not mixed else all true, memorize ctrl.oriChecked if mixed
								for i, obj in ipairs(checkAllArray) do
									local ctrl = obj.ctrl
									local oriCheck = ctrl.oriChecked
									local bool
									if mixed or oriCheck == nil then
										bool = true
									else
										bool = oriCheck
									end
									ctrl.oriChecked = nil
									if mixed then ctrl.oriChecked = ctrl.checked end
									ctrl.checked       = bool
									ctrl.state.checked = bool
									ctrl:Invalidate()
								end
							else -- all on => all off
								for i, obj in ipairs(checkAllArray) do
									local ctrl = obj.ctrl
									ctrl.checked       = false
									ctrl.state.checked = false
									ctrl:Invalidate()
								end
							end
						end
					end
				}
			})
		end
		totalHeight = totalHeight + height

		c = c + 1
		children[c] = ctrl
	end

	local function AddLabel(obj, color)
		local caption = MakeCaption(obj, color)
		local ctrl = Label:New{
			caption = caption,
			align = 'center',
			valign = 'center',
			width = '100%',
			height = LINE_HEIGHT,
			autosize = false,
			textColor = color,
		}
		ctrl.font.autoOutlineColor = false
		if obj.date or obj.diffSize or obj.comment then
			AddChildExtras(ctrl, obj.date, obj.diffSize, obj.comment)
		end
		totalHeight = totalHeight + LINE_HEIGHT

		c = c + 1
		children[c] = ctrl
	end

	local function AddCheckbox(obj, color)
		local caption = MakeCaption(obj, color)
		local ctrl = Checkbox:New{
			caption   = caption,
			textColor = color,
			checked   = obj.validated,
			x         = 5,
			width     = '100%',
			padding   = zeroes,
			height    = LINE_HEIGHT,
			boxalign  = CHECKBOX_ALIGN,
			round     = true,
			--- user defined
			fileObj   = obj,
		}
		ctrl.font.autoOutlineColor = false
		if obj.date or obj.diffSize or obj.comment then
			AddChildExtras(ctrl, obj.date, obj.diffSize, obj.comment)
		end
		totalHeight = totalHeight + LINE_HEIGHT
		obj.ctrl = ctrl

		c = c + 1
		children[c] = ctrl
	end


	function MakeWin(i_toAdd, i_toUpdate, i_custom, i_toRemove, i_upToDate, i_otherFiles, i_backupFiles, updateNeeded)
		children, c = {}, 0
		Checkbox = WG.Chili.Checkbox
		Label = WG.Chili.Label
		totalHeight = 0
		local vsx, vsy = Spring.GetViewSizes()
		local width, height = vsx * 3/4, vsy * 3/4
		local minHeight = 350
		local x, y = vsx/2 - width/2, vsy /2 - height /2
		-- Echo("x:", x, "width:", width, "vsx:", vsx, 'vsx - width', vsx - width, 'center', vsx/2)

		local BUTTON_HEIGHT = 45
		local BOTTOM_HEIGHT = BUTTON_HEIGHT * 1.15
		local FONT_SIZE_SMALL  = 12
		local FONT_SIZE_NORMAL = 14
		local FONT_SIZE_MEDIUM = 17
		local FONT_SIZE_BIG    = 20
		local SPACE_LINE       = LINE_HEIGHT
		local SPACE_LINE_SMALL = LINE_HEIGHT * 0.5
		local MEDIUM_LINE      = LINE_HEIGHT * 1.5
		local TALL_LINE        = LINE_HEIGHT * 2


		
		if cleanInstall then
			AddTitle('--== Hel-K Clean Install  ==--', TALL_LINE, white, FONT_SIZE_BIG)
		elseif updateNeeded then
			AddTitle('--== Hel-K Ready To Update ! ==--', TALL_LINE, white, FONT_SIZE_BIG)
		else
			AddTitle('--== Hel-K Is Up To Date ! ==--', TALL_LINE, white, FONT_SIZE_BIG)
		end
		AddTitle('', SPACE_LINE, white, FONT_SIZE_SMALL)
		---- To Update
		if i_toUpdate[1] then
			AddTitle('-= '.. #i_toUpdate ..' Files To Update =-', MEDIUM_LINE, yellow, FONT_SIZE_MEDIUM, i_toUpdate)
			if (ownManifestIsLegacy or not ownManifest) and not cleanInstall then
				if ownManifestIsLegacy then
					AddTitle('WARN: legacy manifest has been found, file may have been customized by user', LINE_HEIGHT, white, FONT_SIZE_NORMAL)
				elseif not ownManifest then
					AddTitle('WARN: User doesn\'t have manifest', LINE_HEIGHT, white, FONT_SIZE_NORMAL)
				end
				AddTitle('Please verify files', LINE_HEIGHT, white, FONT_SIZE_NORMAL)
			end
			-- AddTitle('Check your existing files being modified below', LINE_HEIGHT, white, FONT_SIZE_NORMAL)
			if cleanInstall then
				AddTitle('If checked, old version files will be deleted', LINE_HEIGHT, white, FONT_SIZE_NORMAL)
			else
				AddTitle('If checked, old version files will be renamed as .backupN', LINE_HEIGHT, white, FONT_SIZE_SMALL)
			end

			for i, obj in ipairs(i_toUpdate) do
				AddCheckbox(obj, yellow)
			end
			AddTitle('', SPACE_LINE, white, FONT_SIZE_SMALL)
		end
		---- Custom
		if i_custom[1] then
			AddTitle('-= '.. #i_custom ..' Custom Files =-', MEDIUM_LINE, blue, FONT_SIZE_MEDIUM, i_custom)
			AddTitle('Files that you\'ve modified after them being updated', LINE_HEIGHT, white, FONT_SIZE_NORMAL)
			-- AddTitle('Check your existing files being modified below', LINE_HEIGHT, white, FONT_SIZE_NORMAL)
			if cleanInstall then
				AddTitle('Clean install mode, if checked, they will be replaced definitely by the original', LINE_HEIGHT, white, FONT_SIZE_NORMAL)
			else
				AddTitle('If checked, old version files will be renamed as .backupN', LINE_HEIGHT, white, FONT_SIZE_SMALL)
			end

			for i, obj in ipairs(i_custom) do
				AddCheckbox(obj, blue)
			end
			AddTitle('', SPACE_LINE, white, FONT_SIZE_SMALL)
		end
		---- To Remove
		if i_toRemove[1] then
			AddTitle('-= '.. #i_toRemove ..' Removed Files =-', MEDIUM_LINE, orange, FONT_SIZE_MEDIUM, i_toRemove)
			if cleanInstall then
				AddTitle('Old Hel-K files (if checked will be physically removed)', LINE_HEIGHT, white, FONT_SIZE_NORMAL)
			else
				AddTitle('Old Hel-K files (if checked will be renamed as .removedN)', LINE_HEIGHT, white, FONT_SIZE_SMALL)
			end
			for i, obj in ipairs(i_toRemove) do
				AddCheckbox(obj, orange)
			end
			AddTitle('', SPACE_LINE, white, FONT_SIZE_SMALL)
		end
		-- Unrecognized Files	
		if i_otherFiles[1] then
			AddTitle('-= '.. #i_otherFiles ..' Unrecognized Files =-', MEDIUM_LINE, brown, FONT_SIZE_MEDIUM, i_otherFiles)
			if not ownManifest then
				AddTitle('User doesn\'t have manifest, those files may be old Hel-k or personal user file', LINE_HEIGHT, white)
			else
				AddTitle('Those files are not written in the manifest and probably user\'s personal files', LINE_HEIGHT, white)
			end
			if cleanInstall then
				AddTitle('if checked, will be physically removed', LINE_HEIGHT, white, FONT_SIZE_SMALL)
			else
				AddTitle('if checked, will be renamed as .removedN', LINE_HEIGHT, white, FONT_SIZE_SMALL)
			end
			for i, obj in ipairs(i_otherFiles) do
				AddCheckbox(obj, brown)
			end
			AddTitle('', SPACE_LINE, white, FONT_SIZE_SMALL)
		end
		-- To Add
		if i_toAdd[1] then
			AddTitle('-= '.. #i_toAdd ..' New Files =-', MEDIUM_LINE, teal, FONT_SIZE_MEDIUM)
			for i, obj in ipairs(i_toAdd) do
				AddLabel(obj, teal)
			end
			AddTitle('', SPACE_LINE, white, FONT_SIZE_SMALL)
		end
		-- Backup Files
		if i_backupFiles[1] then
			AddTitle('-= '.. #i_backupFiles ..' Backup Files to remove =-', MEDIUM_LINE, grey, FONT_SIZE_MEDIUM, i_backupFiles)
			AddTitle('if checked, will be physically removed', LINE_HEIGHT, white, FONT_SIZE_SMALL)
			for i, obj in ipairs(i_backupFiles) do
				AddCheckbox(obj, grey)
			end
			AddTitle('', SPACE_LINE, white, FONT_SIZE_SMALL)
		end
		-- Up To Date
		if i_upToDate[1] then
			if not (i_toUpdate[1] or i_toAdd[1]) then
				AddTitle('-= All ' .. #i_upToDate .. ' files are up to date =-', MEDIUM_LINE, green, FONT_SIZE_MEDIUM)
			else
				AddTitle('-= ' .. #i_upToDate .. ' remaining files are up to date =-', MEDIUM_LINE, green, FONT_SIZE_MEDIUM)
			end
		end

		local scrollpanel = WG.Chili.ScrollPanel:New{
			x             = 5,
			y             = 15,
			right         = 5,
			bottom        = BOTTOM_HEIGHT,
			-- scrollPosY = 0,
			children      = {
				WG.Chili.StackPanel:New{
					x=1,
					y=1,
					height = totalHeight,
					right = 1,
					
					itemPadding = {1,1,1,1},
					itemMargin = {0,0,0,0},
					preserveChildrenOrder = true,
					children = children,
				},
			},
		}

		win = {
			x = x,
			y = y,
			width  = width,
			-- height = math.clamp(totalHeight + BOTTOM_HEIGHT, minHeight, height),
			height = height,
			classname = "main_window_small_tall",
			parent = WG.Chili.Screen0,
			caption = widget.GetInfo().name,
			-- dockable = true,
			-- dockableSavePositionOnly = true,
			minWidth = width,
			minHeight = minHeight,
			children = {
				scrollpanel,
				WG.Chili.Button:New{
					caption = 'Dismiss',
					OnClick = { 
						function(self)
							win:Dispose()
							win = nil
							reset()
						end
					},

					--classname = "navigation_button",
					fontSize = 20,
					x = '40%',
					bottom=4,
					width='28%',
					height=BUTTON_HEIGHT,
				},
				
				--Close button
				WG.Chili.Button:New{
					caption = '✔ Validate',
					OnClick = {
						function(self)
							for i, child in ipairs(children) do
								if child.fileObj then
									child.fileObj.validated = child.checked
								end
							end
							win:Dispose()
							win = nil
							DownloadFiles()
						end
					},

					--classname = "navigation_button",
					fontSize = 20,
					x      = '68%',
					bottom = 4,
					right  = 5,
					height=BUTTON_HEIGHT,
				},

			},
		}
		WG.Chili.Window:New(win)
		if WG.MakeMinizable then
			WG.MakeMinizable(win, false)
		end
	end
end

local function SplitPath(path)
	local parts = {}
	for part in path:gmatch("[^/]+") do parts[#parts + 1] = part:lower() end
	local name = table.remove(parts)
	return parts, name
end

local function SortPaths(a, b)
	if not not a.comment ~= not not b.comment then
		return not not a.comment
	end
	if a.dateBucket ~= b.dateBucket then
		return a.dateBucket < b.dateBucket
	end
	local da, db = a.ldirs, b.ldirs
	for i = 1, math.min(#da, #db) do
		if da[i] ~= db[i] then return da[i] < db[i] end   -- not common parent folders
	end
	if #da ~= #db then return #da < #db end               -- parent goes before children subfolder
	return a.lname < b.lname  
end

function DisplayChoice(toAdd, toUpdate, custom, toRemove, upToDate, otherFiles, backupFiles, updateNeeded)
	local i_toAdd, i_toUpdate, i_custom, i_toRemove, i_upToDate, i_otherFiles, i_backupFiles = {}, {}, {}, {}, {}, {}, {}
	for t, arr in pairs({[toAdd] = i_toAdd, [toUpdate] = i_toUpdate, [custom] = i_custom, [toRemove] = i_toRemove, [upToDate] = i_upToDate, [otherFiles] = i_otherFiles, [backupFiles] = i_backupFiles}) do
		for k, obj in pairs(t) do
			obj.dateBucket = obj.date and math.floor(obj.date / 600) or 0
			obj.ldirs, obj.lname = SplitPath(obj.subpath)
			arr[#arr+1] = obj
		end
	end
	for i, t in ipairs({i_toAdd, i_toUpdate, i_custom, i_toRemove, i_upToDate, i_otherFiles, i_backupFiles}) do
		table.sort(t, SortPaths)
	end
	
	MakeWin(i_toAdd, i_toUpdate, i_custom, i_toRemove, i_upToDate, i_otherFiles, i_backupFiles, updateNeeded)
end

------------------------------------------------------------------------------------
---- manifest security SSL
do
	local BASE = 4096    -- 2^12 (was 2^24, 16777216)
	local floor, max, tonumber, concat = math.floor, math.max, tonumber, table.concat
	local yield = coroutine.yield
	local timer
	local alltime = 0
	local yieldcount = 0
	local function YieldIfLong(rsaDone)
		local time = spDiffTimers(spGetTimer(), timer)
		if time > 0.01 then
			alltime = alltime + time
			time = 0
			yieldcount = yieldcount + 1
			yield()
			timer = spGetTimer()
		end
	end

	local function HexToLimbs(hex)               -- 3 hex digits per limb
		hex = hex:gsub('^0+', '')
		local limbs, pos = {}, #hex
		while pos > 0 do
			local from = max(1, pos - 2)
			limbs[#limbs + 1] = tonumber(hex:sub(from, pos), 16)
			pos = from - 1
		end
		return limbs
	end

	local function LimbsToHex(limbs, hexLen)
		local parts = {}
		for i = #limbs, 1, -1 do parts[#parts + 1] = ('%03x'):format(limbs[i]) end
		return (('0'):rep(hexLen) .. concat(parts)):sub(-hexLen)
	end

	local function GreaterOrEqual(a, b, k)       -- a may carry one extra limb a[k+1]
		if (a[k+1] or 0) > 0 then return true end
		for i = k, 1, -1 do
			if a[i] ~= b[i] then return a[i] > b[i] end
		end
		return true
	end

	local function Subtract(a, b, k)             -- a = a - b, in place, requires a >= b
		local borrow = 0
		for i = 1, k do
			local v = a[i] - b[i] - borrow
			if v < 0 then v = v + BASE; borrow = 1 else borrow = 0 end
			a[i] = v
		end
		a[k+1] = (a[k+1] or 0) - borrow
	end

	local function DoubleMod(x, n, k)            -- x = 2x mod n, with x < n
		local carry = 0
		for i = 1, k do
			local v = x[i] * 2 + carry
			if v >= BASE then x[i] = v - BASE; carry = 1 else x[i] = v; carry = 0 end
		end
		x[k+1] = carry
		if GreaterOrEqual(x, n, k) then Subtract(x, n, k) end
		x[k+1] = nil
		YieldIfLong()
	end

	local function NegInverse(n0)                -- -(n0^-1) mod 2^24, n0 odd (Newton iteration)
		local inv = n0
		for _ = 1, 5 do
			inv = (inv * ((2 - (n0 * inv) % BASE) % BASE)) % BASE
		end
		return (BASE - inv) % BASE
	end

	local function MontMul(a, b, n, k, n0inv)    -- a * b * 2^(-24k) mod n
		local t = {}
		for i = 1, k + 2 do t[i] = 0 end
		for i = 1, k do
			local ai, carry = a[i], 0
			for j = 1, k do
				local v = t[j] + ai * b[j] + carry
				carry = floor(v / BASE)
				t[j] = v - carry * BASE
			end
			local v = t[k+1] + carry
			t[k+2] = floor(v / BASE)
			t[k+1] = v - t[k+2] * BASE

			local m = (t[1] * n0inv) % BASE
			v = t[1] + m * n[1]
			carry = floor(v / BASE)
			for j = 2, k do
				v = t[j] + m * n[j] + carry
				carry = floor(v / BASE)
				t[j-1] = v - carry * BASE
			end
			v = t[k+1] + carry
			carry = floor(v / BASE)
			t[k] = v - carry * BASE
			t[k+1] = t[k+2] + carry
		end
		if GreaterOrEqual(t, n, k) then Subtract(t, n, k) end
		t[k+1], t[k+2] = nil, nil
		YieldIfLong()
		return t
	end

	local function RsaPublicOp(sigHex, nHex)     -- sig^65537 mod n, as a hex string of the modulus length
		local n = HexToLimbs(nHex)
		local k = #n
		local s = HexToLimbs(sigHex)
		if #s > k then return nil end
		for i = #s + 1, k do s[i] = 0 end
		if GreaterOrEqual(s, n, k) then return nil end        -- the signature must be smaller than the modulus

		local n0inv = NegInverse(n[1])
		local r2 = {1}
		for i = 2, k do r2[i] = 0 end
		for _ = 1, 2 * 12 * k do       -- 2^(2*12*k) mod n
			DoubleMod(r2, n, k)
		end 
		local sm = MontMul(s, r2, n, k, n0inv)                 -- s in Montgomery form
		local acc = sm
		for _ = 1, 16 do
			acc = MontMul(acc, acc, n, k, n0inv)
		end   -- s^(2^16)

		acc = MontMul(acc, sm, n, k, n0inv)                    -- s^(2^16 + 1) = s^65537
		local one = {1}
		for i = 2, k do one[i] = 0 end
		return LimbsToHex(MontMul(acc, one, n, k, n0inv), #nHex)
	end

	function VerifySignature(body, signatureHex)
		alltime, yieldcount = 0, 0
		timer = spGetTimer()
		local em = RsaPublicOp(signatureHex:lower(), PUBLIC_N)
		YieldIfLong()
		if not em then return false end
		local hashHex = CalculateHash(body, 1)
		local pad = #PUBLIC_N - 4 - 2 - #SHA512_PREFIX - #hashHex
		local expected = '0001' .. ('ff'):rep(pad / 2) .. '00' .. SHA512_PREFIX .. hashHex
		alltime = alltime + spDiffTimers(spGetTimer(), timer)
		if debugging then
			Echo(sig..'Time Signature Verificiation', alltime, 'nb of yields', yieldcount, 'result', em == expected)
		end
		return em == expected                    -- compare the whole encoded message, never parse it
	end
end

f.DebugWidget(widget)