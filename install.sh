#!/usr/bin/env sh
set -eu

die() {
  printf 'dotfiles: %s\n' "$*" >&2
  exit 1
}

[ "$(uname -s)" = Darwin ] || die 'this bootstrap is for macOS, see README.md for Linux'
repo_dir=$HOME/.dotfiles
repo_url=https://github.com/jschilli/dotfiles.git

if ! git_status=$(git --version 2>&1); then
  printf '%s\n' "$git_status" >&2
  die 'Git is unavailable. Resolve the error above, then rerun the bootstrap.'
fi

if [ -e "$repo_dir" ] || [ -L "$repo_dir" ]; then
  [ -e "$repo_dir/.git" ] && [ -x "$repo_dir/install" ] ||
    die "refusing to replace existing path: $repo_dir"
  origin=$(git -C "$repo_dir" remote get-url origin) || die "missing origin in $repo_dir"
  case "$origin" in
    "$repo_url"|https://github.com/jschilli/dotfiles|git@github.com:jschilli/dotfiles.git|ssh://git@github.com/jschilli/dotfiles.git) ;;
    *) die "unexpected origin in $repo_dir" ;;
  esac
else
  git clone "$repo_url" "$repo_dir"
fi

exec "$repo_dir/install" --profile darwin "$@"
