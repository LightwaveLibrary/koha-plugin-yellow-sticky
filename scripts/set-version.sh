#!/bin/sh
# Sets the plugin's version.
#   scripts/set-version.sh 0.2.0      (a leading "v", as in a tag name, is dropped)
# The release workflow runs this with the release's tag name, so the .kpz attached to a
# release always carries that release's number even if nobody bumped it by hand.
set -eu
cd "$(dirname "$0")/.."
v=${1#v}
echo "$v" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' || { echo "not a version: ${1:-}" >&2; exit 1; }
f=plugin/Koha/Plugin/Pro/Koha/YellowSticky.pm
sed -i.bak "s/^our \$VERSION = '[^']*';/our \$VERSION = '$v';/" "$f" && rm -f "$f.bak"
grep -q "^our \$VERSION = '$v';" "$f" || { echo "no version found in $f" >&2; exit 1; }
echo "version set to $v"
