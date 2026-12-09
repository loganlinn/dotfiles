-- Canary: true loads init_fnl.lua, built from config/rex-fnl by `mise run rex:build`,
-- in place of the rest of this file.
local use_fnl = false
if use_fnl then
	rex.log("config: loading init_fnl.lua, the Fennel build")
	require("init_fnl")
	return
end

-- https://github.com/rtuszik/sex
require("plugins")
rex.bind("ctrl+shift+space>space", "sex_pick")
rex.bind("ctrl+shift+space>l", "sex_last")
rex.bind("ctrl+shift+space>a", "sex_activity")

local NF_OCT_REPO = ""
local NF_PL_BRANCH = ""

local function slug_for_remote(url)
	local path
	if url:match("^%a[%w+.-]*://") then
		path = url:match("^%a[%w+.-]*://[^/]*(/[^?#]*)")
	else
		-- Git also accepts scp-style remotes, including bracketed IPv6 hosts.
		path = url:match("^[^/]*%]:/*(.*)$") or url:match("^[^/:]+:/*(.*)$") or url
	end
	local owner, repo = (path or ""):match("^/*([^/]+)/+([^/]+)")
	if not owner or owner == "." or owner == ".." then return end
	repo = repo:gsub("%.git$", "")
	if repo ~= "" and repo ~= "." and repo ~= ".." then return owner .. "/" .. repo end
end

local function session_name_for_path(args)
	local path = assert(args.path, "Missing directory")
	assert(path:sub(1, 1) == "/", "Expected an absolute directory")
	local remotes = assert(rex.exec({ "git", "-C", path, "remote", "-v" }))
	if remotes.ok then
		local first
		for line in remotes.stdout:gmatch("[^\n]+") do
			local name, url = line:match("^(%S+)\t(.+) %(fetch%)$")
			if url then
				local slug = slug_for_remote(url)
				if slug and name == "origin" then return slug, true end
				first = first or slug
			end
		end
		if first then return first, true end
	end
	path = path:gsub("/+$", "")
	return path:match("([^/]+/[^/]+)$") or path:match("([^/]+)$") or "/", remotes.ok
end

local function session_rename_label_for_path(args)
	local name, is_git_repo = session_name_for_path(args)
	if is_git_repo then return NF_OCT_REPO .. " " .. name end
	return name
end

rex.action({
	name = "open_directory_session",
	title = "New Session in Directory",
	category = "Sessions",
	args = { path = "string" },
	run = function(_, args)
		local session = assert(rex.call("session.create", {
			label = session_name_for_path(args),
			initial_windows = {{ layout = rex.layout.block({
				flavor = "com.superlogical.terminal.shell", options = { cwd = args.path },
			}) }},
		}))
		rex.client.queue("session.select", { session_id = session.session_id })
	end,
})

local function pane_path(session_id, block_id)
	local block = { session_id = session_id, block_id = assert(block_id, "No focused pane") }
	local terminal = "com.superlogical.terminal"
	local process, err = rex.block.call(terminal, "process", block)
	if not process then return nil, err end
	local cwd = process.foreground and process.foreground.cwd
	if cwd and cwd ~= "" then return cwd end

	local info, pwd_err = rex.block.call(terminal, "pwd", block)
	if not info then return nil, pwd_err end
	local pwd = info.pwd
	if not pwd or pwd == "" then return nil, "Focused pane has no working directory" end
	local encoded = pwd:match("^file://[^/]*(/.*)$")
	if encoded then return (encoded:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end)) end
	return pwd
end

local function focused_pane_path(ctx)
	return assert(pane_path(ctx.session_id, ctx.block_id))
end

