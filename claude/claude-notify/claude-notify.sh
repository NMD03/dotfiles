#!/usr/bin/env bash
#
# claude-notify.sh <event>   (hook event as JSON on stdin, see hooks/hooks.json)
#
# 1. dunst: one notification per session when it needs you, closed again when
#    the session continues. Styling: [claude-code*] rules in dunstrc.
# 2. state: one JSON file per session in $XDG_RUNTIME_DIR/claude-sessions/,
#    read by the conky widget (OS/Linux/CONFIG/conky/claude-widget.sh).
#
#   start         SessionStart                  state idle
#   notification  Notification                  notify + state permission/question/waiting
#   working       UserPromptSubmit, PostToolUse close notification + state working
#   stop          Stop                          close notification + state done
#   end           SessionEnd                    close notification + remove state

set -uo pipefail

APP=claude-code
RUN_DIR="${XDG_RUNTIME_DIR:-/tmp}"
NOTIFY_DIR="$RUN_DIR/claude-notify"   # marker: this session has a notification open
SESSIONS_DIR="$RUN_DIR/claude-sessions"

input=$(cat)
field() { jq -r --arg k "$1" '.[$k] // empty' <<<"$input" 2>/dev/null; }

session=$(field session_id)
[[ -n $session ]] || exit 0
cwd=$(field cwd)
marker="$NOTIFY_DIR/$session"
state_file="$SESSIONS_DIR/$session.json"
# dunst needs a numeric id; derive a stable one from the session id
id=$(printf '%s' "$session" | cksum | cut -d' ' -f1)
id=$((id % 2147483647 + 1))

# Session name is not in the hook input: look it up (~0.3 s), fall back to the folder
lookup_name() {
    local name
    name=$(timeout 3 claude agents --json 2>/dev/null |
        jq -r --arg s "$session" '[.[] | select(.sessionId == $s) | .name // empty][0] // empty' 2>/dev/null)
    echo "${name:-$(basename "${cwd:-?}")}"
}

# PID of the claude process running this hook, so the widget can drop
# sessions that crashed without a SessionEnd hook
claude_pid() {
    local pid=$PPID comm
    while [[ $pid -gt 1 ]]; do
        comm=$(ps -o comm= -p "$pid" 2>/dev/null) || return
        [[ $comm == claude ]] && { echo "$pid"; return; }
        pid=$(ps -o ppid= -p "$pid" | tr -d ' ')
    done
}

# write_state <state> [name]: keeps name/pid from the existing file
write_state() {
    local state=$1 name=${2:-} pid old=""
    mkdir -p "$SESSIONS_DIR"
    [[ -f $state_file ]] && old=$(cat "$state_file")
    [[ -z $name ]] && name=$(jq -r '.name // empty' <<<"$old" 2>/dev/null)
    [[ -z $name ]] && name=$(basename "${cwd:-?}")
    pid=$(jq -r '.pid // empty' <<<"$old" 2>/dev/null)
    [[ -z $pid ]] && pid=$(claude_pid)
    jq -cn --arg state "$state" --arg name "$name" --arg cwd "$cwd" \
        --arg pid "$pid" --arg since "$(date +%s)" \
        '{state: $state, name: $name, cwd: $cwd, pid: ($pid | tonumber? // null), since: ($since | tonumber)}' \
        >"$state_file.tmp" && mv "$state_file.tmp" "$state_file"
}

close_notification() {
    # PostToolUse fires on every tool call: only act if this session has one open
    [[ -e $marker ]] || return 0
    dunstify -C "$id"
    rm -f "$marker"
}

case "${1:-}" in
start)
    write_state idle "$(lookup_name)"
    ;;
notification)
    # category selects the frame colour in dunstrc ([claude-code-<category>])
    case "$(field notification_type)" in
    permission_prompt) category=permission label="needs permission" ;;
    elicitation_dialog | elicitation_url_dialog | agent_needs_input) category=question label="has a question" ;;
    idle_prompt) category=idle label="is waiting" ;;
    *) exit 0 ;; # e.g. auth_success: not worth a sticky notification
    esac
    name=$(lookup_name)
    # "idle" is the state of a fresh session; finished-and-waiting is "waiting"
    if [[ $category == idle ]]; then write_state waiting "$name"; else write_state "$category" "$name"; fi
    body=$(field message)
    body=${body:-Claude needs you}
    [[ -n $cwd ]] && body+=$'\n'"$cwd"
    mkdir -p "$NOTIFY_DIR"
    dunstify -a "$APP" -c "claude.$category" -r "$id" "✻ $name · $label" "$body" &&
        touch "$marker"
    ;;
working)
    close_notification
    write_state working
    ;;
stop)
    close_notification
    write_state done
    ;;
end)
    close_notification
    rm -f "$state_file"
    ;;
*)
    echo "usage: $0 start|notification|working|stop|end  (hook JSON on stdin)" >&2
    exit 2
    ;;
esac
