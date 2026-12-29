#!/usr/bin/env bash
# Tests .github/workflows/freeze-sync.yaml by running its own scripts, taken
# from the YAML, against small local git repos. Stand-ins replace curl and
# gh, and "today" is fixed, so nothing touches the network or a real issue.
# Needs git, jq, and python3.
#
#   bash dev/tests/test-freeze-sync.sh

set -u

repo="$(cd "$(dirname "$0")/../.." && pwd)"
workflow="$repo/.github/workflows/freeze-sync.yaml"
work="$(mktemp -d)" || exit 1
fails=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; fails=$((fails + 1)); }
is() { # name, expected, actual
  if [ "$2" = "$3" ]; then ok "$1"; else fail "$1 (wanted '$2', got '$3')"; fi
}
has()   { if grep -qF -- "$2" "$3"; then ok "$1"; else fail "$1"; fi; }
hasnt() { if grep -qF -- "$2" "$3"; then fail "$1"; else ok "$1"; fi; }

# step <name>: prints that step's script from the workflow.
step() {
  awk -v want="- name: $1" '
    { line = $0; sub(/^ +/, "", line) }
    line ~ /^- (name|uses):/ { on = (line == want); body = 0 }
    on && line == "run: |" { body = 1; next }
    on && body { sub(/^          /, ""); print }' "$workflow"
}
mkdir -p "$work/steps" "$work/bin" "$work/tmp" "$work/gh"
step "Find the freeze date" > "$work/steps/freeze"
step "Compare with Bioconductor" > "$work/steps/compare"
step "Update the issue" > "$work/steps/issue"
step "Fail if the freeze date was unreadable" > "$work/steps/final"
for s in freeze compare issue final; do
  [ -s "$work/steps/$s" ] || { echo "FAIL no '$s' step in $workflow"; exit 1; }
done

# Git ignores the user's settings, and Bioconductor's URL points at $work.
export GIT_CONFIG_GLOBAL="$work/gitconfig" GIT_CONFIG_NOSYSTEM=1
git config --global user.name test
git config --global user.email test@example.com
git config --global init.defaultBranch devel
git config --global \
  "url.file://$work/bioc/.insteadOf" "https://git.bioconductor.org/packages/"

export RUNNER_TEMP="$work/tmp" GH_REPO=org/pkg GH_TOKEN=x GH_DIR="$work/gh"
export PAGE="$work/page.html" CONFIG="$work/config.yaml"
export TODAY=2027-03-01

# curl: serves $CONFIG and $PAGE. A missing file is a failed download.
cat > "$work/bin/curl" <<'EOF'
#!/bin/sh
for url; do :; done
case "$url" in
  https://bioconductor.org/config.yaml) cat "$CONFIG" 2> /dev/null ;;
  https://bioconductor.org/developers/release-schedule/)
    cat "$PAGE" 2> /dev/null ;;
  *) false ;;
esac || exit 22
EOF
# gh: keeps the issues in issues.json and logs each change.
cat > "$work/bin/gh" <<'EOF'
#!/usr/bin/env bash
set -eu
cd "$GH_DIR"
all="$*"
opt() { # opt <flag> <args>: the value after that flag
  local want="$1"; shift
  while [ $# -gt 0 ]; do
    if [ "$1" = "$want" ]; then printf '%s' "$2"; return; fi
    shift
  done
}
save() { cat > new.json; mv new.json issues.json; }
case "$1 $2" in
  "api repos/org/pkg/labels/release") [ -e label ] ;;
  "api "*) jq '[.[] | select(.state == "open")]' issues.json ;;
  "label create") touch label; echo "label" >> log ;;
  "issue create")
    [ -e label ]
    echo "create" >> log
    jq --arg t "$(opt --title "$@")" --rawfile b "$(opt --body-file "$@")" \
      '. + [{number: (length + 1), state: "open", title: $t, body: $b,
             user: {login: "github-actions[bot]"}}]' issues.json | save ;;
  "issue edit")
    echo "edit $3" >> log
    jq --argjson n "$3" --rawfile b "$(opt --body-file "$@")" \
      'map(if .number == $n then .body = $b else . end)' issues.json | save ;;
  "issue comment")
    echo "comment $3" >> log
    opt --body "$@" > comment ;;
  "issue close")
    echo "close $3" >> log
    opt --comment "$@" > comment
    jq --argjson n "$3" \
      'map(if .number == $n then .state = "closed" else . end)' \
      issues.json | save ;;
  *) echo "unexpected: gh $all" >&2; exit 1 ;;
