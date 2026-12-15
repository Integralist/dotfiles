#!/usr/bin/env zsh
# Behaviour tests for au (.config/zsh/functions.zsh).
emulate -L zsh
setopt err_exit no_unset pipe_fail

SRC=${1:-${0:A:h}/../.config/zsh/functions.zsh}
WS=${TMPDIR:-/tmp}/au_test.$$
trap 'rm -rf "$WS"' EXIT
mkdir -p "$WS"
FN=$WS/au.fn.zsh
awk '/^au\(\) \{/,/^}/' "$SRC" > "$FN"
[[ -s $FN ]] || { print -u2 "FAIL: could not extract au from $SRC"; exit 1 }
source "$FN"

AU_LOG=$WS/calls
: > "$AU_LOG"
AU_ENTERPRISE_RETRY_DELAY=0
date() {
	case "$1" in
		+%F) print -r -- 2026-10-20 ;;
		+%Y-%m-01) print -r -- 2026-10-01 ;;
		*) return 1 ;;
	esac
}
ccusage() {
	print -r -- "$*" >> "$AU_LOG"
	if [[ ${AU_FAIL:-} == all && "$*" != *claude* && "$*" != *copilot* ]]; then
		return 1
	fi
	if [[ ( ${AU_FAIL:-} == claude || ${AU_FAIL:-} == enterprise-claude ) && "$*" == *claude\ daily* ]]; then
		return 1
	fi
	if [[ ( ${AU_FAIL:-} == copilot || ${AU_FAIL:-} == copilot-pi ) && "$*" == *copilot\ daily* ]]; then
		return 1
	fi
	if [[ "$*" == *claude\ daily* ]]; then
		print -r -- '{"daily":[{"period":"2026-10-20","totalCost":2}],"totals":{"totalCost":2}}'
	elif [[ "$*" == *copilot\ daily* ]]; then
		print -r -- '{"daily":[{"date":"2026-10-20","totalCost":1.25}],"totals":{"totalCost":1.25}}'
	else
		print -r -- '{"daily":[{"period":"2026-10-01","totalCost":10},{"period":"2026-10-20","totalCost":5.25}],"totals":{"totalCost":15.25}}'
	fi
}
claude-usage() {
	[[ ${AU_FAIL:-} != enterprise && ${AU_FAIL:-} != enterprise-claude ]] || return 1
	print -r -- '$3.50 of $10.00 spent'
}
node() {
	[[ ${AU_FAIL:-} != pi && ${AU_FAIL:-} != copilot-pi ]] || return 1
	print -r -- 2.10847918
}
cat > "$WS/gh" <<'EOF'
#!/usr/bin/env zsh
[[ ${AU_FAIL:-} != copilot-limit ]] || exit 1
if [[ ${AU_FAIL:-} == slow-copilot-limit ]]; then
	sleep 13
elif [[ -n ${AU_QUOTA_DELAY:-} ]]; then
	sleep "$AU_QUOTA_DELAY"
fi
quota_json='{"quota_snapshots":{"premium_interactions":{"entitlement":80000}}}'
if [[ -n ${CLICOLOR_FORCE:-} && $CLICOLOR_FORCE != 0 ]]; then
	printf '\033[32m%s\033[0m\n' "$quota_json"
else
	print -r -- "$quota_json"
fi
EOF
chmod +x "$WS/gh"
export PATH="$WS:$PATH"