-- GUI-launched Rex servers inherit launchd's minimal PATH without Homebrew, Nix, or mise.
local exec_env = (function()
	local home = os.getenv("HOME") or ""
	local user = os.getenv("USER")
	local data = os.getenv("XDG_DATA_HOME") or (home .. "/.local/share")
	local mise_shims = (os.getenv("MISE_DATA_DIR") or (data .. "/mise")) .. "/shims"
	local dirs = { "/opt/homebrew/bin", "/usr/local/bin" }
	if user and user ~= "" then dirs[#dirs + 1] = "/etc/profiles/per-user/" .. user .. "/bin" end
	dirs[#dirs + 1] = "/run/current-system/sw/bin"
	if home ~= "" then
		dirs[#dirs + 1] = home .. "/.nix-profile/bin"
		dirs[#dirs + 1] = mise_shims
		dirs[#dirs + 1] = home .. "/.dotfiles/bin"
	end
	dirs[#dirs + 1] = os.getenv("PATH") or "/usr/bin:/bin:/usr/sbin:/sbin"
	return { PATH = table.concat(dirs, ":") }
end)()

local function branch_label_for_path(path)
	local result = assert(rex.exec({ "git", "-C", path, "branch", "--show-current" }))
	if not result.ok then return nil, result.stderr end
	local branch = result.stdout:match("^[^\r\n]+")
	if not branch then return nil, "Detached HEAD has no branch name" end
	-- gh pr view picks the PR for the branch checked out in cwd; no PR or no gh means no suffix.
	local pr = rex.exec({ "gh", "pr", "view", "--json", "number" }, { cwd = path, env = exec_env, timeout = 5 })
	local number = pr and pr.ok and pr.stdout:match('"number"%s*:%s*(%d+)')
	return NF_PL_BRANCH .. " " .. branch .. (number and (" (#" .. number .. ")") or "")
end

local function prompt_rename(session_id, window_id, value)
	local title = window_id and "Rename tab" or "Rename session"
	if rex.ui and rex.ui.input then
		local label, reason, detail = rex.ui.input({ title = title, value = value, confirm = "Rename" })
		if label == nil then
			if reason == "cancelled" or reason == "timeout" then return end
			error(detail or reason)
		end
		if not label:match("%S") then return end
		if window_id then
			assert(rex.session.set_window_label({ session_id = session_id, window_id = window_id, label = label }))
		else
			assert(rex.session.set_label({ session_id = session_id, label = label }))
		end
		return
	end

	-- Older Rex servers lack rex.ui.input; capture the target before the floating pane takes focus.
	local command = { "/bin/zsh", "-lc", [=[
		label=$(gum input --value="$1" --char-limit=128 --no-show-help) || exit
		[[ $label == *[^[:space:]]* ]] || exit 0
		if [[ -n $3 ]]; then
			exec rex window rename -s "$2" -- "$3" "$label"
		fi
		exec rex session rename -- "$2" "$label"
	]=], "rename", value, session_id, window_id or "" }
	assert(rex.session.new_layer({
		session_id = session_id, window_id = window_id, focus = true,
		bounds = { 0.2, 0.44, 0.6, 0.12 },
		layout = rex.layout.block({
			flavor = "com.superlogical.terminal.shell", label = title, options = { command = command },
		}),
	}))
end

rex.action({
	name = "rename_session_from_pane",
	title = "Rename Session from Focused Pane Directory",
	category = "Sessions",
	run = function(ctx)
		local label = session_rename_label_for_path({ path = focused_pane_path(ctx) })
		prompt_rename(ctx.session_id, nil, label)
	end,
})
rex.bind("ctrl+shift+space>r>s", "rename_session_from_pane")

rex.action({
	name = "rename_tab_from_branch",
	title = "Rename Tab from Focused Pane Git Branch",
	description = "Apply the branch label immediately. Pass prompt=true to edit it first.",
	category = "Tabs",
	args = { prompt = "boolean?" },
	run = function(ctx, args)
		local label = assert(branch_label_for_path(focused_pane_path(ctx)))
		local pane = assert(rex.session.describe_block({ session_id = ctx.session_id, block_id = ctx.block_id }))
		local window_id = assert(pane.block.window_id, "Focused pane has no tab")
		if args.prompt then
			prompt_rename(ctx.session_id, window_id, label)
		else
			assert(rex.session.set_window_label({ session_id = ctx.session_id, window_id = window_id, label = label }))
		end
	end,
})
rex.bind("ctrl+shift+space>r>t", "rename_tab_from_branch", { prompt = true })

rex.action({
	name = "rename_tabs_from_branch",
	title = "Rename Tabs from Git Branch…",
	description = "Pick tabs in the session to label with their Git branch. Pass all=true to rename all of them immediately.",
	category = "Tabs",
	args = { all = "boolean?" },
	run = function(ctx, args)
		local view = assert(rex.session.view({ session_id = ctx.session_id }))
		local items, labels = {}, {}
		for index, window in ipairs(view.windows or {}) do
			local first_layer = window.layers and window.layers[1]
			local first_block = first_layer and first_layer.blocks and first_layer.blocks[1]
			local block_id = window.focused_block_id or (first_block and first_block.block_id)
			local path = block_id and pane_path(ctx.session_id, block_id)
			local label = path and branch_label_for_path(path)
			if label then
				local current = window.label or ""
				local changed = current ~= label
				labels[window.window_id] = label
				items[#items + 1] = {
					id = window.window_id,
					title = (current ~= "" and changed) and (current .. " → " .. label) or label,
					subtitle = path,
					detail = "#" .. index,
					icon = "branch",
					selected = changed,
				}
			end
		end
		assert(#items > 0, "No tabs in session are on a Git branch")

		if args.all then
			for _, item in ipairs(items) do
				if item.selected then
					assert(rex.session.set_window_label({
						session_id = ctx.session_id, window_id = item.id, label = labels[item.id],
					}))
				end
			end
			return
		end

		local title = "Rename tabs from Git branch"
		if rex.ui and rex.ui.pick then
			local picked, reason, detail = rex.ui.pick({
				title = title,
				placeholder = "Filter tabs",
				multiple = true,
				confirm = "Rename",
				items = items,
			})
			if picked == nil then
				if reason == "cancelled" or reason == "timeout" then return end
				error(detail or reason)
			end
			for _, window_id in ipairs(picked) do
				if labels[window_id] then
					assert(rex.session.set_window_label({
						session_id = ctx.session_id, window_id = window_id, label = labels[window_id],
					}))
				end
			end
			return
		end

		-- Older Rex servers lack rex.ui.pick; fall back to gum choose in a floating pane.
		local command = {
			"/bin/zsh", "-lc", [=[
				session=$1; shift
				gum choose --no-limit --no-show-help --header="Rename tabs from Git branch" --label-delimiter=$'\t' "$@" |
					while IFS=$'\t' read -r window_id label; do
						[[ -n $window_id ]] && rex window rename -s "$session" -- "$window_id" "$label"
					done
			]=], "rename-tabs", ctx.session_id,
		}
		local choices = {}
		for _, item in ipairs(items) do
			local display = (item.detail .. " " .. item.title):gsub("[\t\r\n]", " ")
			if item.selected and not display:find(",", 1, true) then
				command[#command + 1] = "--selected=" .. display
			end
			choices[#choices + 1] = display .. "\t" .. item.id .. "\t" .. labels[item.id]
		end
		command[#command + 1] = "--"
		for _, choice in ipairs(choices) do command[#command + 1] = choice end
		assert(rex.session.new_layer({
			session_id = ctx.session_id, focus = true,
			bounds = { 0.2, 0.25, 0.6, 0.5 },
			layout = rex.layout.block({
				flavor = "com.superlogical.terminal.shell", label = title, options = { command = command },
			}),
		}))
	end,
})
rex.bind("ctrl+shift+space>r>shift+t", "rename_tabs_from_branch")

rex.action({
	name = "new_zoxide_session",
	title = "New Session from Directory",
	category = "Sessions",
	run = function(ctx)
		local command = { "/bin/zsh", "-lc", [[
			dir=$(zoxide query -i) || exit
			[ -d "$dir" ] || exit 1
				exec rex -C "$1" do open_directory_session "path=$dir"
		]], "zoxide-picker", ctx.client_id }
		assert(rex.session.new_layer({
			focus = true,
			bounds = { 0.1, 0.1, 0.8, 0.8 },
			layout = rex.layout.block({
				flavor = "com.superlogical.terminal.shell",
				label = "Pick directory",
				options = { command = command },
			}),
		}))
	end,
})
rex.bind("ctrl+shift+space>z", "new_zoxide_session")

local function hint(key, patterns, action)
	rex.bind("ctrl+shift+" .. key, "rex_fingers", { patterns = patterns, main_action = action })
end

local paths = "path,quoted-path,file-line"
local urls = "url,markdown-url"
hint("e", urls .. "," .. paths, ":open:")
hint("f", paths, ":paste:")
hint("o>e", urls, ":open:")
hint("o>f", paths, ":open:")
hint("o>i", paths, ":open:")
hint("o>n", "file-line", ":open:")
hint("p>a", "ip,ipv6", ":paste:")
hint("p>e", urls, ":paste:")
hint("p>f", paths, ":paste:")
hint("p>h", "sha", ":paste:")
hint("p>i", "ip,ipv6", ":paste:")
hint("p>n", "file-line", ":paste:")
hint("p>p", "digit", ":paste:")
hint("p>shift+e", urls, ":open:")
hint("p>shift+f", paths, ":open:")
hint("p>u", "uuid", ":paste:")
hint("p>v", "semver", ":paste:")
hint("p>y", urls, ":paste:")
hint("y>e", urls, ":copy:")
hint("y>f", paths, ":copy:")
hint("y>h", "sha", ":copy:")
hint("y>i", "ip,ipv6", ":copy:")
hint("y>n", "file-line", ":copy:")
hint("y>u", "uuid", ":copy:")
hint("y>v", "semver", ":copy:")

local function last_command(text)
	-- shortcut: match Starship's blank line, context line and input line until Rex exposes prompt marks.
	text = "\n\n" .. text
	local pending, first, last
	for boundary, input in text:gmatch("()\n\n[^\n]+\n([^\n]+)") do
		local line = " " .. input:gsub("❮", "❯") .. " "
		local _, arrow_end = line:find(" ❯ ", 1, true)
		if arrow_end then
			if pending then first, last = pending, boundary end
			pending = line:find("%S", arrow_end + 1) and boundary + 2
		end
	end
	if not first then error("No completed command found between Starship prompts", 0) end
	return text:sub(first, last)
end

rex.action({
	name = "copy_last_command",
	title = "Copy Last Command and Output",
	run = function(ctx)
		local terminal = "com.superlogical.terminal"
		local page = assert(rex.block.call(terminal, "format", {
			session_id = ctx.session_id, block_id = assert(ctx.block_id, "No focused pane"),
			format = "text", trim = true, unwrap = true, max_bytes = 983040,
		}))
		local parts, offset = { page.content }, #page.content
		local id = page.id
		while id and not page.eof do
			page = assert(rex.block.call(terminal, "blob_read", {
				session_id = ctx.session_id, block_id = ctx.block_id, id = id, offset = offset,
			}))
			parts[#parts + 1] = page.data
			offset = offset + #page.data
		end
		local copied = assert(rex.exec({ "pbcopy" }, {
			env = { LC_CTYPE = "UTF-8" }, stdin = last_command(table.concat(parts)),
		}))
		if not copied.ok then error(copied.stderr, 0) end
	end,
})
rex.bind("ctrl+shift+y>c", "copy_last_command")

rex.action({
	name = "copy_session_id",
	title = "Copy Session ID",
	run = function(ctx)
		local session_id = assert(ctx.session_id, "No active session")
		local copied = assert(rex.exec({ os.getenv("HOME") .. "/.dotfiles/bin/cb", session_id }, {
			env = { LC_CTYPE = "UTF-8" },
		}))
		if not copied.ok then error(copied.stderr, 0) end
	end,
})
rex.bind("ctrl+shift+y>r>b", "pane.copy_id")
rex.bind("ctrl+shift+y>r>s", "copy_session_id")

----

rex.bind("cmd+shift+ctrl+[", "session.previous")
rex.bind("cmd+shift+ctrl+]", "session.next")
-- rex.bind("cmd+shift+ctrl+1", "session.select", { index = 1 })
-- rex.bind("cmd+shift+ctrl+2", "session.select", { index = 2 })
-- rex.bind("cmd+shift+ctrl+3", "session.select", { index = 3 })
-- rex.bind("cmd+shift+ctrl+4", "session.select", { index = 4 })
-- rex.bind("cmd+shift+ctrl+5", "session.select", { index = 5 })
-- rex.bind("cmd+shift+ctrl+6", "session.select", { index = 6 })
-- rex.bind("cmd+shift+ctrl+7", "session.select", { index = 7 })
-- rex.bind("cmd+shift+ctrl+8", "session.select", { index = 8 })
-- rex.bind("cmd+shift+ctrl+9", "session.select", { index = 9 })
-- rex.bind("cmd+shift+ctrl+0", "session.select", { index = 10 })
--
rex.bind("ctrl+shift+t", "client.tab.new")
rex.bind("ctrl+shift+[", "client.tab.previous")
rex.bind("ctrl+shift+]", "client.tab.next")
rex.bind("ctrl+shift+.", "client.tab.move", { direction = "forward" })
rex.bind("ctrl+shift+,", "client.tab.move", { direction = "backward" })
rex.bind("cmd+1", "client.tab.goto", { index = 1 })
rex.bind("cmd+2", "client.tab.goto", { index = 2 })
rex.bind("cmd+3", "client.tab.goto", { index = 3 })
rex.bind("cmd+4", "client.tab.goto", { index = 4 })
rex.bind("cmd+5", "client.tab.goto", { index = 5 })
rex.bind("cmd+6", "client.tab.goto", { index = 6 })
rex.bind("cmd+7", "client.tab.goto", { index = 7 })
rex.bind("cmd+8", "client.tab.goto", { index = 8 })
rex.bind("cmd+9", "client.tab.goto", { index = 9 })
rex.bind("cmd+0", "client.tab.goto", { index = 10 })
rex.bind("ctrl+shift+f2", "client.palette.toggle")
rex.bind("ctrl+shift+f5", "client.config.reload")
rex.bind("ctrl+shift+f11", "client.window.fullscreen.toggle")
rex.bind("ctrl+shift+1", "client.tab.goto", { index = 1 })
rex.bind("ctrl+shift+2", "client.tab.goto", { index = 2 })
rex.bind("ctrl+shift+3", "client.tab.goto", { index = 3 })
rex.bind("ctrl+shift+4", "client.tab.goto", { index = 4 })
rex.bind("ctrl+shift+5", "client.tab.goto", { index = 5 })
rex.bind("ctrl+shift+6", "client.tab.goto", { index = 6 })
rex.bind("ctrl+shift+7", "client.tab.goto", { index = 7 })
rex.bind("ctrl+shift+8", "client.tab.goto", { index = 8 })
rex.bind("shift+cmd+r", "client.config.reload")
rex.bind("shift+cmd+-", "client.font.decrease")
rex.bind("shift+cmd+0", "client.font.reset")

rex.bind("ctrl+shift+c", "pane.copy")
rex.bind("ctrl+shift+v", "pane.paste")
rex.bind("ctrl+shift+w", "pane.close")
rex.bind("ctrl+shift+h", "pane.focus", { direction = "left" })
rex.bind("ctrl+shift+j", "pane.focus", { direction = "down" })
rex.bind("ctrl+shift+k", "pane.focus", { direction = "up" })
rex.bind("ctrl+shift+l", "pane.focus", { direction = "right" })
rex.bind("ctrl+shift+z", "pane.zoom")
rex.bind("ctrl+shift+enter", "pane.split.auto")
rex.bind("cmd+enter", "pane.split.auto")
rex.bind("cmd+left", "pane.split.left")
rex.bind("cmd+down", "pane.split.down")
rex.bind("cmd+up", "pane.split.up")
rex.bind("cmd+right", "pane.split.right")

rex.bind("cmd+alt+shift+enter", "pane.new_floating")
rex.bind("cmd+alt+enter", "pane.float")
rex.bind("cmd+alt+m", "pane.minimize_floating")
rex.bind("cmd+alt+shift+m", "pane.minimize_all_floating")

rex.bind("ctrl+shift+backspace", "pane.balance")
rex.bind("ctrl+shift+left", "pane.resize", { direction = "right" })
rex.bind("ctrl+shift+down", "pane.resize", { direction = "up" })
rex.bind("ctrl+shift+up", "pane.resize", { direction = "down" })
rex.bind("ctrl+shift+right", "pane.resize", { direction = "left" })

rex.bind("ctrl+shift+d>enter", "pane.move_to_new_tab")
rex.bind("ctrl+shift+d>shift+t", "client.tab.move_to_new_window")

-- -- kitty keyboard mode WIN, named win here: Rex mode names are lowercase (--on-unknown=beep: other keys do nothing). Escape leaves it by default.
-- rex.bind("ctrl+shift+q", "client.mode.enter", { name = "win" })
-- rex.bind("win/ctrl+shift+q", "client.mode.exit")
-- rex.bind("win/ctrl+c", "client.mode.exit")
-- rex.bind("win/ctrl+g", "client.mode.exit")
-- rex.bind("win/q", "client.mode.exit")
-- rex.bind("win/h", "pane.focus", { direction = "left" })
-- rex.bind("win/j", "pane.focus", { direction = "down" })
-- rex.bind("win/k", "pane.focus", { direction = "up" })
-- rex.bind("win/l", "pane.focus", { direction = "right" })
-- rex.bind("win/shift+h", "pane.move", { direction = "left" })
-- rex.bind("win/shift+j", "pane.move", { direction = "down" })
-- rex.bind("win/shift+k", "pane.move", { direction = "up" })
-- rex.bind("win/shift+l", "pane.move", { direction = "right" })
-- rex.bind("win/b", "pane.move", { direction = "down" })
-- rex.bind("win/s", "pane.resize", { amount = 2, direction = "up" })
-- rex.bind("win/ctrl+h", "pane.resize", { amount = 4, direction = "left" })
-- rex.bind("win/ctrl+j", "pane.resize", { amount = 2, direction = "down" })
-- rex.bind("win/ctrl+k", "pane.resize", { amount = 2, direction = "up" })
-- rex.bind("win/ctrl+l", "pane.resize", { amount = 4, direction = "right" })
-- rex.bind("win/ctrl+x", "pane.close")
-- rex.bind("win/x", "pane.close")
-- rex.mode("win", { exclusive = true })
