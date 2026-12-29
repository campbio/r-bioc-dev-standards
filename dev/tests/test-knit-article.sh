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

# A package installed only in its own library, which a .Renviron at the
# package root points to, as some clones do.
mkdir -p "$work/pkg/R" "$work/pkg/vignettes/articles" "$work/lib"
cd "$work/pkg" || exit 1
cp "$repo/templates/Makefile" Makefile
write_description() {
  printf '%s\n' "Package: scratchpkg" "Title: Scratch" "Version: $1" \
    "Description: Scratch package." "License: MIT" > DESCRIPTION
}
write_description 1.0.0
echo 'export(answer)' > NAMESPACE
echo 'answer <- function() 42' > R/answer.R
echo "R_LIBS_USER=$work/lib" > .Renviron
R CMD INSTALL --library="$work/lib" . > "$work/install.log" 2>&1 || {
  echo "Could not install the scratch package:"; cat "$work/install.log"; exit 1; }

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
cp $articles/demo.Rmd "$work/demo.Rmd"
cat > $articles/broken.Rmd.orig << 'RMD'
```{r}
stop("this chunk fails")
```
RMD
stops_with "this chunk fails" make -s knit-article FILTER=broken
name="knit-article: a failed knit writes no results"
check sh -c "[ ! -e $articles/broken.Rmd ]"
rm $articles/broken.Rmd.orig

# 4. Refuses results from another version of the package.
name="knit-article: refuses a version mismatch"
write_description 1.0.1
stops_with "Installed scratchpkg is 1.0.0 but DESCRIPTION says 1.0.1" \
  make -s knit-article FILTER=demo
name="knit-article: a refusal leaves the results and figures alone"
check sh -c "cmp -s $articles/demo.Rmd '$work/demo.Rmd' &&
  [ -f $articles/demo-figures/first-plot-1.png ]"
write_description 1.0.0
name="knit-article: refuses when the package isn't installed"
mv .Renviron "$work/Renviron"
stops_with "Installed scratchpkg is not installed" \
  make -s knit-article FILTER=demo
mv "$work/Renviron" .Renviron

# R prints 1.01.0 as 1.1.0; they're the same version.
name="knit-article: compares versions, not their spelling"
write_description 1.00.0
check make -s knit-article FILTER=demo
write_description 1.0.0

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
