--@runs 2
-- The folder of the plugin can be a link to one somewhere else. An update goes there, and the link stays.
return function(t)
    local lfs = require("libs/libkoreader-lfs")
    local github = t:load("releases")
    local folder = t:plugin().path:gsub("/+$", "")
    local elsewhere = t.out .. "/elsewhere"
    if t.run == 1 then
        os.rename(folder, elsewhere)
        lfs.link(elsewhere, folder, true)
        return
    end

    local newer = github.newer(github.files(folder), "9.9.9")
    github.serve{ zip = github.pack(newer) }
    t:tap_row(t:open_menu("Floating Dictionary"), "Check for updates")
    t:wait_for(function()
        return t:find_text("^Update now$")
    end)
    t:tap_text("^Update now$")
    t:wait_for(function()
        return t:find_text("Restart KOReader") or t:find_text("was not installed")
    end, 8)
    t:check(t:find_text("updated to 9.9.9"), "the update is installed")
    t:eq(lfs.symlinkattributes(folder, "mode"), "link", "the folder of the plugin is still a link")
    local differences = 0
    local now = github.files(elsewhere)
    for name, content in pairs(newer) do
        differences = differences + (now[name] == content and 0 or 1)
    end
    t:eq(differences, 0, "and all files that it leads to are new")
    t:check(not lfs.attributes(elsewhere .. ".update") and not lfs.attributes(folder .. ".update"), "nothing is left behind")
end
