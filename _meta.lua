local _ = require("gettext")

return setmetatable({
	fullname = _("Floating Dictionary"),
	description = _([[Shows a compact Floating Dictionary before opening the full dictionary popup.]]),
	version = "6.2.5", -- installed copies compare this and the tag of a release with theirs
}, {
	-- Since v2026.07 KOReader takes the name from the folder, and logs a warning when
	-- it comes across one in here. Older versions ask for it, to switch the plugin
	-- back on.
	__index = { name = "floatingdictionary" },
})
