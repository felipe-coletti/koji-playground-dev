#!/bin/sh
# Updates the playground when Koji has a new release or this repository new commits, and does
# nothing otherwise. The timer koji-playground-update runs it every hour (deploy/install.sh sets it
# up); run it as root to update at once:
#
#     sudo deploy/update.sh
#
# It pulls this checkout (as the user who owns it), and runs deploy/install.sh with the last release
# of Koji when the release or the commit differs from what is installed. Whoever can push to the
# branch of this checkout can change what the machine runs as root: give the machine nothing else.
set -eu

if [ "$(id -u)" -ne 0 ]; then
    echo "$0: run it as root (sudo)" >&2
    exit 2
fi

repository=$(cd "$(dirname "$0")/.." && pwd)
owner=$(stat -c %U "$repository")
home=$(getent passwd "$owner" | cut -d: -f6)

# git as the owner of the checkout, so that what it writes stays theirs.
as_owner() {
    runuser -u "$owner" -- env HOME="$home" "$@"
}

as_owner git -C "$repository" pull --quiet --ff-only
commit=$(as_owner git -C "$repository" rev-parse HEAD)

# The last release, previews included (all of Koji's are, for now).
version=$(curl -fsS 'https://api.github.com/repos/koji-language/koji/releases?per_page=1' \
    | grep -o '"tag_name": *"[^"]*"' | head -n 1 | sed 's/.*"v//; s/"$//')
case $version in
'' | *[!0-9A-Za-z.-]*)
    echo "$0: the last release of Koji is not a version: '$version'" >&2
    exit 1
    ;;
esac

installed=$(/opt/koji/kojic --version 2> /dev/null | cut -d ' ' -f 2) || installed=
installed_commit=$(cat /opt/koji-playground/commit 2> /dev/null) || installed_commit=

if [ "$version" = "$installed" ] && [ "$commit" = "$installed_commit" ]; then
    echo "Up to date: Koji $version, commit $commit"
    exit 0
fi

echo "Updating: Koji ${installed:-none} to $version, commit ${installed_commit:-none} to $commit"
exec "$repository/deploy/install.sh" "$version"
