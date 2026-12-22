-- A GitHub made up for the scenarios about updates: it answers KOReader's requests from memory.
--     local github = t:load("releases")
local bit = require("bit")
local lfs = require("libs/libkoreader-lfs")

local OUT = os.getenv("FD_OUT")
local LOG = OUT .. "/requests.txt" -- a file, because requests are sent from other processes

local Releases = { TOP = "floatingdictionary.koplugin/" }

local function read(path)
    local file = io.open(path, "rb")
    local content = file and file:read("*a")
    if file then
        file:close()
    end
    return content
end

local function write(path, content, mode)
    local file = assert(io.open(path, mode or "wb"))
    file:write(content)
    file:close()
end
Releases.read, Releases.write = read, write

-- All files of a folder: { ["l10n/es.po"] = content }.
function Releases.files(folder, below, list)
    list = list or {}
    for name in lfs.dir(folder) do
        if name ~= "." and name ~= ".." then
            local path, key = folder .. "/" .. name, (below or "") .. name
            if lfs.symlinkattributes(path, "mode") == "directory" then
                Releases.files(path, key .. "/", list)
            else
                list[key] = read(path)
            end
        end
    end
    return list
end

-- The same plugin as another version. Every program file is marked, so that it shows where it is from.
function Releases.newer(files, version)
    local newer = {}
    for name, content in pairs(files) do
        if name == "_meta.lua" then
            content = content:gsub('version = "[^"]*"', 'version = "' .. version .. '"')
        elseif name:find("%.lua$") then
            content = content .. "\n-- " .. version .. "\n"
        end
        newer[name] = content
    end
    return newer
end

-- A zip file of files, all below the folder top. extra: more entries, { path, content, is_link }; the
-- content of a link is where it leads.
function Releases.pack(files, top, extra)
    local entries = {}
    for name, content in pairs(files) do
        table.insert(entries, { (top or Releases.TOP) .. name, content })
    end
    table.sort(entries, function(a, b)
        return a[1] < b[1]
    end)
    for _, entry in ipairs(extra or {}) do
        table.insert(entries, entry)
    end

    local function le16(n)
        return string.char(n % 256, math.floor(n / 256) % 256)
    end
    local function le32(n)
        n = n % 4294967296
        return le16(n % 65536) .. le16(math.floor(n / 65536))
    end
    local crc_table = {}
    for i = 0, 255 do
        local c = i
        for _ = 1, 8 do
            c = bit.bxor(bit.rshift(c, 1), bit.band(0xEDB88320, -bit.band(c, 1)))
        end
        crc_table[i] = c
    end
    local function crc32(content)
        local c = -1
        for i = 1, #content do
            c = bit.bxor(bit.rshift(c, 8), crc_table[bit.band(bit.bxor(c, content:byte(i)), 255)])
        end
        return bit.bnot(c)
    end

    local body, contents, offset = {}, {}, 0
    for _, entry in ipairs(entries) do
        local path, content = entry[1], entry[2]
        local header = "\20\0\0\8\0\0\0\0\33\0" .. le32(crc32(content)) .. le32(#content) .. le32(#content)
            .. le16(#path) .. "\0\0"
        table.insert(body, "PK\3\4" .. header .. path .. content)
        table.insert(contents, "PK\1\2\20\3" .. header .. "\0\0\0\0\0\0"
            .. le32((entry[3] and 0xA1FF or 0x81A4) * 65536) .. le32(offset) .. path)
        offset = offset + #body[#body]
    end
    contents = table.concat(contents)
    return table.concat(body) .. contents .. "PK\5\6\0\0\0\0" .. le16(#entries) .. le16(#entries)
        .. le32(#contents) .. le32(offset) .. "\0\0", offset
end

function Releases.count_requests()
    local count = 0
    for _ in (read(LOG) or ""):gmatch("\n") do
        count = count + 1
    end
    return count
end

-- Publishes a release, or changes it: the table is read again for each request.
--   version, notes  notes = false: published without a description
--   zip             content of the attached file; asset, size, digest describe it
--   source_zip      what GitHub packs itself; without a zip, nothing is attached
--   answer          { code, body } instead of the description; a word as the code is a network problem
--   delay           seconds until the answer comes
function Releases.serve(release)
    local JSON = require("json")
    local function describe()
        local base = "https://github.com/iamfoz/floating-dictionary.koplugin/"
        local tag = "v" .. (release.version or "9.9.9")
        local name = release.asset or "floatingdictionary.koplugin.zip"
        return JSON.encode{
            tag_name = tag,
            html_url = base .. "releases/tag/" .. tag,
            zipball_url = "https://api.github.com/repos/iamfoz/floating-dictionary.koplugin/zipball/" .. tag,
            body = release.notes == false and JSON.util.null or release.notes or "- Something new.",
            assets = release.zip and { {
                name = name,
                size = release.size or #release.zip,
                digest = release.digest,
                browser_download_url = base .. "releases/download/" .. tag .. "/" .. name,
            } } or JSON.util.InitArray({}),
        }
    end

    require("socket.http").request = function(request)
        write(LOG, request.url .. "\n", "ab")
        if release.delay then
            require("ffi/util").sleep(release.delay)
        end
        local code, body = 200, nil
        if request.url:find("/releases/latest$") then
            if release.answer then
                code, body = release.answer[1], release.answer[2]
            else
                body = describe()
            end
        elseif request.url:find("/zipball/") then
            body = release.source_zip
        elseif request.url:find("/releases/download/") then
            body = release.zip
        end
        if type(code) == "string" then
            return nil, code
        end
        for i = 1, #(body or ""), 8192 do
            local ok, err = request.sink(body:sub(i, i + 8191))
            if not ok then
                return nil, err
            end
        end
        request.sink(nil)
        return 1, body and code or 404, {}, "HTTP/1.1 " .. code
    end

    local NetworkMgr = require("ui/network/manager")
    for _, name in ipairs{ "isOnline", "isConnected", "isWifiOn" } do
        NetworkMgr[name] = function()
            return true
        end
    end
    return release
end

return Releases
