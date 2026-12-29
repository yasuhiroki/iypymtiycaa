[[ -o interactive ]] || return 0
[[ -n "${REX_BLOCK:-}" ]] || return 0

typeset -g _REX_GIT_LAST_KEY=""
typeset -gA _REX_GIT_REPO_CACHE

function _rex_find_bin() {
    local bin
    bin="$(command -v rex 2>/dev/null || true)"
    if [[ -n "$bin" ]]; then
        print -r -- "$bin"
        return 0
    fi
    local app_bin="$HOME/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex"
    if [[ -x "$app_bin" ]]; then
        print -r -- "$app_bin"
        return 0
    fi
    return 1
}

function _rex_git_parse_remote_url() {
    local url="${1#"${1%%[![:space:]]*}"}"
    url="${url%"${url##*[![:space:]]}"}"
    [[ -n "$url" ]] || return 1

    url="${url%/}"
    url="${url%.git}"

    if [[ "$url" != *"://"* && "$url" == *":"* ]]; then
        url="${url/:/\/}"
    fi

    if [[ "$url" == *"://"* ]]; then
        url="${url#*://}"
    fi

    [[ "$url" == */* ]] || return 1
    local path_part="${url#*/}"
    [[ "$path_part" == */* ]] || return 1

    print -r -- "${path_part:h:t}/${path_part:t}"
}

function _rex_git_resolve_repo() {
    local common_dir="$1"
    if [[ -n "${_REX_GIT_REPO_CACHE[$common_dir]:-}" ]]; then
        print -r -- "${_REX_GIT_REPO_CACHE[$common_dir]}"
        return 0
    fi

    local remote_url=""
    remote_url="$(git remote get-url origin 2>/dev/null || true)"
    if [[ -z "$remote_url" ]]; then
        local first_remote
        first_remote="$(git remote 2>/dev/null | head -n 1 || true)"
        if [[ -n "$first_remote" ]]; then
            remote_url="$(git remote get-url "$first_remote" 2>/dev/null || true)"
        fi
    fi

    local repo=""
    if [[ -n "$remote_url" ]]; then
        repo="$(_rex_git_parse_remote_url "$remote_url" || true)"
    fi

    if [[ -z "$repo" ]]; then
        local repo_dir="$common_dir"
        if [[ "${repo_dir:t}" == ".git" || "${repo_dir:t}" == ".bare" ]]; then
            repo_dir="${repo_dir:h}"
        fi
        local repo_name="${repo_dir:t}"
        repo_name="${repo_name%.git}"
        local parent_dir="${repo_dir:h}"
        local home_dir="${HOME%/}"
        if [[ "$parent_dir" == "/" || "$parent_dir" == "$home_dir" ]]; then
            repo="$repo_name"
        else
            repo="${parent_dir:t}/${repo_name}"
        fi
    fi

    [[ -n "$repo" ]] || return 1
    _REX_GIT_REPO_CACHE[$common_dir]="$repo"
    print -r -- "$repo"
}

function _rex_json_escape() {
    local s="$1"
    s="${s//\\/\\\\}"
    s="${s//\"/\\\"}"
    s="${s//$'\n'/}"
    s="${s//$'\r'/}"
    s="${s//$'\t'/}"
    print -r -- "$s"
}

function _rex_git_session_sync() {
    [[ -n "${REX_BLOCK:-}" ]] || return 0

    local rev_out
    rev_out="$(git rev-parse --is-inside-work-tree --is-bare-repository --git-common-dir 2>/dev/null)" || {
        _REX_GIT_LAST_KEY=""
        return 0
    }
    local -a rev=("${(@f)rev_out}")
    local in_work_tree="${rev[1]:-}"
    local is_bare="${rev[2]:-}"
    local raw_common_dir="${rev[3]:-}"
    if [[ "$in_work_tree" != "true" && "$is_bare" != "true" ]]; then
        _REX_GIT_LAST_KEY=""
        return 0
    fi

    local common_dir="${raw_common_dir:A}"
    local repo="" branch=""
    repo="$(_rex_git_resolve_repo "$common_dir" || true)"
    if [[ "$in_work_tree" == "true" ]]; then
        branch="$(git symbolic-ref --short HEAD 2>/dev/null || git rev-parse --short HEAD 2>/dev/null || true)"
    fi
    if [[ -z "$repo" && -z "$branch" ]]; then
        return 0
    fi

    local key="${repo}"$'\037'"${branch}"
    if [[ "$key" == "$_REX_GIT_LAST_KEY" ]]; then
        return 0
    fi
    _REX_GIT_LAST_KEY="$key"

    local rex_bin
    rex_bin="$(_rex_find_bin)" || return 0

    local esc_repo esc_branch payload
    esc_repo="$(_rex_json_escape "$repo")"
    esc_branch="$(_rex_json_escape "$branch")"
    payload="{\"session\":\"${esc_repo}\",\"branch\":\"${esc_branch}\"}"

    # Pass -s "$REX_BLOCK" because REX_SESSION becomes stale after session.transfer_window.
    (
        "$rex_bin" do -s "$REX_BLOCK" -b "$REX_BLOCK" git_session --args "$payload" >/dev/null 2>&1
    ) &!
}

autoload -Uz add-zsh-hook
add-zsh-hook precmd _rex_git_session_sync
