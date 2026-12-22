-- The menu of FastDict: what it says about its state, and the making of the index files.
return function(t)
    local plugin, dictionary = t:plugin(), t:ui().dictionary
    local function rows()
        local texts, enabled = {}, {}
        for i, item in ipairs(plugin:genFastDictMenu()) do
            texts[i] = item.text or item.text_func()
            enabled[i] = not item.enabled_func or item.enabled_func() or false
        end
        return texts, enabled
    end
    local function build(row)
        local menu = t:open_menu("Floating Dictionary", "Dictionary", "Fast lookups")
        t:tap_row(menu, row)
        t:wait_for(function() return t:find_text("caches ready") or t:find_text("failed") end, 10)
        local message = {}
        for _, e in ipairs(t:texts(true)) do
            message[#message + 1] = e.text
        end
        t:shot("built")
        t:close_windows()
        return table.concat(message, "\n")
    end

    -- A folder that may not be read is no reason to give up on the others.
    local lfs = require("libs/libkoreader-lfs")
    local dir_of, locked = lfs.dir, dictionary.data_dir .. "/locked"
    lfs.mkdir(locked)
    lfs.dir = function(path, ...)
        if path == locked then
            error("cannot open " .. path .. ": Permission denied")
        end
        return dir_of(path, ...)
    end

    local texts, enabled = rows()
    t:eq(texts[4], "Status: idle (loads on first lookup)", "nothing was looked up yet")
    t:check(enabled[2] and enabled[3], "the files can be made")
    local message = build("Build index caches now")
    t:check(message:find("caches ready", 1, true) and not message:find("sdcv", 1, true), "all are made: " .. message)
    t:eq(rows()[4], "Status: 3 dictionaries via FastDict, 0 via sdcv", "and in use")

    lfs.dir = dir_of

    -- one more dictionary, which is damaged
    local dir = dictionary.data_dir .. "/damaged"
    os.execute(string.format("mkdir -p '%s'", dir))
    local function write(name, text)
        local file = assert(io.open(dir .. "/" .. name, "wb"))
        file:write(text)
        file:close()
    end
    write("damaged.ifo", "StarDict's dict ifo file\nversion=2.4.2\nbookname=Damaged\nwordcount=2\nidxfilesize=999\nsametypesequence=m\n")
    write("damaged.idx", "river")
    write("damaged.dict", "water")
    message = build("Rebuild index caches")
    t:check(message:find("caches ready", 1, true) and message:find("still answers for: Damaged", 1, true), "the others are made all the same: " .. message)
    t:eq(rows()[4], "Status: 3 dictionaries via FastDict, 1 via sdcv", "and the status says so")

    local menu = t:open_menu("Floating Dictionary", "Dictionary", "Fast lookups")
    t:tap_row(menu, "Enable instant lookups")
    t:close_windows()
    texts, enabled = rows()
    t:eq(texts[4], "Status: off — using sdcv", "switched off")
    t:check(not enabled[2] and not enabled[3], "then there is nothing to make")
end
