--[[--
updater.lua -- "Check for updates", and the version shown in "About".

Asks GitHub for the newest release, shows its notes, and installs it if the reader
wants it. Nothing that can go wrong on an e-reader (the Wi-Fi drops, the disk is
full, the release is damaged) may cost the reader the installed plugin: a new
version is unpacked and checked beside it, and takes its place only as a whole.
--]]--

local ConfirmBox = require("ui/widget/confirmbox")
local DataStorage = require("datastorage")
local InfoMessage = require("ui/widget/infomessage")
local NetworkMgr = require("ui/network/manager")
local TextViewer = require("ui/widget/textviewer")
local Trapper = require("ui/trapper")
local UIManager = require("ui/uimanager")
local ffiUtil = require("ffi/util")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local _ = require("l10n").gettext
local T = ffiUtil.template

local REPOSITORY = "iamfoz/floating-dictionary.koplugin"
-- Attached to each release; tools/build_release.sh makes it. A release without it
-- still works: GitHub packs the files of every release itself.
local PACKAGE = "floatingdictionary.koplugin.zip"
-- Readers put their own button icons in here: icons to choose from, or one that is
-- named after its button.
local ICON_FOLDERS = { "floatingdictionary-images", "icons" }

-- Where the plugin is. If its folder is a link, the one it leads to is updated.
local plugin_dir = debug.getinfo(1, "S").source:match("^@(.+)/[^/]+$")
plugin_dir = ffiUtil.realpath(plugin_dir) or plugin_dir

local Updater = {}

-- Versions ---------------------------------------------------------------------

local function readTable(path)
	local ok, content = pcall(dofile, path)
	return ok and type(content) == "table" and content or {}
end

-- Read once: after an update, the files are newer than what is running.
local running_version = tostring(readTable(plugin_dir .. "/_meta.lua").version or "0")
local running_build = tostring(readTable(plugin_dir .. "/_build.lua").commit):match("^%x+$")
-- Installed, but not running until KOReader restarts.
local installed_version

-- "6.4.0-beta.1" becomes { 6, 4, 0 } and "beta.1".
local function splitVersion(version)
	version = version:gsub("^[vV]", ""):gsub("%+.*$", "")
	local core, pre_release = version:match("^([^-]*)%-(.*)$")
	local numbers = {}
	for number in (core or version):gmatch("%d+") do
		table.insert(numbers, tonumber(number))
	end
	return numbers, pre_release
end

