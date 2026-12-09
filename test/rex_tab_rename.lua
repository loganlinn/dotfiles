-- Run from the repository root with lua test/rex_tab_rename.lua
package.path = "config/rex/?.lua;" .. package.path
package.loaded.plugins = true

for _, config in ipairs({ "config/rex/init.lua", "config/rex/init_fnl.lua" }) do
	local actions, bindings = {}, {}
	local suggestion, applied, gh
	local ctx = { session_id = "session", block_id = "caller" }
	rex = {
		log = function() end,
		action = function(action) actions[action.name] = action.run end,
		bind = function(key, action, args) bindings[key] = { action = action, args = args or {} } end,
		block = { call = function() return { foreground = { cwd = "/repo" } } end },
		exec = function(argv, opts)
			if argv[1] == "gh" then
				assert(opts and opts.env and opts.env.PATH and opts.env.PATH:find("/opt/homebrew/bin", 1, true), config)
				return gh and gh[opts.cwd] or { ok = false }
			end
			return { ok = true, stdout = "topic/checkout\n" }
		end,
		session = {
			describe_block = function(target)
				assert(target.block_id == ctx.block_id)
				return { block = { window_id = "callers-tab" } }
			end,
			set_window_label = function(target)
				assert(target.session_id == ctx.session_id and target.window_id == "callers-tab")
				applied = target.label
				return true
			end,
		},
		ui = {},
	}

	package.loaded.actions = nil
	dofile(config)
	local function expect(default, pr)
		gh = pr and { ["/repo"] = pr }
		rex.ui.input = function(prompt)
			suggestion = prompt.value
			return "edited title"
		end
		local binding = assert(bindings["ctrl+shift+space>r>t"])
		actions[binding.action](ctx, binding.args)
		assert(suggestion == default and applied == "edited title", config)

		rex.ui.input = function() error("unattended rename opened the editor") end
		for _, args in ipairs({ {}, { prompt = false } }) do
			applied = nil
			actions.rename_tab_from_branch(ctx, args)
			assert(applied == default, config)
		end
	end
	expect(" topic/checkout (#49055)", { ok = true, stdout = '{"number":49055,"url":"x"}' })
	expect(" topic/checkout (#49055)", { ok = true, stdout = '{\n  "number": 49055\n}' })
	expect(" topic/checkout", { ok = false, stderr = "no pull requests found" })
	expect(" topic/checkout", nil)

	local cwds = { b1 = "/repo-a", b2 = "/tmp", b3 = "/detached", b4 = "/repo-main", b5 = "/repo-b" }
	local branches = {
		["/repo-a"] = { ok = true, stdout = "topic/a\n" },
		["/tmp"] = { ok = false, stderr = "not a git repo" },
		["/detached"] = { ok = true, stdout = "" },
		["/repo-main"] = { ok = true, stdout = "main\n" },
		["/repo-b"] = { ok = true, stdout = "topic/b\n" },
	}
	local renamed, pick_prompt, layer_req
	rex.block.call = function(_, method, target)
		assert(method == "process")
		return { foreground = { cwd = cwds[target.block_id] } }
	end
	rex.exec = function(argv)
		return argv[1] == "gh" and { ok = false } or assert(branches[argv[3]])
	end
	rex.layout = { block = function(spec) return spec end }
	rex.session.view = function(target)
		assert(target.session_id == ctx.session_id)
		return {
			windows = {
				{ window_id = "w1", label = "Window 1", focused_block_id = "b1" },
				{ window_id = "w2", label = "Scratch", focused_block_id = "b2" },
				{ window_id = "w3", label = "Detached", focused_block_id = "b3" },
				{ window_id = "w4", label = " main", focused_block_id = "b4" },
				{ window_id = "w5", label = "Window 5", layers = { { blocks = { { block_id = "b5" } } } } },
			},
		}
	end
	rex.session.set_window_label = function(target)
		assert(target.session_id == ctx.session_id)
		renamed[#renamed + 1] = { window_id = target.window_id, label = target.label }
		return true
	end
	rex.session.new_layer = function(req)
		layer_req = req
		return true
	end

	local batch_binding = assert(bindings["ctrl+shift+space>r>shift+t"])
	assert(batch_binding.action == "rename_tabs_from_branch", config)

	renamed = {}
	rex.ui.pick = function(prompt)
		pick_prompt = prompt
		return { "w5" }
	end
	actions[batch_binding.action](ctx, batch_binding.args)
	assert(pick_prompt.multiple and #pick_prompt.items == 3, config)
	assert(pick_prompt.items[1].id == "w1" and pick_prompt.items[1].selected and pick_prompt.items[1].detail == "#1", config)
	assert(pick_prompt.items[2].id == "w4" and not pick_prompt.items[2].selected and pick_prompt.items[2].detail == "#4", config)
	assert(pick_prompt.items[3].id == "w5" and pick_prompt.items[3].selected and pick_prompt.items[3].detail == "#5", config)
	assert(#renamed == 1 and renamed[1].window_id == "w5" and renamed[1].label == " topic/b", config)

	renamed = {}
	rex.ui.pick = function() return nil, "cancelled" end
	actions.rename_tabs_from_branch(ctx, {})
	assert(#renamed == 0, config)

	renamed = {}
	rex.ui.pick = function() error("all=true opened the picker") end
	actions.rename_tabs_from_branch(ctx, { all = true })
	assert(#renamed == 2 and renamed[1].window_id == "w1" and renamed[2].window_id == "w5", config)

	rex.ui = nil
	actions.rename_tabs_from_branch(ctx, {})
	assert(layer_req and layer_req.layout.options.command[4] == "rename-tabs", config)

	assert(bindings["ctrl+shift+y>r>b"].action == "pane.copy_id", config)
	local copy_session_binding = assert(bindings["ctrl+shift+y>r>s"], config)
	assert(copy_session_binding.action == "copy_session_id", config)
	local copied_argv
	rex.exec = function(argv)
		copied_argv = argv
		return { ok = true, stdout = "" }
	end
	actions[copy_session_binding.action](ctx, copy_session_binding.args)
	assert(copied_argv[1]:sub(-17) == "/.dotfiles/bin/cb" and copied_argv[2] == ctx.session_id, config)
end
