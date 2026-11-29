#!/usr/bin/env zsh

set -eu

BRANCH="${1:-master}"
GH_REPO_BASE_DIR="$HOME/.iypymtiycaa/init"

mkdir -p "${GH_REPO_BASE_DIR}"
git clone -b "${BRANCH}" https://github.com/yasuhiroki/iypymtiycaa "${GH_REPO_BASE_DIR}/iypymtiycaa"
git clone https://github.com/yasuhiroki/zshef "${GH_REPO_BASE_DIR}/zshef"

case "$(uname -s)" in
    Darwin)
        source "${GH_REPO_BASE_DIR}/iypymtiycaa/init.macos.sh"
        ;;
    Linux)
        if [[ -f /etc/debian_version ]] || grep -qiE '^(ID|ID_LIKE)=.*debian' /etc/os-release 2>/dev/null; then
            source "${GH_REPO_BASE_DIR}/iypymtiycaa/init.debian.sh"
        else
            echo "Unsupported Linux distribution" >&2
            exit 1
        fi
        ;;
    *)
        echo "Unsupported OS: $(uname -s)" >&2
        exit 1
        ;;
esac

(
    cd "${GH_REPO_BASE_DIR}/iypymtiycaa/zshef"
    source ../../zshef/init.sh
    zshef install zsh asdf
    zshef config zsh asdf
    source ~/.zshenv

    zshef install
    zshef config
)
