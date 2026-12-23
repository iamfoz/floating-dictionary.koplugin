-- "Check for updates" tells in plain words whatever comes back, keeps KOReader usable meanwhile, and asks
-- GitHub anew each time.
--@variants offer no_notes too_many no_release login_page unreachable slow old_koreader
--@size 1072x1448 1448x1072
--@expect FloatingDictionary: no check for updates
return function(t)
    local github = t:load("releases")
    local version = require("util").readFromFile(t:plugin().path .. "/_meta.lua"):match('version = "([^"]*)"')
    local release = github.serve{ version = version, zip = "x" }

    local function check(is_answer)
        t:close_windows()
        t:tap_row(t:open_menu("Floating Dictionary"), "Check for updates")
        return is_answer == false or t:wait_for(function()
            local texts = {}
            for _, entry in ipairs(t:texts(true)) do
                table.insert(texts, entry.text)
            end
            local text = table.concat(texts, "\n")
            return t:n_windows() > 2 and not text:find("Checking for updates") and text
        end, 8) or "(nothing)"
    end
    local function expect(text, wanted, message)
        t:check(text:find(wanted, 1, true), message .. " -- got: " .. text:gsub("\n", " "):sub(1, 150))
    end

    if t.variant == "offer" then
        expect(check(), "up to date (" .. version .. ")", "nothing newer")
        release.version = "9.9.9"
        release.notes = "<!-- hidden -->\r\n## What's new\r\n* one **bold** [link](https://example.org/)\r\n* *Polish* and *a b*\r\n- `two` (#14)\r\n\r\n\r\n"
            .. "Written in C#, 2 * 3 * 4 = 24\n" .. ("更新しました。\n"):rep(80)
        local text = check()
        t:shot("offer")
        expect(text, "9.9.9 is available (you have " .. version .. ")", "a version published in the meantime is found")
        expect(text, "What's new\n• one bold link\n• Polish and a b\n• two (#14)\n\nWritten in C#, 2 * 3 * 4 = 24", "the notes are readable")
        t:check(not text:find("hidden"), "GitHub's comments are left out")
        for _, label in ipairs{ "Cancel", "Update now" } do
            local entry = t:find_text("^" .. label .. "$")
            t:check(entry and entry.box and entry.box.y + entry.box.h <= require("device").screen:getHeight(),
                "the button " .. label .. " is on the screen")
        end
        t:tap_text("^Cancel$")
        t:eq(github.count_requests(), 2, "nothing is downloaded after Cancel")
        for _, tag in ipairs{ "6.4.0-beta.1", "0.9", version .. "-rc.1", "nightly" } do
            release.version = tag
            local is_newer = tag == "6.4.0-beta.1" and version:find("^6%.[0-3]%.")
            expect(check(), is_newer and "is available" or "up to date", "version " .. tag)
        end

    elseif t.variant == "no_notes" then
        release.version, release.notes = "9.9.9", false
        expect(check(), "9.9.9 is available", "a release without a description is offered")
        t:check(t:find_text("^Update now$"), "with a button")

    elseif t.variant == "too_many" then
        release.answer = { 403, '{"message":"API rate limit exceeded for 192.0.2.1."}' }
        expect(check(), "try again in an hour", "too many requests")
        release.answer = { 500, "" }
        expect(check(), "error 500", "GitHub has a problem")

    elseif t.variant == "no_release" then
        release.answer = { 404, '{"message":"Not Found"}' }
        expect(check(), "No version has been published yet", "no release")

    elseif t.variant == "login_page" then
        for _, body in ipairs{ "<!DOCTYPE html><html><body>Please log in</body></html>", "", "[]", "null", '{"tag_name":1}' } do
            release.answer = { 200, body }
            expect(check(), "log in first", "an answer of somebody else: " .. body)
        end

    elseif t.variant == "unreachable" then
        release.answer = { "timeout" }
        expect(check(), "could not be reached (timeout)", "no answer")

    elseif t.variant == "slow" then
        release.version, release.delay = "9.9.9", 3
        local time = require("ui/time")
        local start = time.now()
        check(false)
        t:check(time.to_s(time.now() - start) < 5, "KOReader keeps reacting")
        t:check(t:find_text("Checking for updates"), "a message says what is happening")
        t:shot("checking")
        t:tap(100, 100)
        t:check(t:find_text("Update check cancelled"), "a tap cancels")
        t:wait(4)
        t:check(not t:find_text("is available"), "and no window opens by itself afterwards")

    elseif t.variant == "old_koreader" then
        package.loaded["ffi/archiver"] = nil
        package.preload["ffi/archiver"] = function()
            error("not found")
        end
        release.version = "9.9.9"
        check()
        t:tap_text("^Update now$")
        t:check(t:find_text("This version of KOReader cannot unpack updates"), "KOReader is too old for updates")
        t:eq(github.count_requests(), 1, "nothing is downloaded in vain")
    end
end
