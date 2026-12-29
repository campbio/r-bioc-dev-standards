#!/usr/bin/env bash
# Tests `make site` (shared/standards.mk) in a throwaway package. Uses this
# checkout as the download source, so it tests uncommitted changes. Needs
# make, curl, and jq. A stand-in for Rscript replaces pkgdown, so it's fast
# and works offline.
#
#   bash dev/tests/test-site.sh

set -u

repo="$(cd "$(dirname "$0")/../.." && pwd)"
work="$(mktemp -d)"
fails=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; fails=$((fails + 1)); }
check() { if "$@" > /dev/null 2>&1; then ok "$name"; else fail "$name"; fi; }

# Claude Code sets CLAUDECODE, which makes the target refuse.
unset CLAUDECODE
export XDG_CACHE_HOME="$work/cache"
export R_BIOC_STANDARDS_BASE="file://$repo"
settings="$repo/shared/claude-settings.json"

# The stand-in records which .md files it could see.
mkdir -p "$work/bin" "$work/pkg"
cat > "$work/bin/Rscript" << 'EOF'
#!/bin/sh
ls *.md > "$SEEN" 2> /dev/null
echo "$*" > "$SEEN.args"
if [ -n "$RECREATE" ]; then echo new > AGENTS.md; fi
if [ -n "$KILL_PARENT" ]; then kill -TERM $PPID; sleep 1; fi
exit "${STATUS:-0}"
EOF
chmod +x "$work/bin/Rscript"
export SEEN="$work/seen"
# site [VAR=value...]: runs make site with the stand-in and those variables.
site() { env PATH="$work/bin:$PATH" "$@" make -s site; }

cd "$work/pkg" || exit 1
cp "$repo/templates/Makefile" Makefile
echo agents > AGENTS.md
echo claude > CLAUDE.md
echo readme > README.md
# There is no GEMINI.md, as in some packages.
restored() {
  [ "$(cat AGENTS.md)" = agents ] && [ "$(cat CLAUDE.md)" = claude ] &&
    [ ! -e GEMINI.md ]
}

# 1. Hides the agent files from pkgdown and puts them back.
name="builds without the agent files"
site > /dev/null 2>&1
check sh -c "[ \"\$(cat '$SEEN')\" = README.md ] &&
  grep -q 'pkgdown::build_site()' '$SEEN.args'"
name="puts the agent files back"
check restored

# 2. The same when the build fails or is interrupted.
name="a failed build fails"
if site STATUS=3 > /dev/null 2>&1; then fail "$name"; else ok "$name"; fi
name="puts the agent files back after a failed build"
check restored
name="an interrupted build fails"
if site KILL_PARENT=1 > /dev/null 2>&1; then fail "$name"; else ok "$name"; fi
name="puts the agent files back after an interrupted build"
check restored

# 3. Never overwrites a file created during the build.
name="keeps both copies if a file reappears during the build"
msg="$(site RECREATE=1 2>&1)"
aside="$(printf '%s' "$msg" | sed -n 's/^AGENTS.md exists; left the original in //p')"
if [ "$(cat AGENTS.md)" = new ] && [ -n "$aside" ] &&
  [ "$(cat "$aside/AGENTS.md")" = agents ]; then ok "$name"; else fail "$name"; fi
echo agents > AGENTS.md

# A link to AGENTS.md dangles once AGENTS.md has moved.
name="hides links to AGENTS.md too, and puts them back"
ln -s AGENTS.md GEMINI.md
site > /dev/null 2>&1
if [ "$(cat "$SEEN")" = README.md ] && [ -L GEMINI.md ] &&
  [ "$(cat GEMINI.md)" = agents ]; then ok "$name"; else fail "$name"; fi
mv GEMINI.md "$work/gemini-link"

# 4. For people only.
name="refuses when CLAUDECODE is set, and runs nothing"
echo untouched > "$SEEN"
msg="$(site CLAUDECODE=1 2>&1)"
status=$?
if [ $status -ne 0 ] && printf '%s' "$msg" | grep -q "people only" &&
  [ "$(cat "$SEEN")" = untouched ]; then ok "$name"; else fail "$name"; fi
name="denied in the shared settings, with site-check still allowed"
check jq -e '(.permissions.deny | index("Bash(make site)")) and
  (.permissions.deny | index("Bash(make site *)")) and
  (.permissions.allow | index("Bash(make site-check)"))' "$settings"

# 5. A package's own site target, defined below the include, still wins.
name="a package's own site target replaces it"
printf 'site:\n\t@echo own-target\n' >> Makefile
msg="$(site 2> /dev/null)"
if [ "$msg" = own-target ]; then ok "$name"; else fail "$name"; fi
cp "$repo/templates/Makefile" Makefile

# 6. Listed by make help.
name="make help lists site"
check sh -c 'make -s help | grep -q "^  site "'

echo
echo "Test files are in $work"
if [ "$fails" -eq 0 ]; then echo "All passed."; else echo "$fails failed."; exit 1; fi
