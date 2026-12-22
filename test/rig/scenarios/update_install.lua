-- An update is installed as a whole or not at all, whatever is wrong with the download, the package or
-- the disk; and it keeps what the reader has put into the plugin's folder.
--@variants complete packed_by_github packed_on_a_mac cut_off cut_between_files wrong_checksum other_plugin syntax_error link full_disk full_disk_at_the_end not_newer git_checkout linked_folder cancelled
--@expect FloatingDictionary: no update
return function(t)
    local lfs = require("libs/libkoreader-lfs")
    local UIManager = require("ui/uimanager")
    local github = t:load("releases")
    local folder = t:plugin().path:gsub("/+$", "")
    local running = github.read(folder .. "/_meta.lua"):match('version = "([^"]*)"')

    github.write(folder .. "/dropped_module.lua", "return 'not part of the next version'\n")
    local before = github.files(folder)
    local newer = github.newer(before, "9.9.9")
    newer["dropped_module.lua"] = nil
    newer["l10n/a_new_file.txt"] = "new\n"
    local ICON = "floatingdictionary-images/my-own-icon.svg"
    before[ICON] = "<svg/>"
    github.write(folder .. "/" .. ICON, before[ICON])

    -- Which version is in the folder now?
    local function installed()
        local now = github.files(folder)
        local expected = { old = before, new = newer }
        local differences = {}
        for name, files in pairs(expected) do
            local count = 0
            for file, content in pairs(files) do
                count = count + (now[file] == content and 0 or 1)
            end
            for file in pairs(now) do
                count = count + ((files[file] or file == ICON) and 0 or 1)
            end
            if count == 0 then
                return name
            end
            table.insert(differences, count .. " files differ from " .. name)
        end
        return table.concat(differences, ", ")
    end
    -- Checks, taps "Update now" and returns the text of the last window.
    local function update()
        t:tap_row(t:open_menu("Floating Dictionary"), "Check for updates")
        t:wait_for(function()
            return t:find_text("^Update now$")
        end)
        t:tap_text("^Update now$")
        t:wait_for(function()
            return t:find_text("Restart KOReader") or t:find_text("was not installed")
        end, 8)
        local texts = {}
        for _, entry in ipairs(t:texts(true)) do
            table.insert(texts, entry.text)
        end
        return table.concat(texts, "\n")
    end
    local function expect_refusal(reason, message)
        local text = update()
        t:check(text:find("Floating Dictionary " .. running .. " is still in place", 1, true) and text:find(reason, 1, true),
            message .. " -- got: " .. text:gsub("\n", " "))
        t:shot("refused")
        t:eq(installed(), "old", "the installed plugin is untouched")
        t:check(not lfs.attributes(folder .. ".update"), "nothing is left behind")
    end

    if t.variant == "complete" then
        -- a book with something to save
        local book = t:ui().document.file
        for _ = 1, 4 do
            t:event("GotoViewRel", 1)
        end
        t:event("ToggleBookmark")
        t:wait(0.5)

        local zip = github.pack(newer)
        github.serve{ zip = zip, digest = "sha256:" .. require("ffi/sha2").sha256(zip) }
        -- The reader has also drawn one of our icons anew: that one stays.
        local LUPA = "floatingdictionary-images/LUPA.svg"
        newer[LUPA] = "<svg><!-- by the reader --></svg>"
        github.write(folder .. "/" .. LUPA, newer[LUPA])
        local text = update()
        t:check(text:find("updated to 9.9.9", 1, true), "the update is installed")
        t:shot("installed")
        t:eq(installed(), "new", "all files are new, what is no longer used is gone")
        t:eq(github.read(folder .. "/" .. ICON), "<svg/>", "the reader's own icon is still there")
        t:check(not lfs.attributes(folder .. ".update"), "nothing is left behind")

        t:tap_text("^Restart later$")
        t:close_windows()
        t:tap_row(t:open_menu("Floating Dictionary"), "About")
        t:check(t:find_text("Version " .. running, 1, true) and t:find_text("Version 9.9.9 is installed"), "About names both versions")
        t:shot("about")
        t:close_windows()
        local requests = github.count_requests()
        t:tap_row(t:open_menu("Floating Dictionary"), "Check for updates")
        t:wait(0.5)
        t:check(t:find_text("Restart KOReader to finish"), "checking again reminds the reader to restart")
        t:eq(github.count_requests(), requests, "without asking GitHub")

        -- Restart now: what is on disk when KOReader leaves?
        local quit, saved = UIManager.quit, nil
        UIManager.quit = function(self, code, ...)
            if code ~= 85 then
                return quit(self, code, ...)
            end
            local settings = require("docsettings"):open(book)
            saved = { percent = settings:readSetting("percent_finished"), marks = #settings:readSetting("annotations") }
            -- Without any window, KOReader would end here.
            UIManager:show(require("ui/widget/infomessage"):new{ text = "The restart was caught." })
        end
        t:tap_text("^Restart now$")
        t:wait_for(function()
            return saved
        end)
        t:check(saved and saved.percent > 0.3 and saved.marks == 1, "the open book is saved before the restart")

    elseif t.variant == "packed_by_github" then
        github.serve{ source_zip = github.pack(newer, "iamfoz-floating-dictionary.koplugin-0123abc/") }
        update()
        t:eq(installed(), "new", "a release without an attached file can be installed")

    elseif t.variant == "packed_on_a_mac" then
        github.serve{ zip = github.pack(newer, nil, {
            { github.TOP .. ".DS_Store", "Bud1" },
            { "__MACOSX/floatingdictionary.koplugin/._main.lua", "\0\5\22\7" },
        }) }
        update()
        t:eq(installed(), "new", "what the Finder adds does no harm")

    elseif t.variant == "cut_off" then
        local zip = github.pack(newer)
        local release = github.serve{ zip = zip:sub(1, math.floor(#zip * 0.6)), size = #zip }
        expect_refusal("damaged", "the download breaks off")
        release.zip = zip
        t:close_windows()
        update()
        t:eq(installed(), "new", "the next try succeeds")

    elseif t.variant == "cut_between_files" then
        -- GitHub does not tell the size of what it packs itself.
        local zip, end_of_files = github.pack(newer)
        github.serve{ source_zip = zip:sub(1, end_of_files) }
        expect_refusal("damaged", "the table of contents is missing")

    elseif t.variant == "wrong_checksum" then
        github.serve{ zip = github.pack(newer), digest = "sha256:" .. ("0"):rep(64) }
        expect_refusal("damaged", "the checksum is wrong")

    elseif t.variant == "other_plugin" then
        github.serve{ asset = "another.koplugin.zip", zip = github.pack({
            ["_meta.lua"] = 'return { fullname = "Another plugin", version = "9.9.9" }\n',
            ["main.lua"] = 'return { name = "another" }\n',
        }, "another.koplugin/") }
        expect_refusal("does not contain a working Floating Dictionary", "another plugin")

    elseif t.variant == "syntax_error" then
        newer["main.lua"] = "<<<<<<< HEAD\n" .. newer["main.lua"]
        github.serve{ zip = github.pack(newer) }
        expect_refusal("does not contain a working Floating Dictionary", "a program file with an error")

    elseif t.variant == "link" then
        lfs.mkdir(t.out .. "/outside")
        github.serve{ zip = github.pack(newer, nil, {
            { github.TOP .. "extra", t.out .. "/outside", true },
            { github.TOP .. "extra/written.txt", "written through the link" },
        }) }
        expect_refusal("does not contain a working Floating Dictionary", "a link in the package")
        t:check(not lfs.attributes(t.out .. "/outside/written.txt"), "nothing is written elsewhere")

    elseif t.variant == "full_disk" then
        local Reader = require("ffi/archiver").Reader
        local extractToPath, count = Reader.extractToPath, 0
        Reader.extractToPath = function(self, ...)
            count = count + 1
            if count > 9 then
                self.err = "No space left on device"
                return false
            end
            return extractToPath(self, ...)
        end
        github.serve{ zip = github.pack(newer) }
        expect_refusal("No space left on device", "the disk is full")

    elseif t.variant == "full_disk_at_the_end" then
        -- The file of the last icon still gets its name, but not its content.
        local open = io.open
        io.open = function(path, mode)
            if mode and mode:find("w") and path:find(".update/new/" .. ICON, 1, true) then
                open(path, mode):close()
                path = "/dev/full"
            end
            return open(path, mode)
        end
        github.serve{ zip = github.pack(newer) }
        expect_refusal("The new version could not be written", "the reader's icon does not fit on the disk")

    elseif t.variant == "not_newer" then
        github.serve{ zip = github.pack(github.newer(before, running)) }
        expect_refusal("those of version " .. running, "a release that was packed from old files")

    elseif t.variant == "git_checkout" then
        lfs.mkdir(folder .. "/.git")
        github.serve{ zip = github.pack(newer) }
        expect_refusal("Please update it by hand", "a checkout")
        t:eq(github.count_requests(), 1, "nothing is downloaded")

    elseif t.variant == "linked_folder" then
        os.rename(folder, t.out .. "/elsewhere")
        lfs.link(t.out .. "/elsewhere", folder, true)
        github.serve{ zip = github.pack(newer) }
        expect_refusal("Please update it by hand", "a link")

    elseif t.variant == "cancelled" then
        local release = github.serve{ zip = github.pack(newer) }
        t:tap_row(t:open_menu("Floating Dictionary"), "Check for updates")
        t:wait_for(function()
            return t:find_text("^Update now$")
        end)
        release.delay = 3
        t:tap_text("^Update now$")
        t:check(t:find_text("Downloading Floating Dictionary 9.9.9"), "a message says what is happening")
        t:tap(100, 100)
        t:check(t:find_text("Update cancelled"), "a tap cancels")
        t:wait(4)
        t:eq(installed(), "old", "nothing is installed")
        t:check(not lfs.attributes(folder .. ".update"), "nothing is left behind")
    end
end
