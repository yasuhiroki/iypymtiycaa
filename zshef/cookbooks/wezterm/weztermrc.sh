wezterm_sh_app="/Applications/WezTerm.app/Contents/Resources/wezterm.sh"
if [ -f ${wezterm_sh_app} ]; then
    source ${wezterm_sh_app}
fi

if [[ -n "${ZSH_VERSION:-}" && -o interactive && -n "${WEZTERM_PANE:-}" && -z "${REX_BLOCK:-}" ]]; then
    function _wezterm_kambam_cleanup() {
        local socket_key="${${WEZTERM_UNIX_SOCKET:-default}:t}"
        local state_dir="${KAMBAM_WEZTERM_STATE_DIR:-${TMPDIR:-/tmp}/kambam-wezterm}"
        local marker="${state_dir}/${socket_key}-pane-${WEZTERM_PANE}"
        [[ -f "$marker" ]] || return 0
        # Keep the session alive while an agent is suspended (Ctrl+Z).
        (( ${#jobstates} == 0 )) || return 0

        local session_id=""
        IFS= read -r session_id < "$marker" || true
        rm -f "$marker"

        if [[ -t 1 ]]; then
            printf '\033]1337;SetUserVar=AI_STATE=\007'
        fi

        local sync_bin="${KAMBAM_WEZTERM_SYNC_BIN:-${XDG_CONFIG_HOME:-$HOME/.config}/wezterm/plugin/kambam-sync.sh}"
        if [[ -n "$session_id" && -r "$sync_bin" ]]; then
            ( sh "$sync_bin" finish "$session_id" >/dev/null 2>&1 ) &!
        fi
    }

    autoload -Uz add-zsh-hook
    add-zsh-hook precmd _wezterm_kambam_cleanup
fi
