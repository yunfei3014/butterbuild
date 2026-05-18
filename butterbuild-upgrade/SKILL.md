---
name: butterbuild-upgrade
version: 1.0.0
description: |
  Upgrade butterbuild by re-benchmarking it against upstream gstack. Pulls the
  latest gstack, re-applies the butterBuild rebrand, rebuilds, and shows what's
  new. Use when asked to "upgrade butterbuild", "update butterbuild", "benchmark
  to gstack", or "get the latest butterbuild".
  Voice triggers (speech-to-text aliases): "upgrade butterbuild", "update butterbuild", "benchmark to gstack".
triggers:
  - upgrade butterbuild
  - update butterbuild version
  - benchmark butterbuild to gstack
  - get latest butterbuild
allowed-tools:
  - Bash
  - Read
  - Write
  - AskUserQuestion
---
<!-- AUTO-GENERATED from SKILL.md.tmpl — do not edit directly -->
<!-- Regenerate: bun run gen:skill-docs -->

# /butterbuild-upgrade

Upgrade butterbuild and show what's new.

**butterbuild is a brand-mirror of [gstack](https://github.com/garrytan/gstack)** —
the same engine, the same skills, rebranded to butterBuild. There is no separate
butterbuild codebase to pull from. "Upgrading" butterbuild means **re-benchmarking
it against the latest gstack**: fetch upstream, re-apply the rebrand, rebuild.

The rebrand is fully mechanical and lives in `scripts/butterbuild-rebrand.sh`.
This skill orchestrates it.

## Inline upgrade flow

This section is referenced by all skill preambles when they detect `UPGRADE_AVAILABLE`.

### Step 1: Ask the user (or auto-upgrade)

First, check if auto-upgrade is enabled:
```bash
_AUTO=""
[ "${BUTTERBUILD_AUTO_UPGRADE:-}" = "1" ] && _AUTO="true"
[ -z "$_AUTO" ] && _AUTO=$(~/.claude/skills/butterbuild/bin/butterbuild-config get auto_upgrade 2>/dev/null || true)
echo "AUTO_UPGRADE=$_AUTO"
```

**If `AUTO_UPGRADE=true` or `AUTO_UPGRADE=1`:** Skip AskUserQuestion. Log
"Auto-upgrading butterbuild v{old} → v{new}..." and proceed directly to Step 2.
If anything fails during auto-upgrade, restore with `git -C ~/.claude/skills/butterbuild reset --hard HEAD`
and warn the user: "Auto-upgrade failed — restored previous version. Run `/butterbuild-upgrade` manually to retry."

**Otherwise**, use AskUserQuestion:
- Question: "butterbuild **v{new}** is available (you're on v{old}, mirroring gstack). Upgrade now?"
- Options: ["Yes, upgrade now", "Always keep me up to date", "Not now", "Never ask again"]

**If "Yes, upgrade now":** Proceed to Step 2.

**If "Always keep me up to date":**
```bash
~/.claude/skills/butterbuild/bin/butterbuild-config set auto_upgrade true
```
Tell user: "Auto-upgrade enabled. Future updates will install automatically." Then proceed to Step 2.

**If "Not now":** Write snooze state with escalating backoff (first snooze = 24h, second = 48h, third+ = 1 week), then continue with the current skill. Do not mention the upgrade again.
```bash
_SNOOZE_FILE="$HOME/.butterbuild/update-snoozed"
_REMOTE_VER="{new}"
_CUR_LEVEL=0
if [ -f "$_SNOOZE_FILE" ]; then
  _SNOOZED_VER=$(awk '{print $1}' "$_SNOOZE_FILE")
  if [ "$_SNOOZED_VER" = "$_REMOTE_VER" ]; then
    _CUR_LEVEL=$(awk '{print $2}' "$_SNOOZE_FILE")
    case "$_CUR_LEVEL" in *[!0-9]*) _CUR_LEVEL=0 ;; esac
  fi
fi
_NEW_LEVEL=$((_CUR_LEVEL + 1))
[ "$_NEW_LEVEL" -gt 3 ] && _NEW_LEVEL=3
mkdir -p "$HOME/.butterbuild"
echo "$_REMOTE_VER $_NEW_LEVEL $(date +%s)" > "$_SNOOZE_FILE"
```
Note: `{new}` is the remote version from the `UPGRADE_AVAILABLE` output — substitute it from the update check result.

Tell user the snooze duration: "Next reminder in 24h" (or 48h or 1 week, depending on level). Tip: "Set `auto_upgrade: true` in `~/.butterbuild/config.yaml` for automatic upgrades."

**If "Never ask again":**
```bash
~/.claude/skills/butterbuild/bin/butterbuild-config set update_check false
```
Tell user: "Update checks disabled. Run `~/.claude/skills/butterbuild/bin/butterbuild-config set update_check true` to re-enable."
Continue with the current skill.

### Step 2: Detect the butterbuild install

```bash
if [ -d "$HOME/.claude/skills/butterbuild" ]; then
  INSTALL_DIR="$HOME/.claude/skills/butterbuild"
elif [ -d ".claude/skills/butterbuild" ]; then
  INSTALL_DIR="$(cd .claude/skills/butterbuild && pwd -P)"
else
  echo "ERROR: butterbuild not found"; exit 1
fi
OLD_VERSION=$(cat "$INSTALL_DIR/UPSTREAM_VERSION" 2>/dev/null || cat "$INSTALL_DIR/VERSION" 2>/dev/null || echo "unknown")
echo "INSTALL_DIR=$INSTALL_DIR OLD_VERSION=$OLD_VERSION"
```

The install directory and old version printed above are used in every step below.

### Step 3: Fetch the latest gstack

butterbuild re-benchmarks against upstream gstack. Clone a fresh, shallow copy.
Honor `BUTTERBUILD_GSTACK_SRC` if set (points at a local gstack checkout — used
for offline upgrades or testing).

```bash
GSTACK_SRC="${BUTTERBUILD_GSTACK_SRC:-}"
TMP_CLONE=""
if [ -z "$GSTACK_SRC" ]; then
  TMP_CLONE="$(mktemp -d)"
  if git clone --depth 1 --single-branch https://github.com/garrytan/gstack.git "$TMP_CLONE/gstack" 2>&1; then
    GSTACK_SRC="$TMP_CLONE/gstack"
  elif [ -f "$HOME/.claude/skills/gstack/VERSION" ]; then
    echo "clone failed — falling back to local gstack install"
    GSTACK_SRC="$HOME/.claude/skills/gstack"
  else
    echo "ERROR: cannot reach gstack (no network, no local gstack)"; exit 1
  fi
fi
echo "GSTACK_SRC=$GSTACK_SRC  (gstack v$(tr -d '[:space:]' < "$GSTACK_SRC/VERSION"))"
```

### Step 4: Re-benchmark (apply the rebrand)

Run the rebrand engine. It syncs gstack → butterbuild, rewrites every brand
token, renames paths, and preserves butterbuild-native files (the rebrand
script itself and this upgrade skill's `SKILL.md`).

```bash
bash "$INSTALL_DIR/scripts/butterbuild-rebrand.sh" "$GSTACK_SRC" "$INSTALL_DIR"
```

### Step 5: Rebuild + relink skills

```bash
cd "$INSTALL_DIR" && ./setup
```

`./setup` runs `bun install`, compiles the browse/design binaries, and relinks
every skill into `~/.claude/skills/`. If the install was prefixed (skills appear
as `/butterbuild-qa` etc.), setup keeps the prefix — it reads `skill_prefix` from
`~/.butterbuild/config.yaml`.

If `./setup` fails, roll back and warn the user:
```bash
git -C "$INSTALL_DIR" reset --hard HEAD 2>/dev/null || true
```
Tell user: "Upgrade failed during setup — rolled back to the previous version. Run `/butterbuild-upgrade` to retry."

### Step 5.5: Run version migrations

After `./setup`, run any migration scripts for versions between the old and new
version. Migrations handle on-disk state fixes that `./setup` alone can't cover.

```bash
NEW_VERSION=$(cat "$INSTALL_DIR/UPSTREAM_VERSION" 2>/dev/null || echo "unknown")
MIGRATIONS_DIR="$INSTALL_DIR/butterbuild-upgrade/migrations"
if [ -d "$MIGRATIONS_DIR" ] && [ "$OLD_VERSION" != "unknown" ]; then
  for migration in $(find "$MIGRATIONS_DIR" -maxdepth 1 -name 'v*.sh' -type f 2>/dev/null | sort -V); do
    m_ver="$(basename "$migration" .sh | sed 's/^v//')"
    if [ "$(printf '%s\n%s' "$OLD_VERSION" "$m_ver" | sort -V | head -1)" = "$OLD_VERSION" ] && [ "$OLD_VERSION" != "$m_ver" ]; then
      echo "Running migration $m_ver..."
      bash "$migration" || echo "  Warning: migration $m_ver had errors (non-fatal)"
    fi
  done
fi
```

### Step 6: Write marker + clear cache, clean up

```bash
mkdir -p ~/.butterbuild
echo "$OLD_VERSION" > ~/.butterbuild/just-upgraded-from
rm -f ~/.butterbuild/last-update-check ~/.butterbuild/update-snoozed
[ -n "$TMP_CLONE" ] && rm -rf "$TMP_CLONE"
```

### Step 7: Show what's new

Read `$INSTALL_DIR/CHANGELOG.md`. Find all version entries between `OLD_VERSION`
and the new version. Summarize as 5-7 bullets grouped by theme. Focus on
user-facing changes; skip internal refactors unless significant.

Format:
```
butterbuild v{new} — upgraded from v{old} (benchmarked to gstack)!

What's new:
- [bullet 1]
- [bullet 2]
- ...

Happy shipping!
```

### Step 8: Continue

After showing What's New, continue with whatever skill the user originally invoked. The upgrade is done.

---

## Standalone usage

When invoked directly as `/butterbuild-upgrade`:

1. Detect the install and read the current mirrored version (Step 2 block above).

2. Check the latest gstack version without cloning the whole repo:
```bash
LATEST=$(curl -fsSL https://raw.githubusercontent.com/garrytan/gstack/main/VERSION 2>/dev/null | tr -d '[:space:]' || echo "unknown")
echo "LATEST_GSTACK=$LATEST"
```

3. Compare `LATEST` against `OLD_VERSION` (the install's `UPSTREAM_VERSION`):
   - **If `LATEST` is `unknown`:** network is unreachable. Tell the user, and offer
     to upgrade from a local gstack if `~/.claude/skills/gstack` exists.
   - **If `LATEST` equals `OLD_VERSION`:** tell the user "butterbuild is up to date
     (v{OLD_VERSION}, mirroring the latest gstack)." Stop.
   - **If `LATEST` sorts newer** (`printf '%s\n%s' "$OLD_VERSION" "$LATEST" | sort -V | tail -1`
     equals `LATEST`): an upgrade is available. Run the **Inline upgrade flow** above,
     starting at Step 1 (the AskUserQuestion gate), with `{old}=OLD_VERSION` and
     `{new}=LATEST`.

When invoked as part of a periodic re-benchmark (no version difference expected),
it is fine to re-run the flow anyway — the rebrand is idempotent and a no-op
re-mirror is harmless.
