-- The texts of the plugin go by KOReader: by the language that it takes from the device, in its list of plugins, and in an
-- interface that is written from right to left.
--@variants device plugins right_to_left
--@settings { language = ({ plugins = "pt_BR", right_to_left = "ar" })[os.getenv("FD_VARIANT")] }
return function(t)
    local L10n, gettext = t:module("L10n"), require("gettext")
    local name = "Dicionário Flutuante"
    if t.variant == "device" then
        t:eq(t:get("language"), nil, "no language is chosen in KOReader's menu")
        gettext.changeLang("pt_BR.UTF-8") -- as KOReader does at the start, for the language of the device
        t:eq(L10n.getLanguage(), "pt-BR", "the plugin follows")
        t:eq(t:menu_table().text_func(), name, "its name in the menu")
        t:set("language", "es")
        t:eq(L10n.getLanguage(), "es", "a language chosen in KOReader's menu counts more")
    elseif t.variant == "plugins" then
        local found
        for _, section in ipairs(require("pluginloader"):genPluginManagerSubItem()) do
            for _, item in ipairs(section.sub_item_table or { section }) do
                found = found or item.text == name
            end
        end
        t:check(found, "KOReader's list of plugins has the name in its language")
        t:check(t:plugin().description:find("^Mantenha uma palavra"), "and the description: " .. t:plugin().description)
    else
        local LRI = "\226\129\166"
        t:eq(gettext("Nobody has translated this."):sub(1, 3), LRI, "KOReader marks its English texts")
        t:eq(L10n.gettext("No definition."):sub(1, 3), LRI, "and so do we")
        t:open_menu(t:menu_table().text_func())
        t:shot("menu")
        t:close_windows()
        t:hold(t:word_box("river"))
        t:wait_for(function() return t:card() end)
        t:wait(0.6)
        t:shot("card")
        t:check(t:action_button("highlight"), "the card has its buttons")
        t:tap_action("vocabulary")
        t:wait(0.4)
        t:check(t:saved_words().river, "which work")
    end
end