output=$(au)
first_line=${output%%$'\n'*}
[[ $first_line == 'Total AI costs to date: $16.75' ]] || {
	print -u2 "FAIL: unexpected first line: $first_line"
	exit 1
}
[[ $output == *' GitHub Copilot'* && $output == *'󰚩 Claude Code (Enterprise)'* && $output == *'π Copilot via Pi'* && $output == *'∑ Other AI'* && $output == *' One-day usage total'* ]] || {
	print -u2 'FAIL: missing Nerd Font and Pi icons'
	exit 1
}
[[ $output == *$'Total AI costs to date: $16.75\n\n GitHub Copilot'* && $output == *$'Copilot via Pi: $2.11\n\n󰚩 Claude Code'* && $output == *$'Claude Code (Enterprise): $3.50 of $10.00 spent (35%)\n\n∑ Other AI'* && $output == *$'∑ Other AI (ccusage remainder): $9.89\n\n One-day'* ]] || {
	print -u2 'FAIL: cost sections need breathing room'
	exit 1
}
[[ $output == *'GitHub Copilot month-to-date: $3.36 / $800 (0.4%)'* ]] || {
	print -u2 'FAIL: missing combined Copilot month-to-date cost and allowance'
	exit 1
}
[[ $output == *'Copilot CLI: $1.25'* && $output == *'Copilot via Pi: $2.11'* ]] || {
	print -u2 'FAIL: missing Copilot source breakdown'
	exit 1
}
[[ $output == *'Claude Code (Enterprise): $3.50 of $10.00 spent (35%)'* ]] || {
	print -u2 'FAIL: missing Claude Enterprise usage'
	exit 1
}
[[ $output == *'One-day usage total (2026-10-20, included in MTD): $5.25'* ]] || {
	print -u2 'FAIL: missing one-day total'
	exit 1
}
[[ $(wc -l < "$AU_LOG" | tr -d ' ') == 3 ]] || {
	print -u2 'FAIL: expected one invocation per ccusage report'
	exit 1
}
print 'PASS  au calculates all four sections from month-to-date reports'

compact_output=$(au --compact)
[[ $compact_output == ' $3.36 (0.4%) | 󰚩 $3.50 (35%)' ]] || {
	print -u2 "FAIL: unexpected compact monthly summary: $compact_output"
	exit 1
}
compact_output=$(AU_FAIL=copilot-limit au --compact)
[[ $compact_output == ' $3.36 | 󰚩 $3.50 (35%)' ]] || {
	print -u2 "FAIL: compact output without an allowance: $compact_output"
	exit 1
}
compact_output=$(AU_FAIL=slow-copilot-limit au --compact)
[[ $compact_output == ' $3.36 | 󰚩 $3.50 (35%)' ]] || {
	print -u2 "FAIL: a stalled allowance lookup must not block compact spend: $compact_output"
	exit 1
}
compact_output=$(AU_FAIL=enterprise au --compact)
[[ $compact_output == ' $3.36 (0.4%) | 󰚩 $2.00 (local)' ]] || {
	print -u2 "FAIL: compact output without Enterprise usage: $compact_output"
	exit 1
}
if compact_output=$(AU_FAIL=pi au --compact 2>/dev/null); then
	print -u2 'FAIL: partial compact Copilot spend must return a failure'
	exit 1
fi
[[ $compact_output == ' $1.25 (0.2%, CLI only) | 󰚩 $3.50 (35%)' ]] || {
	print -u2 "FAIL: compact output without Pi costs: $compact_output"
	exit 1
}
forced_compact=$(CLICOLOR_FORCE=1 au --compact)
[[ $forced_compact == *$'\033[38;5;83m\033[0m ''$3.36 (0.4%)'* ]] || {
	print -u2 "FAIL: forced color must preserve the Copilot percentage: $forced_compact"
	exit 1
}
print 'PASS  au compact shows spend, budget share, and partial data on one line'

forced_output=$(CLICOLOR_FORCE=1 au)
[[ $forced_output == *$'\033[1m\033[38;5;81mTotal AI costs to date:'* && $forced_output == *$'\033[38;5;83m'*'GitHub Copilot'* && $forced_output == *$'\033[2mCopilot CLI:'* ]] || {
	print -u2 'FAIL: CLICOLOR_FORCE should color au output even when it is not a terminal'
	exit 1
}
forced_no_color=$(CLICOLOR_FORCE=1 NO_COLOR=1 au)
[[ $forced_no_color != *$'\033['* ]] || {
	print -u2 'FAIL: NO_COLOR should win over CLICOLOR_FORCE'
	exit 1
}
print 'PASS  au colors piped output only when CLICOLOR_FORCE is set'

export AU_FAIL=copilot-limit
unsetopt err_exit
output=$(au 2>&1); rc=$?
setopt err_exit
[[ $rc == 0 && $output == *'GitHub Copilot month-to-date: $3.36'* && $output != *' / $800'* && $output != *'GitHub Copilot month-to-date: $3.36 ('* ]] || {
	print -u2 'FAIL: unavailable Copilot allowance should not hide the cost or fail au'
	exit 1
}
print 'PASS  au keeps Copilot costs available when the allowance lookup fails'

