#!/usr/bin/zsh

# IMPORTANT: We MUST use MODIFIED_PATH (see notes in ~/.zshrc).
# Otherwise tools like `curl`, `sh` etc can't be found otherwise.
export PATH="$MODIFIED_PATH"

# gochangelog opens the Go release notes for the active (or specified) Go version.
# For minor/point releases, it opens both the major release doc and the direct
# anchor on the release history page.
function gochangelog() {
  local version="${1:-$(go env GOVERSION 2>/dev/null)}"
  if [[ -z "$version" ]]; then
    echo "gochangelog: go not found or GOVERSION unavailable" >&2
    return 1
  fi
  [[ "$version" != go* ]] && version="go$version"

  local major=$(echo "$version" | cut -d. -f1,2)
  open "https://go.dev/doc/$major"

  local patch=$(echo "$version" | cut -s -d. -f3)
  if [[ -n "$patch" && "$patch" != "0" ]]; then
    open "https://go.dev/doc/devel/release#${version}"
  fi
}

# qt runs the full test suite, filters to just status lines, and highlights
# FAIL in red and PASS in green.
#
# The `|$` in the colorising greps matches the zero-width end-of-line on every
# line, so non-matching lines pass through untouched while FAIL/PASS get
# coloured. Without it, grep would filter out lines that don't contain the
# keyword.
function qt() {
  make test-all 2>&1 | tee /tmp/output | \
    grep -E '^(\s*--- (PASS|FAIL)|PASS|FAIL|ok\s+.*e2e)' | \
    sed -e $'s/FAIL/\033[01;31m&\033[0m/g' -e $'s/PASS/\033[01;32m&\033[0m/g'
}

# brew_update updates Homebrew and checks for outdated packages
function brew_update {
  echo "🚀 Running: brew update"
  brew update
  echo "🚀 Running: brew outdated"
  brew outdated
  echo "🚀 Running: brew upgrade"
  brew upgrade
}

# certdns displays the SAN (Subject Alternative Names) for a website's TLS
# certificate.
function certdns() {
  if [ -z "$1" ]; then
      echo "Usage: certdns <domain>" >&2
      return 1
  fi
  openssl s_client -connect "$1:443" </dev/null 2>/dev/null | \
      openssl x509 -noout -text | \
      grep "DNS:" | \
      sed 's/^[[:space:]]*//' | \
      tr ',' '\n' | \
      sed 's/^[[:space:]]*DNS://' | \
      sed 's/^[[:space:]]*//'
}

# update updates various software (e.g. Homebrew, Go packages etc).
# Rust function is defined in ./tools.zsh
# Go is done separately on cd (see `chpwd` in ./tools.zsh)
function update {
  echo "🔄 Running: brew_update"
  brew_update
  echo "🔄 Running: rust_update"
  rust_update
  echo "🔄 Running: go_tools"
	go_tools
  echo "🔄 Running: ai_update"
	ai_update
  echo "🔄 Running: repos_update"
	repos_update
}

