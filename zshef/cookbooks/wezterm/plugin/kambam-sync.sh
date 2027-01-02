#!/bin/sh
set -eu

PATH="$PATH:$HOME/.asdf/shims:$HOME/.local/bin:$HOME/go/bin:/opt/homebrew/bin:/usr/local/bin"
export PATH

STATE_DIR="${KAMBAM_WEZTERM_STATE_DIR:-${TMPDIR:-/tmp}/kambam-wezterm}"

socket_key() {
    if [ -n "${1:-}" ]; then
        basename "$1"
    else
        printf '%s\n' "default"
    fi
}

marker_path() {
    printf '%s/%s-pane-%s\n' "$STATE_DIR" "$(socket_key "${2:-}")" "$1"
}

read_marker() {
    marker_file="$1"
    old_session_id=""
    old_status=""
    if [ -f "$marker_file" ]; then
        old_session_id="$(sed -n '1p' "$marker_file" 2>/dev/null || true)"
        old_status="$(sed -n '2p' "$marker_file" 2>/dev/null || true)"
    fi
}

write_marker() {
    marker_file="$1"
    m_session_id="$2"
    m_status="$3"
    mkdir -p "$STATE_DIR"
    tmp_file="${marker_file}.tmp.$$"
    printf '%s\n%s\n' "$m_session_id" "$m_status" > "$tmp_file"
    mv "$tmp_file" "$marker_file"
}

normalize_text() {
    printf '%s' "$1" | jq -Rrs --argjson max "$2" '
        gsub("[\\r\\n\\t]+"; " ")
        | gsub("  +"; " ")
        | sub("^ "; "")
        | sub(" $"; "")
        | .[0:$max]
    '
}

cmd_sync() {
    agent="${1:-}"
    state="${2:-}"

    [ -n "$agent" ] || exit 0
    [ -n "${WEZTERM_PANE:-}" ] || exit 0
    [ -z "${REX_BLOCK:-}" ] || exit 0
    command -v kambam >/dev/null 2>&1 || exit 0
    command -v jq >/dev/null 2>&1 || exit 0

    raw_payload=""
    if [ ! -t 0 ]; then
        raw_payload="$(cat 2>/dev/null || true)"
    fi
    if [ -n "$raw_payload" ] && printf '%s' "$raw_payload" | jq -e 'type == "object"' >/dev/null 2>&1; then
        payload="$raw_payload"
    else
        payload="{}"
    fi

    session_id="$(printf '%s' "$payload" | jq -r '.conversationId // .session_id // .sessionId // ""')"
    cwd="$(printf '%s' "$payload" | jq -r '.cwd // (.workspacePaths[0]? // "")')"
    transcript_path="$(printf '%s' "$payload" | jq -r '.transcriptPath // .transcript_path // ""')"
    conversation_id="$(printf '%s' "$payload" | jq -r '.conversationId // ""')"
    model="$(printf '%s' "$payload" | jq -r '.modelName // .model // ""')"
    event="$(printf '%s' "$payload" | jq -r '.hookEventName // .hook_event_name // ""')"
    termination_reason="$(printf '%s' "$payload" | jq -r '.terminationReason // ""')"
    error_msg="$(printf '%s' "$payload" | jq -r '.error // ""')"
    invocation_num="$(printf '%s' "$payload" | jq -r 'if .invocationNum == null then "" else (.invocationNum | tostring) end')"
    raw_title="$(printf '%s' "$payload" | jq -r '.lastUserInput // .prompt // .userPrompt // ""')"

    socket="${WEZTERM_UNIX_SOCKET:-}"
    marker="$(marker_path "$WEZTERM_PANE" "$socket")"
    read_marker "$marker"

    if [ "$state" = "done" ]; then
        if [ -z "$session_id" ]; then
            session_id="$old_session_id"
        fi
        if [ -n "$session_id" ]; then
            kambam session done "$session_id" >/dev/null 2>&1 || true
        fi
        rm -f "$marker"
        exit 0
    fi

    if [ -z "$session_id" ]; then
        session_id="wezterm-pane-${WEZTERM_PANE}-${agent}"
    fi
    if [ -z "$cwd" ]; then
        cwd="${PWD:-}"
    fi

    case "$state" in
        idle)
            status="idle"
            summary="Idle"
            ;;
        running)
            status="running"
            summary="Working on turn"
            ;;
        ask)
            status="waiting"
            summary="Waiting for approval or input"
            ;;
        complete)
            if [ "$termination_reason" = "ERROR" ] || [ -n "$error_msg" ]; then
                status="error"
                if [ -n "$error_msg" ]; then
                    summary="$(normalize_text "$error_msg" 200)"
                else
                    summary="Turn failed"
                fi
            else
                status="waiting"
                summary="Waiting for user input"
            fi
            ;;
        *)
            exit 0
            ;;
    esac

    if [ -n "$old_session_id" ] && [ "$old_session_id" != "$session_id" ]; then
        kambam session done "$old_session_id" >/dev/null 2>&1 || true
    fi

    if [ "$event" = "PreInvocation" ] \
        && [ -n "$invocation_num" ] && [ "$invocation_num" != "0" ] \
        && [ "$old_session_id" = "$session_id" ] \
        && [ "$old_status" = "running" ]; then
        exit 0
    fi

    title=""
    if [ -n "$raw_title" ]; then
        title="$(normalize_text "$raw_title" 120)"
    fi

    workspace=""
    if [ -n "$cwd" ]; then
        trimmed_cwd="${cwd%/}"
        if [ -z "$trimmed_cwd" ]; then
            workspace="/"
        else
            workspace="$(basename "$trimmed_cwd")"
        fi
    fi

    branch=""
    if [ -n "$cwd" ] && [ -d "$cwd" ] && command -v git >/dev/null 2>&1; then
        branch="$(git -C "$cwd" symbolic-ref --short HEAD 2>/dev/null || git -C "$cwd" rev-parse --short HEAD 2>/dev/null || true)"
    fi

    deep_link="wezterm://pane/${WEZTERM_PANE}"
    if [ -n "$socket" ]; then
        encoded_sock="$(jq -rn --arg s "$socket" '$s | @uri')"
        deep_link="${deep_link}?socket=${encoded_sock}"
    fi

    upsert_json="$(jq -n \
        --arg agent "$agent" \
        --arg session_id "$session_id" \
        --arg status "$status" \
        --arg title "$title" \
        --arg workspace "$workspace" \
        --arg branch "$branch" \
        --arg summary "$summary" \
        --arg deep_link "$deep_link" \
        --arg terminal_target "$WEZTERM_PANE" \
        --arg wezterm_socket "$socket" \
        --arg cwd "$cwd" \
        --arg transcript_path "$transcript_path" \
        --arg conversation_id "$conversation_id" \
        --arg model "$model" \
        --arg event "$event" \
        '
        {
            agent: $agent,
            session_id: $session_id,
            status: $status,
            deep_link: $deep_link,
            metadata: (
                {
                    source: "wezterm-hook",
                    terminal: "wezterm",
                    terminal_target: $terminal_target
                }
                + (if $wezterm_socket != "" then { wezterm_socket: $wezterm_socket } else {} end)
                + (if $cwd != "" then { cwd: $cwd } else {} end)
                + (if $transcript_path != "" then { transcript_path: $transcript_path } else {} end)
                + (if $conversation_id != "" then { conversation_id: $conversation_id } else {} end)
                + (if $model != "" then { model: $model } else {} end)
                + (if $event != "" then { event: $event } else {} end)
            )
        }
        + (if $title != "" then { title: $title } else {} end)
        + (if $workspace != "" then { workspace: $workspace } else {} end)
        + (if $branch != "" then { branch: $branch } else {} end)
        + (if $summary != "" then { summary: $summary } else {} end)
        '
    )"

    printf '%s\n' "$upsert_json" | kambam session upsert >/dev/null 2>&1 || true
    write_marker "$marker" "$session_id" "$status"
}