esac
EOF
chmod +x "$work/bin/curl" "$work/bin/gh"

run() { ( cd "$work/pkg" && PATH="$work/bin:$PATH" bash -e "$work/steps/$1" ); }

## 1. Freeze date ---------------------------------------------------------

config() { printf 'release_version: "3.24"\ndevel_version: "%s"\n' "$1"; }
# page <version> <heading above "last day"> [version in that sentence]
page() {
  cat <<EOF
<html><head><title>Bioconductor - Release: Schedule</title></head><body>
<h1>Bioconductor $1 Release Schedule</h1>
<p>The release date for Bioc $1 is schedule for Wednesday.</p>
<h3>Friday Novemeber 20</h3>
<ul><li><p>Deprecated packages will be removed from Bioc 3.25.</p></li></ul>
<h3>$2</h3>
<ul>
<li><p>Last day to commit changes to the Bioc ${3:-$1} branch. NEWS files
must be updated.</p>
<p>The branch will be frozen prior to creating the release branch at
approximately 12:00 ET.</p></li>
<li><p>Creation of the Bioc 3.23 release branch.</p></li>
</ul>
<h3>Wednesday November 25</h3>
</body></html>
EOF
}
mkdir -p "$work/pkg"
# freeze: runs the step and prints "<status> <version> <date>".
freeze() {
  : > "$work/tmp/freeze"
  run freeze > "$work/out" 2>&1 || { echo "step failed"; return; }
  cut -d' ' -f1-3 "$work/tmp/freeze"
}
final() { if run final > /dev/null 2>&1; then echo passes; else echo fails; fi; }

config 3.24 > "$CONFIG"
page 3.24 "Monday November 23" > "$PAGE"
is "reads the 3.24 page" "date 3.24 2026-11-23" "$(TODAY=2026-11-02 freeze)"
is "  and the run passes" passes "$(final)"
is "a date in the next year" "date 3.24 2026-11-23" "$(TODAY=2025-12-30 freeze)"
is "a date in the last year" "date 3.24 2026-11-23" "$(TODAY=2027-01-04 freeze)"

config 3.25 > "$CONFIG"
is "an older release's page is not announced yet" \
  "pending 3.25 -" "$(freeze)"
is "  and the run passes" passes "$(final)"

page 3.25 "<s>Monday April 26</s> Tuesday April 27" > "$PAGE"
is "ignores a struck-through date" "date 3.25 2027-04-27" "$(freeze)"
page 3.25 "Friday Aprl 30th" > "$PAGE"
is "allows a misspelled month" "date 3.25 2027-04-30" "$(freeze)"
page 3.25 "Monday April 26" | tr '\n' ' ' > "$PAGE"
is "reads a page on one line" "date 3.25 2027-04-26" "$(freeze)"

page 3.25 "Tuesday April 26" > "$PAGE"
is "a weekday that fits no year is unreadable" "unreadable 3.25 -" "$(freeze)"
is "  and the run fails" fails "$(final)"
page 3.25 "To be decided" > "$PAGE"
is "a heading with no date is unreadable" "unreadable 3.25 -" "$(freeze)"
page 3.25 "Monday April 26" 3.24 > "$PAGE"
is "a sentence for another version isn't used" \
  "unreadable 3.25 -" "$(freeze)"
echo "<h1>Welcome</h1>" > "$PAGE"
is "a page without the title is unreadable" "unreadable 3.25 -" "$(freeze)"
PAGE=/nonexistent
is "a failed page download is unreadable" "unreadable 3.25 -" "$(freeze)"
PAGE="$work/page.html"
page 3.25 "Monday April 26" > "$PAGE"
echo "nothing: here" > "$CONFIG"
is "a config without devel_version is unreadable" \
  "unreadable - -" "$(freeze)"
CONFIG=/nonexistent
is "a failed config download is unreadable" "unreadable - -" "$(freeze)"

## 2. Comparison ----------------------------------------------------------

