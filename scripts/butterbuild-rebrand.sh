#!/usr/bin/env bash
# butterbuild-rebrand.sh — transform an upstream gstack checkout into butterbuild.
#
# butterbuild is a brand-mirror of gstack: identical engine, rebranded surface.
# "Upgrading" butterbuild means re-running this against the latest gstack.
# This script is the engine behind /butterbuild-upgrade. It is re-runnable:
# it syncs gstack -> butterbuild, rewrites brand tokens, renames paths, and
# preserves butterbuild-native files (this script + the butterbuild-upgrade
# skill's SKILL.md). Migrations are re-imported from upstream on every run.
#
# Usage: butterbuild-rebrand.sh <gstack-src-dir> <butterbuild-dest-dir>
set -euo pipefail

SRC="${1:?usage: butterbuild-rebrand.sh <gstack-src> <butterbuild-dest>}"
DEST="${2:?usage: butterbuild-rebrand.sh <gstack-src> <butterbuild-dest>}"

[ -f "$SRC/VERSION" ] && [ -f "$SRC/package.json" ] \
  || { echo "ERROR: '$SRC' is not a gstack checkout (missing VERSION/package.json)"; exit 1; }
SRC="$(cd "$SRC" && pwd -P)"
mkdir -p "$DEST"
DEST="$(cd "$DEST" && pwd -P)"
[ "$SRC" != "$DEST" ] || { echo "ERROR: src and dest are the same path"; exit 1; }

UPSTREAM_VER="$(tr -d '[:space:]' < "$SRC/VERSION")"
echo "▶ rebrand  gstack v${UPSTREAM_VER}  ->  butterbuild  ($DEST)"

# Brand token rewrite — shared by the content + migration passes. Order matters:
# specific tokens before the generic lowercase catch-all; the cases are distinct
# so they never collide.
#
# Only the gstack PRODUCT is rebranded. The upstream author is left intact:
# "Garry" (the person) and bare "garrytan" (his GitHub user, his Twitter, his
# other repos like garrytan/gbrain) are NEVER rewritten — only "garrytan/gstack"
# (the repo) and "Garry's Stack" (the product name).
brand_sed() {
  LC_ALL=C sed \
    -e "s/Garry's Stack/butterBuild/g" \
    -e 's#garrytan/gstack#yunfei3014/butterbuild#g' \
    -e 's/GSTACK/BUTTERBUILD/g' \
    -e 's/GStack/butterBuild/g' \
    -e 's/Gstack/butterBuild/g' \
    -e 's/gstack/butterbuild/g' \
    "$@"
}

# ── 1. Sync source tree (gstack -> butterbuild) ───────────────────────────────
# Skip: VCS, deps, build output, generated host-adapter dot-dirs, vendored
# assets, local state — and butterbuild-native files (excluded so --delete
# never removes them and re-runs never clobber them).
rsync -a --delete \
  --exclude='.git/' \
  --exclude='node_modules/' \
  --exclude='dist/' \
  --exclude='.agents/' --exclude='.factory/' --exclude='.cursor/' \
  --exclude='.kiro/' --exclude='.opencode/' --exclude='.slate/' \
  --exclude='.openclaw/' --exclude='.hermes/' --exclude='.gbrain/' \
  --exclude='.gbrain-source' --exclude='.context/' \
  --exclude='.gstack/' --exclude='.butterbuild/' \
  --exclude='.gstack-worktrees/' --exclude='.butterbuild-worktrees/' \
  --exclude='extension/lib/xterm.js' --exclude='extension/lib/xterm.css' \
  --exclude='extension/lib/xterm-addon-fit.js' \
  --exclude='bin/gstack-global-discover' \
  --exclude='bin/butterbuild-global-discover' \
  --exclude='*.log' --exclude='*.bun-build' --exclude='.DS_Store' \
  --exclude='.github/workflows/' \
  --exclude='supabase/.temp/' --exclude='docs/throughput-*.json' \
  --exclude='.env' --exclude='.env.local' \
  --exclude='gstack-upgrade/' \
  --exclude='butterbuild-upgrade/' \
  --exclude='scripts/butterbuild-rebrand.sh' \
  --exclude='UPSTREAM_VERSION' \
  --exclude='README.md' \
  --exclude='ETHOS.md' \
  --exclude='browse/src/welcome.html' \
  "$SRC/" "$DEST/"