assert_unavailable() {
	local failure=$1 expected=$2 output rc
	AU_FAIL=$failure
	unsetopt err_exit
	output=$(au 2>&1); rc=$?
	setopt err_exit
	[[ $rc != 0 && $output == *"$expected"* ]] || {
		print -u2 "FAIL: $failure failure did not report $expected"
		exit 1
	}
	print "PASS  au handles $failure report failure"
}
assert_unavailable all 'Total AI costs to date: unavailable'
assert_unavailable claude 'Total AI costs to date: unavailable'

assert_copilot_partial() {
	local failure=$1 expected=$2 output rc
	AU_FAIL=$failure
	unsetopt err_exit
	output=$(au 2>&1); rc=$?
	setopt err_exit
	[[ $rc != 0 && $output == *"$expected"* ]] || {
		print -u2 "FAIL: $failure did not report $expected"
		exit 1
	}
	print "PASS  au reports partial Copilot usage when $failure fails"
}
assert_copilot_partial copilot 'GitHub Copilot month-to-date: $2.11 / $800 (0.3%, Pi only)'
assert_copilot_partial pi 'GitHub Copilot month-to-date: $1.25 / $800 (0.2%, CLI only)'
assert_unavailable copilot-pi 'GitHub Copilot month-to-date: unavailable'

AU_FAIL=enterprise
unsetopt err_exit
output=$(au 2>&1); rc=$?
setopt err_exit
first_line=${output%%$'\n'*}
[[ $rc == 0 && $first_line == 'Total AI costs to date: $15.25' ]] || {
	print -u2 'FAIL: Enterprise failure should fall back to the all-agent ccusage total'
	exit 1
}
[[ $output == *'⚠️ Claude Enterprise costs unavailable; total includes ccusage Claude costs instead.'* ]] || {
	print -u2 'FAIL: missing Claude Enterprise fallback warning'
	exit 1
}
[[ $output == *'Claude Code (Enterprise): unavailable; ccusage Claude fallback: $2.00'* && $output == *'∑ Other AI (ccusage remainder): $9.89'* ]] || {
	print -u2 'FAIL: missing Claude fallback or Other AI residual'
	exit 1
}
print 'PASS  au falls back to ccusage Claude costs when Enterprise usage fails'

AU_FAIL=enterprise-claude
unsetopt err_exit
output=$(au 2>&1); rc=$?
setopt err_exit
first_line=${output%%$'\n'*}
[[ $rc == 0 && $first_line == 'Total AI costs to date: $15.25' ]] || {
	print -u2 'FAIL: aggregate fallback should work without the Claude-only report'
	exit 1
}
[[ $output == *'Claude costs remain included in ccusage total'* && $output == *'∑ Other AI (includes unseparated Claude): $11.89'* ]] || {
	print -u2 'FAIL: missing aggregate-only Claude fallback breakdown'
	exit 1
}
print 'PASS  au falls back to all-agent totals if Claude details also fail'

# Verify Other AI breakdown by Pi provider and remaining CLIs.
AU_OTHER_MODE=breakdown
ccusage() {
	if [[ "$*" == *claude\ daily* ]]; then
		print -r -- '{"daily":[{"period":"2026-10-20","totalCost":2}],"totals":{"totalCost":2}}'
	elif [[ "$*" == *copilot\ daily* ]]; then
		print -r -- '{"daily":[{"date":"2026-10-20","totalCost":1.25}],"totals":{"totalCost":1.25}}'
	else
		print -r -- '{"daily":[{"period":"2026-10-01","totalCost":10,"metadata":{"agents":["pi","gemini"]}},{"period":"2026-10-20","totalCost":5.25,"metadata":{"agents":["claude","codex","copilot","pi"]}}],"totals":{"totalCost":15.25}}'
	fi
}
node() {
	[[ $* == *--by-provider* ]] || {
		print -u2 'FAIL: expected au to pass --by-provider to Pi cost script'
		exit 1
	}
	if [[ ${AU_OTHER_MODE:-} == negative-delta ]]; then
		print -r -- '{"github-copilot":2.10847918,"google-vertex":7.00,"amazon-bedrock":3.10}'
	else
		print -r -- '{"github-copilot":2.10847918,"google-vertex":6.50,"amazon-bedrock":1.38,"pi-auto-model":0}'
	fi
}
AU_FAIL=''
output=$(au)
[[ $output == *$'∑ Other AI (ccusage remainder): $9.89\n  π google-vertex via Pi: $6.50\n  π amazon-bedrock via Pi: $1.38\n  Other CLIs (codex, gemini): $2.01'* ]] || {
	print -u2 "FAIL: missing Other AI provider and CLI breakdown:\n$output"
	exit 1
}
[[ $output != *'pi-auto-model'* ]] || {
	print -u2 'FAIL: zero-cost Pi provider should not be displayed'
	exit 1
}
AU_OTHER_MODE=negative-delta
output=$(au)
[[ $output == *'Other CLIs (codex, gemini): -$0.21'* ]] || {
	print -u2 "FAIL: negative pricing delta should format as -\$0.21:\n$output"
	exit 1
}
print 'PASS  au breaks down Other AI by Pi provider and remaining CLIs'

