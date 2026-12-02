-- Amber owns Lua modules; mise owns their executable dependencies.
local home = assert(os.getenv("HOME"))
local data = os.getenv("XDG_DATA_HOME") or (home .. "/.local/share")
local mise_data = os.getenv("MISE_DATA_DIR") or (data .. "/mise")
local amber = dofile(data .. "/rex/amber/amber.lua")

amber.setup({
	-- Amber replaces this file atomically, so write to the repository itself.
	lockfile = home .. "/.dotfiles/config/rex/amber-lock.json",
	plugins = {
		{ "rtuszik/sex", version = "v0.5.0", opts = { bin = home .. "/.dotfiles/bin/rex-sex" } },
		{
			"xeind/rex-fingers",
			version = "v0.4.1",
			opts = {
				binary = mise_data .. "/shims/rex-fingers",
				alphabet = "abdefghjkloprstuvwxyz",
				hint_style = "30;42",
			},
		},
	},
})