# pi_update updates pi and all installed extensions with clean in-place status reporting
function pi_update {
	if ! command -v pi >/dev/null 2>&1; then
		echo "pi: command not found" >&2
		return 1
	fi

	local green="" red="" dim="" off=""
	local -i is_tty=0
	if [[ -t 1 && -z ${NO_COLOR:-} ]]; then
		is_tty=1
		green=$'\033[32m'
		red=$'\033[31m'
		dim=$'\033[2m'
		off=$'\033[0m'
	fi

	local pi_output
	pi_output=$(pi update --self 2>&1)
	local -i pi_exit=$?
	if (( pi_exit != 0 )); then
		printf "%s❌ pi: %s%s\n" "$red" "$pi_output" "$off"
	elif [[ "$pi_output" =~ "up to date" ]]; then
		printf "%s\n" "$pi_output"
	else
		printf "%s✅ %s%s\n" "$green" "$pi_output" "$off"
	fi

	local list_output
	list_output=$(pi list 2>/dev/null)
	typeset -a pkg_sources pkg_paths pkg_before

	local current_pkg=""
	while IFS= read -r line; do
		if [[ "$line" =~ "^[[:space:]]{2}[^[:space:]]" ]]; then
			current_pkg="${line#"${line%%[! ]*}"}"
			current_pkg="${current_pkg% \(filtered\)}"
		elif [[ "$line" =~ "^[[:space:]]{4}[^[:space:]]" && -n "$current_pkg" ]]; then
			pkg_sources+=("$current_pkg")
			pkg_paths+=("${line#"${line%%[! ]*}"}")
			current_pkg=""
		fi
	done <<< "$list_output"

	local -i total_pkgs=$#pkg_sources
	if (( total_pkgs == 0 )); then
		return 0
	fi

	local -i i
	for (( i = 1; i <= total_pkgs; i++ )); do
		local pkg_dir="${pkg_paths[i]}"
		if [[ -d "$pkg_dir/.git" ]]; then
			pkg_before+=("$(git -C "$pkg_dir" rev-parse HEAD 2>/dev/null)")
		elif [[ -f "$pkg_dir/package.json" ]]; then
			pkg_before+=("$(grep -m1 '"version":' "$pkg_dir/package.json" 2>/dev/null | tr -d '", ' | cut -d: -f2)")
		else
			pkg_before+=("")
		fi
		(( is_tty )) && printf "Updating %s...\n" "${pkg_sources[i]}"
	done

	local tmp_log
	tmp_log=$(mktemp "${TMPDIR:-/tmp}/pi_update.XXXXXX") || return 1
	pi update --extensions > "$tmp_log" 2>&1
	local -i update_exit=$?

	(( is_tty )) && printf "\033[%dA" "$total_pkgs"

	for (( i = 1; i <= total_pkgs; i++ )); do
		local pkg="${pkg_sources[i]}"
		local pkg_dir="${pkg_paths[i]}"
		local before="${pkg_before[i]}"
		local after=""
		if [[ -d "$pkg_dir/.git" ]]; then
			after=$(git -C "$pkg_dir" rev-parse HEAD 2>/dev/null)
		elif [[ -f "$pkg_dir/package.json" ]]; then
			after=$(grep -m1 '"version":' "$pkg_dir/package.json" 2>/dev/null | tr -d '", ' | cut -d: -f2)
		fi

		local line_prefix=""
		(( is_tty )) && line_prefix=$'\r\033[K'

		if [[ -n "$before" && -n "$after" && "$before" != "$after" ]] || [[ -z "$before" && -n "$after" ]]; then
			printf "%s%s✅ %s%s\n" "$line_prefix" "$green" "$pkg" "$off"
		elif (( update_exit != 0 )) && grep -qi "$pkg" "$tmp_log"; then
			printf "%s%s❌ %s%s\n" "$line_prefix" "$red" "$pkg" "$off"
		else
			printf "%s%s• %s%s\n" "$line_prefix" "$dim" "$pkg" "$off"
		fi
	done

	if (( update_exit != 0 )); then
		printf "\n%sUpdate errors occurred:%s\n" "$red" "$off"
		cat "$tmp_log" >&2
	fi

	rm -f "$tmp_log"
	return $update_exit
}

# ai_update updates various AI clients
function ai_update {
	echo "🚀 Running: pi_update"
	pi_update
	echo "🚀 Running: claude update"
	claude update
	echo "🚀 Running: opencode upgrade"
	opencode upgrade
	echo "🚀 Running: agy update"
	agy update
	echo "🚀 Running: copilot update"
	copilot update
	echo "🚀 Running: gemini update"
	npm install -g @google/gemini-cli@latest && echo "🚀 Running: gemini extensions update --all" && gemini extensions update --all
}

# dedupe ensures there are no duplicates in the $PATH
function dedupe {
  export PATH=$(echo -n "$PATH" | awk -v RS=: '!($0 in a) {a[$0]; printf("%s%s", length(a) > 1 ? ":" : "", $0)}')
}

# fix gpg agent by restarting it
#
function gpgfix() {
	gpgconf --kill gpg-agent
	gpgconf --launch gpg-agent
}

# remove "" warning from a binary
#
function force_run() {
  if [ -z "$1" ]; then
    echo "Provide path to a binary you want to run."
    return
  fi
  binpath=$1
	xattr -d com.apple.quarantine $binpath
}

# create directory structure and cd into it
#
function mkcdir() {
  mkdir -p -- "$1" && cd -P -- "$1" || exit
}

# pretty print $PATH
#
function ppath() {
  echo "${PATH//:/$'\n'}"
}

# random number generator
# selects from the given number (default 100)
#
function rand() {
  local limit=${1:-100}
  seq "$limit" | gshuf -n 1
}

# tabs are indicated by ^I and line endings by $
# useful for validating things like a Makefile
#
function hiddenchars() {
  local filename=$1
  cat -e -t -v "$filename"
}

# Route `g show [rev]` to tuicr's commit review; use Git for flags or other commands.
unalias g 2>/dev/null || true
function g() {
  if [[ "$1" == "show" ]]; then
    shift
    if [[ $# -eq 0 ]]; then
      tuicr -r HEAD
    elif [[ $# -eq 1 && "$1" != -* ]]; then
      tuicr -r "$1"
    else
      command git show "$@"
    fi
  else
    command git "$@"
  fi
}

# restore a file to either the main branch (default) or to an earlier commit
# version.
#
git_restore() {
  local file=$1
  local commit=$2

  if [[ -z "$file" ]]; then
    echo "Usage: git_restore <file> [commit]"
    return 1
  fi

  if [[ -z "$commit" ]]; then
    # restore file from current branch (e.g., main)
    git restore -- "$file"
  else
    # restore file from specific commit
    git restore --source="$commit" -- "$file"
  fi
}

# open files modified in a commit hash (defaults to HEAD) in neovim
#
vcom() {
  v $(git show --pretty="" --name-only "${1:-HEAD}")
}

# open files changed in a commit and every later commit up to HEAD in neovim
#
vcomall() {
  if [[ -z "$1" ]]; then
    echo "Usage: vcomall <commit>"
    return 1
  fi

  local -a files
  files=("${(@uf)$(git log --reverse --pretty= --name-only --diff-filter=ACMRT "$1^..HEAD")}") || return 1
  v "${files[@]}"
}

# delete tag from both local and remote repositories
#
function git_tag_delete() {
  if [ -z "$1" ]; then
    echo "Please pass the tag you want deleted."
    echo "NOTE: Go requires a v prefix."
    return
  fi
  git tag -d "$1"
  git push --delete origin "$1"
}

# cut a new release for a git project
#
function git_tag_release() {
  if [ -z "$1" ]; then
    echo "Please pass the tag you want created."
    echo "NOTE: Go requires a v prefix."
    return
  fi
  tag="$1"
  git tag -s "$tag" -m "$tag" && git push origin "$tag"
  # git tag $tag -m "$tag" && git push origin $tag
}

# display contents of archive file
#
function list_contents() {
  if echo "$1" | grep -Ei '\.t(ar\.)?gz$' &> /dev/null; then
    tar -ztvf "$1"
    return
  fi

  if echo "$1" | grep -Ei '.zip$' &> /dev/null; then
    unzip -l "$1"
    return
  fi

  echo unsupported file extension
}

# clean out docker
#
function docker_clean() {
  dockerrmc
  dockerrmi
  dockerprune
}

# digc is dig-clean meaning the output is just ANSWER and AUTHORITY.
# it also hides comment lines that start with ;
#
if ! command -v pcregrep &> /dev/null
then
  brew install pcre2
fi
function digc() {
  if [ -z "$1" ]; then
    echo "USAGE: digc <DOMAIN> [RECORD-TYPE: SOA|CNAME|NS|A|...]"
    return
  fi
	# NOTE: I don't use `+noall` as it hides lines like `;; ANSWER` and `;; AUTHORITY` which I want to keep
	# The regex also filters out empty lines (^$)
	dig "$1" $2 +answer +authority | pcregrep -v '^(;[^;]|;;(?! (ANSWER|AUTHORITY))|^$)'
}

# digg adds colors to the standard dig output to improve readability while not losing contextual information.
#
# DIG_COMMENT_COLOR_SINGLE="\e[48;5;8m\e[1;37m"  # Grey background, bold white text
# DIG_COMMENT_COLOR_SINGLE="\e[34m"  # Blue text, no background, no bold
DIG_COMMENT_COLOR_SINGLE="\e[38;5;8m"  # Dark grey text, no background, no bold
DIG_COMMENT_COLOR_DOUBLE="\e[48;5;88m\e[1;37m" # Dark red background, bold white text
DIG_RESET_COLOR="\e[0m"
digg() {
	local domain="$1"
	local record="${2:-A}"
	local dig_output=$(dig "$domain" "$record")
	local question_section_found=0

	while IFS= read -r line; do
		if [[ "$line" == ";"* ]]; then
			if [[ "$line" == ";;"* ]]; then
				if [[ "$line" == *' SECTION:'* ]]; then
					if [[ "$line" == *'QUESTION SECTION:'* ]]; then
						question_section_found=1;
						echo ""
					fi
					echo -e "${DIG_COMMENT_COLOR_DOUBLE}${line#';;'} ${DIG_RESET_COLOR}"
				else
					echo -e "${DIG_COMMENT_COLOR_SINGLE}${line#';;'} ${DIG_RESET_COLOR}"
				fi
			else
				if [[ "$question_section_found" -eq 1 ]]; then
					echo "${line#';'}";
					question_section_found=0;
				else
					echo -e "${DIG_COMMENT_COLOR_SINGLE}${line#';'}${DIG_RESET_COLOR}"
				fi
			fi
		else
			echo "$line";
		fi
	done <<< "$dig_output"
}

# check ssl connection to a website
#
function ssl_check() {
  if [ -z "$1" ]; then
    echo "USAGE: ssl_check <DOMAIN>"
    return
  fi
	openssl s_client -connect $1:443 | openssl x509 -noout -text
}

# use sips command to resize images
#
function imgr() {
  if [ -z "$1" ]; then
    echo "Please pass a width size in pixels"
    return
  fi
  if [ -z "$2" ]; then
    echo "Please pass an output path/filename"
    return
  fi
  if [ -z "$3" ]; then
    echo "Please pass an input path/filename"
    return
  fi
	sips --resampleWidth "$1" -o "$2" "$3"
}

# Git Notes: metadata attached to commits without modifying the commit SHA.
# Unlike trailers (Signed-off-by, Co-authored-by) which live inside the commit
# message, notes are stored in separate refs (refs/notes/*) and can be
# added/edited/removed after the fact. Multiple namespaces are supported via
# --ref (e.g. refs/notes/docs, refs/notes/review).
#
# Requires fetch.notes=true and log.showNotes=true in ~/.gitconfig to
# automatically fetch and display notes. See also the `gn` alias in alias.zsh
# which adds a fetch refspec for pulling all remote note refs.
#
# Docs: https://git-scm.com/docs/git-notes
#
# add a git note to a commit
#
function gnote {
  if [ -z "$1" ]; then
		echo "Please pass reference (e.g. docs)"
    return
  fi
  if [ -z "$2" ]; then
    echo "Please pass message"
    return
  fi
  if [ -z "$3" ]; then
    echo "Please pass commit"
    return
  fi
	git notes --ref=$1 add -m "$2" $3
}

# push all git notes
#
function gnoteup {
	for ref in $(git for-each-ref --format='%(refname)' refs/notes/); do
		git push origin "$ref"
	done
}

# curl with dump headers + json format
#
# EXAMPLES:
#
# GET request
# curl_json http://localhost:8080/api
#
# POST request with data
# curl_json --request POST --data '{"foo": "bar"}' http://localhost:8080/api
#
# PUT with data
# curl_json -X PUT --data '{"id":123,"status":"active"}' http://localhost:8080/update
#
# Set HTTP header(s)
# curl_json -H "Foo: Bar" -H "Baz: Qux" http://localhost:8080/api
# curl_json -X POST --data '{"foo":"bar"}' -H "Content-Type: application/json" http://localhost:8080/api
#
function curl_json() {
  verb="GET"
  data_flag=""
  data_value=""
  url=""
  extra_args=()

  while [ $# -gt 0 ]; do
    case "$1" in
      -X|--request)
        verb="$2"
        shift 2
        ;;
      --data|--data-raw|--data-binary)
        data_flag="$1"
        data_value="$2"
        shift 2
        ;;
      -H|--header)
        extra_args+=("$1" "$2")
        shift 2
        ;;
      *)
        if [[ "$1" =~ ^https?:// ]]; then
          url="$1"
          shift
        else
          # anything else not matching above gets passed to curl as-is
          extra_args+=("$1")
          shift
        fi
        ;;
    esac
  done

  if [ -z "$url" ]; then
    echo "Usage: curl_json [--request VERB] [--data 'JSON'] [-H 'Header: Value'] URL"
    return 1
  fi

  if [ -n "$data_flag" ]; then
    curl -s -D - -X "$verb" "$data_flag" "$data_value" "${extra_args[@]}" "$url"
  else
    curl -s -D - -X "$verb" "${extra_args[@]}" "$url"
  fi | awk 'BEGIN {body=0} /^[[:space:]]*$/ {body=1; next} {if (body) print > "/dev/stderr"; else print}' \
    2> >(jq .)
}

# psw generates a password using pwgen.
# Pass NO_SYM=true to omit symbols (drops the -y flag).
#
# brew install pwgen
#
function psw() {
  if [[ "$1" == "--help" || "$1" == "-h" ]]; then
    cat <<-EOF
	Usage: psw [LENGTH]

	Generate a secure password using pwgen.

	Arguments:
	  LENGTH         password length (default: 20)

	Environment overrides:
	  NO_SYM=true    omit symbols (drops the -y flag)

	Examples:
	  psw
	  psw 32
	  NO_SYM=true psw 32
	EOF
    return
  fi
  local length="${1:-20}"
  if [[ "$NO_SYM" == "true" ]]; then
    pwgen -s "$length" 1
  else
    pwgen -sy "$length" 1
  fi
}

# claude_cost reads the Claude Session Costs log file to sum up the costs for
# today. you can specify a date if you want to check a day other than today.
# e.g. claude_cost 2026-02-22
# or you can calculate multiple days:
# e.g. claude_cost -5
#
# REQUIRES:
# ~/.claude/scripts/log-session-cost.sh to generate the costs log.
# That script is invoked via Claude Code's "SessionEnd" hook.
#
claude_cost() {
    local log_file="$HOME/.claude/session-costs.log"

    if [[ ! -f "$log_file" ]]; then
        echo "Log file not found."
        return 1
    fi

    if [[ "$1" =~ ^-[0-9]+$ ]]; then
        local days=${1#-}
        local dates=()
        for (( i=0; i<days; i++ )); do
            dates+=("$(date -v-${i}d +%F)")
        done
        local pattern="${(j:|:)dates}"

        awk -v date="$pattern" -v days="$days" '
        $0 ~ "^("date")" {
            found = 1
            for (i=1; i<=NF; i++) {
                if ($i ~ /^total_cost=/) {
                    split($i, parts, "=")
                    val = substr(parts[2], 2)
                    sum += val
                }
            }
        }
        END {
            if (found) {
                printf "Total for last %d days: $%.4f\n", days, sum
            } else {
                printf "No entries found for last %d days.\n", days
            }
        }
        ' "$log_file"
    else
        local target_date="${1:-$(date +%F)}"

        awk -v date="$target_date" '
        $0 ~ "^"date {
            found = 1
            for (i=1; i<=NF; i++) {
                if ($i ~ /^total_cost=/) {
                    split($i, parts, "=")
                    val = substr(parts[2], 2)
                    sum += val
                }
            }
        }
        END {
            if (found) {
                printf "Total for %s: $%.4f\n", date, sum
            } else {
                printf "No entries found for %s.\n", date
            }
        }
        ' "$log_file"
    fi
}

# aicosts calculates all AI CLI harness usage for the last N days
# Default: 0 (the current day)
# npm install -g ccusage
# https://github.com/ryoppippi/ccusage
#
aicosts() {
	local compact=0 days=${1:-0}
	[[ $days == --compact ]] && compact=1
	local today_date=$(date +%Y-%m-%d)
	local since_date=$today_date
	if (( ! compact )); then
		since_date=$(date -v-"${days}"d +%Y-%m-%d)
	fi
	local reports_dir json_pid json_status format_status
	local interactive_spinner=0 frame=1 spin
	local c_reset='' c_bold='' c_header='' c_subtotal='' c_grand=''
	local -a frames extra_agents agent_pids
	local agent since_compact today_compact agent_map_file pending_agents
	local gemini_dir=${GEMINI_DATA_DIR:-$HOME/.gemini/tmp}
	local staged_gemini_dir='' rel=''
	frames=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)
	if [[ ( -t 1 || -n ${CLICOLOR_FORCE:-} ) && -z ${NO_COLOR:-} ]]; then
		c_reset=$'\033[0m'
		c_bold=$'\033[1m'
		c_header=$'\033[38;5;81m'
		c_subtotal=$'\033[38;5;220m'
		c_grand=$'\033[38;5;83m'
	fi
	setopt local_options no_err_exit no_err_return no_monitor pipefail
	reports_dir=$(mktemp -d "${TMPDIR:-/tmp}/aicosts.XXXXXX") || return 1

	# ccusage reads every JSON/JSONL file under GEMINI_DATA_DIR regardless of
	# --since; stage only files modified in the requested window.
	if [[ -d $gemini_dir ]]; then
		staged_gemini_dir="$reports_dir/gemini"
		mkdir -p "$staged_gemini_dir" || { rm -rf "$reports_dir"; return 1 }
		(cd -q "$gemini_dir" && find . -type f -newermt "$since_date 00:00:00" -print0 2>/dev/null) | while IFS= read -r -d '' rel; do
			rel=${rel#./}
			[[ $rel == */* ]] && mkdir -p "$staged_gemini_dir/${rel%/*}"
			ln "$gemini_dir/$rel" "$staged_gemini_dir/$rel" 2>/dev/null || cp "$gemini_dir/$rel" "$staged_gemini_dir/$rel"
		done
	fi

	(
		setopt local_options no_err_exit no_err_return
		[[ -n $staged_gemini_dir ]] && export GEMINI_DATA_DIR="$staged_gemini_dir"
		ccusage daily --json --since "$since_date" --until "$today_date" >"$reports_dir/models.json" 2>"$reports_dir/models.err"
		print -r -- "$?" >"$reports_dir/models.status"
	) &
	json_pid=$!

	[[ -t 2 ]] && interactive_spinner=1
	if (( interactive_spinner )); then
		printf '%s 💸 Calculating AI costs...' "${frames[1]}" >&2
	fi
	while [[ ! -f "$reports_dir/models.status" ]]; do
		if (( interactive_spinner )); then
			frame=$((frame % ${#frames} + 1))
			spin=${frames[$frame]}
			printf '\r\033[K%s Calculating AI costs...' "$spin" >&2
		fi
		sleep 0.1
	done
	wait "$json_pid" 2>/dev/null || true
	json_status=$(<"$reports_dir/models.status")
	if (( json_status != 0 )); then
		if (( interactive_spinner )); then
			printf '\r\033[K' >&2
		fi
		cat "$reports_dir/models.err" >&2
		rm -rf "$reports_dir"
		return 1
	fi

	extra_agents=(${(f)"$(jq -r '
		[.daily[]? |
			([.modelBreakdowns[]? | .modelName | capture("^\\[(?<h>[^\\]]+)\\]\\s*") | .h] | unique) as $prefixed |
			((.metadata.agents // []) - $prefixed) as $unprefixed |
			select(($unprefixed | length) > 1 and any(.modelBreakdowns[]?; (.modelName | test("^\\[[^\\]]+\\]\\s*") | not))) |
			$unprefixed[]
		] | unique | .[]
	' "$reports_dir/models.json" 2>/dev/null)"})

	if (( ${#extra_agents} > 0 )); then
		since_compact=${since_date//-/}
		today_compact=${today_date//-/}
		for agent in $extra_agents; do
			(
				setopt local_options no_err_exit no_err_return
				[[ -n $staged_gemini_dir ]] && export GEMINI_DATA_DIR="$staged_gemini_dir"
				if [[ $agent == claude ]]; then
					ccusage claude daily --json --breakdown --since "$since_compact" --until "$today_compact" >"$reports_dir/agent-$agent.json" 2>"$reports_dir/agent-$agent.err"
				else
					ccusage "$agent" daily --json --offline --since "$since_date" --until "$today_date" >"$reports_dir/agent-$agent.json" 2>"$reports_dir/agent-$agent.err"
				fi
				print -r -- "$?" >"$reports_dir/agent-$agent.status"
			) &
			agent_pids+=($!)
		done

		while true; do
			pending_agents=0
			for agent in $extra_agents; do
				if [[ ! -f "$reports_dir/agent-$agent.status" ]]; then
					pending_agents=1
					break
				fi
			done
			(( pending_agents == 0 )) && break
			if (( interactive_spinner )); then
				frame=$((frame % ${#frames} + 1))
				spin=${frames[$frame]}
				printf '\r\033[K%s Calculating AI costs...' "$spin" >&2
			fi
			sleep 0.1
		done
		wait "${agent_pids[@]}" 2>/dev/null || true
	fi

	if (( interactive_spinner )); then
		printf '\r\033[K' >&2
	fi

	agent_map_file="$reports_dir/agent-map.json"
	print -r -- '{}' >"$agent_map_file"
	for agent in $extra_agents; do
		if [[ -f "$reports_dir/agent-$agent.status" && $(<"$reports_dir/agent-$agent.status") == 0 ]]; then
			jq --arg agent "$agent" --slurpfile rep "$reports_dir/agent-$agent.json" '.[$agent] = $rep[0]' "$agent_map_file" >"$agent_map_file.tmp" 2>/dev/null \
				&& mv "$agent_map_file.tmp" "$agent_map_file" \
				|| rm -f "$agent_map_file.tmp"
		fi
	done

	jq -r --slurpfile agents "$agent_map_file" --arg today "$today_date" --argjson compact "$compact" '
		def model_key:
			sub("^global\\.openai\\."; "")
			| if test("^claude-(haiku|opus|sonnet)-[0-9]+-[0-9]+$") then
				sub("-(?<major>[0-9]+)-(?<minor>[0-9]+)$"; "-\(.major).\(.minor)")
			else . end;
		def usd:
			(.*100 | round) as $cents
			| "$" + (($cents / 100 | floor | tostring) + "." + (($cents % 100 | tostring) | if length == 1 then "0" + . else . end));
		def rule($width): [range(0; $width)] | map("-") | join("");
		def spaces($width): [range(0; $width)] | map(" ") | join("");
		def agent_models($rep; $day_date):
			[($rep.daily // [])[] | select((.date // .period) == $day_date) | ((.modelsUsed // []) + [(.modelBreakdowns // [])[]? | .modelName] + ((.models // {}) | keys))[]] | unique;
		def claude_model_cost($rep; $day_date; $model):
			[($rep.daily // [])[] | select((.date // .period) == $day_date) | (.modelBreakdowns // [])[]? | select(.modelName == $model) | .cost] | add;
		def resolve_day($day; $agent_map):
			($day.period) as $date
			| ($day.modelBreakdowns // []) as $breakdowns
			| ([$breakdowns[] | .modelName | capture("^\\[(?<h>[^\\]]+)\\]\\s*") | .h] | unique) as $prefixed
			| (($day.metadata.agents // []) - $prefixed) as $unprefixed
			| [$unprefixed[] | select($agent_map[.] != null)] as $available_unprefixed
			| ($unprefixed - $available_unprefixed) as $missing_unprefixed
			| [
				$breakdowns[] | . as $item
				| (if ($item.modelName | test("^\\[[^\\]]+\\]\\s*")) then ($item.modelName | capture("^\\[(?<h>[^\\]]+)\\]\\s*(?<m>.*)$")) else null end) as $cap
				| if $cap != null then
					{ date: $date, model: $cap.m, harness: $cap.h, cost: $item.cost }
				elif ($unprefixed | length) == 1 then
					{ date: $date, model: $item.modelName, harness: $unprefixed[0], cost: $item.cost }
				else
					([$available_unprefixed[] | select((agent_models($agent_map[.]; $date) | index($item.modelName)) != null)]) as $matches
					| if ($matches | length) == 0 then
						if ($missing_unprefixed | length) == 1 then
							{ date: $date, model: $item.modelName, harness: $missing_unprefixed[0], cost: $item.cost }
						elif ($unprefixed | length) > 0 then
							{ date: $date, model: $item.modelName, harness: ($unprefixed | join("+")), cost: $item.cost }
						else
							{ date: $date, model: $item.modelName, harness: "unknown", cost: $item.cost }
						end
					elif ($matches | index("claude")) != null and ($matches | length) > 1 then
						(claude_model_cost($agent_map["claude"]; $date; $item.modelName) // 0) as $claude_cost
						| ($item.cost - $claude_cost) as $remainder
						| ($matches - ["claude"]) as $others
						| (
							{ date: $date, model: $item.modelName, harness: "claude", cost: $claude_cost },
							(if $remainder > 0.000001 then { date: $date, model: $item.modelName, harness: ($others | join("+")), cost: $remainder } else empty end)
						)
					else
						{ date: $date, model: $item.modelName, harness: ($matches | join("+")), cost: $item.cost }
					end
				end
			];
		($agents[0] // {}) as $agent_map
		| (.daily // []) as $days
		| [$days[] | resolve_day(.; $agent_map) | map(.model |= sub("^.*/"; ""))] as $days_rows
		| if $compact == 1 then
			[$days_rows[][] | select(.date == $today)] as $rows
			| (($rows | map(.cost) | add // 0) | usd) as $total
			| ($rows | map(.model | model_key) | unique | length) as $count
			| "\($total) (today | \($count) \(if $count == 1 then "model" else "models" end))"
		else
		(([14] + [$days_rows[][] | (.model | length)]) | max) as $model_width
		| (([7] + [$days_rows[][] | (.harness | length)]) | max) as $harness_width
		| (
			[["Date", "Model", "Harness", "Cost (USD)"]]
			+ (
				reduce range(0; ($days_rows | length)) as $i
					([]; . + (
						($days_rows[$i] | map([
							.date,
							.model,
							.harness,
							(.cost | usd)
						]))
						+ [[spaces(10), spaces($model_width), spaces($harness_width), (((($days_rows[$i] | map(.cost) | add) // 0) | usd) + " (daily subtotal) 📅")]]
						+ (if $i < ($days_rows | length) - 1 then [[rule(10), rule($model_width), rule($harness_width), rule(10)]] else [] end)
					))
			)
			+ (if ($days_rows | length) > 1 then [[rule(10), rule($model_width), rule($harness_width), rule(10)], [spaces(10), spaces($model_width), spaces($harness_width), (((($days_rows | flatten(1) | map(.cost) | add) // 0) | usd) + " (grand total) 🏁")]] else [] end)
		) | .[] | @tsv
		end
	' "$reports_dir/models.json" | column -t -s $'\t' | awk \
		-v bold="$c_bold" -v header="$c_header" -v subtotal="$c_subtotal" \
		-v grand="$c_grand" -v reset="$c_reset" -v compact="$compact" '
		compact { print bold subtotal $0 reset; next }
		NR == 1 { print bold header $0 reset; next }
		/\(daily subtotal\)/ { print bold subtotal $0 reset; next }
		/\(grand total\)/ { print bold grand $0 reset; next }
		{ print }
	'
	format_status=$?
	rm -rf "$reports_dir"
	return $format_status
}

# claude-usage prints the spend line from Claude Code's /usage screen by
# driving the TUI with expect (ships with macOS). Enterprise spend isn't in
# the local logs that ccusage reads.
#
claude-usage() {
	# An empty folder, so accepting Claude's trust prompt there grants nothing.
	local workdir="${CLAUDE_USAGE_DIR:-$HOME/.cache/claude-usage}"
	mkdir -p "$workdir" || return 1
	(cd -q "$workdir" && TERM="${TERM:-xterm-256color}" CLAUDE_USAGE_WAIT="${CLAUDE_USAGE_WAIT:-15}" expect -c '
		log_user 0
		set stty_init "cols 200 rows 60"
		spawn claude

		# First run in this folder shows a trust prompt defaulting to "No, exit",
		# so move down to "Yes, I trust this folder" before confirming. Claude
		# drops input for the rest of that session, so relaunch it; the answer is
		# saved, so later runs skip this.
		set timeout 3
		expect {
			-re {trust[^\n]{0,40}folder} {
				sleep 0.5
				send "\033\[B"
				sleep 0.5
				send "\r"
				sleep 2
				close
				wait
				spawn claude
				sleep 3
			}
			timeout {}
		}

		set timeout $env(CLAUDE_USAGE_WAIT)
		send "/usage\r"
		expect {
			-re {\$[0-9][0-9.,]* (of|/) \$[0-9][0-9.,]* spent} {
				puts [string trim $expect_out(0,string)]
			}
			timeout { puts stderr "claude-usage: no spend line"; exit 1 }
		}
	')
}

# au reports month-to-date AI costs and today's ccusage total. Each report runs
# once in parallel; the Claude enterprise spend is reused in the combined total.
# If it is unavailable, keep the all-agent ccusage total to avoid dropping Claude.
# Copilot via Pi is identified by provider; it is a breakdown, not added to that total.
#
au() {
	setopt local_options no_err_exit no_monitor pipefail

	local compact=0
	[[ ${1:-} == --compact ]] && compact=1

	local c_reset='' c_bold='' c_total='' c_copilot='' c_claude='' c_pi='' c_day='' c_warning='' c_detail=''
	if [[ ( -t 1 || -n ${CLICOLOR_FORCE:-} ) && -z ${NO_COLOR:-} ]]; then
		c_reset=$'\033[0m'
		c_bold=$'\033[1m'
		c_total=$'\033[38;5;81m'
		c_copilot=$'\033[38;5;83m'
		c_claude=$'\033[38;5;208m'
		c_pi=$'\033[38;5;141m'
		c_day=$'\033[38;5;75m'
		c_warning=$'\033[38;5;220m'
		c_detail=$'\033[2m'
	fi

	local today month_start month_start_compact today_compact tmpdir
	local all_pid claude_pid copilot_pid pi_copilot_pid enterprise_pid copilot_limit_pid
	today=$(date +%F)
	month_start=$(date +%Y-%m-01)
	month_start_compact=${month_start//-/}
	today_compact=${today//-/}
	local pi_copilot_script=${PI_COPILOT_COST_SCRIPT:-$HOME/.config/zsh/pi-copilot-cost.cjs}
	local pi_sessions_dir=${PI_COPILOT_SESSIONS_DIR:-$HOME/.pi/agent/sessions}
	local gemini_dir=${GEMINI_DATA_DIR:-$HOME/.gemini/tmp}
	local staged_gemini_dir='' rel=''
	tmpdir=$(mktemp -d "${TMPDIR:-/tmp}/au.XXXXXX") || return 1

	# ccusage reads every JSON/JSONL file under GEMINI_DATA_DIR regardless of
	# --since; stage only files modified in the requested window.
	if [[ -d $gemini_dir ]]; then
		staged_gemini_dir="$tmpdir/gemini"
		mkdir -p "$staged_gemini_dir" || { rm -rf "$tmpdir"; return 1 }
		(cd -q "$gemini_dir" && find . -type f -newermt "$month_start 00:00:00" -print0 2>/dev/null) | while IFS= read -r -d '' rel; do
			rel=${rel#./}
			[[ $rel == */* ]] && mkdir -p "$staged_gemini_dir/${rel%/*}"
			ln "$gemini_dir/$rel" "$staged_gemini_dir/$rel" 2>/dev/null || cp "$gemini_dir/$rel" "$staged_gemini_dir/$rel"
		done
	fi

	(
		setopt local_options no_err_exit
		[[ -n $staged_gemini_dir ]] && export GEMINI_DATA_DIR="$staged_gemini_dir"
		ccusage daily --json --since "$month_start" --until "$today" >"$tmpdir/all.json" 2>"$tmpdir/all.err"
		print -r -- "$?" >"$tmpdir/all.status"
	) &
	all_pid=$!
	(
		setopt local_options no_err_exit
		ccusage claude daily --json --since "$month_start_compact" --until "$today_compact" >"$tmpdir/claude.json" 2>"$tmpdir/claude.err"
		print -r -- "$?" >"$tmpdir/claude.status"
	) &
	claude_pid=$!
	(
		setopt local_options no_err_exit
		ccusage copilot daily --json --since "$month_start" --until "$today" >"$tmpdir/copilot.json" 2>"$tmpdir/copilot.err"
		print -r -- "$?" >"$tmpdir/copilot.status"
	) &
	copilot_pid=$!
	(
		setopt local_options no_err_exit
		node "$pi_copilot_script" --by-provider "$pi_sessions_dir" "$month_start" "$today" >"$tmpdir/pi-copilot.out" 2>"$tmpdir/pi-copilot.err"
		print -r -- "$?" >"$tmpdir/pi-copilot.status"
	) &
	pi_copilot_pid=$!
	(
		setopt local_options no_err_exit
		local attempt=1 max_attempts=3 rc=1
		while (( attempt <= max_attempts )); do
			claude-usage >"$tmpdir/enterprise.out" 2>"$tmpdir/enterprise.err"
			rc=$?
			[[ $rc == 0 ]] && break
			(( attempt < max_attempts )) && sleep "${AU_ENTERPRISE_RETRY_DELAY:-1}"
			attempt=$((attempt + 1))
		done
		print -r -- "$rc" >"$tmpdir/enterprise.status"
	) &
	enterprise_pid=$!
	(
		setopt local_options no_err_exit
		CLICOLOR_FORCE=0 gtimeout -k 2s 10s gh api copilot_internal/user >"$tmpdir/copilot-user.json" 2>"$tmpdir/copilot-user.err"
		print -r -- "$?" >"$tmpdir/copilot-limit.status"
	) &
	copilot_limit_pid=$!

	local -a frames
	frames=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)
	local pending completed task frame=1 spin progress
	local interactive_spinner=0 report_count=6
	[[ -t 2 ]] && interactive_spinner=1
	if (( interactive_spinner )); then
		printf '%s Calculating costs... 0%% (0/6 reports)' "${frames[1]}" >&2
	fi
	while true; do
		pending=0
		completed=0
		for task in all claude copilot pi-copilot enterprise copilot-limit; do
			if [[ -f "$tmpdir/$task.status" ]]; then
				completed=$((completed + 1))
			else
				pending=$((pending + 1))
			fi
		done
		progress=$((completed * 100 / report_count))
		if (( interactive_spinner )); then
			frame=$((frame % ${#frames} + 1))
			spin=${frames[$frame]}
			printf '\r\033[K%s Calculating costs... %d%% (%d/6 reports)' "$spin" "$progress" "$completed" >&2
		fi
		if (( pending == 0 )); then
			if (( interactive_spinner )); then sleep 0.5; fi
			break
		fi
		sleep 0.1
	done
	if (( interactive_spinner )); then
		printf '\r\033[K' >&2
	fi
	wait "$all_pid" 2>/dev/null || true
	wait "$claude_pid" 2>/dev/null || true
	wait "$copilot_pid" 2>/dev/null || true
	wait "$pi_copilot_pid" 2>/dev/null || true
	wait "$enterprise_pid" 2>/dev/null || true
	wait "$copilot_limit_pid" 2>/dev/null || true

	local all_rc claude_rc copilot_rc pi_copilot_rc enterprise_rc copilot_limit_rc
	all_rc=$(<"$tmpdir/all.status")
	claude_rc=$(<"$tmpdir/claude.status")
	copilot_rc=$(<"$tmpdir/copilot.status")
	pi_copilot_rc=$(<"$tmpdir/pi-copilot.status")
	enterprise_rc=$(<"$tmpdir/enterprise.status")
	copilot_limit_rc=$(<"$tmpdir/copilot-limit.status")

	local all_total claude_total copilot_total pi_copilot_total one_day_total copilot_limit=''
	if [[ $copilot_limit_rc == 0 ]]; then
		local copilot_entitlement
		copilot_entitlement=$(jq -er '.quota_snapshots.premium_interactions.entitlement | numbers' "$tmpdir/copilot-user.json" 2>/dev/null) || copilot_limit_rc=1
		if [[ $copilot_limit_rc == 0 ]]; then
			# Match copilot-usage's conversion: 100 AI credits per dollar.
			copilot_limit=$(LC_NUMERIC=C awk -v credits="$copilot_entitlement" 'BEGIN { amount = credits / 100; if (amount == int(amount)) printf "%.0f", amount; else printf "%.2f", amount }')
		fi
	fi
	local copilot_limit_suffix=''
	[[ -n $copilot_limit ]] && copilot_limit_suffix=" / \$$copilot_limit"
	if [[ $all_rc == 0 ]]; then
		all_total=$(jq -er '.totals.totalCost | numbers' "$tmpdir/all.json" 2>/dev/null) || all_rc=1
		one_day_total=$(jq -er --arg today "$today" '([.daily[]? | select(.period == $today) | .totalCost] | add // 0)' "$tmpdir/all.json" 2>/dev/null) || all_rc=1
	fi
	if [[ $claude_rc == 0 ]]; then
		claude_total=$(jq -er '.totals.totalCost | numbers' "$tmpdir/claude.json" 2>/dev/null) || claude_rc=1
	fi
	if [[ $copilot_rc == 0 ]]; then
		copilot_total=$(jq -er '.totals.totalCost | numbers' "$tmpdir/copilot.json" 2>/dev/null) || copilot_rc=1
	fi
	if [[ $pi_copilot_rc == 0 ]]; then
		pi_copilot_total=$(jq -er 'if type == "object" then (."github-copilot" // 0 | numbers) elif type == "number" then . else error("unexpected") end' "$tmpdir/pi-copilot.out" 2>/dev/null) || pi_copilot_rc=1
	fi

	local enterprise_line='' enterprise_spend='' enterprise_limit='' enterprise_pct='' total_cost='' copilot_cost='' cli_cost='' pi_cost='' claude_cost='' day_cost='' other_cost='' other_label='∑ Other AI (ccusage remainder)' failed=0 claude_fallback=0
	if [[ $enterprise_rc == 0 ]]; then
		enterprise_line=$(<"$tmpdir/enterprise.out")
		if [[ $enterprise_line == \$* ]]; then
			enterprise_spend=${enterprise_line#\$}
			enterprise_spend=${enterprise_spend%% *}
			enterprise_spend=${enterprise_spend//,/}
			jq -en --arg amount "$enterprise_spend" '$amount | tonumber' >/dev/null 2>&1 || enterprise_rc=1
			local enterprise_rest=${enterprise_line#\$}
			if [[ $enterprise_rc == 0 && $enterprise_rest == *\$* ]]; then
				enterprise_limit=${enterprise_rest#*\$}
				enterprise_limit=${enterprise_limit%% *}
				enterprise_limit=${enterprise_limit//,/}
				jq -en --arg amount "$enterprise_limit" '$amount | tonumber | . > 0' >/dev/null 2>&1 || enterprise_limit=''
			fi
		else
			enterprise_rc=1
		fi
	fi

	local copilot_pct='' copilot_meta=''
	if [[ $copilot_rc == 0 ]]; then
		cli_cost=$(LC_NUMERIC=C awk -v cost="$copilot_total" 'BEGIN { printf "%.2f", cost }')
	fi
	if [[ $pi_copilot_rc == 0 ]]; then
		pi_cost=$(LC_NUMERIC=C awk -v cost="$pi_copilot_total" 'BEGIN { printf "%.2f", cost }')
	fi
	if [[ $copilot_rc == 0 && $pi_copilot_rc == 0 ]]; then
		copilot_cost=$(LC_NUMERIC=C awk -v cli="$copilot_total" -v pi="$pi_copilot_total" 'BEGIN { printf "%.2f", cli + pi }')
	fi
	if [[ $enterprise_rc == 0 ]]; then
		claude_cost=$(LC_NUMERIC=C awk -v cost="$enterprise_spend" 'BEGIN { printf "%.2f", cost }')
	fi
	local pct_format='BEGIN { if (limit > 0) { s = sprintf("%.1f", (spend / limit) * 100); sub(/\.0$/, "", s); printf "%s%%", s } }'
	local copilot_spend=${copilot_cost:-${cli_cost:-$pi_cost}}
	if [[ -n $copilot_spend && -n $copilot_limit ]]; then
		copilot_pct=$(LC_NUMERIC=C awk -v spend="$copilot_spend" -v limit="$copilot_limit" "$pct_format")
	fi
	if [[ -n $claude_cost && -n $enterprise_limit ]]; then
		enterprise_pct=$(LC_NUMERIC=C awk -v spend="$enterprise_spend" -v limit="$enterprise_limit" "$pct_format")
	fi
	if [[ -n $copilot_spend && -z $copilot_cost ]]; then
		local source_label='Pi only'
		[[ $copilot_rc == 0 ]] && source_label='CLI only'
		copilot_meta="${copilot_pct:+$copilot_pct, }$source_label"
	fi

	if (( compact )); then
		local copilot_summary='unavailable' claude_summary='unavailable'
		if [[ -n $copilot_spend ]]; then
			copilot_summary="\$$copilot_spend"
			local copilot_note=${copilot_meta:-$copilot_pct}
			copilot_summary+=${copilot_note:+" ($copilot_note)"}
		fi
		if [[ -n $claude_cost ]]; then
			claude_summary="\$$claude_cost${enterprise_pct:+ ($enterprise_pct)}"
		elif [[ $claude_rc == 0 ]]; then
			claude_summary=$(LC_NUMERIC=C awk -v cost="$claude_total" 'BEGIN { printf "$%.2f (local)", cost }')
		else
			failed=1
		fi
		[[ -n $copilot_cost ]] || failed=1
		print -r -- "${c_copilot}${c_reset} $copilot_summary | ${c_claude}󰚩${c_reset} $claude_summary"
		rm -rf "$tmpdir"
		return $failed
	fi

	if [[ $all_rc == 0 && $claude_rc == 0 && $enterprise_rc == 0 ]]; then
		total_cost=$(LC_NUMERIC=C awk -v all="$all_total" -v claude="$claude_total" -v enterprise="$enterprise_spend" 'BEGIN { printf "%.2f", all - claude + enterprise }')
		print -r -- "${c_bold}${c_total}Total AI costs to date:${c_reset} ${c_bold}\$$total_cost${c_reset}"
	elif [[ $all_rc == 0 && $enterprise_rc != 0 ]]; then
		total_cost=$(LC_NUMERIC=C awk -v all="$all_total" 'BEGIN { printf "%.2f", all }')
		claude_fallback=1
		print -r -- "${c_bold}${c_total}Total AI costs to date:${c_reset} ${c_bold}\$$total_cost${c_reset}"
		print -r -- "${c_warning}⚠️ Claude Enterprise costs unavailable; total includes ccusage Claude costs instead.${c_reset}"
	else
		print -r -- "${c_bold}${c_total}Total AI costs to date:${c_reset} unavailable"
		failed=1
	fi
	print

	if [[ $copilot_rc == 0 && $pi_copilot_rc == 0 ]]; then
		print -r -- "${c_copilot} GitHub Copilot month-to-date:${c_reset} \$$copilot_cost$copilot_limit_suffix${copilot_pct:+ ($copilot_pct)}"
		print -r -- "  ${c_detail}Copilot CLI:${c_reset} \$$cli_cost"
		print -r -- "  ${c_pi}π Copilot via Pi:${c_reset} \$$pi_cost"
	elif [[ $copilot_rc == 0 ]]; then
		print -r -- "${c_copilot} GitHub Copilot month-to-date:${c_reset} \$$cli_cost$copilot_limit_suffix ($copilot_meta)"
		print -r -- "${c_warning}⚠️ Pi Copilot costs unavailable; subtotal excludes Pi.${c_reset}"
		failed=1
	elif [[ $pi_copilot_rc == 0 ]]; then
		print -r -- "${c_copilot} GitHub Copilot month-to-date:${c_reset} \$$pi_cost$copilot_limit_suffix ($copilot_meta)"
		print -r -- "${c_warning}⚠️ Copilot CLI costs unavailable; subtotal excludes CLI.${c_reset}"
		failed=1
	else
		print -r -- "${c_copilot} GitHub Copilot month-to-date:${c_reset} unavailable"
		failed=1
	fi
	print

	if [[ $enterprise_rc == 0 ]]; then
		print -r -- "${c_claude}󰚩 Claude Code (Enterprise):${c_reset} $enterprise_line${enterprise_pct:+ ($enterprise_pct)}"
	elif (( claude_fallback )); then
		if [[ $claude_rc == 0 ]]; then
			claude_cost=$(LC_NUMERIC=C awk -v cost="$claude_total" 'BEGIN { printf "%.2f", cost }')
			print -r -- "${c_claude}󰚩 Claude Code (Enterprise):${c_reset} unavailable; ccusage Claude fallback: \$$claude_cost"
		else
			other_label='∑ Other AI (includes unseparated Claude)'
			print -r -- "${c_claude}󰚩 Claude Code (Enterprise):${c_reset} unavailable; Claude costs remain included in ccusage total"
		fi
	else
		print -r -- "${c_claude}󰚩 Claude Code (Enterprise):${c_reset} unavailable"
		failed=1
	fi
	if [[ $all_rc == 0 && $copilot_rc == 0 && $pi_copilot_rc == 0 ]]; then
		if [[ $enterprise_rc == 0 && $claude_rc == 0 ]] || (( claude_fallback )); then
			if [[ $claude_rc == 0 ]]; then
				other_cost=$(LC_NUMERIC=C awk -v total="$total_cost" -v copilot="$copilot_cost" -v claude="$claude_cost" 'BEGIN { printf "%.2f", total - copilot - claude }')
			else
				other_cost=$(LC_NUMERIC=C awk -v total="$total_cost" -v copilot="$copilot_cost" 'BEGIN { printf "%.2f", total - copilot }')
			fi
		fi
	fi
	print
	if [[ -n $other_cost ]]; then
		print -r -- "${c_detail}$other_label:${c_reset} \$$other_cost"
		local pi_other_rows pi_provider pi_provider_raw pi_provider_cost pi_other_sum=0 pi_other_count=0 other_agents='' other_cli_delta formatted_delta cli_label
		pi_other_rows=$(jq -r 'if type == "object" then to_entries | map(select(.key != "github-copilot" and (.value | numbers) >= 0.005)) | sort_by(-.value, .key) | .[] | "\(.key)\t\(.value)" else empty end' "$tmpdir/pi-copilot.out" 2>/dev/null)
		other_agents=$(jq -r '[.daily[]?.metadata?.agents[]? | select(. != "claude" and . != "copilot" and . != "pi")] | unique | sort | join(", ")' "$tmpdir/all.json" 2>/dev/null)
		if [[ -n $pi_other_rows ]]; then
			while IFS=$'\t' read -r pi_provider pi_provider_raw; do
				pi_provider_cost=$(LC_NUMERIC=C awk -v cost="$pi_provider_raw" 'BEGIN { printf "%.2f", cost }')
				pi_other_sum=$(LC_NUMERIC=C awk -v sum="$pi_other_sum" -v cost="$pi_provider_cost" 'BEGIN { printf "%.2f", sum + cost }')
				pi_other_count=$((pi_other_count + 1))
				print -r -- "  ${c_pi}π $pi_provider via Pi:${c_reset} \$$pi_provider_cost"
			done <<< "$pi_other_rows"
		fi
		if (( pi_other_count > 0 )); then
			other_cli_delta=$(LC_NUMERIC=C awk -v other="$other_cost" -v pi_sum="$pi_other_sum" 'BEGIN { d = other - pi_sum; if (d > -0.005 && d < 0.005) d = 0; printf "%.2f", d }')
			if [[ $other_cli_delta != 0.00 || -n $other_agents ]]; then
				if [[ $other_cli_delta == -* ]]; then
					formatted_delta="-\$${other_cli_delta#-}"
				else
					formatted_delta="\$$other_cli_delta"
				fi
				if (( claude_fallback )) && [[ $claude_rc != 0 ]]; then
					cli_label=${other_agents:+"Other CLIs ($other_agents) + unseparated Claude"}
					cli_label=${cli_label:-Other / unseparated Claude}
				elif [[ -n $other_agents ]]; then
					cli_label="Other CLIs ($other_agents)"
				else
					cli_label='Pricing / rounding delta'
				fi
				print -r -- "  ${c_detail}$cli_label:${c_reset} $formatted_delta"
			fi
		elif [[ -n $other_agents ]]; then
			print -r -- "  ${c_detail}Other CLIs ($other_agents):${c_reset} \$$other_cost"
		fi
	else
		print -r -- "${c_detail}$other_label:${c_reset} unavailable"
	fi
	print

	if [[ $all_rc == 0 ]]; then
		day_cost=$(LC_NUMERIC=C awk -v cost="$one_day_total" 'BEGIN { printf "%.2f", cost }')
		print -r -- "${c_day} One-day usage total ($today, included in MTD):${c_reset} \$$day_cost"
	else
		print -r -- "${c_day} One-day usage total ($today, included in MTD):${c_reset} unavailable"
		failed=1
	fi

	if (( failed )); then
		print -u2 -r -- "au: one or more cost reports failed"
	fi
	rm -rf "$tmpdir"
	return $failed
}

# repos_update fast-forwards the default branch (main/master) of every git repo
# under a directory (default: ~/code/fastly) without disturbing work in
# progress.
#
# Each Git repository costs one network round trip, and independent Git common
# directories are fetched concurrently (up to 8 at a time). Linked worktrees
# share a common directory and therefore share one fetch. Fetches only write
# remote-tracking refs:
#
#   git fetch origin +refs/heads/*:refs/remotes/origin/*
#
# refs/remotes/origin/* mirror origin and are always safe to force, so this is
# performed in dry-run mode too. Everything after it is local: the repo is
# classified from those refs, and only then, and only in a live run, is the
# local branch moved with
#
#   git fetch . refs/remotes/origin/<branch>:<branch>
#
# which writes the fetched commits straight into refs/heads/<branch> and never
# reads or writes the working tree, the index or HEAD. Without a leading `+`
# that refspec is fast-forward only, so a diverged local branch is rejected
# rather than clobbered. That is also why there is no stash/pop here: nothing
# in the working tree is ever at risk, and stash/pop is the step that would
# actually put it at risk. It never runs checkout, stash, reset or pull.
#
# Git refuses that refspec when <branch> is checked out here or in a linked
# worktree. Being checked out here falls back to `git merge --ff-only`, and
# only when the working tree is clean; a linked worktree is skipped. Anything
# else is skipped with a printed reason.
#
# Classifying before mutating is what makes --dry-run trustworthy: both modes
# run the same checks in the same order and diverge only at the final update,
# so a preview cannot promise something a live run then refuses.
#
# Usage: repos_update [-n|--dry-run] [directory]
function repos_update {
	# Keep zsh from printing job-control messages for the background fetches.
	setopt localoptions no_monitor

	# Flags are accepted in any position. A misplaced flag must never be treated
	# as a path or silently dropped: doing so would turn a requested preview
	# into a live run.
	local dry_run=0 root= arg
	local -i show_progress=0
	for arg in "$@"; do
		case $arg in
			-n|--dry-run) dry_run=1 ;;
			-*)
				echo "repos_update: unknown option: $arg" >&2
				echo "usage: repos_update [-n|--dry-run] [directory]" >&2
				return 2 ;;
			*)
				if [[ -n $root ]]; then
					echo "repos_update: unexpected argument: $arg" >&2
					return 2
				fi
				root=$arg ;;
		esac
	done

	root=${root:-$HOME/code/fastly}
	if [[ ! -d $root ]]; then
		echo "repos_update: not a directory: $root" >&2
		return 1
	fi
	[[ -t 1 ]] && show_progress=1
	if (( show_progress )); then
		printf 'Thinking...'
	fi

	# Across 80+ repos a single credential prompt would stall the whole run, and
	# an unresponsive host would stall it just as effectively, so both fail fast
	# rather than block. The ssh options bound the ssh transport; the
	# http.lowSpeed* pair does the same for https by aborting a transfer that
	# sits under 1KB/s for 20s. Neither transport is left able to hang forever.
	local ssh_cmd="${GIT_SSH_COMMAND:-ssh}"
	local -x GIT_TERMINAL_PROMPT=0
	local -x GIT_SSH_COMMAND="$ssh_cmd -o BatchMode=yes -o ConnectTimeout=10 -o ServerAliveInterval=10 -o ServerAliveCountMax=3"
	local -a timeout_opts=(-c http.lowSpeedLimit=1000 -c http.lowSpeedTime=20)

	# Escapes only when stdout is a terminal, so piping to a file or a pager
	# yields plain text rather than literal control codes.
	local green= yellow= red= dim= off=
	if [[ -t 1 && -z ${NO_COLOR:-} ]]; then
		green=$'\033[32m' yellow=$'\033[33m' red=$'\033[31m' dim=$'\033[2m' off=$'\033[0m'
	fi

	local -i updated=0 uptodate=0 skipped=0 failed=0
	local dir name git_dir top branch cur_branch before remote_sha after err msg counts b
	local common_dir fetch_tmp fetch_index pid
	local -i ahead behind fetch_count=0 i
	local -i completed=0 batch_start=1 batch_end=0 batch_done=0 batch_size=0 last_progress=-1
	local -a g fetch_dirs pids
	local -A fetch_index_by_common

	# Pointing at a repo root should act on that one repo, not on its
	# subdirectories.
	local -a repos
	top=$(git -C $root rev-parse --show-toplevel 2>/dev/null)
	if [[ -n $top && ${top:A} == ${root:A} ]]; then
		repos=($root)
	else
		repos=($root/*(N-/))
	fi

	# Schedule one fetch per Git common directory. Linked worktrees share
	# remote-tracking refs, so fetching each common directory only once avoids
	# competing writes to the same refs. Preflight the same conditions as the
	# processing loop so repos that would be skipped do not fetch needlessly.
	fetch_tmp=$(mktemp -d "${TMPDIR:-/tmp}/repos_update.XXXXXXXX") || {
		echo "repos_update: could not create temporary directory" >&2
		return 1
	}
	for dir in $repos; do
		top=$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null) || continue
		[[ -n $top && ${top:A} == ${dir:A} ]] || continue
		g=(git "${timeout_opts[@]}" -C "$dir")
		$g remote get-url origin >/dev/null 2>&1 || continue
		git_dir=$($g rev-parse --absolute-git-dir 2>/dev/null) || continue
		[[ -e $git_dir/rebase-merge || -e $git_dir/rebase-apply || -e $git_dir/MERGE_HEAD || -e $git_dir/CHERRY_PICK_HEAD || -e $git_dir/BISECT_LOG ]] && continue

		branch=$($g symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null)
		if [[ -z $branch ]]; then
			$g remote set-head origin --auto >/dev/null 2>&1
			branch=$($g symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null)
		fi
		branch=${branch#origin/}
		if [[ -z $branch ]]; then
			for b in main master; do
				$g show-ref --verify --quiet refs/remotes/origin/$b && { branch=$b; break }
			done
		fi
		[[ -n $branch ]] || continue

		common_dir=$($g rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || continue
		if [[ -z ${fetch_index_by_common[$common_dir]-} ]]; then
			(( fetch_count++ ))
			fetch_index_by_common[$common_dir]=$fetch_count
			fetch_dirs[$fetch_count]=$dir
		fi
	done

	# Fetch independent Git repositories in batches of 8. Each task writes its
	# result separately so reporting and local branch updates stay ordered.
	if (( show_progress )); then
		printf '\rThinking... 0/%d repos fetched' $fetch_count
	fi
	while (( batch_start <= fetch_count )); do
		batch_end=$(( batch_start + 7 ))
		(( batch_end > fetch_count )) && batch_end=$fetch_count
		batch_size=$(( batch_end - batch_start + 1 ))
		pids=()
		for (( i = batch_start; i <= batch_end; i++ )); do
			dir=$fetch_dirs[$i]
			(
				if err=$(git "${timeout_opts[@]}" -C "$dir" fetch --quiet origin "+refs/heads/*:refs/remotes/origin/*" 2>&1 >/dev/null); then
					print -r -- 0 > "$fetch_tmp/$i.status"
				else
					print -r -- "$err" > "$fetch_tmp/$i.error"
					print -r -- 1 > "$fetch_tmp/$i.status"
				fi
			) &
			pids+=($!)
		done

		if (( show_progress )); then
			batch_done=0
			while (( batch_done < batch_size )); do
				batch_done=0
				for (( i = batch_start; i <= batch_end; i++ )); do
					[[ -f $fetch_tmp/$i.status ]] && (( batch_done++ ))
				done
				completed=$(( batch_start - 1 + batch_done ))
				if (( completed != last_progress )); then
					printf '\rThinking... %d/%d repos fetched' $completed $fetch_count
					last_progress=$completed
				fi
				(( batch_done < batch_size )) && sleep 0.1
			done
		fi
		for pid in $pids; do wait $pid || true; done
		batch_start=$(( batch_end + 1 ))
	done
	if (( show_progress )); then
		printf '\r\033[K'
	fi

	for dir in $repos; do
		name=${dir:t}

		# rev-parse discovers the *enclosing* repo, so without this check any
		# plain subdirectory of a repo masquerades as a repo of its own and the
		# same repo gets processed once per subdirectory.
		top=$(git -C $dir rev-parse --show-toplevel 2>/dev/null) || continue
		[[ -n $top && ${top:A} == ${dir:A} ]] || continue
		git_dir=$(git -C $dir rev-parse --absolute-git-dir 2>/dev/null) || continue
		printf '%-34s ' $name

		# Pin git to this repo once instead of repeating -C on every call.
		g=(git $timeout_opts -C $dir)

		if ! $g remote get-url origin >/dev/null 2>&1; then
			printf '%s\n' "${dim}skip: no origin remote${off}"; (( skipped++ )); continue
		fi

		# A rebase/merge/cherry-pick/bisect leaves HEAD detached, which would let
		# the update move a branch the operation is still replaying onto.
		if [[ -e $git_dir/rebase-merge || -e $git_dir/rebase-apply || -e $git_dir/MERGE_HEAD || -e $git_dir/CHERRY_PICK_HEAD || -e $git_dir/BISECT_LOG ]]; then
			printf '%s\n' "${yellow}skip: git operation in progress${off}"; (( skipped++ )); continue
		fi

		# Resolve the default branch from the cached origin/HEAD; set-head only
		# rewrites a remote-tracking ref, so it is safe to repair on the fly.
		branch=$($g symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null)
		if [[ -z $branch ]]; then
			$g remote set-head origin --auto >/dev/null 2>&1
			branch=$($g symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null)
		fi
		branch=${branch#origin/}
		if [[ -z $branch ]]; then
			for b in main master; do
				$g show-ref --verify --quiet refs/remotes/origin/$b && { branch=$b; break }
			done
		fi
		if [[ -z $branch ]]; then
			printf '%s\n' "${yellow}skip: cannot determine default branch${off}"; (( skipped++ )); continue
		fi

		# The fetch was the only network operation and ran in the bounded batch
		# above. It writes only remote-tracking refs, so dry-run and live mode
		# classify the same fetched state.
		common_dir=$($g rev-parse --path-format=absolute --git-common-dir 2>/dev/null)
		fetch_index=${fetch_index_by_common[$common_dir]-}
		if [[ -z $fetch_index || ! -f $fetch_tmp/$fetch_index.status ]]; then
			printf '%s\n' "${red}fetch failed: no fetch result${off}"; (( failed++ )); continue
		fi
		if [[ $(<"$fetch_tmp/$fetch_index.status") != 0 ]]; then
			err=$(<"$fetch_tmp/$fetch_index.error")
			msg=$(printf '%s\n' $err | grep -m1 -E '^(fatal|error):')
			printf '%s\n' "${red}fetch failed: ${msg:-${err##*$'\n'}}${off}"; (( failed++ )); continue
		fi

		before=$($g rev-parse --quiet --verify refs/heads/$branch 2>/dev/null)
		remote_sha=$($g rev-parse --quiet --verify refs/remotes/origin/$branch 2>/dev/null)
		if [[ -z $remote_sha ]]; then
			printf '%s\n' "${yellow}skip: origin/$branch missing after fetch${off}"; (( skipped++ )); continue
		fi

		# Nothing to do beats every other outcome: a repo that is already current
		# is reported as such even if its tree is dirty, because no update is
		# being withheld.
		ahead=0 behind=0
		if [[ -n $before ]]; then
			# left = commits only we have, right = commits only origin has.
			counts=$($g rev-list --left-right --count refs/heads/$branch...refs/remotes/origin/$branch 2>/dev/null)
			ahead=${counts%%[[:space:]]*}
			behind=${counts##*[[:space:]]}
			if (( ahead > 0 )); then
				printf '%s\n' "${yellow}skip: $branch diverged (ahead $ahead, behind $behind)${off}"; (( skipped++ )); continue
			fi
			if (( behind == 0 )); then
				printf '%s\n' "${dim}up to date${off}"; (( uptodate++ )); continue
			fi
		fi

		# An update is due. Rule out the cases where it cannot be applied before
		# attempting it, so that a dry run reaches the same verdict a live run
		# would rather than inferring it from a failure message afterwards.
		cur_branch=$($g symbolic-ref --quiet --short HEAD 2>/dev/null)
		if [[ $cur_branch == $branch ]]; then
			# $branch is checked out here, so the branch update is refused by
			# design and this falls back to a merge. Untracked files are not
			# checked because merge aborts itself rather than overwrite them.
			if [[ -n $($g status --porcelain --untracked-files=no 2>/dev/null) ]]; then
				printf '%s\n' "${yellow}skip: $branch checked out with uncommitted changes${off}"; (( skipped++ )); continue
			fi
		elif $g worktree list --porcelain 2>/dev/null | grep -qxF "branch refs/heads/$branch"; then
			printf '%s\n' "${yellow}skip: $branch checked out in another worktree${off}"; (( skipped++ )); continue
		fi

		if (( dry_run )); then
			if [[ -z $before ]]; then
				printf '%s\n' "${green}would create $branch${off}"
			else
				printf '%s\n' "${green}would fast-forward $branch by $behind${off}"
			fi
			(( updated++ )); continue
		fi

		if [[ $cur_branch == $branch ]]; then
			if ! err=$($g merge --ff-only --quiet origin/$branch 2>&1 >/dev/null); then
				printf '%s\n' "${yellow}skip: $branch not fast-forwardable${off}"; (( skipped++ )); continue
			fi
		elif ! err=$($g fetch . "refs/remotes/origin/$branch:$branch" 2>&1 >/dev/null); then
			# Purely local, and every expected refusal was ruled out above, so a
			# failure here is genuinely unexpected rather than a known skip.
			msg=$(printf '%s\n' $err | grep -m1 -E '^(fatal|error):')
			printf '%s\n' "${red}update failed: ${msg:-${err##*$'\n'}}${off}"; (( failed++ )); continue
		fi

		after=$($g rev-parse --quiet --verify refs/heads/$branch 2>/dev/null)
		if [[ -z $before ]]; then
			printf '%s\n' "${green}created $branch @ ${after:0:7}${off}"
		else
			printf '%s\n' "${green}$branch ${before:0:7} → ${after:0:7} (+$behind)${off}"
		fi
		(( updated++ ))
	done

	rm -rf "$fetch_tmp"
	printf '\n%d updated, %d up to date, %d skipped, %d failed\n' $updated $uptodate $skipped $failed
	(( failed == 0 ))
}
