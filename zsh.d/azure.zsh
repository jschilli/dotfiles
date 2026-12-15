# Only load Azure completion for interactive shells
if [[ -o interactive ]] && (( $+commands[brew] )); then
  local azure_brew_prefix
  if azure_brew_prefix=$(brew --prefix 2>/dev/null) && [[ -r "$azure_brew_prefix/etc/bash_completion.d/az" ]]; then
    autoload bashcompinit && bashcompinit
    source "$azure_brew_prefix/etc/bash_completion.d/az"
  fi
fi
