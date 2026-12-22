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
    local function tabs()
        local found = {}
        for _, tab in ipairs(t:card().kindle_tabs or {}) do
            found[#found + 1] = t:walk(t:card(), function(w)
                return w.max_width and w.face and (w.text == tab.label or tab.short_label and w.text == tab.short_label)
            end)
        end
        return found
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
        for _, button in ipairs(card.buttons) do
            all[#all + 1] = button
        end
        for _, button in ipairs(all) do
            local box, label = button.dimen, button.text or button.icon or button.icon_file
            t:check(box.x >= inside.x and box.x + box.w <= inside.x + inside.w + 1, name .. ": '" .. label .. "' is on the card")
            t:check(not seen[label], name .. ": only one button reads '" .. label .. "'")
            t:check(util.fixUtf8(label, "?") == label, name .. ": '" .. label .. "' has whole letters")
            seen[label] = true
        end
        local result = labels(card.buttons)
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
    t:plugin()._ext_actions = nil -- the list of them: other plugins add theirs when KOReader starts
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
