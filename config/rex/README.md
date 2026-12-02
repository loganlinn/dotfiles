# Rex configuration

The checkout lives at `~/.dotfiles`. Mise installs command-line dependencies;
Amber installs and loads Lua plugins. Both are needed for sex and rex-fingers.
Configuration loading never downloads plugins.

## Bootstrap

Install Rex and Git first. On macOS, install Rex in `/Applications` or
`~/Applications` and start the app. The `bin/rex` wrapper finds its bundled CLI;
no privileged symlink is needed. Building Go tools requires the platform's
developer tools (Xcode Command Line Tools on macOS).

From a fresh checkout:

```sh
cd ~/.dotfiles
./bin/mise trust
./bin/mise run --skip-tools rex:bootstrap
```

The checked-in mise wrapper installs mise if necessary. `--skip-tools` prevents
the task runner from installing unrelated global tools before bootstrap starts;
the bootstrap script explicitly installs its dependencies. It applies the mise
configuration, installs tools and Amber, links the Rex configuration, registers
Amber, installs missing plugins, restores locked revisions, and checks the result.
Reruns reuse installations; dirty plugin checkouts are not discarded.

Finally, `rex skill setup` installs or updates Rex's skills and supported hooks
for detected agents. If none are detected, it installs the shared skill. Rerun
bootstrap after installing another agent. Existing session-naming preferences
are preserved, and conflicting skills are not overwritten. Follow any hook
approval instructions printed by Rex; `bin/rex skill status` shows integration
status.

This deployment uses `~/.config/mise` and `~/.config/rex`. Run without overrides
for `XDG_CONFIG_HOME` or `REX_CONFIG`. Amber respects `XDG_DATA_HOME`; mise's shims
respect `MISE_DATA_DIR` and `XDG_DATA_HOME`. Use consistent values in the shell
and the Rex server's environment.

Activate mise in your shell to expose the tools and the dotfiles wrappers outside
this repository. For the current zsh session:

```sh
eval "$(~/.dotfiles/bin/mise activate zsh)"
```

Enable Remote Control in Rex Settings → Rex Server for sex to switch sessions.
The bootstrap's final `sex doctor` reports whether connected clients allow it.
A missing `sesh.toml` is fine: sesh uses defaults and zoxide's directory history.

## Maintenance

`plugins.lua` contains both plugin declarations and their setup options.
Executable versions live in `../mise/conf.d/tools.toml`; keep plugin versions
compatible when changing them. `bin/rex-sex` supplies mise shims on PATH even
when the GUI server did not inherit shell activation.

Amber writes directly to `~/.dotfiles/config/rex/amber-lock.json`, because its
atomic writes would replace a symlink. Commit this file with plugin changes.
After changing a plugin's version declaration, run `bin/amber update owner/repo`
from the repository root and review the lockfile. Bootstrap restores those exact
commits. `bin/amber self-update` updates Amber's CLI and Lua library together.

```sh
./bin/mise run --skip-tools rex:check
./bin/mise run --skip-tools rex:build
```

`rex:check` checks the configuration, Amber, and sex. `rex:build` installs its Lua
compiler through mise and compiles `../rex-fnl/init.fnl` into `init_fnl.lua`, then
checks that deployed config. Commit the source and generated output together.
The `use_fnl` switch in `init.lua` selects these bindings; both paths share
`plugins.lua`. Neither check nor build reloads the running server.
