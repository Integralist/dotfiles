#!/bin/sh
set -eu

command -v brew >/dev/null || {
  echo "Install Homebrew first: https://brew.sh/" >&2
  exit 1
}

approve() {
  printf 'Continue? [y/N] '
  if IFS= read -r answer; then
    case "$answer" in y|Y|yes|YES) return ;; esac
  fi
  printf '\nStopped before this stage. Completed stages were not undone.\n'
  exit 1
}

printf '\n1/6 Prepare Homebrew\n'
printf '  Add taps: jamesmontemagno/tiny-clips, terraform-linters/tap, warrensbox/tap\n'
printf '  Trust casks: tiny-clips, tflint, tfswitch\n'
approve
brew tap jamesmontemagno/tiny-clips https://github.com/jamesmontemagno/tiny-clips
brew tap terraform-linters/tap
brew tap warrensbox/tap
brew trust --cask jamesmontemagno/tiny-clips/tiny-clips
brew trust --cask terraform-linters/tap/tflint
brew trust --cask warrensbox/tap/tfswitch

printf '\n2/6 Install Brewfile packages (may also upgrade installed packages)\n'
awk 'NF { print "  " $0 }' Brewfile
approve
brew bundle install --file=Brewfile

printf '\n3/6 Link dotfiles\n'
sh scripts/link_dotfiles.sh "$PWD" --preview
approve
"$1" setup_links

printf '\n4/6 Install or update the Hunk extension\n'
printf '  evantravers/hunk-mark-as-reviewed (try install, then update if install fails)\n'
approve
"$1" setup_hunk

printf '\n5/6 Install pinned tools with mise\n'
awk 'NF { print "  " $0 }' .mise.toml
approve
"$1" tools-install

printf '\n6/6 Switch Herdr to the main-aicosts layout\n'
printf '  Needs the Herdr app open; if it is not, this prints how to retry\n'
approve
"$1" setup_herdr
printf '\nBootstrap complete.\n'
