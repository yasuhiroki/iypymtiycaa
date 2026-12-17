#!/usr/bin/env zsh

function my::asdf::is_installed() {
  local lang="$1"
  local ver="$2"
  asdf list ${lang} |& grep -q -v No && {
    asdf list ${lang} |& grep -q "${ver}"
  }
}

function my::asdf::is_current() {
  local lang="$1"
  local ver="$2"
  local output
  output="$(asdf current --no-header "${lang}" 2>/dev/null)" || return 1

  local current_lang current_ver
  read -r current_lang current_ver _ <<< "${output}"
  [[ "${current_lang}" == "${lang}" && "${current_ver}" == "${ver}" ]]
}

function my::asdf::default_install() {
  local lang="$1"
  local version="$2"
  local plugin_url="$3"

  if ! asdf plugin list 2>/dev/null | grep -qx "${lang}"; then
    asdf plugin add "${lang}" "${plugin_url}" || return 1
  fi
  if [ -f ~/.asdf/plugins/${lang}/bin/import-release-team-keyring ]; then
    bash ~/.asdf/plugins/${lang}/bin/import-release-team-keyring || return 1
  fi

  asdf install "${lang}" "${version}" || return 1
  asdf set -u "${lang}" "${version}" || return 1

  export ASDF_DATA_DIR="${ASDF_DATA_DIR:-$HOME/.asdf}"
  path=("${ASDF_DATA_DIR}/shims" $path)
  typeset -U path PATH
  export PATH
  rehash
}

function my::asdf::rc::name() {
  echo 'asdfrc.sh'
}
