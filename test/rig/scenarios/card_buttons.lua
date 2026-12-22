--@size 1072x1448 600x800
--@variants classic kobo kindle
--@settings { ["floatingdictionary_small_menu_enabled"] = false }
-- The buttons of the card say what they do, and never make it wider than the screen, whatever stands on them.
local Blitbuffer = require("ffi/blitbuffer")
local Screen = require("device").screen
local util = require("util")

return function(t)
    local function labels(button_list)
        local texts = {}
        for i, button in ipairs(button_list or {}) do
            texts[i] = button.text or "[" .. (button.icon or button.icon_file:match("([^/]+)%.svg$")) .. "]"
        end
        return table.concat(texts, " ")
    end
    local function widgets(actions)
        local found = {}
        for i, action in ipairs(actions or {}) do
            found[i] = t:card().buttons[action.id]
        end
        return found
    end
    local function tabs()
        return widgets(t:card().kindle_tabs)
    end
    local function open(name)
        t:hold(t:word_box("river"))
        t:wait(0.6)
        t:shot(name)
        local card, seen = t:card(), {}
        local inside = card.container.dimen
        t:check(inside.x >= 0 and inside.x + inside.w <= Screen:getWidth(), name .. ": the card is as wide as the screen at most")
        t:check(card.htmlwidget.dimen.x < Screen:getWidth() * 0.1, name .. ": the definition begins at the left")
        local all = tabs()
        for _, button in ipairs(widgets(card.actions)) do
            all[#all + 1] = button
        end
        for _, button in ipairs(all) do
            local box, label = button.dimen, button.text or button.icon or button.icon_file
            t:check(box.x >= inside.x and box.x + box.w <= inside.x + inside.w + 1, name .. ": '" .. label .. "' is on the card")
            t:check(not seen[label], name .. ": only one button reads '" .. label .. "'")
            t:check(util.fixUtf8(label, "?") == label, name .. ": '" .. label .. "' has whole letters")
            seen[label] = true
        end
        local result = labels(widgets(card.actions))
        t:log(name, result, "/", labels(tabs()))
        return result, labels(tabs())
    end

    t:set("floatingdictionary_popup_style", t.variant)
    local kindle = t.variant == "kindle"

    local row, tab_row = open("default")
    if kindle then
        t:eq(row, "[chevron.left] [chevron.right]", "only the arrows are at the bottom")
        t:eq(tab_row, "Dictionary Highlight Fulltext search Wikipedia Save for review Translate", "the others at the top, by their names")
        for _, tab in ipairs(tabs()) do
            local _, darkest = t:ink(tab.dimen)
            t:check(darkest < Blitbuffer.COLOR_DARK_GRAY:getColor8().a, "'" .. tab.text .. "' does not look switched off")
        end
    else
        t:eq(row, "[chevron.left] Highlight Search Wiki Save Translate [chevron.right]", "every button has a name")
    end
    t:close_card()

    -- buttons of other plugins
    for _, name in ipairs({ "Übersetzen", "日本語辞書", "A button with a rather long name" }) do
        t:ui().dictionary:addToDictButtons({ id = "rig_" .. name, text = name, callback = function() end })
    end
    row, tab_row = open("others")
    t:check((row .. tab_row):find("Übersetzen", 1, true), "a button of another plugin has its whole name")
    if t.variant ~= "kindle" then
        t:check(row:find("[RESALTADOR]", 1, true), "icons replace the names when there is no room for these")
    end
    t:close_card()
    t:set("floatingdictionary_popup_font_size", 44)
    open("others_44")
    t:close_card()

    local long = { highlight = "Highlight this", search_book = "Search in the book", wikipedia = "Wikipedia article",
        vocabulary = "Save for review", translate = "Translate the word", nav_prev = "Previous entry", nav_next = "Next entry" }
    t:set("floatingdictionary_action_custom_labels", long)
    for _, size in ipairs({ 16, 26, 44 }) do
        t:set("floatingdictionary_popup_font_size", size)
        row, tab_row = open("own_names_" .. size)
        t:check((row .. tab_row):find(long.highlight, 1, true) and not (row .. tab_row):find("[", 1, true),
            "names that the reader gave are not replaced by icons")
        t:close_card()
    end
    t:set("floatingdictionary_popup_font_size", 20)
    if kindle and Screen:getWidth() > 1000 then -- the tabs get smaller until all of them can be read whole
        t:set("floatingdictionary_action_custom_labels", { highlight = "Mark this", search_book = "Search book", vocabulary = "Save word",
            translate = "Translate it", ["ext:rig_A button with a rather long name"] = "Pronounce" })
        open("own_names_whole")
        for _, tab in ipairs(tabs()) do
            t:check(not (tab[1].isTruncated and tab[1]:isTruncated()), "'" .. tab.text .. "' is whole")
        end
        t:close_card()
    end
    t:set("floatingdictionary_action_custom_labels", { translate = "Übersetze" })
    t:set("floatingdictionary_action_custom_icons", { highlight = "CAJA.svg" })
    row, tab_row = open("own_icon")
    if kindle then
        local icon = t:walk(t:card(), function(w) return w.icon_file and w.icon_file:find("CAJA.svg", 1, true) end)
        t:check(icon, "an icon that the reader chose stands among the tabs, too")
    else
        t:check(row:find("[CAJA]", 1, true), "an icon that the reader chose is shown")
    end
    t:check((row .. tab_row):find("Übersetze", 1, true), "and so is a name")
    t:close_card()

    t:set("floatingdictionary_action_custom_icons", { vocabulary = "CAJA.svg" })
    row, tab_row = open("own_icon_saved")
    t:check(not (row .. tab_row):find("✓", 1, true), "an icon for Save")
    if kindle then
        t:tap(t:walk(t:card(), function(w) return w.icon_file and w.icon_file:find("CAJA.svg", 1, true) end).dimen)
    else
        t:tap_action("vocabulary")
    end
    t:wait(0.3)
    t:check(t:find_text("^✓$"), "gives way to a tick when the word is saved")
    t:shot("own_icon_saved_ticked")
    t:close_card()
    t:set("floatingdictionary_action_custom_icons", {})

    -- or one that is only put into the folder "icons" of the plugin, under the name of its button
    local folder = t:plugin().path .. "/icons"
    require("libs/libkoreader-lfs").mkdir(folder)
    require("ffi/util").copyFile(t:plugin().path .. "/floatingdictionary-images/CAJA.svg", folder .. "/wikipedia.svg")
    open("named_icon")
    t:check(t:walk(t:card(), function(w) return w.icon_file == folder .. "/wikipedia.svg" end), "an icon with the name of its button")
    t:close_card()
    os.remove(folder .. "/wikipedia.svg")

    -- a tap reaches the button that it lands on
    t:set("floatingdictionary_action_custom_labels", {})
    t:set("floatingdictionary_action_custom_icons", {})
    open("tap")
    local translated
    require("ui/network/manager").runWhenOnline = function(_, callback) callback() end
    require("ui/translator").showTranslation = function(_, text) translated = text end
    if kindle then
        t:tap_text("^Translate$")
    else
        t:tap_action("translate")
    end
    t:wait(0.3)
    t:eq(translated, "river", "Translate translates")
end
