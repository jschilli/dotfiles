# dotfiles

Jeff's Git, shell, terminal, and developer-tool configuration.

## Set up a new Mac

If you want the same global instructions for Claude Code, Codex, and Gemini,
transfer the approved file to the Mac privately before running the installer.
For example, with Remote Login enabled on the Mac and a verified SSH host key,
run this from a trusted computer that already has the file. Substitute the Mac's
SSH address.

```sh
mac=your-user@your-mac.local
staging=$(ssh "$mac" 'umask 077; mktemp -d "$HOME/.agent-setup.XXXXXXXX"') &&
  scp "$HOME/.agents/AGENTS.md" "$mac:$staging/AGENTS.md" &&
  printf '%s/AGENTS.md\n' "$staging"
```

On the Mac, set `agent_file` to the printed path and paste this command into
Terminal. The installer downloads the public bootstrap, clones the dotfiles into
`~/.dotfiles`, and runs the macOS profile.

```sh
agent_file="$HOME/.agent-setup.REPLACE_ME/AGENTS.md"
bootstrap=$(mktemp) &&
  /usr/bin/curl -fsSL https://raw.githubusercontent.com/jschilli/dotfiles/main/install.sh -o "$bootstrap" &&
  /bin/sh "$bootstrap" --agent-instructions "$agent_file"
```

Omit `--agent-instructions "$agent_file"` when `~/.agents/AGENTS.md` is already
on the Mac or to set up the Mac before transferring the instructions. The
installer reports when it has no private file. To add the file later, run
`~/.dotfiles/install --without-tools --agent-instructions "$agent_file"`.

The installer copies a supplied file to `~/.agents/AGENTS.md` with private
permissions and links `~/.claude/CLAUDE.md`, `~/.codex/AGENTS.md`, and
`~/.gemini/AGENTS.md` to it. It preserves matching links and stops on
conflicting files or links. Verify the three paths point to the canonical
file before removing the staged copy. The public repository contains the
bootstrap and configuration only.

If Git asks for Apple Command Line Tools, run `xcode-select --install` and
finish the installation. If Git asks you to accept the Xcode license, run
`sudo xcodebuild -license` to review it. Rerun the bootstrap after resolving
the prompt.
Homebrew and some apps may ask for administrator approval. Finish app sign-ins
and macOS permission prompts in the apps when you first open them. If a cask
blocks installation, resolve the prompt and rerun the installer. It reuses the
installed configuration and packages.

The macOS profile installs Homebrew if needed, runs the tracked Brewfile,
provisions Node LTS and npm through nvm if no nvm default is usable, and installs
Herdr with its Claude Code and Codex integrations. It adds one source line to a
local `~/.zshrc` so endpoint-managed settings can stay in that file. Open a
new Terminal session after installation. Use `--without-tools` to apply
configuration without downloading tools. Other managed dotfiles refuse to
replace existing regular files or unrelated symlinks.

The Brewfile scopes third-party Homebrew trust to the iTermocil formula.
Neofetch and VMware Fusion are no longer available under their Homebrew names.
The Brewfile installs the IBM Plex Mono, Sans, Sans Condensed, and Serif casks.

## Install on a Linux development VM

Requirements are Git, Make, and curl. Clone into the persistent home directory.

```sh
git clone https://github.com/jschilli/dotfiles.git ~/.dotfiles
make -C ~/.dotfiles linux
```

The Linux profile installs a portable Zsh and login-shell environment, a
Linux-safe Git configuration, Herdr, and the Claude Code and Codex Herdr
integrations. It keeps an existing Herdr config. The same
`--agent-instructions FILE` option works on Linux.

## Shared agent skills (profile-scoped sync)

`Skillsfile.json` declares shared coding-agent skills scoped by machine profile:

- `personal`: `jschilli/agent-skills` plus public upstream skill repositories only
  (zero `warmhub/*`, `warmhub-labs/*`, `warmautomation/*`, or work-only repos).
  Intended for personal machines, Home OS nodes, and Linux orbit hosts.
- `work`: `personal` plus WarmHub and work-only skill repositories.

### Configure profile and run sync

`bin/sync-agent-skills` fails closed unless you pass `--profile <personal|work>`
or configure `~/.config/dotfiles/skill-profile`.

```sh
mkdir -p "$HOME/.config/dotfiles"
printf 'personal\n' > "$HOME/.config/dotfiles/skill-profile"

# Safe preview (default mode is --dry-run)
~/.dotfiles/bin/sync-agent-skills --dry-run

# Apply installs and project relative symlinks into ~/.claude/skills and ~/.gemini/skills
~/.dotfiles/bin/sync-agent-skills --profile personal --apply

# Apply and remove unmanaged canonical skills plus stale broken projection symlinks
~/.dotfiles/bin/sync-agent-skills --profile personal --apply --prune
```

Installed skills live canonically in `~/.agents/skills` and are projected as
relative symlinks (`../../.agents/skills/<name>`) into both `~/.claude/skills`
and `~/.gemini/skills` so Claude Code, Codex, and Antigravity discover the same
set. Sync and `--prune` never modify `~/.gemini/config/skills`,
`~/.agents/.orca-skill-digests` (or any skill listed there), or
`~/.orca/bots/*/skills/`.

### Personal `AGENTS.md` template

For personal or Home OS machines that should not receive work-specific global
instructions, install the tracked personal template:

```sh
~/.dotfiles/install --without-tools --agent-instructions ~/.dotfiles/agents/AGENTS.personal.md
```

### Periodic sync on macOS (`launchd`)

`launchd/com.jschilli.sync-agent-skills.plist` runs daily at 05:00 and at login
(`RunAtLoad`), pulling `~/.dotfiles` fast-forward and running
`sync-agent-skills --profile personal --apply --prune`. Because `launchd` does
not expand `~` or `$HOME` in `StandardOutPath`/`StandardErrorPath`, substitute
`__HOME__` when installing:

```sh
mkdir -p "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"
sed "s|__HOME__|$HOME|g" "$HOME/.dotfiles/launchd/com.jschilli.sync-agent-skills.plist" \
  > "$HOME/Library/LaunchAgents/com.jschilli.sync-agent-skills.plist"
launchctl bootstrap "gui/$(id -u)" "$HOME/Library/LaunchAgents/com.jschilli.sync-agent-skills.plist"
```

Logs write to `~/Library/Logs/sync-agent-skills.out.log` and
`~/Library/Logs/sync-agent-skills.err.log`.

### Periodic sync on Linux (`systemd` user timer)

For Linux orbit machines (Proxmox, NUC, MS-A2, etc.), install the user service
and timer units:

```sh
mkdir -p "$HOME/.config/systemd/user"
cp "$HOME/.dotfiles/systemd/sync-agent-skills.service" "$HOME/.config/systemd/user/"
cp "$HOME/.dotfiles/systemd/sync-agent-skills.timer" "$HOME/.config/systemd/user/"
systemctl --user daemon-reload
systemctl --user enable --now sync-agent-skills.timer
```

On headless Linux nodes where the user is not logged in interactively, also run
`loginctl enable-linger "$USER"` so user timers execute on schedule.

## Update

```sh
git -C ~/.dotfiles pull --ff-only
~/.dotfiles/install
```

The repository and installed configuration survive VM rebuilds when the home
directory is on a persistent volume.

Run `make test-install` and `make test-skills` from the checkout to exercise
the installer, bootstrap, and profile-scoped skill sync in isolated temporary
homes.
