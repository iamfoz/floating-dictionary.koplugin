-- The rows of the settings fit into the menu, in any language of the plugin, also on a small screen. Only the grey
-- explanations above a list, and rows with the name of a dictionary or of an icon that was chosen, can be longer: a
-- long-press shows all of the text then.
--@variants en es pt pt-BR
--@size 600x800
--@settings { floatingdictionary_language = os.getenv('FD_VARIANT') }
return function(t)
    local menu = t:open_menu(t:menu_table().text_func())
    local n, n_too_long, seen = 0, 0, {}
    local function check_rows(path)
        for page = 1, menu.page_num do
            if menu.page ~= page then
                menu:onGotoPage(page)
            end
            for _, row in ipairs(menu.item_group) do
                local item = rawget(row, "item")
                local text = item and (item.text or item.text_func(menu))
                n = n + (item and 1 or 0)
                if item and row.text_truncated and not seen[text] then
                    seen[text], n_too_long = true, n_too_long + 1
                    t:check(item.enabled == false or text:find("Rig ", 1, true), "the row is not cut off: " .. path .. "/" .. text)
                    t:wait(0.1)
                    t:hold(row.dimen)
                    t:wait(0.2)
                    local shown = t:top().text
                    t:check(shown and shown:find(text, 1, true), "a long-press shows all of it: " .. text)
                    if shown then
                        t:tap(300, 780)
                        t:wait(0.2)
                    end
                end
            end
        end
    end
    local function visit(path, depth)
        check_rows(path)
        if depth == 5 then
            return
        end
        for _, item in ipairs(menu.item_table) do
            if (item.sub_item_table or item.sub_item_table_func) and not (item.enabled_func and not item.enabled_func()) then
                local text = item.text or item.text_func(menu)
                menu:onMenuSelect(item)
                visit(path .. "/" .. text, depth + 1)
                menu:backToUpperMenu()
            end
        end
    end
    visit("", 0)

    -- "Buttons shown in preview": the rows above the list name the button that is selected in it.
    menu:onMenuSelect(menu.item_table[5])
    menu:onMenuSelect(menu.item_table[1])
    local selected, n_selected = {}, 0
    for i = 1, 7 do
        t:wait(0.2) -- until the page is drawn
        t:tap_row(menu, i .. ". ")
        t:wait(0.2)
        check_rows("button " .. i)
        local name = menu.item_table[2].text_func()
        n_selected = n_selected + (selected[name] and 0 or 1)
        selected[name] = true
    end
    t:eq(n_selected, 7, "all buttons of the card were selected")
    t:check(n > 200, "the settings were read: " .. n .. " rows")
    t:eq(n_too_long, t.variant == "es" and 5 or 4, "rows that are longer than the menu is wide")
end
