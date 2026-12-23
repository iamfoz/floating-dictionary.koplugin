-- The icons that can stand on the buttons: those that come with the plugin, and the reader's own.
-- The own ones are in KOReader's folder for icons, because installers such as ZenPM replace the folder of a plugin as a
-- whole, with everything that was added to it.
local DataStorage = require("datastorage")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local md5 = require("ffi/sha2").md5
local util = require("util")

local Icons = {
	OWN_FOLDER = "icons/floatingdictionary", -- in KOReader's data folder
}

local BUNDLED_FOLDER = "floatingdictionary-images"
-- Up to 6.5.0, readers put icons that are named after a button in here, and all others into the folder above.
local OLD_FOLDER = "icons"

-- The MD5 sums of the icons that come with the plugin, or once did. Whatever else is in their folder is the reader's.
local BUNDLED = {
	["A+.svg"] = "e32eb85309223e61d990b74daae97283",
	["A.svg"] = "56f1ce84e152f60f28a3b5deeabd30f2",
	["CAJA.svg"] = "254c95e831852700db6f5ae6aa7cd212",
	["FLECHA DERECHA.svg"] = "770d9012c00bc4f02733ec6d4151f0ee",
	["FLECHA IZQUIERDA.svg"] = "cf659f335b6ffb7882478d50d46200cf",
	["FULLTEXT.svg"] = "98eedef45ad121580fac9a37789f8e15",
	["LUPA.svg"] = "38c5f546cda8095352e8aa32662c5d2d",
	["RESALTADOR.svg"] = "a2e5ff77bb861944d56eaffacc2398a2",
	["TRADUCTOR.svg"] = "374ba3c7bef4b8fce908a9761b165235",
	["VOCABULARIO.svg"] = "6e4ba98fd07c1d07101e37af117eb662",
	["WIKIPEDIA.svg"] = "bf602c1b6357be75fb8b30be4ddb4081",
}

local function getOwnFolder()
	return DataStorage:getDataDir() .. "/" .. Icons.OWN_FOLDER
end

local function isFile(path)
	return lfs.attributes(path, "mode") == "file"
end

-- The names of the files in a folder, or an empty list if it is missing or cannot be read.
local function getFiles(folder)
	local files = {}
	local ok, get_next, dir = pcall(lfs.dir, folder)
	if ok then
		for name in get_next, dir do
			if isFile(folder .. "/" .. name) then
				table.insert(files, name)
			end
		end
	end
	return files
end

-- The path of an icon, or nil. One of the reader's takes the place of ours with the same name.
function Icons.find(plugin_path, file)
	for _i, folder in ipairs({ getOwnFolder(), plugin_path .. "/" .. BUNDLED_FOLDER }) do
		if isFile(folder .. "/" .. file) then
			return folder .. "/" .. file
		end
	end
end

-- An icon that is named after its button, such as "highlight.svg". Nobody has to choose it.
function Icons.findForButton(plugin_path, action_id)
	for _i, folder in ipairs({ getOwnFolder(), plugin_path .. "/" .. OLD_FOLDER }) do
		for _j, name in ipairs({ action_id, "floatingdictionary." .. action_id }) do
			for _k, extension in ipairs({ ".svg", ".png" }) do
				local path = folder .. "/" .. name .. extension
				if isFile(path) then
					return path
				end
			end
		end
	end
end

-- The names of the files to choose from, in alphabetical order.
function Icons.getNames(plugin_path)
	local names, seen = {}, {}
	for _i, folder in ipairs({ getOwnFolder(), plugin_path .. "/" .. BUNDLED_FOLDER }) do
		for _j, name in ipairs(getFiles(folder)) do
			if name:lower():match("%.svg$") and not seen[name] then
				seen[name] = true
				table.insert(names, name)
			end
		end
	end
	table.sort(names, function(a, b)
		return a:lower() < b:lower()
	end)
	return names
end

-- Once after KOReader has started: what the reader has put into the plugin's folder moves to where it outlives the plugin.
-- Whatever cannot be moved stays, and is found there, too. Nothing is overwritten: an icon whose name is already taken in
-- the new place stays as well.
local has_moved = false
function Icons.moveOwn(plugin_path)
	-- In a clone of the repository, a new icon is one that is being drawn for the plugin.
	if has_moved or lfs.attributes(plugin_path .. "/.git") then
		return
	end
	has_moved = true
	for _i, folder in ipairs({ OLD_FOLDER, BUNDLED_FOLDER }) do
		folder = plugin_path .. "/" .. folder
		for _j, name in ipairs(getFiles(folder)) do
			local path, new_path = folder .. "/" .. name, getOwnFolder() .. "/" .. name
			local extension = name:lower():match("%.(%w+)$")
			if (extension == "svg" or extension == "png") and not lfs.attributes(new_path)
				and not (BUNDLED[name] and BUNDLED[name] == md5(util.readFromFile(path, "rb") or "")) then
				util.makePath(getOwnFolder())
				local ok, reason = os.rename(path, new_path)
				logger.info("FloatingDictionary: the icon", name, ok and "is now in " .. Icons.OWN_FOLDER or "stays:", reason or "")
			end
		end
	end
end

return Icons
