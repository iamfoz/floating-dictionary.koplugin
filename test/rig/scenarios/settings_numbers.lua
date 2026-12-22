-- The numbers of the settings are chosen in KOReader's window for that, which leads back to the usual value, too.
return function(t)
    local plugin = t:plugin()
    local menu
    local function open(row)
        t:close_windows()
        menu = t:open_menu("Floating Dictionary", "Appearance")
        t:tap_row(menu, row)
        t:wait(0.3)
    end
    local function text_of(row)
        for _, text in ipairs(t:row_texts(menu)) do
            if text:find(row, 1, true) then
                return text
            end
        end
    end

    for _, case in ipairs({
        { "Card height", "Card height: 38 % of screen", "Card height: 37 % of screen", "getCardHeightRatio" },
        { "Popup font size", "Popup font size: 20", "Popup font size: 16", "getPopupFontSize" },
        { "Popup border thickness", "Popup border thickness: 1", "Popup border thickness: 0", "getPopupBorderThickness" },
        { "Popup border darkness", "Popup border darkness: 100 %", "Popup border darkness: 90 %", "getPopupBorderDarkness" },
    }) do
        local name, usual, lower, getter = case[1], case[2], case[3], case[4]
        local before = plugin[getter](plugin)
        open(name)
        t:shot(name:gsub(" ", "_"))
        t:check(t:find_text("^Close$") and t:find_text("^Set$") and t:find_text("^Default value"), name .. ": the window has its buttons")
        t:check(not t:find_text("[Cc]ancel"), name .. ": and no other text for closing")
        t:tap_text("▼")
        t:tap_text("^Close$")
        t:wait(0.2)
        t:eq(text_of(name), usual, name .. ": closing it changes nothing")

        t:tap_row(menu, name)
        t:wait(0.3)
        t:tap_text("▼")
        t:tap_text("^Set$")
        t:wait(0.3)
        t:eq(text_of(name), lower, name .. ": a lower number")

        t:tap_row(menu, name)
        t:wait(0.3)
        t:tap_text("^Default value")
        t:wait(0.2)
        t:tap_text("^Set$")
        t:wait(0.3)
        t:eq(text_of(name), usual, name .. ": the usual number again")
        t:eq(plugin[getter](plugin), before, name .. ": the value")
    end
    t:close_windows()

    -- The size of the text follows KOReader as long as the reader has not chosen one here.
    t:eq(t:get("floatingdictionary_popup_font_size"), nil, "the usual size is no choice")
    t:set("dict_font_size", 32)
    t:eq(plugin:getPopupFontSize(), 34, "KOReader's dictionary window has larger text now")
    t:set("floatingdictionary_popup_font_size", 24)
    t:eq(plugin:getPopupFontSize(), 24, "a choice made here counts more")

    -- The Kindle style has one place only.
    menu = t:open_menu("Floating Dictionary", "Appearance")
    local function position()
        for _, item in ipairs(menu.item_table) do
            local text = item.text or item.text_func()
            if text:find("^Popup position") then
                return text, item.enabled_func()
            end
        end
    end
    local text, enabled = position()
    t:check(text == "Popup position: Near word" and enabled, "the position can be chosen")
    t:set("floatingdictionary_popup_style", "kindle")
    text, enabled = position()
    t:check(text == "Popup position: Screen edge" and not enabled, "but not for the Kindle style")
end
