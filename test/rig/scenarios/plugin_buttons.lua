--@variants classic kobo kindle
--@settings { ["floatingdictionary_smallmenu_buttons"] = { "ext:rig_plain", "ext:rig_greyed", "ext:rig_spanish", "ext:rig_never", "ext:rig_old" } }
--@expect a button of another plugin does not work
-- The buttons of other plugins are offered under the same conditions as in KOReader's own dictionary window, and they
-- are told what the card shows.
local UIManager = require("ui/uimanager")

return function(t)
    t:set("floatingdictionary_popup_style", t.variant)
    local ui, called = t:ui(), nil
    local function add(id, fields)
        fields.id = id
        fields.callback = fields.callback or function(window)
            called = { id = id, window = window }
        end
        ui.dictionary:addToDictButtons(fields)
    end
    add("rig_plain", { text = "Basic" })
    add("rig_greyed", { text = "Greyed", enable_func = function() return false end })
    add("rig_spanish", { menu_text = "Only Spanish", text_func = function(window) return window.lookupword .. "!" end,
        show_func = function(window) return window.dictionary == "Rig Español" end })
    add("rig_never", { text = "Zero", show_func = function() return false end })
    add("rig_faulty", { text = "Faulty", show_func = function(window) return window.no_such_thing.at_all end })
    -- Plugins that know only the way of KOReader up to v2025.10: one is for some words only, one puts its button beside one
    -- of KOReader's, one in the place of one that cannot be used (as Vocabulary Builder did), and one does not work.
    local function add_old(name, change)
        table.insert(ui, require("ui/widget/container/widgetcontainer"):new({
            name = name,
            onDictButtonsReady = function(_, window, rows)
                change(rows, window, function(text)
                    return { id = name, text = text, callback = function()
                        called = { id = name, window = window }
                    end }
                end)
            end,
        }))
    end
    add_old("rig_old", function(rows, window, button)
        if window.word == "river" then
            table.insert(rows, 1, { button("Legacy") })
        end
    end)
    add_old("rig_beside", function(rows, _, button)
        table.insert(rows[2], 2, button("Mine"))
    end)
    add_old("icon_only", function(rows)
        table.insert(rows, { { id = "icon_only", icon = "appbar.search", callback = function() end } })
    end)
    add_old("rig_instead", function(rows, _, button)
        for _, row in ipairs(rows) do
            for i, other in ipairs(row) do
                if other.id == "highlight" and not other.enabled then
                    row[i] = button("Known")
                end
            end
        end
    end)
    add_old("rig_old_faulty", function(rows, window, button)
        table.insert(rows, { button(window.no_such_thing.at_all) })
    end)

    local river = t:word_box("river")
    local function look_up(box)
        t:close_windows()
        ui.highlight:clear()
        called = nil
        t:hold(box or river)
        t:wait(0.4)
    end
    -- The card has only the first letters of the names, but for the tabs of the Kindle style.
    local function on_card(name, tab)
        return t:walk(t:card(), function(w)
            if t.variant == "kindle" then
                return w.onTapBreadcrumbWord and w.text == (tab or name)
            end
            return w.onTapSelectButton and w.text == name:sub(1, 1)
        end)
    end
    local function in_menu(label)
        return t:small_menu() and t:walk(t:small_menu(), function(w)
            return w.onTapSelectButton and w.text == label
        end)
    end
    local function in_settings()
        t:close_windows()
        local rows = t:row_texts(t:open_menu("Floating Dictionary", "Context menu", "Other plugins"))
        t:close_windows()
        return table.concat(rows, "\n")
    end
    local function tap(button, message)
        if t:check(button, message) then
            t:tap(button.dimen)
            t:wait(0.3)
        end
        return button and called and called.window or {}
    end

    -- before the first look-up, the settings know those that every word has
    local rows = in_settings()
    t:check(rows:find("Basic", 1, true) and rows:find("Only Spanish", 1, true) and rows:find("Zero", 1, true), "the settings list the buttons, shown or not")

    look_up()
    t:shot("first_entry")
    t:check(on_card("Basic") and in_menu("Basic"), "a button of another plugin is on the card and in the small menu")
    t:check(on_card("Legacy") and in_menu("Legacy"), "so is one that is only offered for this word")
    t:check(on_card("Mine"), "and one that stands beside a button of KOReader's")
    t:check(on_card("Icon", "icon_only"), "and one without a text, which goes by its id")
    t:check(not on_card("Zero") and not on_card("Known") and not on_card("Faulty"), "one that is not offered is not on the card, nor is a faulty one")
    t:check(not in_menu("Zero"), "nor in the small menu")
    t:check(not on_card("Only Spanish", "river!") and not in_menu("river!") and not in_menu("Only Spanish"), "nor is one for another dictionary")
    local greyed = on_card("Greyed")
    t:check(t.variant == "kindle" and not greyed or greyed and greyed.disabled, "one that is greyed out is so on the card")
    t:check(in_menu("Greyed").disabled, "and in the small menu")
    for _, button in ipairs({ in_menu("Greyed"), greyed }) do
        t:tap(button.dimen)
        t:check(not called and t:card() and t:small_menu(), "and does nothing")
    end

    look_up()
    local window = tap(in_menu("Basic"), "the small menu has the button")
    t:check(called and t:card() and not t:small_menu(), "it runs, and the card stays open")
    t:check(window.ui == ui and window.word == "river" and window.lookupword == "river" and window.dictionary == "Rig English", "it is told what is looked up")
    t:check(window.definition and window.definition:find("natural") and window.is_html, "and what the card says about that")
    t:check(window.word_boxes[1].w > 0 and window.highlight == ui.highlight, "and where it was selected")
    t:check(window.isDocless and not window:isDocless(), "it can use the functions of KOReader's window")

    -- the next entry
    look_up()
    t:card():onNextDictionary()
    t:wait(0.4)
    t:shot("next_entry")
    t:check(on_card("Only Spanish", "river!"), "a button that is for this entry is there now")
    window = tap(in_menu("Basic"), "the small menu is still there")
    t:eq(window.dictionary, "Rig Español", "and tells the plugin about the entry on the screen")
    look_up()
    t:card():onNextDictionary()
    t:wait(0.4)
    window = tap(on_card("Only Spanish", "river!"), "it can be tapped")
    t:eq(window.dictionary, "Rig Español", "and is told about the entry on the screen, too")
    t:check(not t:card(), "which closes the card")

    -- the dictionaries give the entry for this word second
    look_up(t:word_box("the"))
    t:eq(t:card_word(), "the", "the card begins with the word itself")
    window = tap(on_card("Basic"), "it has the button")
    local entry = window.results and window.results[window.dict_index]
    t:eq(entry and entry.word, "the", "which finds that entry among the results")

    look_up(t:word_box("stream"))
    t:check(on_card("Basic") and on_card("Mine") and not on_card("Legacy") and not in_menu("Legacy"), "another word does not have the button that is not for it")
    rows = in_settings()
    t:check(rows:find("Legacy", 1, true), "but the settings know it now")

    ui.highlight:clear()
    ui.dictionary:onLookupWord("river", true)
    t:wait(0.6)
    t:check(on_card("Known"), "a word that is not selected in the book has the button that is there instead of Highlight")

    look_up()
    t:tap(t:link_box(1))
    t:wait(0.8)
    t:tap_text("^river$") -- in the trail
    t:wait(0.4)
    window = tap(on_card("Basic"), "the trail leads back to the first word and its buttons")
    t:check(window.word == "river" and window.highlight == ui.highlight, "which know that it is selected in the book")

    if t.variant ~= "classic" then
        return
    end
    -- a plugin that closes the window; the card has gone already when its own button is tapped
    for _, case in ipairs({ { "card", "onClose()" }, { "menu", "onClose()" }, { "menu", "onClose(true)" }, { "menu", "UIManager:close()" } }) do
        local place, way = unpack(case)
        ui.dictionary:addToDictButtons({ id = "rig_plain", text = "Basic", callback = function(popup)
            if way == "UIManager:close()" then
                UIManager:close(popup)
            else
                popup:onClose(way == "onClose(true)")
            end
        end })
        look_up()
        local name = way .. " from the " .. place
        tap(place == "card" and on_card("Basic") or in_menu("Basic"), name .. ": there is the button")
        t:wait(0.3)
        t:check(not t:card() and not t:small_menu() and t:n_windows() == 1, name .. " closes the card")
        if place == "menu" then
            t:eq(ui.highlight.selected_text ~= nil, way == "onClose(true)", name .. ": is the word still selected in the book?")
        end
    end
end