# ── 2. Rewrite brand tokens in file contents ──────────────────────────────────
cd "$DEST"
_count=0
while IFS= read -r -d '' f; do
  LC_ALL=C grep -Iq . "$f" 2>/dev/null || continue   # text files only
  tmp="$(mktemp)"
  brand_sed "$f" > "$tmp"
  if ! cmp -s "$f" "$tmp"; then cat "$tmp" > "$f"; _count=$((_count+1)); fi
  rm -f "$tmp"
done < <(find . \
    -name .git -prune -o \
    -name node_modules -prune -o \
    -name dist -prune -o \
    -path './scripts/butterbuild-rebrand.sh' -prune -o \
    -path './butterbuild-upgrade' -prune -o \
    -type f \
    ! -name '*.png' ! -name '*.jpg' ! -name '*.jpeg' ! -name '*.gif' \
    ! -name '*.webp' ! -name '*.ico' ! -name '*.woff' ! -name '*.woff2' \
    ! -name '*.ttf' ! -name '*.otf' ! -name '*.eot' ! -name '*.zip' \
    ! -name '*.gz' ! -name '*.tar' ! -name '*.pdf' ! -name '*.mp4' \
    ! -name '*.mp3' ! -name '*.wasm' ! -name 'bun.lock' ! -name '*.lock' \
    -print0)
echo "  rewrote tokens in ${_count} file(s)"

# ── 3. Rename paths containing the brand token (deepest-first) ────────────────
while IFS= read -r -d '' p; do
  base="$(basename "$p")"
  nbase="$(printf '%s' "$base" | sed -e 's/gstack/butterbuild/g' \
            -e 's/GSTACK/BUTTERBUILD/g' -e 's/GStack/butterBuild/g')"
  [ "$base" != "$nbase" ] && mv "$p" "$(dirname "$p")/$nbase"
done < <(find . -depth \( -iname '*gstack*' \) \
    ! -path './.git/*' ! -path './node_modules/*' -print0)

# ── 4. Repoint symlinks at renamed targets ────────────────────────────────────
while IFS= read -r -d '' l; do
  tgt="$(readlink "$l")"
  ntgt="$(printf '%s' "$tgt" | sed 's/gstack/butterbuild/g')"
  if [ "$tgt" != "$ntgt" ]; then rm "$l"; ln -s "$ntgt" "$l"; fi
done < <(find . -name .git -prune -o -name node_modules -prune -o \
    \( -type l -print0 \))

# ── 5. Stamp version + upstream marker ────────────────────────────────────────
printf '%s\n' "$UPSTREAM_VER" > "$DEST/VERSION"
printf '%s\n' "$UPSTREAM_VER" > "$DEST/UPSTREAM_VERSION"

# ── 5b. Re-import upgrade-skill migrations from upstream ───────────────────────
# butterbuild-upgrade/ is butterbuild-native (its SKILL.md is hand-written), but
# its migrations/ track gstack's verbatim — rebranded — so re-benchmarks stay
# forward-compatible with upstream on-disk state changes.
if [ -d "$SRC/gstack-upgrade/migrations" ]; then
  mkdir -p "$DEST/butterbuild-upgrade/migrations"
  find "$DEST/butterbuild-upgrade/migrations" -maxdepth 1 -name 'v*.sh' -delete 2>/dev/null || true
  for m in "$SRC"/gstack-upgrade/migrations/v*.sh; do
    [ -f "$m" ] || continue
    out="$DEST/butterbuild-upgrade/migrations/$(basename "$m")"
    brand_sed "$m" > "$out"
    chmod +x "$out"
  done
fi

# ── 5c. Drop the upstream author's personal content ───────────────────────────
# gstack's README is Garry Tan's first-person founder story; butterbuild ships
# its own honest README + ETHOS (excluded from the sync above). These personal
# assets — his LOC essay and GitHub contribution screenshots — have no place in
# a rebrand-mirror. Drop them on every re-benchmark.
rm -f "$DEST/docs/ON_THE_LOC_CONTROVERSY.md" \
      "$DEST/docs/images/github-2013.png" \
      "$DEST/docs/images/github-2026.png"

# ── 6. Report leftover brand tokens (sanity check) ────────────────────────────
leftover="$(grep -rIl 'gstack' "$DEST" \
  --exclude-dir=.git --exclude-dir=node_modules --exclude-dir=dist \
  --exclude=butterbuild-rebrand.sh 2>/dev/null \
  | grep -v '/butterbuild-upgrade/' | wc -l | tr -d ' ')"
echo "✔ rebrand complete — butterbuild mirrors gstack v${UPSTREAM_VER}"
echo "  files still containing 'gstack': ${leftover} (expected: 0–2 test fixtures)"