cmd_finish() {
    session_id="${1:-}"
    [ -n "$session_id" ] || exit 0
    command -v kambam >/dev/null 2>&1 || exit 0
    kambam session done "$session_id" >/dev/null 2>&1 || true
}

cmd_reap() {
    live_csv="${1:-}"
    current_socket="${2:-}"

    command -v kambam >/dev/null 2>&1 || exit 0
    command -v jq >/dev/null 2>&1 || exit 0

    sessions_json="$(kambam session list --json 2>/dev/null || true)"
    [ -n "$sessions_json" ] || exit 0
    printf '%s' "$sessions_json" | jq -e 'type == "array"' >/dev/null 2>&1 || exit 0

    tab="$(printf '\t')"
    printf '%s' "$sessions_json" \
        | jq -r '.[]? | select(.metadata.source == "wezterm-hook") | [.session_id, (.metadata.terminal_target // ""), (.metadata.wezterm_socket // "")] | @tsv' \
        | while IFS="$tab" read -r sess_id sess_pane sess_sock; do
            [ -n "$sess_id" ] || continue
            is_dead=0
            if [ "$sess_sock" = "$current_socket" ] || [ -z "$sess_sock" ]; then
                if [ -z "$sess_pane" ]; then
                    is_dead=1
                else
                    case ",${live_csv}," in
                        *",${sess_pane},"*) is_dead=0 ;;
                        *) is_dead=1 ;;
                    esac
                fi
            else
                if [ ! -S "$sess_sock" ]; then
                    is_dead=1
                fi
            fi

            if [ "$is_dead" -eq 1 ]; then
                kambam session done "$sess_id" >/dev/null 2>&1 || true
                if [ -n "$sess_pane" ]; then
                    rm -f "$(marker_path "$sess_pane" "$sess_sock")"
                fi
            fi
        done
}

subcmd="${1:-}"
if [ $# -gt 0 ]; then
    shift
fi

case "$subcmd" in
    sync)
        cmd_sync "$@"
        ;;
    finish)
        cmd_finish "$@"
        ;;
    reap)
        cmd_reap "$@"
        ;;
    *)
        printf 'Usage: %s {sync <agent> <state>|finish <session_id>|reap <live_pane_ids_csv> [current_socket]}\n' "$0" >&2
        exit 1
        ;;
esac
