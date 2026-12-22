--@variants classic kobo kindle
--@settings { ["floatingdictionary_smallmenu_buttons"] = { "highlight", "ext:rig_plain", "ext:rig_greyed", "ext:rig_spanish", "ext:rig_old" } }
--@expect a button of another plugin does not work
-- The buttons of other plugins are offered under the same conditions as in KOReader's own dictionary window, and they
-- are told what the card shows.
return function(t)
    t:set("floatingdictionary_popup_style", t.variant)
    local ui, called = t:ui(), nil
    local function add(id, fields)
        fields.id = id
        fields.text = fields.text or id
        fields.callback = fields.callback or function(window)
            called = { id = id, window = window }
        end
        ui.dictionary:addToDictButtons(fields)
    end
    add("rig_plain", { text = "Plain" })
    add("rig_greyed", { text = "Greyed", enable_func = function() return false end })
    add("rig_spanish", { menu_text = "Spanish only", text_func = function(window) return window.lookupword .. "!" end,
        show_func = function(window) return window.dictionary == "Rig Español" end })
    add("rig_never", { text = "Never", show_func = function() return false end })
    add("rig_faulty", { text = "Faulty", show_func = function(window) return window.no_such_thing.at_all end })
    -- A plugin that knows only the way of KOReader up to v2025.10, and only some words.
    local Old = require("ui/widget/container/widgetcontainer"):extend({ name = "rig_old" })
    function Old:onDictButtonsReady(window, rows)
        if window.word == "river" then
            table.insert(rows, 1, { { id = "rig_old", text = "Old", callback = function()
                called = { id = "rig_old", window = window }
            end } })
            table.insert(rows, "not a row")
            table.insert(rows[2], "not a button")
        end
    end
    table.insert(ui, Old:new())
    local Icon = require("ui/widget/container/widgetcontainer"):extend({ name = "rig_icon" })
    function Icon:onDictButtonsReady(_window, rows)
        table.insert(rows, { { id = "icon_only", icon = "appbar.search", callback = function() end } })
    end
    table.insert(ui, Icon:new())

    local river = t:word_box("river")
    local function look_up(box)
        t:close_windows()
        ui.highlight:clear()
        called = nil
        t:hold(box or river)
        t:wait(0.4)
    end
    local function in_menu(label)
        for i, button in ipairs(t:small_menu() and t:small_menu().buttons or {}) do
            if t:small_menu().actions[i].text == label then
                return button
            end
        end
    end

    -- before the first look-up, the settings know those that every word has
    local function in_settings()
        t:open_menu("Floating Dictionary", "Context menu", "Other plugins", "Buttons from other plugins")
        t:wait(0.3)
        return t:sort_state()
    end
    local rows = in_settings()
    t:check(rows:find("Plain", 1, true) and rows:find("Spanish only", 1, true) and rows:find("Never", 1, true), "the settings list the buttons, shown or not")

    look_up()
    t:shot("first_entry")
    t:check(t:action_button("ext:rig_plain") and in_menu("Plain"), "a button of another plugin is on the card and in the small menu")
    t:check(t:action_button("ext:rig_old") and in_menu("Old"), "so is one that is only offered for this word")
    t:check(t:action_button("ext:icon_only") and t:find_text("^icon_only$"), "and one without a text, which goes by its id")
    t:check(not t:action_button("ext:rig_never") and not t:action_button("ext:rig_faulty"), "one that is not offered is not there, nor is a faulty one")
    t:check(not t:action_button("ext:rig_spanish") and not t:find_text("river!"), "nor one for another dictionary")
    local greyed = t:action_button("ext:rig_greyed")
    t:check(t.variant == "kindle" and not greyed or greyed and greyed.disabled, "one that is greyed out is so on the card")
    if greyed then
        t:tap(greyed.dimen)
    end
    t:check(in_menu("Greyed").disabled, "and in the small menu")
    t:tap(in_menu("Greyed").dimen)
    t:check(not called and t:card() and t:small_menu(), "and does nothing")

    t:tap(in_menu("Plain").dimen)
    t:wait(0.3)
    t:eq(called and called.id, "rig_plain", "the small menu runs the button")
    t:check(t:card() and not t:small_menu(), "the card stays open")
    local window = called.window
    t:check(window.ui == ui and window.word == "river" and window.lookupword == "river" and window.dictionary == "Rig English"
        and window.definition:find("natural") and window.results[window.dict_index].definition == window.definition
        and window.word_boxes[1].w > 0 and window.highlight == ui.highlight and not window:isDocless(), "it is told what is looked up")

    -- the next entry
    look_up()
    t:tap_action("nav_next")
    t:wait(0.3)
    t:shot("next_entry")
    local spanish = t:action_button("ext:rig_spanish")
    t:check(spanish and t:find_text("river!"), "a button that is for this entry is there now, with the label that it wants to have")
    t:tap(in_menu("Plain").dimen)
    t:wait(0.3)
    t:eq(called and called.window.dictionary, "Rig Español", "a button of the small menu is told about the entry on the screen")
    t:tap(t:action_button("ext:rig_spanish").dimen)
    t:wait(0.3)
    t:check(called.id == "rig_spanish" and called.window.dictionary == "Rig Español", "so is one on the card")
    t:check(not t:card(), "which closes the card")

    look_up(t:word_box("stream"))
    t:check(t:action_button("ext:rig_plain") and not t:action_button("ext:rig_old") and not in_menu("Old"), "another word does not have the button that is not for it")
    rows = in_settings()
    t:check(rows:find("Old", 1, true), "but the settings know it now")

    -- a button that needs the word to be selected in the book
    ui.dictionary:addToDictButtons({ id = "rig_plain", text = "Plain", callback = function() end,
        enable_func = function(popup) return popup.highlight ~= nil end })
    look_up()
    t:tap(t:link_box(1))
    t:wait(0.8)
    t:plugin():goBackTo(1)
    t:wait(0.4)
    t:check(t:card_word() == "river" and not t:action_button("ext:rig_plain").disabled, "it works when the trail leads back to that word")

    -- a plugin that closes the window
    for _, no_clear in ipairs({ false, true }) do
        for _, place in ipairs({ "card", "menu" }) do
            local name = place .. (no_clear and ", keeping the selection" or "")
            ui.dictionary:addToDictButtons({ id = "rig_plain", text = "Plain", callback = function(popup) popup:onClose(no_clear) end })
            look_up()
            t:tap((place == "card" and t:action_button("ext:rig_plain") or in_menu("Plain")).dimen)
            t:wait(0.6)
            t:check(not t:card() and not t:small_menu() and t:n_windows() == 1, name .. ": the window that the plugin closes is the card")
            if place == "menu" then
                t:eq(ui.highlight.selected_text ~= nil, no_clear, name .. ": is the word selected in the book?")
            end
        end
    end
end
