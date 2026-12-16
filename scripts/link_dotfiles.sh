#!/usr/bin/env sh
set -eu

DOTFILES_DIR="${1:-$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)}"
TIMESTAMP="$(date +%Y%m%d-%H%M%S)"
PREVIEW="${2:-}"

link_entry() {
  src="$1"
  dest="$2"
  [ -e "$src" ] || return 0
  if [ -L "$dest" ] && [ "$(readlink "$dest")" = "$src" ]; then
    if [ "$PREVIEW" = --preview ]; then
      printf '  Already linked: %s -> %s\n' "$dest" "$src"
    fi
    return 0
  fi
  if [ "$PREVIEW" = --preview ]; then
    if [ -e "$dest" ] || [ -L "$dest" ]; then
      printf '  Back up existing %s before linking\n' "$dest"
    fi
    printf '  Link %s -> %s\n' "$dest" "$src"
    return 0
  fi
  mkdir -p "$(dirname "$dest")"
  if [ -e "$dest" ] || [ -L "$dest" ]; then
    backup="${dest}.bak.${TIMESTAMP}"
    mv "$dest" "$backup"
    printf 'WARNING: %s already exists; backed up to %s\n' "$dest" "$backup" >&2
  fi
  ln -s "$src" "$dest"
  printf 'Linked %s -> %s\n' "$dest" "$src"
}

for name in .editorconfig .gitattributes .gitcommit .gitconfig .gitignore .gitmodules \
  .gnupg .golangci.yml .ignore .localrc .pip .shellcheckrc .snippets .spectral.yaml .zshrc; do
  link_entry "$DOTFILES_DIR/$name" "$HOME/$name"
done

for src in "$DOTFILES_DIR/.config"/*; do
  name="$(basename "$src")"
  case "$name" in README.md|tuicr|herdr-app) continue ;; esac
  link_entry "$src" "$HOME/.config/$name"
done

link_entry "$DOTFILES_DIR/.config/tuicr/config.toml" "$HOME/.config/tuicr/config.toml"
link_entry "$DOTFILES_DIR/.config/herdr-app/keys.json" "$HOME/.config/herdr-app/keys.json"
link_entry "$DOTFILES_DIR/.config/herdr-app/mods/copy-link" "$HOME/.config/herdr-app/mods/copy-link"
link_entry "$DOTFILES_DIR/.config/herdr-app/mods/pi-scroll" "$HOME/.config/herdr-app/mods/pi-scroll"
link_entry "$DOTFILES_DIR/.config/herdr-app/mods/shell-pane" "$HOME/.config/herdr-app/mods/shell-pane"
link_entry "$DOTFILES_DIR/.config/herdr-app/layouts/main-aicosts.json" "$HOME/.config/herdr-app/layouts/main-aicosts.json"
link_entry "$DOTFILES_DIR/.config/herdr-app/themes/tokyonight-storm.json" "$HOME/.config/herdr-app/themes/tokyonight-storm.json"

for src in "$DOTFILES_DIR/.local/bin"/*; do
  link_entry "$src" "$HOME/.local/bin/$(basename "$src")"
done
