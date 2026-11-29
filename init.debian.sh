#!/usr/bin/env zsh

set -eu

if [[ -z "$(ls -A /var/lib/apt/lists 2>/dev/null || true)" ]]; then
    sudo apt-get update
fi
