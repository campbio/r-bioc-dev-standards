# Spec: warn when Bioconductor's devel falls behind GitHub (#23)

## Why

Bioconductor cuts each release branch from its own git server, not from
GitHub. Pushing `devel` there before the freeze is a manual step, and
nothing reminds anyone. For Bioc 3.24, celda's last push was six weeks
before the freeze, so 96 commits of fixes missed the release.

The same check found a second problem: Bioconductor's core team commits to
packages too. musicatk's GitHub `devel` lacks two Bioconductor commits and
has a lower version (2.7.43 against 2.9.0), so it can't be pushed until
they are merged.

## Behavior

A shared reusable workflow, `.github/workflows/freeze-sync.yaml`, called
from a package by `templates/github/workflows/freeze-sync.yaml` (the same
pattern as `sync-stable`). It runs weekly, on Monday, and on
`workflow_dispatch`. It never pushes and never changes a branch.

### What it compares

GitHub `devel` against `devel` at
`https://git.bioconductor.org/packages/<Package>`, which can be read without
credentials. `<Package>` comes from DESCRIPTION, so there are no inputs.

- **Unpushed changes:** commits on GitHub `devel` that Bioconductor lacks
  and that change package files. Top-level files and folders outside the
  built package don't count: `.github/`, `.claude/`, `dev/`, `docs/`,
  `AGENTS.md`, `CLAUDE.md`, `GEMINI.md`, `Makefile`, `.lintr`,
  `.worktreeinclude`, `.Rbuildignore` and `.gitignore`. Only files that
  still differ between the branches count, so a reverted change doesn't.
- **Age:** when the oldest unpushed change reached `devel`. Only the
  branch's own line of commits counts (`--first-parent`), so a merged PR is
  dated by its merge, not by when the work was written. Known limit: if
  someone merges GitHub's `devel` into a branch started from `bioc/devel`,
  rather than the other way round, the waiting work is dated by that merge.
  Git history can't tell this from a PR merged right after a push.
- **Missing commits:** commits on Bioconductor's `devel` that GitHub lacks.
- **Versions:** `Version:` in each DESCRIPTION.

### When an issue is open

The issue is open exactly when at least one of these is true:

1. GitHub lacks commits from Bioconductor, or its version is lower.
2. An unpushed change is more than 14 days old.
3. There are unpushed changes and the freeze is 21 days away or less.

When none is true, the workflow comments and closes the issue. So a fix
merged yesterday doesn't hold the issue open after a push, except close to
the freeze. If changes are still unpushed when it closes, the comment says
so, and says when they missed the freeze.

There is at most one open issue per package. The workflow finds it by the
`release` label, the `github-actions[bot]` author, and a hidden marker in
the description. It creates the label if it is missing and never changes an
existing one. If someone closes the issue by hand while a reason still
holds, the next run opens a new one.

### What the issue says

Title: `Bioconductor devel is out of sync with GitHub`. The description is
rewritten on every run:

- both versions, the number of unpushed and missing commits, and the date
  of the oldest unpushed change;
- the freeze date and days left, or why the date is unknown;
- which of the reasons above apply;
- what a maintainer does, in order, showing only the steps that apply:
  merge `bioc/devel` into `devel`, set the version above Bioconductor's,
  then push `devel` to Bioconductor;
- a warning to merge `bioc/devel` with a merge commit, never a squash: a
  squash drops Bioconductor's commits from the history, so GitHub would
  still lack them and the push would still be refused;
- a line saying that the push is for a maintainer, not an agent.

It doesn't list commit messages: `#12` and `@name` in them would link
unrelated issues and notify people.

Editing a description notifies nobody, so the workflow also comments when
the freeze gets closer: once at 21 days or less, and once at 7 days or
less. The marker records the last stage announced, so neither repeats. The
comment goes first, so a failed one is retried on the next run. An
issue first opened inside one of those windows needs no comment for it,
since opening it already notifies.

## Freeze date

Bioconductor publishes the date only on
<https://bioconductor.org/developers/release-schedule/>. `config.yaml` has
past release dates but no freeze date.

