#!/usr/bin/env zsh

set -eu

source ~/.zshef/init.sh
cd zshef
zshef config zsh asdf
source ~/.zshenv
zshef run

