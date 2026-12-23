--@variants moved blocked
--@runs 3
-- The reader's own icons outlive the plugin's folder, which installers such as ZenPM replace as a whole. Up to 6.5.0 that is
-- where the reader had to put them: they move at the next start. If they cannot, they stay and are used all the same.
return function(t)
    local lfs = require("libs/libkoreader-lfs")
    local util = require("util")
    local plugin = t:plugin().path:gsub("/+$", "")
    local data = require("datastorage"):getDataDir()
    local own, pristine = data .. "/icons/floatingdictionary/", t.out .. "/pristine"
    local function read(path)
        return util.readFromFile(path, "rb")
    end
    local function names(folder)
        local found = {}
        if lfs.attributes(folder, "mode") == "directory" then
            for name in lfs.dir(folder) do
                if lfs.attributes(folder .. "/" .. name, "mode") == "file" then
                    table.insert(found, name)
                end
            end
        end
        table.sort(found)
        return table.concat(found, ", ")
    end
    -- The folder of the icon on the card with this file name.
    local function shown(file)
        local button = t:walk(t:card(), function(w)
            return w.icon_file and w.icon_file:sub(-#file - 1) == "/" .. file
        end)
        return button and button.icon_file:sub(1, -#file - 1)
    end
    local function look_up()
        t:hold(t:word_box("river"))
        t:wait(0.6)
    end
    local function read_menu()
        local list = {}
        for _, item in ipairs(t:plugin():genButtonIconMenu({ id = "highlight" })) do
            table.insert(list, item.text)
        end
        return table.concat(list, ", ")
    end
    if t.run == 1 then
        util.writeToFile(read(plugin .. "/floatingdictionary-images/LUPA.svg"), t.out .. "/ours.svg")
    end
    local OURS = read(t.out .. "/ours.svg")
    local MINE = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="M2 2h20v20H2z"/></svg>'

    if t.run == 1 then
        t:eq(names(own), "", "none of our own icons is taken for one of the reader's")
        os.execute(("cp -r '%s' '%s'"):format(plugin, pristine))
        if t.variant == "blocked" then
            util.writeToFile("a file where the folder should be", data .. "/icons")
        end
        -- One to choose, one with the name of its button, and one of ours in another colour, with as many bytes as before.
        util.writeToFile(MINE, plugin .. "/floatingdictionary-images/mine.svg")
        lfs.mkdir(plugin .. "/icons")
        util.writeToFile(MINE, plugin .. "/icons/translate.svg")
        local recoloured = OURS:gsub("%d(%D*)$", "9%1")
        t:check(recoloured ~= OURS and #recoloured == #OURS, "a small change that keeps the size")
        util.writeToFile(recoloured, plugin .. "/floatingdictionary-images/LUPA.svg")
        -- Two with the same name, and one that is already in the new place in a later version.
        util.writeToFile(MINE .. "1", plugin .. "/icons/twice.svg")
        util.writeToFile(MINE .. "2", plugin .. "/floatingdictionary-images/twice.svg")
        util.writeToFile(MINE .. "old", plugin .. "/floatingdictionary-images/edited.svg")
        if t.variant == "moved" then
            util.makePath(own)
            util.writeToFile(MINE .. "new", own .. "edited.svg")
        end
        t:set("floatingdictionary_action_custom_icons", { highlight = "mine.svg", search_book = "LUPA.svg" })
        look_up()
        t:eq(shown("mine.svg"), plugin .. "/floatingdictionary-images/", "a new icon shows at once")
        t:eq(shown("translate.svg"), plugin .. "/icons/", "also one that is named after its button")
        t:close_card()
        return
    end

    look_up()
    t:shot("card")
    if t.variant == "blocked" then
        t:eq(shown("mine.svg"), plugin .. "/floatingdictionary-images/", "it is still used where it is")
        t:eq(shown("translate.svg"), plugin .. "/icons/", "and so is the other one")
        t:check(read(plugin .. "/floatingdictionary-images/LUPA.svg") ~= OURS, "and the icon that replaces ours")
        t:check(read_menu():find("mine", 1, true), "it can be chosen")
        t:close_card()
        return
    end
    for _, file in ipairs({ "mine.svg", "translate.svg", "LUPA.svg" }) do
        t:eq(shown(file), own, "the card has " .. file .. " from the reader's folder")
    end
    t:eq(names(own), "LUPA.svg, edited.svg, mine.svg, translate.svg, twice.svg", "all are there")
    t:eq(read(own .. "mine.svg"), MINE, "as they were")
    t:check(read(own .. "LUPA.svg") ~= OURS and #read(own .. "LUPA.svg") == #OURS, "and it is the reader's version of ours")
    t:eq(names(plugin .. "/icons"), "", "the plugin's folder has none of them any more")
    local menu = read_menu()
    t:check(menu:find("mine", 1, true) and select(2, menu:gsub("Magnifying glass", "")) == 1, "each can be chosen, and is listed once: " .. menu)
    t:close_card()
    t:eq(read(own .. "edited.svg"), MINE .. "new", "one that was already there is not replaced")
    t:eq(read(own .. "twice.svg"), MINE .. "1", "of two with one name, the one that was in use moves")
    if t.run == 2 then
        t:check(not lfs.attributes(plugin .. "/floatingdictionary-images/LUPA.svg"), "what has moved is not in the old place, too")
        t:eq(read(plugin .. "/floatingdictionary-images/twice.svg"), MINE .. "2", "the other one stays")
        t:eq(read(plugin .. "/floatingdictionary-images/edited.svg"), MINE .. "old", "and so does the older version")
        -- What ZenPM does with an update
        os.execute(("rm -r '%s' && mv '%s' '%s'"):format(plugin, pristine, plugin))
    else
        t:eq(read(plugin .. "/floatingdictionary-images/LUPA.svg"), OURS, "the plugin's folder is a new one")
    end
end
