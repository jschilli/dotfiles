#!/usr/bin/env sh
set -eu

repo_dir=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
scratch=$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-bootstrap.XXXXXX")
trap 'rm -rf -- "$scratch"' EXIT

export HOME="$scratch/home"
export BOOTSTRAP_FIXTURE_REPO="$repo_dir"
export BOOTSTRAP_FIXTURE_LOG="$scratch/calls"
mkdir -p "$HOME/.nvm" "$scratch/bin" "$scratch/private data"
export PATH="$scratch/bin:$PATH"
instructions="$scratch/private data/AGENTS.md"
printf 'synthetic coding instructions\n' >"$instructions"

cat >"$scratch/bin/git" <<'MOCK'
#!/bin/sh
case "$1" in
  --version) printf 'fixture git\n' ;;
  clone)
    [ "$2" = https://github.com/jschilli/dotfiles.git ] || exit 1
    ln -s "$BOOTSTRAP_FIXTURE_REPO" "$3" || exit 1
    printf 'cloned dotfiles\n' >>"$BOOTSTRAP_FIXTURE_LOG"
    ;;
  -C) printf '%s\n' https://github.com/jschilli/dotfiles.git ;;
  *) exit 1 ;;
esac
MOCK
cat >"$scratch/bin/uname" <<'MOCK'
#!/bin/sh
printf 'Darwin\n'
MOCK
for tool in brew herdr; do
  cat >"$scratch/bin/$tool" <<'MOCK'
#!/bin/sh
printf '%s %s\n' "${0##*/}" "$*" >>"$BOOTSTRAP_FIXTURE_LOG"
MOCK
done
cat >"$HOME/.nvm/nvm.sh" <<'MOCK'
nvm() {
  printf 'nvm %s\n' "$*" >>"$BOOTSTRAP_FIXTURE_LOG"
  [ "$1" = install ]
}
node() { printf 'node %s\n' "$*" >>"$BOOTSTRAP_FIXTURE_LOG"; }
npm() { printf 'npm %s\n' "$*" >>"$BOOTSTRAP_FIXTURE_LOG"; }
MOCK
chmod +x "$scratch/bin/"*

output=$scratch/output
"$repo_dir/install.sh" --without-integrations --agent-instructions "$instructions" >"$output"
"$repo_dir/install.sh" --without-tools >"$output"
[ "$(grep -cFx 'cloned dotfiles' "$BOOTSTRAP_FIXTURE_LOG")" -eq 1 ]
checkout=$(CDPATH='' cd -- "$HOME/.dotfiles" && pwd)
grep -Fxq "brew bundle install --no-upgrade --file=$checkout/Brewfile" "$BOOTSTRAP_FIXTURE_LOG"
grep -Fxq 'nvm install --lts --default' "$BOOTSTRAP_FIXTURE_LOG"
grep -Fxq 'node --version' "$BOOTSTRAP_FIXTURE_LOG"
grep -Fxq 'npm --version' "$BOOTSTRAP_FIXTURE_LOG"
grep -Fxq 'herdr --version' "$BOOTSTRAP_FIXTURE_LOG"
cmp "$instructions" "$HOME/.agents/AGENTS.md"
[ "$(find "$HOME/.agents/AGENTS.md" -perm 600 -print)" = "$HOME/.agents/AGENTS.md" ]
for link in .claude/CLAUDE.md .codex/AGENTS.md .gemini/AGENTS.md; do
  [ "$(readlink "$HOME/$link")" = ../.agents/AGENTS.md ]
  cmp "$instructions" "$HOME/$link"
done

printf 'conflicting canonical instructions\n' >"$instructions"
if "$repo_dir/install.sh" --without-tools --agent-instructions "$instructions" >"$output" 2>&1; then
  printf 'expected installer to refuse to overwrite existing instructions\n' >&2
  exit 1
fi
grep -Fq 'refusing to replace existing instructions' "$output"
grep -Fxq 'synthetic coding instructions' "$HOME/.agents/AGENTS.md"

mv "$HOME/.codex/AGENTS.md" "$HOME/.codex/AGENTS.saved"
printf 'existing local instructions\n' >"$HOME/.codex/AGENTS.md"
if "$repo_dir/install.sh" --without-tools >"$output" 2>&1; then
  printf 'expected installer to refuse to overwrite an unmanaged destination\n' >&2
  exit 1
fi
grep -Fq 'refusing to replace existing path' "$output"
grep -Fxq 'existing local instructions' "$HOME/.codex/AGENTS.md"

printf 'macOS bootstrap tests passed\n'