-- "beta.2" comes before "beta.10", and numbers come before words.
local function isEarlierPreRelease(a, b)
	local parts_a, parts_b = {}, {}
	for part in a:lower():gmatch("[^.-]+") do
		table.insert(parts_a, tonumber(part) or part)
	end
	for part in b:lower():gmatch("[^.-]+") do
		table.insert(parts_b, tonumber(part) or part)
	end
	for i = 1, math.max(#parts_a, #parts_b) do
		local x, y = parts_a[i], parts_b[i]
		if x == nil or y == nil then
			return x == nil
		elseif x ~= y then
			if type(x) == type(y) then
				return x < y
			end
			return type(x) == "number"
		end
	end
	return false
end

local function isOlder(a, b)
	local numbers_a, pre_a = splitVersion(a)
	local numbers_b, pre_b = splitVersion(b)
	for i = 1, math.max(#numbers_a, #numbers_b) do
		local x, y = numbers_a[i] or 0, numbers_b[i] or 0
		if x ~= y then
			return x < y
		end
	end
	if pre_a and pre_b then
		return isEarlierPreRelease(pre_a, pre_b)
	end
	-- 6.4.0-beta.1 comes before 6.4.0.
	return pre_a ~= nil and pre_b == nil
end

--- For "About".
-- @return the version running now, the build it was made from (nil if unknown), the
--   address of the repository, and the version that KOReader starts next time (nil
--   if it is the same)
function Updater.getVersionInfo()
	return running_version, running_build, "https://github.com/" .. REPOSITORY, installed_version
end

-- Messages ---------------------------------------------------------------------

local function tell(...)
	UIManager:show(InfoMessage:new{ text = table.concat({ ... }, "\n\n") })
end

local function tellCheckFailed(reason)
	logger.warn("FloatingDictionary: no check for updates:", reason)
	tell(_("Could not check for updates."), reason)
end

local function tellNotInstalled(reason)
	logger.warn("FloatingDictionary: no update:", reason)
	tell(T(_("The update was not installed. Floating Dictionary %1 is still in place."), running_version), reason)
end

local function askForRestart()
	-- KOReader saves the open book first, and leaves out the button on devices that
	-- cannot restart by themselves.
	UIManager:askForRestart(T(_("Floating Dictionary updated to %1.\nRestart KOReader to finish."), installed_version))
end

-- Running ----------------------------------------------------------------------

local is_busy = false

-- Runs task, which may wait for the network while KOReader keeps reacting.
local function run(task, tellFailed)
	if is_busy then
		return
	end
	is_busy = true
	Trapper:wrap(function()
		local ok, err = xpcall(task, debug.traceback)
		is_busy = false
		if not ok then
			logger.err("FloatingDictionary: updater:", err)
			tellFailed(tostring(err):match("^[^\n]*"))
		end
	end)
end

-- Runs task in a process of its own, below a message that can be tapped away to
-- cancel it. Returns whether it was completed, and up to two results.
local function runBelowMessage(text, task)
	local message = InfoMessage:new{ text = text }
	UIManager:show(message)
	UIManager:forceRePaint()
	local completed, first, second = Trapper:dismissableRunInSubprocess(task, message)
	message.dismiss_callback = nil
	UIManager:close(message)
	return completed, first, second
end

-- Network ----------------------------------------------------------------------

-- What fetch() returns besides the HTTP status and words like "timeout".
local NO_CERTIFICATES = "no certificates"
local PROXY = "proxy"

-- The certificates of the authorities that vouch for servers. KOReader comes with them since 2026, a computer has them
-- anyway.
local CA_FILES = {
	"data/ca-bundle.crt", -- in the folder of KOReader, which it runs in
	"/etc/ssl/certs/ca-certificates.crt",
	"/etc/pki/tls/certs/ca-bundle.crt",
	"/etc/ssl/ca-bundle.pem",
	"/etc/ssl/cert.pem",
}

local function findCaFile()
	for _i, path in ipairs(CA_FILES) do
		if lfs.attributes(path, "mode") == "file" then
			return path
		end
	end
end

-- Is the certificate made out to this host? "*.example.org" stands for one more part in front of the name.
local function isIssuedTo(certificate, host)
	host = host:lower()
	local names = (certificate:extensions() or {})["2.5.29.17"] -- subjectAltName
	for _i, name in ipairs(names and names.dNSName or {}) do
		name = name:lower()
		local parent = name:match("^%*(%.[^*]+%.[^*]+)$")
		if name == host or parent and parent == host:match("^[^.]+(%..+)$") then
			return true
		end
	end
	return false
end

-- Makes the connections for a request to this host. KOReader itself did not check who answers until late in 2026: anybody
-- who runs the Wi-Fi network could have sent another plugin.
local function connector(host, ca_file)
	local socket = require("socket")
	local create = require("ssl.https").tcp{ verify = "peer", cafile = ca_file }
	return function()
		local connection = create()
		local connect = connection.connect
		function connection:connect(address, port)
			-- Older versions of KOReader leave an encrypted request to the proxy, which could answer what it likes.
			socket.try(address == host, PROXY)
			socket.try(connect(self, address, port))
			local certificate = self:getpeercertificate()
			socket.try(certificate and isIssuedTo(certificate, host), "certificate of another server")
			return 1
		end
		return connection
	end
end

-- Returns the HTTP status, or a word like "timeout".
-- makeSink: called for each request, as a redirection has an answer of its own
local function fetch(address, makeSink)
	local http = require("socket.http")
	local url = require("socket.url")
	local ca_file = findCaFile()
	if not ca_file then
		return NO_CERTIFICATES
	end
	-- LuaSocket would follow a redirection without checking the certificate.
	for _i = 1, 5 do
		local parts = url.parse(address)
		if parts.scheme ~= "https" or not parts.host then
			return "not https"
		end
		local result, code, headers = http.request{
			url = address,
			-- KOReader's own would also name the device.
			headers = { ["User-Agent"] = "KOReader-FloatingDictionary-Updater" },
			sink = makeSink(),
			redirect = false,
			create = connector(parts.host, ca_file),
		}
		if not result then
			return code
		end
		local location = headers and headers.location
		if not location or code ~= 301 and code ~= 302 and code ~= 303 and code ~= 307 and code ~= 308 then
			return code
		end
		address = url.absolute(address, location)
	end
	return "too many redirections"
end

local function fetchText(address)
	local socketutil = require("socketutil")
	socketutil:set_timeout(socketutil.LARGE_BLOCK_TIMEOUT, socketutil.LARGE_TOTAL_TIMEOUT)
	local chunks
	local code = fetch(address, function()
		chunks = {}
		return (socketutil.table_sink(chunks))
	end)
	socketutil:reset_timeout()
	return code, table.concat(chunks or {})
end

local function fetchFile(address, path)
	local socketutil = require("socketutil")
	socketutil:set_timeout(socketutil.FILE_BLOCK_TIMEOUT, socketutil.FILE_TOTAL_TIMEOUT)
	local code = fetch(address, function()
		return socketutil.file_sink(io.open(path, "wb"))
	end)
	socketutil:reset_timeout()
	return code
end

local function explainCode(code)
	if code == 403 or code == 429 then
		return _("GitHub has received too many requests from this network. Please try again in an hour.")
	elseif type(code) == "number" then
		return T(_("GitHub answered with error %1. Please try again later."), code)
	elseif code == NO_CERTIFICATES then
		return _("This version of KOReader cannot check that an update comes from GitHub. Please update KOReader, or install the new version by hand.")
	elseif code == PROXY then
		return _("This version of KOReader cannot check that an update comes from GitHub when it uses a proxy. Please switch the proxy off, or install the new version by hand.")
	elseif tostring(code):find("certificate", 1, true) then
		return _("The server could not prove that it is GitHub. Please check that the date and time of the device are right. If they are, this network cannot be trusted with an update.")
	end
	return T(_("GitHub could not be reached (%1). Please check the connection and try again."), code or "?")
end

-- Releases ---------------------------------------------------------------------

-- Release notes are written in Markdown.
local function toPlainText(markdown)
	local text = "\n" .. markdown:gsub("\r\n?", "\n") .. "\n"
	text = text:gsub("<!%-%-.-%-%->", "")
	text = text:gsub("!?%[([^%]\n]+)%]%([^)\n]+%)", "%1")
	text = text:gsub("\n[ \t]*#+[ \t]+", "\n")
	text = text:gsub("\n([ \t]*)[*+-][ \t]+", "\n%1• ")
	text = text:gsub("%*%*([^*\n]+)%*%*", "%1"):gsub("`([^`\n]+)`", "%1")
	text = text:gsub("%*([^%s*][^*\n]-[^%s*])%*", "%1"):gsub("%*([^%s*])%*", "%1")
	text = text:gsub("\n[ \t]*\n%s*\n", "\n\n")
	return text:match("^%s*(.-)%s*$")
end

-- Reads GitHub's description of a release. Returns nil if it is something else,
-- like the login page of a hotel.
local function readRelease(body)
	local JSON = require("json")
	local ok, data = pcall(JSON.decode, body, JSON.decode.simple)
	if not ok or type(data) ~= "table" or type(data.tag_name) ~= "string" then
		return nil
	end
	local package
	for _i, asset in ipairs(type(data.assets) == "table" and data.assets or {}) do
		local name = tostring(asset.name)
		if name == PACKAGE then
			package = asset
			break
		elseif name:lower():match("%.zip$") then
			package = package or asset
		end
	end
	package = package or { browser_download_url = data.zipball_url }
	return {
		version = data.tag_name:gsub("^[vV]", ""),
		notes = type(data.body) == "string" and toPlainText(data.body) or "",
		url = tostring(package.browser_download_url),
		size = tonumber(package.size),
		sha256 = tostring(package.digest):match("^sha256:(%x+)$"),
	}
end

-- Installing -------------------------------------------------------------------

-- Unlike KOReader's purgeDir(), this never deletes what a link leads to.
local function remove(path)
	if lfs.symlinkattributes(path, "mode") == "directory" then
		for name in lfs.dir(path) do
			if name ~= "." and name ~= ".." then
				remove(path .. "/" .. name)
			end
		end
	end
	os.remove(path)
end

local function readFile(path)
	local file = io.open(path, "rb")
	local content = file and file:read("*a")
	if file then
		file:close()
	end
	return content or ""
end

-- Is this the whole zip file? One that breaks off would be unpacked as far as it
-- goes, without any complaint.
local function isComplete(path, release)
	local content = readFile(path)
	if release.size and #content ~= release.size then
		return false
	end
	-- The end of the table of contents, after which only a comment may follow.
	if not content:sub(-65557):find("PK\5\6", 1, true) then
		return false
	end
	return not release.sha256 or require("ffi/sha2").sha256(content) == release.sha256:lower()
end

-- Unpacks the plugin from the zip file into an empty folder. Returns the paths of
-- its files, or nil and what is wrong.
local function unpackPlugin(zip_path, folder)
	local damaged = _("The download is damaged. Please try again.")
	local no_plugin = _("This release does not contain a working Floating Dictionary.")
	local archive = require("ffi/archiver").Reader:new()
	if not archive:open(zip_path) then
		return nil, damaged
	end

	-- The plugin is where its main.lua is, whatever the folder is called.
	local root
	local entries = {}
	for entry in archive:iterate() do
		local path = entry.path
		if path:sub(1, 1) == "/" or ("/" .. path .. "/"):find("/../", 1, true) then
			archive:close()
			return nil, no_plugin
		end
		-- Zip files made on a Mac also hold notes of the Finder.
		if not path:find("^__MACOSX/") and not path:find("%.DS_Store$") then
			table.insert(entries, { path = path, mode = entry.mode, size = tonumber(entry.size) })
			local main_folder = path == "main.lua" and "" or path:match("^(.*/)main%.lua$")
			if main_folder and (not root or #main_folder < #root) then
				root = main_folder
			end
		end
	end
	if archive.err or not root then
		local reason = archive.err and damaged or no_plugin
		archive:close()
		return nil, reason
	end

	local files, reason = {}, nil
	for _i, entry in ipairs(entries) do
		if entry.path:sub(1, #root) == root and entry.mode ~= "directory" then
			local path = folder .. "/" .. entry.path:sub(#root + 1)
			if entry.mode ~= "file" then -- a link could lead anywhere
				reason = no_plugin
				break
			end
			if not archive:extractToPath(entry.path, path) or lfs.attributes(path, "size") ~= entry.size then
				reason = T(_("The new version could not be written (%1)."), archive.err or path)
				break
			end
			table.insert(files, path)
		end
	end
	archive:close()
	if reason then
		return nil, reason
	end

	for _i, path in ipairs(files) do
		if path:find("%.lua$") and not loadfile(path) then
			return nil, no_plugin
		end
	end
	if not readFile(folder .. "/main.lua"):find("name%s*=%s*[\"']floatingdictionary[\"']") then
		return nil, no_plugin
	end
	return files
end

-- Replaces the installed plugin by the one in the zip file. Returns its version, or
-- nil and what went wrong: then the installed plugin is as it was.
local function install(zip_path, work_folder)
	local new, old = work_folder .. "/new", work_folder .. "/old"
	if not lfs.mkdir(new) then
		return nil, _("The folder of the plugin cannot be written to.")
	end
	local files, reason = unpackPlugin(zip_path, new)
	if not files then
		return nil, reason
	end
	-- Read, not run: nothing of a new version runs before KOReader restarts.
	local version = readFile(new .. "/_meta.lua"):match("version%s*=%s*[\"']([^\"'\n]+)[\"']") or "?"
	if not isOlder(running_version, version) then
		return nil, T(_("The files of this release are those of version %1."), version)
	end

	-- The icons stay as they are: any of them can be the reader's own, also one that
	-- has the name of ours.
	for _i, folder in ipairs(ICON_FOLDERS) do
		local icons, new_icons = plugin_dir .. "/" .. folder, new .. "/" .. folder
		if lfs.attributes(icons, "mode") == "directory" then
			lfs.mkdir(new_icons)
			for name in lfs.dir(icons) do
				local from, to = icons .. "/" .. name, new_icons .. "/" .. name
				if lfs.attributes(from, "mode") == "file" then
					local err = ffiUtil.copyFile(from, to)
					if err or lfs.attributes(to, "size") ~= lfs.attributes(from, "size") then
						return nil, T(_("The new version could not be written (%1)."), err or to)
					end
					table.insert(files, to)
				end
			end
		end
	end

	-- If the battery dies right afterwards, no file may turn out empty.
	for _i, path in ipairs(files) do
		local file = io.open(path, "rb")
		ffiUtil.fsyncOpenedFile(file)
		file:close()
	end

	local ok, err = os.rename(plugin_dir, old)
	if ok then
		ok, err = os.rename(new, plugin_dir)
		if not ok then
			os.rename(old, plugin_dir)
		end
	end
	if not ok then
		return nil, err
	end
	ffiUtil.fsyncDirectory(plugin_dir .. "/..")
	return version
end

-- What stands in the way of any update, to be told before the download.
local function getObstacle()
	if not pcall(require, "ffi/archiver") then -- v2025.04 and older
		return _("This version of KOReader cannot unpack updates. Please update KOReader, or install the new version by hand.")
	end
	if lfs.attributes(plugin_dir .. "/.git") then
		return _("The folder of the plugin is a Git checkout. Please update it by hand.")
	end
end

-- Downloads the release and installs it.
local function update(release)
	local obstacle = getObstacle()
	if obstacle then
		return tellNotInstalled(obstacle)
	end
	if not release.url:match("^https://") then
		return tellNotInstalled(_("The download address is not secure (https)."))
	end
	-- Beside the plugin, so that renaming is all it takes in the end. KOReader does
	-- not look for plugins in a folder with this ending.
	local work_folder = plugin_dir .. ".update"
	remove(work_folder) -- left behind if KOReader was stopped during an update
	if not lfs.mkdir(work_folder) then
		return tellNotInstalled(_("The folder of the plugin cannot be written to."))
	end

	local zip_path = work_folder .. "/" .. PACKAGE
	local completed, code = runBelowMessage(T(_("Downloading Floating Dictionary %1…"), release.version), function()
		return fetchFile(release.url, zip_path)
	end)
	if not completed then
		remove(work_folder)
		return tell(_("Update cancelled."))
	end

	local ok, version, reason
	if code ~= 200 then
		reason = explainCode(code)
	elseif not isComplete(zip_path, release) then
		reason = _("The download is damaged. Please try again.")
	else
		-- Not in a process of its own: this may not be stopped half-way.
		local message = InfoMessage:new{ text = _("Installing…"), dismissable = false }
		UIManager:show(message)
		UIManager:forceRePaint()
		ok, version, reason = pcall(install, zip_path, work_folder)
		if not ok then
			version, reason = nil, version
		end
		UIManager:close(message)
	end
	remove(work_folder)
	if not version then
		return tellNotInstalled(tostring(reason))
	end
	logger.info("FloatingDictionary: updated from", running_version, "to", version)
	installed_version = version
	askForRestart()
end

-- Checking ---------------------------------------------------------------------

local function offer(release)
	local title = T(_("Floating Dictionary %1 is available (you have %2)."), release.version, running_version)
	local function updateNow()
		run(function()
			update(release)
		end, tellNotInstalled)
	end
	if release.notes == "" then
		UIManager:show(ConfirmBox:new{
			text = title,
			ok_text = _("Update now"),
			ok_callback = updateNow,
		})
		return
	end
	local viewer
	viewer = TextViewer:new{
		title = title,
		title_multilines = true,
		text = release.notes,
		buttons_table = {
			{
				{
					text = _("Cancel"),
					callback = function()
						UIManager:close(viewer)
					end,
				},
				{
					text = _("Update now"),
					is_enter_default = true,
					callback = function()
						UIManager:close(viewer)
						updateNow()
					end,
				},
			},
		},
	}
	UIManager:show(viewer)
end

local function check()
	local url = "https://api.github.com/repos/" .. REPOSITORY .. "/releases/latest"
	local completed, code, body = runBelowMessage(_("Checking for updates…"), function()
		return fetchText(url)
	end)
	if not completed then
		return tell(_("Update check cancelled."))
	elseif code == 404 then
		return tell(_("No version has been published yet."))
	elseif code ~= 200 then
		return tellCheckFailed(explainCode(code))
	end
	local release = readRelease(body)
	if not release then
		return tellCheckFailed(_("The answer did not come from GitHub. If this Wi-Fi network has a login page, please log in first."))
	elseif isOlder(running_version, release.version) then
		offer(release)
	else
		tell(T(_("Floating Dictionary is up to date (%1)."), running_version))
	end
end

--- For the menu.
function Updater.checkForUpdates()
	if installed_version then
		return askForRestart()
	end
	-- What version 6.2.4 and older left in the settings folder.
	for _i, name in ipairs{ "update_cache.json", "update_cache_beta.json", "update.zip" } do
		os.remove(DataStorage:getSettingsDir() .. "/floatingdictionary_" .. name)
	end
	NetworkMgr:runWhenOnline(function()
		run(check, tellCheckFailed)
	end)
end

return Updater
