--[[--
FastDict: multi-dictionary lookup orchestration.

Scans dictionary directories for .ifo files, opens them with stardict.lua,
and answers batched lookups with the same dictionary filtering and ordering
semantics as KOReader's sdcv invocation (-u bookname options).

Pure LuaJIT; no unconditional KOReader dependencies.

From FastDict by asxelot, https://github.com/asxelot/fastdict.koplugin, and changed for Floating Dictionary in 2026.
GNU General Public License, version 3: see LICENSES/GPL-3.0.txt.
]]

local stardict = require("stardict")

local ok_lfs, lfs = pcall(require, "libs/libkoreader-lfs")
if not ok_lfs then
    ok_lfs, lfs = pcall(require, "lfs")
end

local M = {
    similar_forms = stardict.similar_forms,
}

local Engine = {}
Engine.__index = Engine

function M.new(opts)
    return setmetatable({
        dict_dirs = assert(opts.dict_dirs),
        cache_dir = opts.cache_dir or "/tmp",
        dicts = nil,
    }, Engine)
end

local function find_ifos(dir, out)
    if ok_lfs then
        if lfs.attributes(dir, "mode") ~= "directory" then return end
        local ok, iterate, handle = pcall(lfs.dir, dir)
        if not ok then return end -- a folder that may not be read
        for name in iterate, handle do
            -- KOReader's sdcv leaves out hidden files and the pictures and
            -- sounds of a dictionary, too.
            if name ~= "res" and not name:match("^%.") then
                local path = dir .. "/" .. name
                local m = lfs.attributes(path, "mode")
                if m == "directory" then
                    find_ifos(path, out)
                elseif m == "file" and name:match("%.ifo$") then
                    out[#out + 1] = path
                end
            end
        end
    else
        -- desktop test fallback without lfs. %q is Lua quoting (adequate
        -- here for test-only use); -not -path '*/.*' also excludes a root
        -- dir that itself lives under a dot-directory.
        local p = io.popen(string.format(
            "find %q -name '*.ifo' -not -path '*/.*' -not -path '*/res/*' 2>/dev/null", dir))
        if p then
            for line in p:lines() do out[#out + 1] = line end
            p:close()
        end
    end
end

-- sdcv does not load a dictionary without a name, and neither do we. The name can also go while KOReader runs, when the
-- files of a dictionary are replaced.
local function has_name(d)
    return d.bookname ~= nil and d.bookname ~= ""
end

--- Forgets the dictionaries. The next look-up reads the folders anew.
function Engine:reset()
    for _, d in ipairs(self.dicts or {}) do
        d:close()
    end
    self.dicts = nil
end

function Engine:load()
    self:reset()
    self.dicts = {}
    self.by_name = {} -- lists: two dictionaries can have the same name
    self.unknown_names = {}
    for folder, dir in ipairs(self.dict_dirs) do
        local ifos = {}
        find_ifos(dir, ifos)
        -- sdcv uses readdir order; sorted order is a deliberate deterministic
        -- choice (only observable when no dict_names filter is passed).
        table.sort(ifos)
        for _, ifo in ipairs(ifos) do
            local d = stardict.open(ifo, self.cache_dir)
            if d and has_name(d) then
                d.folder = folder
                self.dicts[#self.dicts + 1] = d
                self.by_name[d.bookname] = self.by_name[d.bookname] or {}
                table.insert(self.by_name[d.bookname], d)
            end
        end
    end
end

-- The dictionaries to ask, in order: like KOReader, first all of those in the first folder, then those in the one for
-- dictionaries with many words but poor definitions. A name that is not known yet belongs to a
-- dictionary that was installed after the folders were read.
function Engine:_ordered_dicts(dict_names)
    if not self.dicts then
        self:load()
    end
    if not dict_names or #dict_names == 0 then
        return self.dicts
    end
    for _, name in ipairs(dict_names) do
        if not self.by_name[name] and not self.unknown_names[name] then
            self:load()
            for _, unknown in ipairs(dict_names) do
                self.unknown_names[unknown] = not self.by_name[unknown] or nil
            end
            break
        end
    end
    local order = {}
    for folder = 1, #self.dict_dirs do
        local seen = {}
        for _, name in ipairs(dict_names) do
            for _, d in ipairs(not seen[name] and self.by_name[name] or {}) do
                if d.folder == folder then
                    order[#order + 1] = d
                end
            end
            seen[name] = true
        end
    end
    return order
end

--- The names of these dictionaries in the order in which they answer.
function Engine:order_names(dict_names)
    local names = {}
    for i, d in ipairs(self:_ordered_dicts(dict_names)) do
        names[i] = d.bookname
    end
    return names
end

-- Words sdcv would route to regex/fuzzy/data lookup instead of simple lookup
-- (analyze_query): leading '/' or '|', any '*', '?' or '\'.
function M.is_special_query(word)
    return word:sub(1, 1) == "/" or word:sub(1, 1) == "|"
        or word:find("[*?\\]") ~= nil
end

--- Batched lookup.
-- @param words array of query strings
-- @param dict_names optional array of booknames (KOReader's enabled dicts, in
--   priority order); nil or empty = all dictionaries, like sdcv without -u.
-- @param similar whether a dictionary without the word is asked for its other
--   forms ("rivers" finds "river"), like sdcv without --exact-search. Words that
--   only look alike are never searched here.
-- @return results[i] = array of {dict, word, definition} for words[i], and an
--   array with the names of the dictionaries that only sdcv can read; or nil,
--   reason when sdcv has to answer the whole call.
function Engine:lookup_words(words, dict_names, similar)
    for _, w in ipairs(words) do
        if M.is_special_query(w) then
            return nil, "special query syntax: " .. w
        end
    end
    local order = self:_ordered_dicts(dict_names)
    if #self.dicts == 0 then
        return nil, "no dictionaries found"
    end

    local all = {}
    for wi, word in ipairs(words) do
        local per, forms = {}, nil
        local similar_forms = similar and function()
            forms = forms or stardict.similar_forms(word)
            return forms
        end
        for _, d in ipairs(order) do
            for _, r in ipairs(d.supported and self:_lookup(d, word, similar_forms) or {}) do
                per[#per + 1] = { dict = d.bookname, word = r.word, definition = r.definition }
            end
        end
        all[wi] = per
    end

    local unread, seen = {}, {}
    for _, d in ipairs(order) do
        if not d.supported and has_name(d) and not seen[d.bookname] then
            seen[d.bookname] = true
            unread[#unread + 1] = d.bookname
        end
    end
    return all, unread
end

function Engine:_lookup(d, word, similar_forms)
    local ok, entries = pcall(d.lookup, d, word, similar_forms)
    if not ok then
        -- Perhaps only our own index file is damaged.
        d:drop_index()
        ok, entries = pcall(d.lookup, d, word, similar_forms)
    end
    if not ok then
        d.supported, d.unsupported_reason = false, "lookup error: " .. tostring(entries)
        d:close()
        return nil
    end
    return entries
end

--- Build (or load) sidecar caches for every supported dictionary. One for
-- which that is not possible is left to sdcv from then on.
-- @return array with the names of the dictionaries that only sdcv can read
function Engine:build_all()
    if not self.dicts then
        self:load()
    end
    local unread = {}
    for _, d in ipairs(self.dicts) do
        if d.supported then
            local ok, done, err = pcall(d.ensure_index, d)
            if not (ok and done) then
                d.supported, d.unsupported_reason = false, "no index: " .. tostring(ok and err or done)
                d:close()
            end
        end
        if not d.supported and has_name(d) then
            unread[#unread + 1] = d.bookname
        end
    end
    return unread
end

--- Delete sidecar caches and rebuild from scratch, re-scanning dictionaries
-- (this also gives those that failed another chance).
function Engine:rebuild_all()
    self:load()
    for _, d in ipairs(self.dicts) do
        d:drop_index()
    end
    return self:build_all()
end

function Engine:status()
    if not self.dicts then
        self:load()
    end
    local st = {}
    for _, d in ipairs(self.dicts) do
        st[#st + 1] = {
            bookname = d.bookname or d.ifo_path,
            supported = d.supported,
            ready = d.ready or false,
            reason = d.unsupported_reason,
        }
    end
    return st
end

return M
