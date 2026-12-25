local _ = require("gettext")

return setmetatable({
	fullname = _("Floating Dictionary"),
	description = _("Long-press a word to read what your dictionaries say about it, in a small card beside the word."),
	version = "6.6.0", -- installed copies compare this and the tag of a release with theirs
}, {
	-- Since v2026.07 KOReader takes the name from the folder, and logs a warning when
	-- it comes across one in here. Older versions ask for it, to switch the plugin
	-- back on.
	__index = { name = "floatingdictionary" },
})