# Verify claude-usage retries up to 2 times (3 total attempts) before falling back.
AU_FAIL=''
claude-usage() {
	local n=0
	[[ -s $WS/enterprise_attempts ]] && n=$(<"$WS/enterprise_attempts")
	n=$((n + 1))
	print -r -- "$n" > "$WS/enterprise_attempts"
	(( n >= 3 )) || return 1
	print -r -- '$3.50 of $10.00 spent'
}
: > "$WS/enterprise_attempts"
output=$(au)
[[ $(<"$WS/enterprise_attempts") == 3 && $output == *'Claude Code (Enterprise): $3.50 of $10.00 spent (35%)'* ]] || {
	print -u2 'FAIL: expected au to retry claude-usage twice and succeed on the 3rd attempt'
	exit 1
}
claude-usage() {
	local n=0
	[[ -s $WS/enterprise_attempts ]] && n=$(<"$WS/enterprise_attempts")
	print -r -- "$((n + 1))" > "$WS/enterprise_attempts"
	return 1
}
: > "$WS/enterprise_attempts"
output=$(au)
[[ $(<"$WS/enterprise_attempts") == 3 && $output == *'Claude Code (Enterprise): unavailable; ccusage Claude fallback: $2.00'* ]] || {
	print -u2 'FAIL: expected au to fall back after 3 failed claude-usage attempts'
	exit 1
}
print 'PASS  au retries claude-usage up to 2 times before falling back'

