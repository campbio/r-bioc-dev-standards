#!/usr/bin/env bash
# Tests `make knit-article` (shared/standards.mk) in a throwaway package.
# Uses this checkout as the download source, so it tests uncommitted
# changes. Needs make, curl, jq, and Rscript with knitr.
#
#   bash dev/tests/test-knit-article.sh

set -u

repo="$(cd "$(dirname "$0")/../.." && pwd)"
work="$(mktemp -d)"
fails=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; fails=$((fails + 1)); }
check() { if "$@" > /dev/null 2>&1; then ok "$name"; else fail "$name"; fi; }
# stops_with <message> <command...>: the command fails and prints message.
stops_with() {
  local want="$1" msg status
  shift
  msg="$("$@" 2>&1)"
  status=$?
  if [ $status -ne 0 ] && printf '%s' "$msg" | grep -qF -- "$want"; then
    ok "$name"; else fail "$name"; printf '%s\n' "$msg" | sed 's/^/     /'; fi
}

# R_LIBS_USER would take precedence over the package's .Renviron.
unset R_LIBS_USER R_ENVIRON_USER
export XDG_CACHE_HOME="$work/cache"
export R_BIOC_STANDARDS_BASE="file://$repo"
settings="$repo/shared/claude-settings.json"

# The package needs another one, scratchdep, which is installed only in a
# library that a .Renviron at the package root points to, as in some clones.
# That library also holds an old copy of the package itself.
mkdir -p "$work/dep/R" "$work/pkg/R" "$work/pkg/vignettes/articles" "$work/lib"
write_description() {
  printf '%s\n' "Package: $1" "Title: Scratch" "Version: 1.0.0" \
    "Description: Scratch package." "License: MIT" "${@:2}" > DESCRIPTION
}
install_to_lib() {
  R_LIBS="$work/lib" R CMD INSTALL --library="$work/lib" . \
    > "$work/install.log" 2>&1 || {
    echo "Could not install a scratch package:"; cat "$work/install.log"; exit 1; }
}
cd "$work/dep" || exit 1
write_description scratchdep
echo 'export(base_answer)' > NAMESPACE
echo 'base_answer <- function() 40' > R/base.R
install_to_lib
cd "$work/pkg" || exit 1
cp "$repo/templates/Makefile" Makefile
write_description scratchpkg "Imports: scratchdep"
echo 'export(answer)' > NAMESPACE
echo 'answer <- function() "old copy"' > R/answer.R
install_to_lib
echo 'answer <- function() scratchdep::base_answer() + 2' > R/answer.R
echo "R_LIBS_USER=$work/lib" > .Renviron

articles=vignettes/articles
cat > $articles/demo.Rmd.orig << 'RMD'
---
title: "Demo"
---

Computed with version `r packageVersion("scratchpkg")`.

```{r answer}
scratchpkg::answer()
```

```{r first-plot}
plot(1:3)
```

```{r second-plot}
plot(3:1)
```
RMD

# 1. Knits the results and figures, using the library .Renviron names.
name="knit-article: succeeds with a .Renviron library"
check make -s knit-article FILTER=demo
name="knit-article: writes results, not code to run"
check sh -c "grep -q 'Computed with version 1.0.0' $articles/demo.Rmd &&
  grep -q '42' $articles/demo.Rmd && ! grep -q '{r' $articles/demo.Rmd"
name="knit-article: figures are next to the article and linked"
check sh -c "[ -f $articles/demo-figures/first-plot-1.png ] &&
  [ -f $articles/demo-figures/second-plot-1.png ] &&
  grep -q 'demo-figures/first-plot-1.png' $articles/demo.Rmd"
name="knit-article: leaves nothing else behind"
check sh -c "[ \"\$(ls $articles | tr '\n' ' ')\" = 'demo-figures demo.Rmd demo.Rmd.orig ' ] &&
  [ ! -e figure ] && [ ! -e Rplots.pdf ]"