# commit <date> <file> <text>: commits a change in the current repo.
commit() {
  mkdir -p "$(dirname "$2")"; echo "$3" > "$2"; git add -A
  GIT_AUTHOR_DATE="$1T12:00:00Z" GIT_COMMITTER_DATE="$1T12:00:00Z" \
    git commit -q -m "change $2"
}
version() { printf 'Package: pkg\nVersion: %s\n' "$1"; }
# start: a new pair of repos at the same commit, version 1.1.1.
n=0
start() {
  n=$((n + 1))
  mkdir -p "$work/$n/pkg" "$work/$n/bioc"
  ln -sfn "$work/$n/bioc" "$work/bioc"
  [ -L "$work/pkg" ] || rmdir "$work/pkg"
  ln -sfn "$work/$n/pkg" "$work/pkg"
  cd "$work/$n/pkg" || exit 1
  git init -q
  commit 2026-12-01 DESCRIPTION "$(version 1.1.1)"
  git clone -q "$work/$n/pkg" "$work/$n/bioc/pkg" 2> /dev/null
}
# compare: prints "<unpushed> <missing> <oldest> <age> <github> <bioc>".
compare() {
  : > "$work/tmp/compare"
  run compare > "$work/out" 2>&1 || { echo "step failed"; return; }
  cat "$work/tmp/compare"
}

start
is "in sync" "0 0 - 0 1.1.1 1.1.1" "$(compare)"
for f in .github/a dev/a docs/a .claude/a AGENTS.md CLAUDE.md GEMINI.md \
  Makefile .lintr .worktreeinclude .Rbuildignore .gitignore; do
  commit 2026-12-02 "$f" x
done
is "ignores files outside the package" "0 0 - 0 1.1.1 1.1.1" "$(compare)"
commit 2027-02-16 R/a.R x
mkdir src && commit 2027-02-16 src/Makefile x
is "but counts src/Makefile" "2 0 2027-02-16 13 1.1.1 1.1.1" "$(compare)"
git rm -q src/Makefile && git commit -q -m revert
is "a 13-day-old change" "1 0 2027-02-16 13 1.1.1 1.1.1" "$(compare)"
commit 2027-02-20 DESCRIPTION "$(version 1.1.2)"
is "the oldest of two" "2 0 2027-02-16 13 1.1.2 1.1.1" "$(compare)"
commit 2027-02-21 DESCRIPTION "$(version 1.1.1)"
git rm -q R/a.R && git commit -q -m revert
is "changes that cancel out don't count" "0 0 - 0 1.1.1 1.1.1" "$(compare)"

commit 2027-02-28 R/b.R x
is "nor do they age a new change" "1 0 2027-02-28 1" \
  "$(compare | cut -d' ' -f1-4)"
commit 2027-02-28 "R/a file [1].R" x
is "odd file names" "2 0 2027-02-28 1" "$(compare | cut -d' ' -f1-4)"

start
version 1.1.2 | sed "s/\$/$(printf '\r')/" > "$work/crlf"
commit 2027-02-28 DESCRIPTION "$(cat "$work/crlf")"
is "Windows line endings" "1 0 2027-02-28 1 1.1.2 1.1.1" "$(compare)"

start
git switch -q -c feature/x
commit 2026-12-05 R/x.R x
git switch -q devel
GIT_COMMITTER_DATE=2027-02-27T12:00:00Z git merge -q --no-ff -m merge feature/x
is "a PR is dated by its merge" "0 2027-02-27 2" \
  "$(compare | cut -d' ' -f2-4)"

start
( cd "$work/bioc/pkg" && commit 2027-02-01 DESCRIPTION "$(version 1.3.0)" )
commit 2027-02-10 R/a.R x
is "missing commits and a lower version" \
  "1 1 2027-02-10 19 1.1.1 1.3.0" "$(compare)"

commit 2027-02-11 DESCRIPTION "not a description"
is "an unreadable DESCRIPTION fails" "step failed" "$(compare)"
commit 2027-02-11 DESCRIPTION "$(printf 'Package: ../pkg\nVersion: 1.1.1')"
is "a bad package name fails" "step failed" "$(compare)"
commit 2027-02-11 DESCRIPTION "$(version 1.1.2)"
ln -sfn /nonexistent "$work/bioc"
is "an unreachable git server fails" "step failed" "$(compare)"

## 3. Issue ---------------------------------------------------------------

reset() {
  echo '[]' > "$work/gh/issues.json"
  rm -f "${work:?}/gh/label"
}
# issue "<freeze>" "<compare>": runs the step, prints what it changed.
issue() {
  : > "$work/gh/log"; echo "$1" > "$work/tmp/freeze"
  echo "$2" > "$work/tmp/compare"
  run issue > "$work/out" 2>&1 || { echo "step failed"; cat "$work/out"; return; }
  jq -r '.[-1].body // ""' "$work/gh/issues.json" > "$work/body"
  if [ -s "$work/gh/log" ]; then paste -sd, - < "$work/gh/log"
  else echo none; fi
}
pending="pending 3.25 - -"
unread="unreadable 3.25 - -"
sync="0 0 - 0 1.1.2 1.1.2"
fresh="1 0 2027-02-15 14 1.1.2 1.1.1"
old="3 0 2027-02-14 15 1.1.2 1.1.1"

