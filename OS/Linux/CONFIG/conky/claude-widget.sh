#!/usr/bin/env bash
#
# Prints the Claude widget for conky (${execpi} in claude.conf):
#   - one line per Claude Code session, from the state files the claude-notify
#     plugin writes to $XDG_RUNTIME_DIR/claude-sessions/
#   - the usage limits (5 h and 7 d), fetched at most every 3 min in the background
# Colours: ${color1} Claude orange (needs you), ${color2} text, ${color3} muted.

SESSIONS_DIR="${XDG_RUNTIME_DIR:-/tmp}/claude-sessions"
CREDS="$HOME/.claude/.credentials.json"
USAGE_CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/claude-widget/usage.json"
USAGE_POLL=180

# conky expands $ in exec output: escape it in user-controlled text
esc() { printf '%s' "${1//\$/\$\$}"; }

sessions() {
    local f pid lines=()
    shopt -s nullglob
    for f in "$SESSIONS_DIR"/*.json; do
        pid=$(jq -r '.pid // empty' "$f" 2>/dev/null)
        # session crashed without SessionEnd: forget it
        if [[ -n $pid ]] && ! kill -0 "$pid" 2>/dev/null; then
            rm -f "$f"
            continue
        fi
        lines+=("$(jq -r '
            ({permission: 0, question: 1, waiting: 2, working: 3, done: 4, idle: 5}[.state] // 6) as $prio
            | ({permission: "${color1}⛔", question: "${color1}✋", waiting: "${color2}💤",
                working: "${color2}⚙ ", done: "${color3}✔ ", idle: "${color3}● "}[.state] // "${color3}? ") as $icon
            | "\($prio)\t\($icon)\t\(.name)\t\(.cwd // "" | split("/") | last)"' "$f" 2>/dev/null)")
    done
    if [[ ${#lines[@]} -eq 0 ]]; then
        echo '${color3}no sessions'
        return
    fi
    printf '%s\n' "${lines[@]}" | sort -n | while IFS=$'\t' read -r _ icon name dir; do
        printf '%s %-20.20s ${color3}%s\n' "$icon" "$(esc "$name")" "$(esc "$dir")"
    done
}

# Undocumented endpoint behind Claude Code's /usage panel; token stays out of ps
usage_refresh() {
    [[ -r $CREDS ]] || return
    local stamp="$USAGE_CACHE.stamp"
    mkdir -p "$(dirname "$USAGE_CACHE")"
    [[ -f $stamp && $(($(date +%s) - $(stat -c %Y "$stamp"))) -lt $USAGE_POLL ]] && return
    touch "$stamp"
    (
        tmp=$(mktemp)
        jq -r '.claudeAiOauth.accessToken // empty
               | "Authorization: Bearer \(.)\nanthropic-beta: oauth-2025-04-20"' "$CREDS" |
            curl -sf -m 8 -H @- https://api.anthropic.com/api/oauth/usage -o "$tmp" &&
            jq -e '.five_hour.utilization != null' "$tmp" >/dev/null &&
            mv "$tmp" "$USAGE_CACHE"
        rm -f "$tmp"
    ) >/dev/null 2>&1 &
}

usage() {
    [[ -f $USAGE_CACHE ]] || return
    jq -r --arg now "$(date +%s)" '
        def ts: sub("\\.[0-9]+"; "") | sub("\\+00:00$"; "Z") | fromdate;
        def left: ts - ($now | tonumber)
                  | if . <= 0 then "resetting"
                    elif . >= 86400 then "\(. / 86400 | floor)d \(. % 86400 / 3600 | floor)h"
                    elif . >= 3600 then "\(. / 3600 | floor)h \(. % 3600 / 60 | floor)m"
                    else "\(. / 60 | floor)m" end;
        def bar($p): [range(0; 10)] | map(if . < ($p / 10 | round) then "█" else "░" end) | join("");
        def col($p): if $p >= 90 then "${color1}" elif $p >= 75 then "${color1}" else "${color2}" end;
        (.five_hour.utilization | round) as $p5
        | (.seven_day.utilization // 0 | round) as $p7
        | "\(col($p5))5h \($p5)% \(bar($p5)) ${color3}\(.five_hour.resets_at | left)",
          "\(col($p7))7d \($p7)% \(bar($p7)) ${color3}"
            + (if .seven_day.resets_at then (.seven_day.resets_at | ts | strflocaltime("%a %H:%M")) else "" end)
        ' "$USAGE_CACHE" 2>/dev/null
}

echo '${color1}✻ Claude'
sessions
usage_refresh
u=$(usage)
[[ -n $u ]] && printf '${color3}${hr}\n%s\n' "$u"
