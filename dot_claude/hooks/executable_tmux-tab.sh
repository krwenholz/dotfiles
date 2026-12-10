#!/usr/bin/env bash
# Claude Code hook: mirror session state and a short topic label into the
# tmux window that hosts this session. We only set window options
# (@claude_state, @claude_label); tmux.conf decides how to render them, so
# truncation to the available tab width happens there, not here.
#
# Wired to: SessionStart, UserPromptSubmit, Notification, Stop, SessionEnd.
#
# Label precedence: Haiku-refreshed label > Claude's own ai-title > dir name.
# Claude's ai-title is written once and never updated, so every
# REFRESH_EVERY turns (counted at Stop) we ask Haiku to re-name the session
# from the recent prompts, in a detached background job.
set -u

REFRESH_EVERY=${CLAUDE_TMUX_TAB_REFRESH_EVERY:-5}
state_dir=${XDG_STATE_HOME:-$HOME/.local/state}/claude-tmux-tab

[ -n "${TMUX_PANE:-}" ] || exit 0
command -v tmux >/dev/null 2>&1 || exit 0
# The naming job runs `claude -p`; never let it re-enter this hook.
[ -z "${CLAUDE_TMUX_TAB_CHILD:-}" ] || exit 0

set_opt() { tmux set-option -w -t "$TMUX_PANE" "$@" 2>/dev/null || true; }

sanitize_label() {
  head -n 1 | tr 'A-Z' 'a-z' | tr -c 'a-z0-9-\n' '-' | sed 's/--*/-/g; s/^-//; s/-$//' | cut -c1-24
}

# --- background job: ask Haiku for a fresh label -------------------------
if [ "${1:-}" = "--name" ]; then
  sid=$2 transcript=$3
  label_file=$state_dir/$sid.label
  prompts=$(jq -r 'select(.type=="user" and (.isMeta|not) and (.isSidechain|not))
      | .message.content
      | if type=="string" then . else (map(select(.type=="text").text | select(startswith("<")|not)) | join(" ")) end' \
      "$transcript" 2>/dev/null | grep -v '^$' | tail -n 6 | cut -c1-300)
  [ -n "$prompts" ] || exit 0
  prev=$(cat "$label_file" 2>/dev/null)
  new=$(cd "$state_dir" && CLAUDE_TMUX_TAB_CHILD=1 timeout 30 claude -p --model haiku \
    --no-session-persistence --tools "" --disable-slash-commands --strict-mcp-config \
    --setting-sources "" --settings '{"disableAllHooks":true}' \
    --system-prompt "You name coding sessions for a tmux tab. Reply with ONLY a label: 1-3 lowercase words joined by hyphens, max 20 characters, most distinguishing word first, naming what the user is working on right now (not the repo or tool names alone). If the previous label still fits, repeat it exactly." \
    "Previous label: ${prev:-none}

Recent user prompts, oldest first:
$prompts" 2>/dev/null | sanitize_label)
  if [ -n "$new" ]; then
    printf '%s\n' "$new" > "$label_file"
    set_opt @claude_label "$new"
  fi
  exit 0
fi

input=$(cat)
event=$(jq -r '.hook_event_name // empty' <<<"$input")
sid=$(jq -r '.session_id // empty' <<<"$input")
transcript=$(jq -r '.transcript_path // empty' <<<"$input")
cwd=$(jq -r '.cwd // empty' <<<"$input")

update_label() {
  local title=""
  [ -n "$sid" ] && title=$(cat "$state_dir/$sid.label" 2>/dev/null)
  if [ -z "$title" ] && [ -n "$transcript" ] && [ -r "$transcript" ]; then
    title=$(grep '"type":"ai-title"' "$transcript" | tail -n 1 | jq -r '.aiTitle // empty' 2>/dev/null)
  fi
  if [ -z "$title" ] && [ -n "$cwd" ]; then
    title=$(basename "$cwd")
    title=${title#maintainx-}
  fi
  [ -n "$title" ] && set_opt @claude_label "$title"
}

# Count finished turns; every REFRESH_EVERY-th one (and the 2nd, once there is
# enough conversation to name) kicks off a detached refresh.
maybe_refresh() {
  [ -n "$sid" ] && [ -r "$transcript" ] || return 0
  mkdir -p "$state_dir"
  local n_file=$state_dir/$sid.turns n
  n=$(( $(cat "$n_file" 2>/dev/null || echo 0) + 1 ))
  echo "$n" > "$n_file"
  if [ "$n" -eq 2 ] || [ $(( n % REFRESH_EVERY )) -eq 0 ]; then
    setsid nohup "$0" --name "$sid" "$transcript" >/dev/null 2>&1 </dev/null &
  fi
}

# Mirror the label into Claude's own session title (same effect as /rename,
# so /resume shows it too). Only UserPromptSubmit and SessionStart can set it,
# so the background job can't; the next prompt picks up its result. Skipped
# when the title already matches, so it isn't reset on every prompt.
# Disable with CLAUDE_TMUX_TAB_SESSION_TITLE=0.
emit_session_title() {
  [ "${CLAUDE_TMUX_TAB_SESSION_TITLE:-1}" = 1 ] || return 0
  [ -n "$sid" ] || return 0
  local want have
  want=$(cat "$state_dir/$sid.label" 2>/dev/null)
  [ -n "$want" ] || return 0
  have=$(jq -r '.session_title // empty' <<<"$input")
  [ "$want" = "$have" ] && return 0
  jq -cn --arg e "$event" --arg t "$want" \
    '{hookSpecificOutput: {hookEventName: $e, sessionTitle: $t}}'
}

case "$event" in
  SessionStart)
    set_opt @claude_state idle
    update_label
    case "$(jq -r '.source // empty' <<<"$input")" in
      startup|resume|fork) emit_session_title ;;
    esac
    # Drop state for sessions untouched for two weeks.
    find "$state_dir" -type f -mtime +14 -delete 2>/dev/null
    ;;
  UserPromptSubmit)
    set_opt @claude_state work
    update_label
    emit_session_title
    ;;
  Notification)
    # Only the "blocked on you" notifications; idle_prompt fires a minute
    # after Stop and shouldn't override the done marker.
    case "$(jq -r '.notification_type // empty' <<<"$input")" in
      permission_prompt|elicitation_dialog) set_opt @claude_state ask ;;
    esac
    ;;
  Stop)
    set_opt @claude_state done
    update_label
    maybe_refresh
    ;;
  SessionEnd)
    set_opt -u @claude_state
    set_opt -u @claude_label
    ;;
esac
exit 0