reset
is "in sync: no issue" none "$(issue "$pending" "$sync")"
is "a 14-day-old change: no issue" none "$(issue "$pending" "$fresh")"
is "22 days before the freeze: no issue" none \
  "$(issue "date 3.25 2027-04-26 22" "$fresh")"
is "after the freeze: no issue" none \
  "$(issue "date 3.25 2027-02-26 -3" "$fresh")"
is "in sync near the freeze: no issue" none \
  "$(issue "date 3.25 2027-04-26 5" "$sync")"

is "a 15-day-old change opens it" "label,create" "$(issue "$pending" "$old")"
has "  with both versions" "1.1.2" "$work/body"
has "  with the oldest date" "2027-02-14" "$work/body"
has "  says the date isn't announced" "hasn't announced" "$work/body"
has "  with the push step" "git push bioc" "$work/body"
hasnt "  without the merge step" "git merge bioc/devel" "$work/body"
hasnt "  without the version step" "Raise \`Version:\`" "$work/body"
is "the next run updates it" "edit 1" "$(issue "$pending" "$old")"
is "comments at 21 days" "comment 1,edit 1" \
  "$(issue "date 3.25 2027-04-26 21" "$old")"
has "  with the date" "2027-04-26" "$work/gh/comment"
is "but only once" "edit 1" "$(issue "date 3.25 2027-04-26 14" "$old")"
is "an unreadable date keeps the stage" "edit 1" "$(issue "$unread" "$old")"
is "so it isn't repeated" "edit 1" "$(issue "date 3.25 2027-04-26 14" "$old")"
is "comments again at 7 days" "comment 1,edit 1" \
  "$(issue "date 3.25 2027-04-26 7" "$old")"
is "but only once" "edit 1" "$(issue "date 3.25 2027-04-26 0" "$old")"
is "an unreadable date never closes it" "edit 1" "$(issue "$unread" "$sync")"
is "closes when nothing is overdue" "close 1" "$(issue "$pending" "$fresh")"
has "  and says what isn't pushed" "1 package change(s)" "$work/gh/comment"
hasnt "  without mentioning a freeze" "missed" "$work/gh/comment"
is "opens a new one later" "create" \
  "$(issue "date 3.25 2027-04-26 6" "$fresh")"
is "without repeating that stage" "edit 2" \
  "$(issue "date 3.25 2027-04-26 5" "$fresh")"

is "closes after the freeze" "close 2" \
  "$(issue "date 3.25 2027-02-26 -3" "$fresh")"
has "  and says what missed it" "missed the Bioconductor 3.25 freeze" \
  "$work/gh/comment"

reset
is "missing commits open it" "label,create" \
  "$(issue "$pending" "1 2 2027-02-27 2 2.9.0 2.10.0")"
has "  with the merge step" "git merge bioc/devel" "$work/body"
has "  warns against a squash" "never a squash" "$work/body"
has "  with the version step" "Raise \`Version:\`" "$work/body"
has "  counts each side" "| 1 package change(s) | 2 commit(s) |" "$work/body"
reset
is "only missing commits" "label,create" \
  "$(issue "$pending" "0 2 - 0 1.1.1 1.3.0")"
has "  needs the merge step" "git merge bioc/devel" "$work/body"
hasnt "  but no version step" "Raise \`Version:\`" "$work/body"
hasnt "  and no push step" "git push bioc" "$work/body"
reset
is "a lower version opens it (2.9.0 < 2.10.0)" "label,create" \
  "$(issue "$pending" "1 0 2027-02-27 2 2.9.0 2.10.0")"
reset
is "a higher version doesn't (2.10.0 > 2.9.0)" none \
  "$(issue "$pending" "1 0 2027-02-27 2 2.10.0 2.9.0")"

reset
is "opened for one change" "label,create" "$(issue "$pending" "$old")"
jq 'map(.user.login = "someone")' "$work/gh/issues.json" > "$work/i"
mv "$work/i" "$work/gh/issues.json"
is "ignores a person's copy of the issue" none "$(issue "$pending" "$sync")"

cd / && rm -rf "${work:?}"
if [ "$fails" -gt 0 ]; then echo "$fails failed"; exit 1; fi
echo "All passed"
