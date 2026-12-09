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

## Update

```sh
git -C ~/.dotfiles pull --ff-only
~/.dotfiles/install
```

The repository and installed configuration survive VM rebuilds when the home
directory is on a persistent volume.

Run `make test-install` from the checkout to exercise both profiles and the
bootstrap in temporary homes.
