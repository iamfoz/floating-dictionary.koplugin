-- No row of the settings is cut off at the edge of the menu, in any language of the plugin, on a small screen and a usual one.
--@variants C es pt_PT pt_BR
--@size 600x800
--@settings { language = os.getenv('FD_VARIANT') }
return function(t)
    local menu = t:open_menu(t:menu_table().text_func())
    local n, cut = 0, {}
    local function visit(path, depth)
        for page = 1, menu.page_num do
            if menu.page ~= page then
                menu:onGotoPage(page)
            end
            for _, row in ipairs(menu.item_group) do
                local item = rawget(row, "item")
                if item then
                    n = n + 1
                    local text = item.text or item.text_func(menu)
                    if row.text_truncated then
                        cut[#cut + 1] = path .. "/" .. text
                    end
                end
            end
        end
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
    t:check(n > 150, "the settings were read: " .. n .. " rows")
    for _, path in ipairs(cut) do
        t:log("cut off:", path)
    end
    t:eq(#cut, 0, "rows that are cut off")
end
