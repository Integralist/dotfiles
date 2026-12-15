# dotfiles

## Set up a new Mac

1. Install Homebrew using the [official instructions](https://brew.sh/).
2. Follow the installer's instructions to put `brew` on your `PATH`.
3. From this checkout, run `make bootstrap`.

Bootstrap installs the [Brewfile](./Brewfile) packages (including mise), links
the dotfiles, installs the Hunk extension, installs the pinned tools, and
switches Herdr to the `main-aicosts` layout if the app is open.
It backs up existing files before linking and prints the backup paths.
It stops with a setup hint if `brew` isn't on your `PATH`. Before each stage,
it shows what will change and asks `Continue? [y/N]`. Press Enter or answer
`n` to stop without undoing completed stages.

> [!IMPORTANT]
> The ultimate source of truth is this repo. \
> All other published content is likely stale.
>
> This includes...
>
> [This blog post](https://www.integralist.co.uk/posts/dev-tools/) which gives a
> summary of all my favourite developer tools. \
> [This blog post](https://www.integralist.co.uk/posts/laptop-setup-v2) which
> gives a detailed break down of how to set up a new macOS laptop. \
> [This gist](https://gist.github.com/Integralist/05e5415de6743e66b112574a1a5c1970) which gives a concise summary of the steps from the blog post.

## Terminal

As of Dec 2024 I'm using [Ghostty](https://ghostty.org/). \
As of Nov 2024 I'm using [Rio](https://raphamorim.io/rio/). \
As of 2022 I'm using [Warp](https://www.warp.dev/).

### Prompt

![Terminal Prompt](./terminal-prompt-ui.png)

> [!NOTE]
> If using Ghostty, it comes with Nerd Fonts installed `ghostty +list-fonts`.\
> Otherwise you'll need [nerdfonts.com](https://www.nerdfonts.com/) installed and selected as the terminal's font.\
> e.g. `brew install font-hack-nerd-font`\
> Will install "Hack Nerd Font Mono".

## Tools

`make bootstrap` sets up the Homebrew taps and installs the
[`Brewfile`](./Brewfile) packages. To install just those packages, run these
commands from the dotfiles checkout:

```shell
brew tap jamesmontemagno/tiny-clips https://github.com/jamesmontemagno/tiny-clips
brew tap terraform-linters/tap
brew tap warrensbox/tap
brew trust --cask jamesmontemagno/tiny-clips/tiny-clips 2>/dev/null || true
brew trust --cask terraform-linters/tap/tflint 2>/dev/null || true
brew trust --cask warrensbox/tap/tfswitch 2>/dev/null || true
brew bundle install --file=Brewfile
```

To overwrite the `Brewfile` with a snapshot of your currently installed
Homebrew packages, run this from the dotfiles checkout:

```shell
brew bundle dump --force
```

### Global Node tools

With fnm, global npm packages are installed per Node version. After changing
the default, run this to recreate the current tool set:

```shell
fnm exec --using=default npm install -g \
  @earendil-works/pi-coding-agent@1.6.0 \
  @github/copilot@1.0.59 \
  @google/gemini-cli@0.70.0 \
  @mermaid-js/mermaid-cli@11.16.0 \
  @poai/mcpm-aider@1.2.0 \
  @shuv1337/pi-mcp-adapter@2.2.3 \
  @stoplight/spectral-cli@6.15.0 \
  alex@11.0.1 \
  ccusage@20.0.6 \
  corepack@0.34.0 \
  eslint_d@14.3.0 \
  fixjson@1.1.2 \
  js-beautify@1.15.4 \
  markdownlint-cli@0.50.0 \
  npm@12.2.2 \
  pi-intercom@0.13.0
```

The `npm` pin sets the npm version for the selected Node installation.
If you switch to an older Node release, check that it supports this npm
version or keep the npm version bundled with Node.

In a fresh shell, run `node -v && npm -v && pi --version` to verify the setup.

To keep `pi` working in directories where `fnm` switches to another Node
version, symlink the wrapper from this repo into `~/.local/bin` (which already
exists for other local binaries, so link the file rather than the directory):

```sh
mkdir -p ~/.local/bin
ln -s ~/code/dotfiles/.local/bin/pi ~/.local/bin/pi
```

## GUIs

- [Android File Transfer](https://www.android.com/filetransfer/): `brew install --cask android-file-transfer`
- [goread](https://github.com/TypicalAM/goread): `brew install goread`.
- [alltomp3](https://alltomp3.org/): for backing up Spotify music.
- [makemkv](https://makemkv.com/): rip DVDs and Blu-ray discs.

## Go tooling

`make bootstrap` installs the tools pinned in [`.mise.toml`](./.mise.toml)
and links `go-fmt` and `go-lint` into `~/.local/bin`. With that directory on
your `PATH`, run either wrapper from a directory containing `go.mod`. Both
use the dotfiles linter configuration, even if the module has none.

```shell
go-fmt                                 # Format all packages in place
go-fmt DIFF=true                       # Preview formatting without writing
go-lint                                # Lint all packages without fixing
go-lint GO_PACKAGES=./internal/example  # Lint one package
go-lint FIX=true                       # Apply supported fixes
go-fmt --help
go-lint --help
```

From the dotfiles checkout, run the Make targets directly:

```shell
make go-fmt go-lint GO_MODULE=../path/to/module
make go-errortype GO_MODULE=../path/to/module  # Check error type consistency and comparisons
make go-hawk GO_MODULE=../path/to/module       # Check concurrency and resource lifecycles
make go-vuln GO_MODULE=../path/to/module       # Check for known vulnerabilities
make tools-verify                              # Validate the linter configuration
```

For wrappers and Go analysis targets, `GO_MODULE` selects the directory
containing `go.mod`, and `GO_PACKAGES` narrows the check from all packages
(`./...`) to a package or pattern.

### Advisory Go lint in GitHub Actions

[`templates/github/workflows/go-lint-advisory.yml`](./templates/github/workflows/go-lint-advisory.yml)
is a copy-ready workflow that runs `golangci-lint` on changed lines only and
reports findings as inline PR warnings without failing CI.

To adopt it in a Go repository:

1. Copy [`.golangci.yml`](./.golangci.yml) to the repository root.
2. Pin `golangci-lint` (and Go via `go.mod`) in the repository's `.mise.toml`:

   ```toml
   [tools]
   "aqua:golangci/golangci-lint" = "2.15.0"

   [settings]
   idiomatic_version_file_enable_tools = ["go"]
   ```

3. Copy
   [`templates/github/workflows/go-lint-advisory.yml`](./templates/github/workflows/go-lint-advisory.yml)
   to `.github/workflows/go-lint-advisory.yml` (or paste its lint step into an
   existing Go CI job that checks out with `fetch-depth: 0`). For multi-module
   repositories, list each module directory in `GO_MODULES`.

## Android Phone Access

> [!IMPORTANT]
> You need to enable developer and debug mode on your phone when connected via
> USB.
>
> 1. Enable USB Debugging on your Pixel 10:
>
> - Go to Settings > About phone.
> - Tap Build number 7 times until it says "You are now a developer".
> - Go back to Settings > System > Developer options.
> - Enable USB debugging.
>
> 2. Connect and Authorize:
>
> - Connect your phone via USB-C.
> - When your phone asks whether to allow USB debugging, select
>   "Always allow from this computer" and tap **Allow**. Run `adb devices`
>   to confirm the phone is listed as `device`, not `unauthorized`.

```bash
brew install --cask android-platform-tools
adb devices
adb shell ls -lh /sdcard/DCIM/Camera/
adb pull /sdcard/DCIM/Camera/PXL_20260106_093830288.mp4 .
```

### Pull all images to external drive

Files are sorted into year directories based on the filename (e.g.
`PXL_20260106_...` goes into `2026/`).

```bash
#!/usr/bin/env bash
set -euo pipefail

BASE="/Volumes/LaCie 1/Photos/Google"

adb shell ls /sdcard/DCIM/Camera/ | tr -d '\r' | while read -r file; do
  year="${file:4:4}"
  dest="$BASE/$year"
  mkdir -p "$dest"
  if [ ! -f "$dest/$file" ]; then
    echo "Pulling $file -> $dest/"
    adb pull "/sdcard/DCIM/Camera/$file" "$dest/"
  else
    echo "Skipping $file (already exists)"
  fi
done
```
