-- Unit tests for the parts that work without KOReader: FastDict, the text helpers and the page of the card.
-- Usage (from the plugin directory):
--   python3 test/make_fixture.py /tmp/fixture
--   luajit run_tests.lua /tmp/fixture
-- From FastDict by asxelot, https://github.com/asxelot/fastdict.koplugin, and changed for Floating Dictionary in 2026.
-- GNU General Public License, version 3: see LICENSES/GPL-3.0.txt.
package.path = "./?.lua;" .. package.path

T = { tests = {}, fixture_dir = arg[1] or error("usage: run_tests.lua <fixture_dir>") }

function T.add(name, fn)
    T.tests[#T.tests + 1] = { name = name, fn = fn }
end

function T.eq(got, expected, msg)
    if got ~= expected then
        error(string.format("%s\n  expected: %q\n  got:      %q",
            msg or "not equal", tostring(expected), tostring(got)), 2)
    end
end

function T.run()
    local failed = 0
    for _, t in ipairs(T.tests) do
        local ok, err = pcall(t.fn)
        if ok then
            io.write("PASS ", t.name, "\n")
        else
            failed = failed + 1
            io.write("FAIL ", t.name, "\n  ", tostring(err), "\n")
        end
    end
    io.write(string.format("%d/%d passed\n", #T.tests - failed, #T.tests))
    os.exit(failed == 0 and 0 or 1)
end

-- test files register themselves into T
for _, mod in ipairs({ "test_dictzip", "test_stardict", "test_engine", "test_textutil", "test_cardhtml" }) do
    dofile("test/" .. mod .. ".lua")
end

T.run()