# Verify au stages only Gemini files modified on or after month_start.
mkdir -p "$WS/gemini-old/proj/chats" "$WS/gemini-mixed/proj/chats"
: > "$WS/gemini-old/proj/chats/session.json"
touch -t 202609302359 "$WS/gemini-old/proj/chats/session.json"
: > "$WS/gemini-mixed/proj/chats/old.json"
touch -t 202609302359 "$WS/gemini-mixed/proj/chats/old.json"
: > "$WS/gemini-mixed/proj/chats/new.json"
touch -t 202610011200 "$WS/gemini-mixed/proj/chats/new.json"
GEMINI_ENV_LOG=$WS/gemini-env
claude-usage() {
	print -r -- '$3.50 of $10.00 spent'
}
ccusage() {
	if [[ "$*" == *claude\ daily* ]]; then
		print -r -- '{"daily":[{"period":"2026-10-20","totalCost":2}],"totals":{"totalCost":2}}'
	elif [[ "$*" == *copilot\ daily* ]]; then
		print -r -- '{"daily":[{"date":"2026-10-20","totalCost":1.25}],"totals":{"totalCost":1.25}}'
	else
		local files=''
		[[ -n ${GEMINI_DATA_DIR:-} && -d $GEMINI_DATA_DIR ]] && files=$(cd "$GEMINI_DATA_DIR" && find . -type f | sort | paste -sd, -)
		print -r -- "${GEMINI_DATA_DIR:-}|$files" > "$GEMINI_ENV_LOG"
		print -r -- '{"daily":[{"period":"2026-10-20","totalCost":5.25}],"totals":{"totalCost":15.25}}'
	fi
}
GEMINI_DATA_DIR=$WS/gemini-old au >/dev/null
seen_old=$(<"$GEMINI_ENV_LOG")
[[ -n ${seen_old%|*} && ${seen_old%|*} != "$WS/gemini-old" && -z ${seen_old#*|} ]] || {
	print -u2 "FAIL: expected empty GEMINI_DATA_DIR override when no Gemini files changed since month_start, got '$seen_old'"
	exit 1
}
GEMINI_DATA_DIR=$WS/gemini-mixed au >/dev/null
seen_mixed=$(<"$GEMINI_ENV_LOG")
[[ -n ${seen_mixed%|*} && ${seen_mixed%|*} != "$WS/gemini-mixed" && ${seen_mixed#*|} == './proj/chats/new.json' ]] || {
	print -u2 "FAIL: expected staged GEMINI_DATA_DIR with only recent Gemini files, got '$seen_mixed'"
	exit 1
}
print 'PASS  au stages only recent Gemini files into GEMINI_DATA_DIR'

# Exercise interactive job control and spinner redraws in a pseudo-terminal.
TTY_SCRIPT=$WS/terminal.zsh
TTY_LOG=$WS/terminal.log
print -r -- "source ${(q)FN}" > "$TTY_SCRIPT"
cat >> "$TTY_SCRIPT" <<'EOF'
export AU_QUOTA_DELAY=0.5
date() {
	case "$1" in
		+%F) print -r -- 2026-10-20 ;;
		+%Y-%m-01) print -r -- 2026-10-01 ;;
	esac
}
ccusage() {
	if [[ "$*" == *claude\ daily* ]]; then
		sleep "${AU_CLAUDE_DELAY:-0.85}"
	elif [[ "$*" == *copilot\ daily* ]]; then
		sleep "${AU_COPILOT_DELAY:-1.35}"
	else
		sleep "${AU_ALL_DELAY:-0.35}"
	fi
	if [[ "$*" == *claude\ daily* ]]; then
		print -r -- '{"daily":[],"totals":{"totalCost":2}}'
	elif [[ "$*" == *copilot\ daily* ]]; then
		print -r -- '{"daily":[],"totals":{"totalCost":1.25}}'
	else
		print -r -- '{"daily":[{"period":"2026-10-20","totalCost":5.25}],"totals":{"totalCost":15.25}}'
	fi
}
claude-usage() {
	sleep "${AU_ENTERPRISE_DELAY:-2.35}"
	print -r -- '$3.50 of $10.00 spent'
}
node() {
	sleep "${AU_PI_DELAY:-1.85}"
	print -r -- 2.10847918
}
au
EOF
env -u NO_COLOR AU_ALL_DELAY=0.35 AU_CLAUDE_DELAY=0.85 AU_COPILOT_DELAY=1.35 AU_PI_DELAY=1.85 AU_ENTERPRISE_DELAY=2.35 script -q "$TTY_LOG" zsh -f -i -c "source ${(q)TTY_SCRIPT}" >/dev/null 2>&1 || {
	print -u2 'FAIL: interactive au test failed to run'
	exit 1
}
if grep -Eq '\[[0-9]+\] [0-9]+' "$TTY_LOG"; then
	print -u2 'FAIL: interactive au leaked background job PIDs'
	exit 1
fi
if grep -Fq $'\e[4A' "$TTY_LOG" || ! grep -Fq $'\r\e[K' "$TTY_LOG"; then
	print -u2 'FAIL: spinner should redraw one line with carriage return'
	exit 1
fi
grep -Fq 'Calculating costs...' "$TTY_LOG" || {
	print -u2 'FAIL: missing generic calculation status'
	exit 1
}
for percent in 0 16 33 50 66 83 100; do
	grep -Fq "Calculating costs... $percent%" "$TTY_LOG" || {
		print -u2 "FAIL: progress did not reach $percent percent"
		exit 1
	}
done
zero_frames=$(tr '\r' '\n' < "$TTY_LOG" | grep -cF 'Calculating costs... 0%' || true)
(( zero_frames >= 4 )) || {
	print -u2 'FAIL: spinner frame should update faster than progress polling'
	exit 1
}
grep -Eq $'\\e\\[[0-9;]*m' "$TTY_LOG" || {
	print -u2 'FAIL: interactive output should use color'
	exit 1
}
NO_COLOR=1 AU_ALL_DELAY=0.05 AU_CLAUDE_DELAY=0.05 AU_COPILOT_DELAY=0.05 AU_PI_DELAY=0.05 AU_ENTERPRISE_DELAY=0.05 script -q "$WS/no-color.log" zsh -f -i -c "source ${(q)TTY_SCRIPT}" >/dev/null 2>&1 || {
	print -u2 'FAIL: NO_COLOR au test failed to run'
	exit 1
}
grep -Eq $'\\e\\[[0-9;]*m' "$WS/no-color.log" && {
	print -u2 'FAIL: NO_COLOR should disable output colors'
	exit 1
}
print 'PASS  au keeps the interactive spinner readable and styles output safely'
