-- From FastDict by asxelot, https://github.com/asxelot/fastdict.koplugin, and changed for Floating Dictionary in 2026.
-- GNU General Public License, version 3: see LICENSES/GPL-3.0.txt.
local engine_mod = require("engine")

local function new_engine()
    -- both fixture dicts in one "data dir" tree: pass the parent so the
    -- recursive .ifo scan finds dz/ and plain/
    return engine_mod.new{ dict_dirs = { T.fixture_dir }, cache_dir = "/tmp" }
end

local function u32(n)
    return string.char(math.floor(n / 16777216) % 256, math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256)
end

local function write_file(path, content)
    local f = assert(io.open(path, "wb"))
    f:write(content)
    f:close()
end

-- Writes a small dictionary: entries is a sorted list of { word, data }.
local function write_dict(base, name, entries, sequence)
    local idx, dict = {}, ""
    for _, entry in ipairs(entries) do
        idx[#idx + 1] = entry[1] .. "\0" .. u32(#dict) .. u32(#entry[2])
        dict = dict .. entry[2]
    end
    idx = table.concat(idx)
    write_file(base .. ".idx", idx)
    write_file(base .. ".dict", dict)
    write_file(base .. ".ifo", "StarDict's dict ifo file\nversion=2.4.2\nbookname=" .. name
        .. "\nwordcount=" .. #entries .. "\nidxfilesize=" .. #idx
        .. (sequence and "\nsametypesequence=" .. sequence or "") .. "\n")
end

-- Calls fn with a new, empty folder.
local function with_dir(fn)
    local dir = os.tmpname()
    os.remove(dir)
    assert(os.execute(string.format("mkdir -p %q", dir)))
    local ok, err = pcall(fn, dir, engine_mod.new{ dict_dirs = { dir }, cache_dir = dir })
    os.execute(string.format("rm -r %q", dir))
    if not ok then error(err, 0) end
end

-- "dictionary: word" of every answer to one word
local function found(e, word, names, similar)
    local out = {}
    for _, r in ipairs(assert(e:lookup_words({ word }, names, similar))[1]) do
        out[#out + 1] = r.dict .. ": " .. r.word
    end
    return table.concat(out, ", ")
end

T.add("engine: lookup across dicts with per-word result arrays", function()
    local e = new_engine()
    local res, err = e:lookup_words({ "apples", "cat", "nosuch" })
    assert(res, err)
    T.eq(#res, 3, "one result array per input word")
    T.eq(#res[1], 1)
    T.eq(res[1][1].dict, "Fixture fixture h")
    T.eq(res[1][1].word, "apple")
    T.eq(#res[2], 1)
    T.eq(res[2][1].dict, "Fixture fixture x")
    T.eq(#res[3], 0)
end)

T.add("engine: dict_names filters and orders dictionaries", function()
    local e = new_engine()
    -- only the x dict enabled: 'apples' must find nothing
    local res = assert(e:lookup_words({ "apples", "cat" }, { "Fixture fixture x" }))
    T.eq(#res[1], 0)
    T.eq(#res[2], 1)
    -- unknown names are skipped like sdcv skips unknown -u values
    local res2 = assert(e:lookup_words({ "cat" }, { "No Such Dict", "Fixture fixture x" }))
    T.eq(#res2[1], 1)
    -- empty dict_names behaves like nil (sdcv without -u uses all dicts)
    local res3 = assert(e:lookup_words({ "cat" }, {}))
    T.eq(#res3[1], 1)
end)

T.add("engine: special query characters defer to sdcv", function()
    local e = new_engine()
    local res, reason = e:lookup_words({ "ca*t" })
    T.eq(res, nil, "glob chars are sdcv regex territory")
    assert(reason, "must give a reason")
    T.eq(e:lookup_words({ "/fuzzy" }), nil)
    T.eq(e:lookup_words({ "|data" }), nil)
    -- a backslash is also special in sdcv's analyze_query
    T.eq(e:lookup_words({ "back\\slash" }), nil)
end)

T.add("engine: a dictionary that fails is left to sdcv, the others still answer", function()
    local e = new_engine()
    assert(e:lookup_words({ "cat" })) -- loads dicts
    local victim = e.by_name["Fixture fixture h"][1]
    local calls = 0
    victim.lookup = function()
        calls = calls + 1
        error("simulated corruption")
    end
    for _ = 1, 2 do
        local res, unread = e:lookup_words({ "cat" })
        T.eq(#res[1], 1)
        T.eq(table.concat(unread, ","), "Fixture fixture h")
    end
    T.eq(calls, 2, "tried again once with a new index, and then no more")
    assert(victim.unsupported_reason:match("simulated corruption"), victim.unsupported_reason)
    -- a call that does not involve it needs no sdcv
    local _, unread = e:lookup_words({ "cat" }, { "Fixture fixture x" })
    T.eq(#unread, 0)
end)

T.add("engine: other forms of a word, for each dictionary by itself", function()
    with_dir(function(dir, e)
        write_dict(dir .. "/a", "A", { { "rivers", "plural" } }, "m")
        write_dict(dir .. "/b", "B", { { "river", "singular" } }, "m")
        T.eq(found(e, "Rivers", nil, true), "A: rivers, B: river")
        T.eq(found(e, "Rivers", nil, false), "")
        T.eq(found(e, "ripe", nil, true), "", "no words that only look alike")
    end)
end)

T.add("engine: a format only sdcv reads does not hold up the others", function()
    with_dir(function(dir, e)
        write_dict(dir .. "/a", "WordNet", { { "river", "<xml/>" } }, "n")
        write_dict(dir .. "/b", "Plain", { { "river", "water" } }, "m")
        local res, unread = e:lookup_words({ "river" }, { "WordNet", "Plain" })
        T.eq(#res[1], 1)
        T.eq(table.concat(unread, ","), "WordNet")
    end)
end)

T.add("engine: entries made of several fields", function()
    with_dir(function(dir, e)
        write_dict(dir .. "/tm", "tm", { { "a", "eɪ\0first letter" }, { "b", "\0second" } }, "tm")
        write_dict(dir .. "/wm", "Wm", { { "a", u32(3) .. "\1\2\3first letter" } }, "Wm")
        write_dict(dir .. "/none", "none", { { "a", "teɪ\0mfirst\0W" .. u32(2) .. "\0\0h<b>letter</b>\0" } })
        local function definition(word, name)
            local results, unread = e:lookup_words({ word }, { name })
            T.eq(#unread, 0)
            return results[1][1].definition
        end
        T.eq(definition("a", "tm"), "\n[eɪ]\nfirst letter")
        T.eq(definition("b", "tm"), "\nsecond")
        T.eq(definition("a", "Wm"), "\nfirst letter")
        T.eq(definition("a", "none"), "\n[eɪ]\nfirst\n<b>letter</b>")
    end)
end)

T.add("engine: two dictionaries with one name both answer", function()
    with_dir(function(dir, e)
        write_dict(dir .. "/a", "Same", { { "river", "one" } }, "m")
        write_dict(dir .. "/b", "Same", { { "river", "two" }, { "tree", "three" } }, "m")
        T.eq(found(e, "river", { "Same" }), "Same: river, Same: river")
        T.eq(found(e, "tree", { "Same" }), "Same: tree")
    end)
end)

T.add("engine: dictionaries installed or replaced later are noticed", function()
    with_dir(function(dir, e)
        write_dict(dir .. "/a", "A", { { "river", "old" } }, "m")
        T.eq(found(e, "river", { "A", "B" }), "A: river")
        write_dict(dir .. "/b", "B", { { "river", "new" } }, "m")
        T.eq(found(e, "river", { "A", "B" }), "A: river", "a name that was missing is not looked for each time")
        T.eq(found(e, "river", { "A", "B", "C" }), "A: river, B: river")
        write_dict(dir .. "/a", "A", { { "brook", "a small river" }, { "river", "a big brook" } }, "m")
        T.eq(found(e, "brook", { "A" }), "A: brook")
    end)
end)

T.add("engine: a damaged index file is built anew", function()
    with_dir(function(dir)
        local entries = {}
        for i = 1, 50 do entries[i] = { string.format("word%02d", i), "definition " .. i } end
        write_dict(dir .. "/a", "A", entries, "m")
        local function start() return engine_mod.new{ dict_dirs = { dir }, cache_dir = dir } end
        T.eq(found(start(), "word30"), "A: word30")
        local f = assert(io.open(dir .. "/a.fdx", "rb"))
        local index = f:read("*a")
        f:close()
        write_file(dir .. "/a.fdx", index:sub(1, 40) .. ("\0"):rep(#index - 40))
        T.eq(found(start(), "word30"), "A: word30")
        f = assert(io.open(dir .. "/a.fdx", "rb"))
        T.eq(f:read("*a"), index)
        f:close()
    end)
end)

T.add("engine: pictures and sounds are not searched for dictionaries", function()
    with_dir(function(dir, e)
        assert(os.execute(string.format("mkdir -p %q", dir .. "/res")))
        write_dict(dir .. "/a", "A", { { "river", "water" } }, "m")
        write_dict(dir .. "/res/b", "B", { { "river", "water" } }, "m")
        T.eq(found(e, "river"), "A: river")
    end)
end)

T.add("engine: build_all and status", function()
    local e = new_engine()
    T.eq(#e:build_all(), 0)
    local st = e:status()
    T.eq(#st, 2)
    for _, s in ipairs(st) do
        T.eq(s.supported, true)
        T.eq(s.ready, true)
    end
end)

T.add("engine: rebuild_all gives a dictionary that failed another chance", function()
    local e = new_engine()
    assert(e:lookup_words({ "cat" })) -- loads dicts
    local victim = e.by_name["Fixture fixture h"][1]
    local cache_file = victim:cache_path()
    victim.lookup = function() error("transient failure") end
    T.eq(found(e, "apples"), "")
    T.eq(victim.supported, false)
    assert(e:rebuild_all())
    T.eq(found(e, "apples"), "Fixture fixture h: apple")
    local f = io.open(cache_file, "rb")
    assert(f, "sidecar cache rebuilt")
    f:close()
end)

T.add("engine: build_all goes on after a dictionary that cannot be indexed", function()
    with_dir(function(dir, e)
        write_dict(dir .. "/a", "Whole", { { "river", "water" } }, "m")
        write_dict(dir .. "/b", "Damaged", { { "river", "water" } }, "m")
        write_file(dir .. "/b.idx", "river") -- cut off
        write_dict(dir .. "/c", "Whole as well", { { "river", "water" } }, "m")
        T.eq(table.concat(e:build_all(), ", "), "Damaged")
        for _, s in ipairs(e:status()) do
            T.eq(s.supported, s.bookname ~= "Damaged", s.bookname)
            T.eq(s.ready, s.bookname ~= "Damaged", s.bookname)
        end
        write_dict(dir .. "/b", "Damaged", { { "river", "water" } }, "m")
        T.eq(#e:rebuild_all(), 0, "repaired since")
    end)
end)

T.add("engine: a dictionary that loses its name while it is in use is left out, as sdcv does", function()
    with_dir(function(dir, e)
        write_dict(dir .. "/a", "Whole", { { "river", "water" } }, "m")
        write_dict(dir .. "/b", "Second", { { "river", "water" } }, "m")
        T.eq(found(e, "river"), "Whole: river, Second: river")
        write_file(dir .. "/b.ifo", "StarDict's dict ifo file\nversion=2.4.2\nwordcount=1\nidxfilesize=14\nsametypesequence=m\n# replaced")
        T.eq(found(e, "river"), "Whole: river")
        local _, unread = e:lookup_words({ "river" })
        T.eq(#unread, 0, "there is no name to give to sdcv")
        T.eq(#e:build_all(), 0)
    end)
end)

T.add("engine: empty dict dir defers to sdcv", function()
    local tmp = os.tmpname()
    os.remove(tmp)
    os.execute(string.format("mkdir -p %q", tmp))
    local e = engine_mod.new{ dict_dirs = { tmp }, cache_dir = "/tmp" }
    local res, reason = e:lookup_words({ "cat" })
    T.eq(res, nil, "no dicts must defer")
    assert(reason, "must give a reason")
    os.execute(string.format("rmdir %q", tmp))
end)
