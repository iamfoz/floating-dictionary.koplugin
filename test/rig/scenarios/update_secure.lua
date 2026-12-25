-- An update only comes from a server that can prove to be GitHub. All connections lead to a server on this computer, as
-- they would if somebody on the same Wi-Fi answered for GitHub. The encryption and the requests are the real ones.
--@variants github self_signed other_names other_redirect proxy no_certificates
--@expect FloatingDictionary: no (check for updates|update)
return function(t)
    local lfs = require("libs/libkoreader-lfs")
    local https, http, socket = require("ssl.https"), require("socket.http"), require("socket")
    local github = t:load("releases")
    local folder = t:plugin().path:gsub("/+$", "")
    local names = ({
        self_signed = "self-signed api.github.com github.com '*.githubusercontent.com'",
        other_names = "'*.com' '*.api.github.com' notapi.github.com api.github.com.example.org",
        other_redirect = "api.github.com github.com githubusercontent.com '*.release-assets.githubusercontent.com'",
    })[t.variant] or "API.github.com github.com '*.githubusercontent.com'"

    local site = t.out .. "/site"
    lfs.mkdir(site)
    local files = github.newer(github.files(folder), "9.9.9")
    files["main.lua"] = files["main.lua"] .. "\n-- FROM THE SERVER\n"
    -- Nothing of the new version may run before the restart.
    files["_meta.lua"] = "io.open('" .. t.out .. "/has_run', 'w'):close()\n" .. files["_meta.lua"]
    local zip = github.pack(files)
    github.write(site .. "/package.zip", zip)
    github.write(site .. "/release.json", require("json").encode{
        tag_name = "v9.9.9",
        body = "- Something new.",
        assets = { {
            name = "floatingdictionary.koplugin.zip",
            size = #zip,
            digest = "sha256:" .. require("ffi/sha2").sha256(zip),
            browser_download_url = "https://github.com/iamfoz/floating-dictionary.koplugin/releases/download/v9.9.9/floatingdictionary.koplugin.zip",
        } },
    })
    os.execute(("python3 -I '%s/tls_server.py' '%s' %s >'%s/server.log' 2>&1 &"):format(os.getenv("FD_RIG"), site, names, site))
    local port = t:wait_for(function()
        return tonumber(github.read(site .. "/port") or "")
    end, 15)
    if not t:check(port, "the server runs") then
        return
    end

    local probe = socket.tcp()
    local methods = getmetatable(probe).__index
    probe:close()
    local connect = methods.connect
    methods.connect = function(self)
        return connect(self, "127.0.0.1", port)
    end
    local NetworkMgr = require("ui/network/manager")
    for _, name in ipairs{ "isOnline", "isConnected", "isWifiOn" } do
        NetworkMgr[name] = function()
            return true
        end
    end
    -- The authority of the test in place of the real ones. Up to v2026.07.2 KOReader did not compare the names itself.
    local tcp = https.tcp
    https.tcp = function(params)
        params.cafile = site .. "/ca.pem"
        return tcp(params)
    end
    pcall(function()
        require("ssl.core").setmethod("checkhostname", function() return true end)
    end)
    if t.variant == "proxy" then
        http.PROXY = "http://127.0.0.1:" .. port
    elseif t.variant == "no_certificates" then -- like v2025.10
        local attributes = lfs.attributes
        lfs.attributes = function(path, ...)
            if type(path) == "string" and path:find("%.crt$") or path == "/etc/ssl/ca-bundle.pem" or path == "/etc/ssl/cert.pem" then
                return nil
            end
            return attributes(path, ...)
        end
    end

    local function text()
        local texts = {}
        for _, entry in ipairs(t:texts(true)) do
            table.insert(texts, entry.text)
        end
        return (table.concat(texts, " | "):gsub("\n", " "))
    end
    local function wait_for(...)
        local patterns = { ... }
        return t:wait_for(function()
            for _, pattern in ipairs(patterns) do
                if t:find_text(pattern) then
                    return true
                end
            end
        end, 25)
    end

    t:tap_row(t:open_menu("Floating Dictionary"), "Check for updates")
    wait_for("^Update now$", "Could not check")
    t:shot("check")
    local is_offered = t:find_text("^Update now$")
    if t.variant == "github" or t.variant == "other_redirect" then
        if not t:check(is_offered, "the release is offered -- " .. text():sub(1, 200)) then
            return
        end
        t:tap_text("^Update now$")
        wait_for("Restart KOReader", "not installed")
        t:shot("update")
    else
        t:check(not is_offered, "the release is not offered")
        t:check(not github.read(site .. "/requests.txt"), "the server is told nothing")
    end
    local wanted = ({
        github = "updated to 9.9.9",
        proxy = http.PROXY and "Could not check",
        no_certificates = "cannot check that an update comes from GitHub",
    })[t.variant] or "could not prove that it is GitHub"
    t:check(text():find(wanted, 1, true), "the reader is told: " .. wanted .. " -- " .. text():sub(1, 300))
    local main = github.read(folder .. "/main.lua")
    t:eq(main:find("FROM THE SERVER", 1, true) ~= nil, t.variant == "github", "whether the new version is installed")
    t:check(not lfs.attributes(t.out .. "/has_run"), "nothing of the new version has run")
end