1. Read `devel_version` from `config.yaml`, such as 3.25.
2. On the schedule page, find "Last day to commit changes to the Bioc 3.25
   branch". The date is the heading above it, such as "Monday April 26".
3. The heading has no year. Try last year, this year and next year, and
   keep the one where the weekday matches. No date falls on the same
   weekday twice in three consecutive years, so at most one matches.

That sentence is the same in all 14 versions of the page checked, covering
Bioc 3.13 to 3.24. Two things in those versions shape the parser:

- A moved date is shown as `<s>Tuesday October 28</s> Wednesday October
  29`, so struck-through text is removed first.
- The 3.24 page once said "Creation of the Bioc 3.23 release branch", so
  only the "Last day to commit" sentence is trusted.

For Bioc 3.14 to 3.24, the page went up 31 to 63 days before the freeze, so
the 21-day warning always had a date. Outcomes:

| Page | Freeze date | Run |
|---|---|---|
| Has the sentence for `devel_version` | Used; a past date counts as no freeze ahead | Passes |
| Still about an older release | "Not announced yet" | Passes |
| Titled for `devel_version`, or no title found, and no date can be read | "Couldn't read it", with the link | Updates the issue, then fails |
| Page or `config.yaml` can't be downloaded | "Couldn't read it", with the link | Updates the issue, then fails |

Failing after the update means a page redesign is noticed instead of
silently turning off the freeze warning. Without a date, reasons 1 and 2
still work.

An issue is never closed because something couldn't be read. If
Bioconductor's git server fails, the run fails and the issue is left as it
is. If only the freeze date is unreadable, an open issue is updated but
stays open.

## Security

- Permissions: `contents: read` and `issues: write`, in both the caller and
  the shared job. There are no secrets, and no push access anywhere.
- The checkout is pinned to a commit SHA and doesn't keep its credentials.
- Text from the page, DESCRIPTION and git reaches scripts only through
  files and variables, never `${{ }}`. The package name, versions and date
  must match strict patterns before they are used.
- No package code runs.

## What changes

- New: `.github/workflows/freeze-sync.yaml`,
  `templates/github/workflows/freeze-sync.yaml`, and
  `dev/tests/test-freeze-sync.sh`.
- `standards.md`: the release bullet says an open sync issue is resolved
  before the freeze, and that agents may prepare the merge of `bioc/devel`
  by PR (merged with a merge commit) but never push to Bioconductor.
- `README.md`: a row in the files table, the count of shared workflows, a
  paragraph under "Keeping GitHub and Bioconductor in sync", and the
  release list.
- `ADOPTING.md`: step 7 copies the new caller with the others, to `devel`
  and the current release branch, because GitHub runs schedules only from
  the default branch. "Updating" gets an entry for packages already set up,
  which also suggests that the first step of `dev/RELEASE.md` become "close
  the sync issue".

The standards title stays at v1.3. `v1` moves once, after this and #22 merge.

## Testing

`dev/tests/test-freeze-sync.sh` runs the workflow's own scripts, taken from
the YAML file, against small local git repos, with stand-ins for `curl` and
`gh` and a fixed "today". No network and no real issues. Cases:

- **Freeze date:** the 3.24 page; a struck-through date; a page for the
  wrong release; a page with the sentence but no usable date; a failed
  download; a date in the following year.
- **Comparison:** in sync; only ignored files differ; a change 13 and 15
  days old; an old PR merged recently; missing commits; a lower version;
  `2.9.0` against `2.10.0`.
- **Issue:** opens; updates without a second issue; comments once at each
  stage; closes; leaves the issue alone when the git server fails; ignores
  an issue a person wrote with the same title.

Then a read-only run of the comparison on the real celda, decontX,
ExperimentSubset, musicatk and singleCellTK repos, printing the issue text
instead of posting it.

What can't be tested before `v1` moves: the schedule trigger and the real
`issues: write` token. After the move, start the workflow by hand in one
package and check the issue.

## Not included

- Checking whether release branches match between GitHub and Bioconductor.
- Porting fixes that already missed a release.
- Pushing to Bioconductor, or opening the merge PR.