# 2. A dropped plot leaves no stale figure.
name="knit-article: removes figures the article no longer makes"
sed -i.bak '/second-plot/,$d' $articles/demo.Rmd.orig
rm $articles/demo.Rmd.orig.bak
make -s knit-article FILTER=demo > /dev/null 2>&1
check sh -c "[ -f $articles/demo-figures/first-plot-1.png ] &&
  [ ! -e $articles/demo-figures/second-plot-1.png ]"

# 3. A chunk that fails stops the knit, and leaves the committed results.
name="knit-article: an error in the article stops it"
cat > $articles/broken.Rmd.orig << 'RMD'
```{r}
stop("this chunk fails")
```
RMD
stops_with "this chunk fails" make -s knit-article FILTER=broken
name="knit-article: a failed knit writes no results"
check sh -c "[ ! -e $articles/broken.Rmd ]"
rm $articles/broken.Rmd.orig

# 4. Runs this checkout, whatever is installed. (Test 1 already showed that
# the old installed copy isn't used: it answers "old copy", not 42.)
name="knit-article: picks up a code change without a version bump"
echo 'answer <- function() scratchdep::base_answer() + 3' > R/answer.R
make -s knit-article FILTER=demo > /dev/null 2>&1
check grep -q 43 $articles/demo.Rmd
name="knit-article: leaves the installed copy alone"
check sh -c "R_LIBS='$work/lib' Rscript -e 'cat(scratchpkg::answer())' |
  grep -q 'old copy'"
name="knit-article: adds nothing to the checkout but the article"
check sh -c "[ \"\$(ls | tr '\n' ' ')\" = 'DESCRIPTION Makefile NAMESPACE R vignettes ' ]"
name="knit-article: stops if the checkout doesn't install"
cp $articles/demo.Rmd "$work/demo.Rmd"
cp R/answer.R "$work/answer.R"
echo 'answer <- function( {' > R/answer.R
stops_with "Could not install this checkout" make -s knit-article FILTER=demo
name="knit-article: a failed install leaves the results and figures alone"
check sh -c "cmp -s $articles/demo.Rmd '$work/demo.Rmd' &&
  [ -f $articles/demo-figures/first-plot-1.png ]"
cp "$work/answer.R" R/answer.R

# A cached chunk runs again, since the package may have changed.
name="knit-article: reruns cached chunks and redraws their figures"
cat > $articles/cached.Rmd.orig << 'RMD'
```{r cached-plot, cache=TRUE}
cat("run", Sys.getenv("RUN"))
plot(1:3)
```
RMD
RUN=one make -s knit-article FILTER=cached > /dev/null 2>&1
RUN=two make -s knit-article FILTER=cached > /dev/null 2>&1
check sh -c "grep -q 'run two' $articles/cached.Rmd &&
  [ -f $articles/cached-figures/cached-plot-1.png ] && [ ! -e $articles/cache ]"

# 5. Checks FILTER.
name="knit-article: missing source"
stops_with "No vignettes/articles/nope.Rmd.orig" make -s knit-article FILTER=nope
name="knit-article: empty FILTER"
stops_with "Usage: make knit-article FILTER=<name>" make -s knit-article
name="knit-article: FILTER with a space"
stops_with "FILTER may contain only" make -s knit-article "FILTER=demo x"
# Without the package Makefile's own check, the shared recipe still refuses.
name="knit-article: the shared recipe checks FILTER itself"
stops_with "FILTER may contain only" env FILTER='demo;x' make -s \
  -f "$XDG_CACHE_HOME/r-bioc-dev-standards/v1/standards.mk" knit-article

# 6. Always prompts, even in auto mode.
name="knit-article: is an ask rule and not allowed"
check jq -e '(.permissions.ask | index("Bash(make knit-article *)")) and
  ([.permissions.allow[] | select(contains("knit-article"))] | length == 0)' \
  "$settings"

# 7. Listed by make help.
name="make help lists knit-article"
check sh -c 'make -s help | grep -q "^  knit-article "'

echo
echo "Test files are in $work"
if [ "$fails" -eq 0 ]; then echo "All passed."; else echo "$fails failed."; exit 1; fi
