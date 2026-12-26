#!/usr/bin/env bash
# Build the site for berinaniesh.xyz and sync it to the server.
#
# GitHub Actions builds and deploys this repo to berinaniesh.github.io using
# the baseURL in hugo.toml. The self-hosted domain is built here with its own
# baseURL and rsynced to berinaniesh.xyz.
#
# Usage:
#   ./deploy.sh               # build and deploy to berinaniesh.xyz
#   SITE_URL=... ./deploy.sh  # override the base URL
#   DRY_RUN=1 ./deploy.sh     # build and show rsync changes, don't apply
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SITE_URL="${SITE_URL:-https://berinaniesh.xyz/}"
REMOTE="${REMOTE:-berinaniesh.xyz}"
REMOTE_DIR="${REMOTE_DIR:-/srv/berinaniesh.xyz/public}"
TOOLS="$(cd "$ROOT/.." && pwd)/.tools"

# Use HUGO from the environment, then Hugo from PATH, then the local binary.
if [ -z "${HUGO:-}" ]; then
  if command -v hugo >/dev/null 2>&1; then
    HUGO="$(command -v hugo)"
  elif [ -x "$TOOLS/hugo" ]; then
    HUGO="$TOOLS/hugo"
  fi
fi
if [ -z "$HUGO" ] || [ ! -x "$HUGO" ]; then
  echo "error: hugo not found (install Hugo or set HUGO)" >&2
  exit 1
fi

# Hugo's css.Sass needs Dart Sass on PATH; fall back to the local copy.
if ! command -v sass >/dev/null 2>&1 && ! command -v dart-sass >/dev/null 2>&1 \
  && [ -x "$TOOLS/dart-sass/sass" ]; then
  export PATH="$TOOLS/dart-sass:$PATH"
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/berinaniesh-deploy.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
STAGE="$WORK/site"
mkdir -p "$STAGE"

echo "==> Building site for $SITE_URL"
HUGO_ENVIRONMENT=production HUGO_ENV=production \
  HUGO_RESOURCEDIR="$WORK/resources" \
  "$HUGO" --minify \
    --baseURL "$SITE_URL" \
    --destination "$STAGE" \
    --cacheDir "$WORK/cache"

if [ ! -f "$STAGE/index.html" ]; then
  echo "error: build did not produce index.html" >&2
  exit 1
fi

echo "==> Deploying to $REMOTE:$REMOTE_DIR"
RSYNC_ARGS=(-az --delete --itemize-changes -e ssh)
if [ "${DRY_RUN:-0}" = "1" ]; then
  RSYNC_ARGS+=(--dry-run)
fi
rsync "${RSYNC_ARGS[@]}" "$STAGE/" "$REMOTE:$REMOTE_DIR/"

echo "==> Done: $SITE_URL"
