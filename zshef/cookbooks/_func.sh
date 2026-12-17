#!/usr/bin/env zsh

function my::mybin::dir() {
    echo "${HOME}/mybin"
}

function my::mybin::ensure() {
    mkdir -p "$(my::mybin::dir)"
}

function my::mybin::install() {
    local filename="${1:?filename is required}"
    if [[ "${filename}" == */* || "${filename}" == "." || "${filename}" == ".." ]]; then
        echo "Invalid mybin filename: ${filename}" >&2
        return 1
    fi

    local dir
    dir="$(my::mybin::dir)"
    my::mybin::ensure || return 1

    local tmpfile
    tmpfile="$(mktemp "${dir}/.${filename}.XXXXXX")" || return 1

    if ! cat > "${tmpfile}" || [[ ! -s "${tmpfile}" ]]; then
        rm -f "${tmpfile}"
        return 1
    fi

    chmod 755 "${tmpfile}" && mv -f "${tmpfile}" "${dir}/${filename}" || {
        rm -f "${tmpfile}"
        return 1
    }
}
