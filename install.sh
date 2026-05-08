#!/usr/bin/env bash
#
# safeline_ta — install / package helper
#
# Usage:
#   ./install.sh package                # build safeline_ta-<version>.tar.gz next to this folder
#   ./install.sh install [SPLUNK_HOME]  # copy into $SPLUNK_HOME/etc/apps and restart Splunk
#
# Notes:
#   The packaged tarball uses the lowercase app id "safeline_ta" as its root
#   folder, regardless of what the source directory on disk is named. This
#   matches the [id]/[package] stanzas in default/app.conf and Splunkbase
#   AppInspect rules (lowercase id, no hidden files in package, etc.).
#
set -euo pipefail

APP_NAME="safeline_ta"
HERE="$(cd "$(dirname "$0")" && pwd)"
PARENT="$(cd "$HERE/.." && pwd)"
VERSION="$(awk -F'= *' '/^version *=/{print $2; exit}' "$HERE/default/app.conf")"

cmd="${1:-}"

case "$cmd" in
  package)
    OUT="$PARENT/${APP_NAME}-${VERSION}.tar.gz"
    STAGE="$(mktemp -d)"
    trap 'rm -rf "$STAGE"' EXIT
    echo "→ Staging $APP_NAME v$VERSION in $STAGE"

    # Copy source into staging under the canonical lowercase folder name.
    # rsync excludes everything Splunk AppInspect rejects (hidden files,
    # local overrides, build artifacts, install helper itself).
    rsync -a \
      --exclude='.*' \
      --exclude='local/' \
      --exclude='local.meta' \
      --exclude='metadata/local.meta' \
      --exclude='install.sh' \
      --exclude='*.tar.gz' \
      --exclude='*.tgz' \
      --exclude='*.spl' \
      --exclude='*.zip' \
      --exclude='*.pyc' \
      --exclude='__pycache__/' \
      "$HERE/" "$STAGE/$APP_NAME/"

    # Belt-and-braces: scrub any hidden file/dir that might have slipped through.
    find "$STAGE/$APP_NAME" -name '.*' -print -exec rm -rf {} + 2>/dev/null || true

    echo "→ Packaging → $OUT"
    tar -C "$STAGE" -czvf "$OUT" "$APP_NAME"
    echo "✓ Done."
    ;;

  install)
    SPLUNK_HOME="${2:-${SPLUNK_HOME:-/opt/splunk}}"
    DEST="$SPLUNK_HOME/etc/apps/$APP_NAME"
    if [[ ! -d "$SPLUNK_HOME" ]]; then
      echo "✗ SPLUNK_HOME not found: $SPLUNK_HOME" >&2
      exit 1
    fi
    echo "→ Installing to $DEST"
    rm -rf "$DEST"
    mkdir -p "$DEST"
    rsync -a \
      --exclude='.*' \
      --exclude='install.sh' \
      "$HERE/" "$DEST/"
    if command -v splunk >/dev/null 2>&1; then
      splunk restart || "$SPLUNK_HOME/bin/splunk" restart
    else
      "$SPLUNK_HOME/bin/splunk" restart
    fi
    echo "✓ Installed. Configure inputs in $DEST/local/inputs.conf"
    ;;

  *)
    cat <<EOF
Usage:
  $0 package
  $0 install [SPLUNK_HOME]   # default: /opt/splunk

Examples:
  $0 package
  sudo $0 install /opt/splunk
  SPLUNK_HOME=/Applications/Splunk $0 install
EOF
    exit 1
    ;;
esac
