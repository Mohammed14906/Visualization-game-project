#!/usr/bin/env bash
# Restores the binary assets that are deliberately not tracked in git, then
# verifies them against assets/assets.sha256. POSIX counterpart of
# fetch_assets.ps1 -- see that file's header for the full description.
#
#   ./tools/dev/fetch_assets.sh /path/to/colosseum-assets-v1.zip
#   ./tools/dev/fetch_assets.sh https://.../colosseum-assets-v1.zip
#   ./tools/dev/fetch_assets.sh --verify-only
#
# Source precedence: argument, then $COLOSSEUM_ASSETS_URL, then
# tools/dev/assets_source.txt.

set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../.." && pwd)"
manifest="$root/assets/assets.sha256"

[ -f "$manifest" ] || { echo "Manifest not found: $manifest" >&2; exit 1; }

verify_only=0
source_arg=""
force=0
for arg in "$@"; do
    case "$arg" in
        --verify-only) verify_only=1 ;;
        --force)       force=1 ;;
        -h|--help)     sed -n '2,13p' "$0"; exit 0 ;;
        *)             source_arg="$arg" ;;
    esac
done

# Prints "<missing> <bad> <total>"; with $1 = "loud", also reports per file.
check_assets() {
    local loud="${1:-quiet}" missing=0 bad=0 total=0 hash path actual
    while IFS= read -r line; do
        case "$line" in ''|\#*) continue ;; esac
        hash="${line:0:64}"
        path="${line:65}"
        path="${path#\*}"
        total=$((total + 1))
        if [ ! -f "$root/$path" ]; then
            missing=$((missing + 1))
            [ "$loud" = loud ] && echo "  missing   $path"
            continue
        fi
        actual="$(sha256sum "$root/$path" | cut -d' ' -f1)"
        if [ "$actual" != "$hash" ]; then
            bad=$((bad + 1))
            [ "$loud" = loud ] && echo "  MISMATCH  $path"
        fi
    done < "$manifest"
    echo "$missing $bad $total"
}

echo "Colosseum - asset restore"
echo "Project root: $root"

read -r missing bad total <<< "$(check_assets)"

if [ "$verify_only" = 1 ]; then
    check_assets loud > /dev/null
    echo "$((total - missing - bad)) / $total assets present and matching"
    if [ "$missing" -gt 0 ] || [ "$bad" -gt 0 ]; then
        check_assets loud | grep -E 'missing|MISMATCH' || true
        exit 1
    fi
    echo "All assets verified."
    exit 0
fi

if [ "$missing" = 0 ] && [ "$bad" = 0 ] && [ "$force" = 0 ]; then
    echo "All $total assets already present and matching. Nothing to do."
    echo "(Re-run with --force to unpack anyway.)"
    exit 0
fi

src="$source_arg"
[ -n "$src" ] || src="${COLOSSEUM_ASSETS_URL:-}"
if [ -z "$src" ] && [ -f "$here/assets_source.txt" ]; then
    src="$(grep -vE '^\s*(#|$)' "$here/assets_source.txt" | head -1 | tr -d '\r' | xargs || true)"
fi
if [ -z "$src" ]; then
    cat >&2 <<'MSG'

No asset pack source given. Pass one of:
    ./tools/dev/fetch_assets.sh <path-to-colosseum-assets-*.zip>
    ./tools/dev/fetch_assets.sh <https://.../colosseum-assets-*.zip>
or set $COLOSSEUM_ASSETS_URL, or write the URL into tools/dev/assets_source.txt.

See docs/SETUP.md for where the pack lives.
MSG
    exit 1
fi

temp="$(mktemp -d)"
trap 'rm -rf "$temp"' EXIT

case "$src" in
    http://*|https://*)
        echo "Downloading $src"
        if command -v curl > /dev/null; then
            curl -fL --progress-bar -o "$temp/assets.zip" "$src"
        else
            wget -q --show-progress -O "$temp/assets.zip" "$src"
        fi
        zip="$temp/assets.zip"
        ;;
    *)
        zip="$src"
        echo "Using local pack $zip"
        [ -f "$zip" ] || { echo "No such file: $zip" >&2; exit 1; }
        ;;
esac

echo "Unpacking into $root"
unzip -o -q "$zip" -d "$root"

echo "Verifying..."
read -r missing bad total <<< "$(check_assets)"
echo "$((total - missing - bad)) / $total assets present and matching"
if [ "$missing" -gt 0 ] || [ "$bad" -gt 0 ]; then
    check_assets loud | grep -E 'missing|MISMATCH' || true
    echo "Restore incomplete. The pack may be the wrong version for this commit." >&2
    exit 1
fi

echo "Assets restored. Next step:"
echo "    godot --headless --path . --import"
