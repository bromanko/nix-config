#!/bin/bash
set -euo pipefail
export HOME=/var/root
export PATH=/run/current-system/sw/bin:/nix/var/nix/profiles/default/bin:/usr/bin:/bin:/usr/sbin:/sbin
export GIT_TERMINAL_PROMPT=0

repo=bromanko/nix-config
# The initial activation loads this job before publishing /run/current-system.
state=/run/current-system/etc/skydive-revision
[[ -f $state ]] || exit 0
head=$(git ls-remote --exit-code "https://github.com/$repo.git" refs/heads/main)
revision=${head%%[[:space:]]*}
[[ $revision =~ ^[0-9a-f]{40}$ ]] || exit 1
if [[ $(cat "$state") == "$revision" ]]; then
  exit 0
fi

echo "$(date) Switching skydive to $revision"
darwin-rebuild switch --no-update-lock-file --flake "github:$repo/$revision#skydive"
echo "$(date) Activated $revision"
