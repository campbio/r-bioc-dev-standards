# r-bioc-dev-standards

Development standards for R packages distributed through Bioconductor,
and a process for adding or changing code in them with help from AI coding
agents such as Claude Code. The standards apply to people and agents alike,
and anyone maintaining a Bioconductor package can use or adapt them.

This repo has two versions of the same standards:

- **`standards.md`** is the condensed version that Claude Code loads
  automatically at the start of every session in a package that uses it.
  It's kept short because it takes up space in every session.
- **This README** explains the same rules in full, including why each one
  exists. Read this if you're new to a package that follows these
  standards, or if you want to understand or change a rule.

When you change a rule, update both files so they stay in sync.

## How the standards reach each package

The shared files live only in this repo. Packages keep small, stable
pieces that fetch or call them, so a fix made here reaches every package
without editing each one. There are three ways a file gets to a package:

- **Downloaded at session start.** Each package has a startup hook,
  `dev/hooks/load-standards.sh`, registered in `.claude/settings.json`,
  which `make claude-setup` writes from the shared settings
  (`shared/claude-settings.json`) and the package's
  `dev/claude-settings.json`. That file isn't committed, because
  BiocCheck (1.49 and later) rejects a tracked `.claude/` folder.
  When a Claude Code session starts, resumes, is cleared, or is compacted,
  the hook downloads `standards.md`, the lint hook, and the shared make
  targets (`shared/standards.mk`) into `~/.cache/r-bioc-dev-standards/`,
  then adds `standards.md` to Claude's context. If GitHub can't be
  reached, it uses the last downloaded copies and tells Claude they may be
  out of date.
- **Called by GitHub.** The workflows that keep the stable branch current,
  check PR base branches, and close fixed issues live in this repo's
  `.github/workflows/`.
  Each package has short workflows that call them.
- **Copied once, then edited per package.** Files that differ between
  packages (`dev/claude-settings.json`, `AGENTS.md`, `.lintr`, the PR
  template) start from `templates/` and belong to the package afterwards.

A second hook, `dev/hooks/lint-changed.sh`, runs lintr on each R file right
after Claude edits it and passes any lints back to Claude, so style problems
are caught as the code is written rather than in CI. It only reports; it
never rewrites the file. The package's copy is a short stub that runs the
downloaded version.

Both hooks are registered with paths relative to the package root
(`bash dev/hooks/...`), so start `claude` from the package's top folder.

**Versions.** Packages use the `v1` tag of this repo, not `main`. Changes
merged to `main` reach packages only when the maintainer moves `v1`, which
gives a chance to test a change first (see "Changing these standards").
Because packages download and run scripts and make recipes from this repo,
`main` is protected and changes arrive by pull request.

**Trusting the `v1` tag.** Whatever `v1` points to runs on every
developer's machine (make recipes and the lint hook), enters Claude's
context (`standards.md`), and runs in each package's CI with write access
to the repo (`sync-stable`). So `v1` is protected like `main`: a tag
ruleset (`v-tags`) blocks updating or deleting `v*` tags for everyone but
repository admins, who are its only bypass actors. Keep the admin role to
the maintainer, with two-factor authentication on. Downloads must use
`https://` (or `file://`, for testing a local checkout); the Makefile and
the startup hook refuse anything else. A package that wants to review each
change before it runs can pin a commit instead of the tag: set
`R_BIOC_STANDARDS_REF` to the SHA in the Makefile and the environment, and
replace `@v1` with `@<sha>` in its workflows. It then updates the pin by
hand, and Dependabot (`package-ecosystem: github-actions`) can propose the
workflow bumps. Checksums published alongside the files wouldn't help,
since whoever can move the tag could update them too.

Each package's own `AGENTS.md` adds what's specific to that package: its
structure, slow tests, related packages, and any exceptions to these
standards. When the two disagree, the package's "Overrides" section wins,
then these standards, then the default behavior of any skill Claude is using.
That order lets a package make a deliberate exception without editing the
shared rules, and it keeps general-purpose skills from overriding the
standards.

To set up a package, follow [ADOPTING.md](ADOPTING.md). To use these
standards for your own packages, fork this repo, point each package's hook at
your fork, and adapt the rules to your project.

## Files in this repo

| File | Purpose |
|---|---|
| `standards.md` | The condensed standards loaded into each session |
| `README.md` | The full explanation of each rule (this file) |
| `ADOPTING.md` | Steps to set up a package |
| `hooks/load-standards.sh` | The startup hook, copied once into each package's `dev/hooks/` |
| `hooks/lint-changed.sh` | Stub for the after-edit lint hook, copied once into each package's `dev/hooks/` |
| `shared/lint-changed.sh` | The lint hook itself, downloaded at session start |
| `shared/standards.mk` | The standard `make` targets, downloaded and included by each package's Makefile |
| `shared/claude-settings.json` | Hook registration and permissions shared by every package; `make claude-setup` combines it with the package's own |
| `.github/workflows/sync-stable.yaml` | Shared workflow: keeps `main`/`master` matching the current release, and tags releases |
| `.github/workflows/pr-base-devel.yaml` | Shared workflow: fails PRs aimed at the stable branch |
| `.github/workflows/close-fixed-issues.yaml` | Shared workflow: comments on and closes the issues a PR fixes when it merges into `devel` or a release branch |
| `.github/workflows/freeze-sync.yaml` | Shared workflow: keeps an issue open while `devel` is overdue for a push to Bioconductor, or lacks its commits |
| `templates/dev/claude-settings.json` | Empty starting point for a package's own permission rules and hooks |
| `templates/.worktreeinclude` | Makes Claude Code copy the generated settings into worktrees it creates |
| `templates/Makefile` | A package Makefile: settings, the shared targets, and extra targets |
| `templates/.lintr` | lintr settings: 80 columns, indentation set per package (4 spaces by default) |
| `templates/dev/adr/` | Decision record (ADR) template and index |
| `templates/AGENTS.md`, `templates/CLAUDE.md` | Starting points for package-specific notes |
| `templates/github/workflows/*.yaml` | Short workflows that call the four shared workflows |
| `templates/github/pull_request_template.md` | PR template: base-branch reminder, checklist, ADR link, scientific-correctness and generated-content sections |

## What you need on your machine

- **Claude Code.**
- **The superbrainstorming plugin**, which provides the brainstorming skill
  used to design features (step 1 below). Install it once, from inside
  Claude Code:

  ```
  /plugin marketplace add harrymunro/superbrainstorming
  /plugin install superbrainstorming@superbrainstorming
  ```
- **Two Bioconductor skills**, from Bioconductor's official
  [ai-agent-skills](https://github.com/Bioconductor/ai-agent-skills)
  repository:

  ```bash
  git clone https://github.com/Bioconductor/ai-agent-skills.git ~/src/ai-agent-skills
  mkdir -p ~/.claude/skills
  ln -s ~/src/ai-agent-skills/skills/build-check-bioccheck ~/.claude/skills/
  ln -s ~/src/ai-agent-skills/skills/update-r-news ~/.claude/skills/
  ```

  Run `git pull` in that clone now and then to get updates.
- **Optional: the grill-me skill**, which you start with `/grill-me` to
  have Claude question you about a spec or an issue you wrote, one round
  of numbered questions at a time, until nothing is left assumed. It calls
  a second skill, `grilling`, so link both:

  ```bash
  git clone https://github.com/mattpocock/skills.git ~/src/mattpocock-skills
  ln -s ~/src/mattpocock-skills/skills/productivity/grill-me ~/.claude/skills/
  ln -s ~/src/mattpocock-skills/skills/productivity/grilling ~/.claude/skills/
  ```

  Run `git pull` in that clone now and then. The `mattpocock-skills`
  plugin also installs it, along with about 25
  other skills you may not want.

**Superpowers is optional.** Earlier versions of these standards required
the [Superpowers](https://github.com/obra/superpowers) plugin for the whole
workflow. With current models, its step-by-step implementation plans cost
a lot of context and time without improving the result (see "Write a spec"
below), so the standards now use only its brainstorming part, through
superbrainstorming. You can still use Superpowers if you prefer it, but
install it or superbrainstorming, not both: each has a `brainstorming`
skill and a session-start hook. The standards override its defaults where
they conflict, such as detailed implementation plans.

The standards still make sense if a skill is missing: each step also
describes what to do, so the process can be followed by hand.

## The development process

Every change, whether a bug fix, a new feature, or a dependency update,
goes through the same six steps. The point is to catch mistakes when they
are cheapest to fix, and to keep a person in control of everything that
leaves your machine.

### 1. Evaluate before writing anything

The first step changes no files. For a bug, Claude traces the problem to its
root cause and reports it before proposing a fix; a fix aimed at a symptom
often just moves the bug. It reproduces the bug first, so the fix can be
shown to work. For a feature, the brainstorming skill asks questions one
at a time until the design is clear, and suggests two or three approaches
when there is a real choice. To have your own idea questioned harder, run
`/grill-me`. For a dependency change, such as a new version of an upstream
package, it reads that package's NEWS and lists every place in this
package's code that the change affects. You then decide whether and how to
proceed.

### 2. Write a spec

Claude writes a spec: what will change, why, and how it will be tested. It
covers everything the change touches: code, documentation, example data,
tests, vignettes and articles, the NEWS entry, the version bump, checks,
and, for release bugs, the port to the release branch. A small change gets
a few sentences in the chat. A larger one, or one where it's unclear, gets
a file in `dev/plans/`, committed once the work branch exists. Specs
can't go in `docs/`, because pkgdown generates that folder and overwrites
it; this includes `docs/specs/`, where superbrainstorming saves them by
default.

When the brainstorming skill produced a design, that design is the spec.
Superbrainstorming starts building as soon as you approve its design; the
standards first have Claude create the work branch (step 3).

A spec is not a step-by-step implementation plan. Current models do better
building from a spec than following a script of every edit, and long plans
take time to write and review and fill the context the model needs for the
work itself. (This repo's own change to untrack the Claude settings had
780 lines of design and plan for about 330 lines of change.) Keep the spec
in proportion to the change.

Review the spec before approving it. Correcting a wrong approach in a spec
takes minutes; correcting it after implementation takes hours.

### 3. Execute on a new branch

Work never happens directly on `devel`, a release branch, or a refactor
branch. First, fetch the latest `devel` from the shared GitHub repo, or the
refactor branch if the work is part of an open refactor (see "Large
refactors" under "Branches, releases, and tags"). Starting from current
code avoids merge conflicts later. Then create a branch from it named
`fix/<topic>` or `feature/<topic>`.

Claude builds from the approved spec and stays within it. Problems it
notices elsewhere are logged as issues rather than fixed on the way, which
keeps the diff reviewable.

Code is written test-first. For each piece of behavior, write a testthat
test, confirm it fails, then write the code that makes it pass. A test that
has never failed may not be testing anything. The failure has to be the
right one: the assertion fails because the behavior is wrong, not because
the function doesn't exist yet. A test that fails with "could not find
function" says nothing about whether its assertions work.

Claude never weakens, skips, or deletes a test to make it pass. If a test
looks wrong, it says so and asks. A test changed to match the code no
longer checks anything.

Claude commits locally as it goes, in small commits whose messages say what
changed and why. Local commits are checkpoints: they make it easy to see how
the change was built, and to back out one step without losing the rest.
Nothing leaves your machine yet.

### 4. Review

A fresh subagent, which hasn't seen the work being done, is given the
spec and checks the diff against it. Then Claude runs `/code-review` on the whole branch and
fixes what it finds before showing it to you. Where a finding doesn't
apply, it says why. The two reviews catch different things: the first
checks that the spec was carried out, and nothing more, and `/code-review`
looks for bugs and risks in the diff itself, including in files the spec
didn't mention. A reviewer with a fresh context is more likely to question
the work than the session that wrote it.

### 5. Hand off to the developer

Claude stops before pushing anything. It summarizes the change, lists
anything it couldn't verify, and shows the branch's commits and full diff,
measured from `devel` or, for refactor work, from the shared repo's
refactor branch as last fetched (`<remote>/refactor/<topic>`).
It also says whether the change alters results: numbers, model output, or
what a plot shows. You review the whole branch and either approve it or ask
for changes, which become new or amended local commits.

This is the most important rule in the process. Agents can produce a lot of
plausible-looking code quickly. The hand-off guarantees that a person has
read every change before anyone else sees it.

Reading the code isn't the same as checking the science. Tests confirm that
code does what its author expected, not that the expectation was right. When
a change alters results, a person who knows the method checks that the new
output is scientifically correct, and says who checked and how in the PR.

### 6. Push and open a pull request

Only after your approval does the branch get pushed, followed by a PR
against `devel`, or against the refactor branch for a piece of a refactor.
Note that GitHub suggests the default branch (`main` or `master`) as the
base, so change it to `devel` or the refactor branch; a check fails any PR
aimed at the stable branch. The PR template asks what changed, why, and how
it was tested, and has a checklist, a link to any ADR, and a note of which
parts an AI agent wrote, so reviewers know where to look hardest. Its
"Scientific correctness" section is for a person only; Claude never fills
it in.

GitHub Actions then runs R CMD check and the linter on the PR. If something
fails, fix it on the same branch and push again. The PR updates
automatically, so there's no need to open a new one. A PR is merged only when
CI passes and a person approves it on GitHub. Merging on GitHub keeps a
record of every change and its review. Pushed history is never rewritten,
because others may already have pulled it.

## Remotes

New contributors usually work from a fork:

1. Fork the package on GitHub to your own account.
2. Clone your fork. That clone's `origin` remote is your fork.
3. Add the shared repo as a second remote, named after the GitHub
   organization or owner:
   `git remote add <org> https://github.com/<org>/<package>.git`
4. Maintainers also add Bioconductor:
   `git remote add bioc git@git.bioconductor.org:packages/<package>.git`

People name remotes differently, and many use `upstream` for the shared repo.
So Claude is told to identify each remote by its URL (from `git remote -v`)
rather than trusting its name. That prevents mistakes like syncing from, or
pushing to, the wrong place.

Only maintainers push to Bioconductor. Every push there triggers an official
build, so Claude never does it.

## Branches, releases, and tags

Each package's GitHub repo has three kinds of permanent branches, plus a
temporary one for large refactors:

| Branch | Contains | Updated by |
|---|---|---|
| `devel` | The development version. All work lands here by PR, directly or through a refactor branch. | Merged PRs; mirrors Bioconductor devel |
| `RELEASE_X_Y` | A Bioconductor release, e.g. `RELEASE_3_23` | Bioconductor at release time; approved release fixes |
| `main` or `master` | A copy of the current release | A GitHub Action, never by hand |
| `refactor/<topic>` | A large refactor in progress, until it merges into `devel` | Merged PRs for each piece of the refactor |

The stable branch (`main` or `master`) is the GitHub default. That way,
visitors see the released version of the package on its GitHub page, and
`remotes::install_github("<org>/<package>")` installs the same version as
`BiocManager::install("<package>")`. To try the development version from
GitHub, install from `devel` explicitly, e.g.
`remotes::install_github("<org>/<package>@devel")`, which may require
R-devel.

**How the stable branch stays current.** The `sync-stable.yaml` Action
reads the current release from Bioconductor's `config.yaml`, then makes the
stable branch identical to that `RELEASE_X_Y` branch. It runs on every push
to a release branch, once a day, and on demand. It updates the branch with an
ordinary commit rather than a force-push, so the branch keeps its history and
can be protected against force-pushes and deletion. If someone commits to
it by hand, the next run undoes the change. That's why nobody should.

**Pull requests.** Because the stable branch is the default, GitHub suggests
it as the base for new PRs. The `pr-base-devel.yaml` check fails any PR aimed
at it, with instructions to switch the base to `devel`.

**Issues.** GitHub closes an issue named by "Fixes #N" in a PR only when
the PR merges into the default branch. Here that's the stable branch, which
only the sync Action updates, so fixed issues would stay open until someone
closed them by hand. Instead, the `close-fixed-issues.yaml` Action runs
when a PR merges into `devel` or a release branch. For each issue the PR's
description names with a closing keyword (`fixes`, `closes`, or `resolves`,
in any form, followed by `#N`), it adds a comment and closes the issue. A
merge into `devel` says which devel version has the fix, that it reaches
the release at the next Bioconductor release, and how to install the
devel version from GitHub. A merge into a release branch says the fix is
in the release version and reaches `BiocManager::install()` once it's
pushed to Bioconductor and built. Only `#N` references to the same repo
count, and HTML comments in the description are ignored. PRs from forks
are handled too: the Action runs with `pull_request_target`, which gives it
a token that can write issues, and it is safe because it never checks out
or runs the PR's code. GitHub reads a `pull_request_target` workflow from
the default branch, so the caller takes effect, and later changes to it
apply, only once the sync copies it from the release branch. PRs into a
refactor branch don't close issues; the final PR into `devel` lists them
all.

**Large refactors.** Some refactors are too big for one PR, but merging
them into `devel` piece by piece would leave it half-converted. Bioconductor
builds `devel` every night, so `devel` has to stay releasable. For these, a
`refactor/<topic>` branch serves as a temporary base:

1. Propose the refactor in an issue and write its ADR, naming the
   `refactor/<topic>` branch. The ADR merges into `devel` by an ordinary
   PR, so the decision is on record even if the refactor is dropped.
2. A maintainer creates `refactor/<topic>` from current `devel` and pushes
   it to the shared repo. Claude never creates, pushes, or commits directly
   to a refactor branch.
3. Each piece is an ordinary `fix/<topic>` or `feature/<topic>` branch made
   from the refactor branch, with its PR based on the refactor branch. All
   six steps of the development process apply, and so does the full PR
   checklist, version bump included. (The pieces can't be named
   `refactor/<topic>/<part>`: git can't have a branch and a folder of
   branches with the same name.)
4. `devel` is not merged into the refactor branch while it's open. That
   keeps the process simple, so keep other changes to `devel` to a minimum
   until the refactor lands. The one exception is the final PR's conflicts,
   below.
5. When the refactor is complete, tested, and documented, review the whole
   branch: a fresh subagent checks the full diff against the ADR, then
   `/code-review`, `make check-full`, and `make bioccheck`. Then open one PR
   from the refactor branch into `devel`, with `Fixes #N` for every issue
   the pieces fixed, since PRs into the refactor branch don't close issues
   (pieces say "Part of #N" instead). If it conflicts, a maintainer
   (never Claude) resolves it, in GitHub's conflict editor or by merging
   `devel` into the refactor branch locally; either way, that merge lands on
   the refactor branch. If both branches bumped the version, DESCRIPTION
   gets one past the higher of the two. A person approves the PR on GitHub,
   and it's merged with a merge commit, never squashed or rebased, so the
   reviewed pieces stay in `devel`'s history and `git bisect` can still find
   which one broke something.
6. A maintainer then deletes the refactor branch. If a refactor is
   abandoned, the maintainer deletes the branch, and a new ADR supersedes
   the old one.

To get CI on the pieces, the package's check workflow has to run on PRs to
`refactor/**` as well as `devel` (see ADOPTING.md).

**Tags and GitHub Releases.** Bioconductor doesn't use git tags; it goes by
the version in DESCRIPTION. On GitHub, the same Action tags each version
that appears on the current release branch, e.g. `v1.22.0` at release and
`v1.22.1` after a release fix, and publishes a GitHub Release whose notes
are the NEWS.md section for that version. It looks in the release branch's
NEWS.md first and then in `devel`'s, because a release branch cut before
NEWS was updated can lack the section; if neither has one, the notes just
name the version. Devel versions aren't tagged: every change bumps the
version, and those versions never reach users. Connecting the repo to
Zenodo gives each GitHub Release a citable DOI.

**Keeping GitHub and Bioconductor in sync.** Development happens on GitHub,
and a maintainer pushes `devel` to Bioconductor when a version-bumped change
is ready. Bioconductor's core team also commits to your package, most
visibly the version bumps at each release, so merge `bioc/devel` into
`devel` before each push. Merge it with a merge commit: a squash or rebase
drops Bioconductor's commits from the history, and it then refuses the push.

Bioconductor cuts each release from its own copy of `devel`, so work not
pushed there before the freeze misses the release. celda's Bioc 3.24
release missed 96 commits this way. Each Monday the `freeze-sync.yaml`
Action compares the two copies and keeps one issue open, with the steps to
fix it, while any of these is true:

- GitHub lacks commits that Bioconductor has, or its version is lower;
- a change to the package has waited more than two weeks to be pushed;
- the freeze is three weeks away or less and any change isn't pushed yet.

It comments when the freeze is three weeks and then one week away, and
closes the issue once nothing is overdue. It never pushes. The freeze date
comes from [Bioconductor's schedule
page](https://bioconductor.org/developers/release-schedule/), which usually
appears one to two months ahead. If the page can't be read, the run fails so
someone looks, and the other two checks still work.

**Release day,** twice a year. Using a package at 1.23.z as an example:

1. Bioconductor creates `RELEASE_3_24` on git.bioconductor.org with the
   package at 1.24.0, and bumps devel to 1.25.0.
2. Fetch from `bioc`, merge `bioc/devel` into `devel`, and push `devel` to
   GitHub.
3. Create `RELEASE_3_24` from `bioc/RELEASE_3_24` and push it to GitHub.
4. The Action updates the stable branch and tags `v1.24.0` once Bioconductor
   updates `config.yaml` to the new release, which can lag release day by a
   little. The daily run catches it; you can also start it by hand from the
   Actions tab.

## Commands

All building, testing, and checking goes through the package's Makefile:

| Target | What it does | When |
|---|---|---|
| `make test-one FILTER=<pattern>` | Runs matching test files | While developing |
| `make test` | Runs the full test suite | Before hand-off |
| `make coverage` | Prints test coverage, overall and per file | Before hand-off |
| `make check` | Quick R CMD check | Any time |
| `make check-full` | Full check: rebuilds vignettes, runs `\donttest` examples, requires all Suggests | Before a PR |
| `make bioccheck` | Runs BiocCheck and prints the tarball size | Before a PR |
| `make docs` | Regenerates `man/*.Rd` and `NAMESPACE` from roxygen | After editing roxygen comments |
| `make lint` | Runs lintr | Any time |
| `make site-check` | Checks the pkgdown reference index lists every export, without building the site | After adding an export |
| `make article FILTER=<name>` | Renders one vignette or pkgdown article into a temporary folder, leaving `docs/` alone | After editing an article |
| `make knit-article FILTER=<name>` | Knits a precomputed article (`vignettes/articles/<name>.Rmd.orig`) into `<name>.Rmd` and its figures, running this checkout's code from a temporary install | After editing a precomputed article, and before each release freeze |
| `make site` | Builds the whole pkgdown site into `docs/`, without the agent instruction files; people only | When a package that commits `docs/` needs its site rebuilt |
| `make claude-setup` | Writes `.claude/settings.json`; people only | Once per clone, and after the settings change |

Using the same commands everywhere means everyone runs checks the same way,
and Claude Code's permission settings can allow exactly these commands
without asking every time. If a needed target doesn't exist, Claude asks
rather than improvising, and it uses these targets even when a skill
suggests raw `R CMD` commands.

The recipes for these targets live in `shared/standards.mk` in this repo.
Each package's Makefile includes a cached copy, downloading it the first
time `make` runs, and the startup hook refreshes it at every session;
`make standards-update` refreshes it by hand. A package changes a shared
target through settings set above the include, such as
`FORCE_SUGGESTS = FALSE` for a package whose Suggests can't all be
installed, rather than by copying the recipe.

A package can add its own targets, such as `build` or `clean` for a package
with compiled code, or `app` to launch a Shiny app. List them in the
package's AGENTS.md, along with whether Claude may run each one without
asking. Claude asks before running any extra target that isn't marked safe
there, and anything that deletes files should stay a target for people
only. Add safe extra targets to the allow list in `dev/claude-settings.json` so
Claude isn't prompted for them, and add people-only targets to its deny
list (for example `Bash(make clean)`), so the rule is enforced rather than
only written down. Also list them in `PEOPLE_ONLY` in the package Makefile,
which makes them refuse to run when `CLAUDECODE` is set, as it is in
Claude Code's shell. Both are courtesy guards, not security boundaries:
deny rules match command prefixes, and unsetting `CLAUDECODE` gets past the
Makefile check. What stops Claude is the permission prompt for any
command that isn't allow-listed, and the standards' rule against working
around a guard.

`make test-one` is allow-listed with any arguments, since the filter
changes every time. Permission rules can't constrain arguments reliably, so
the package's Makefile checks them itself, before anything else runs:
`FILTER` may contain only letters, digits, `.`, `_` and `-` (checked before
make expands it), no other variable may be set on the command line, and
`test-one` must be the only target. The shared recipe also passes `FILTER`
to R through the environment rather than pasting it into R code. A deny
rule, `Bash(make * -*)`, blocks make's own flags such as `-f`, which would
read a different makefile.

The same reasoning applies to git. Rather than allowing `git branch` or
`git switch` with any arguments and then denying dangerous flags, which git
lets you bundle (`-qD`) or abbreviate (`--dele`), the allow list names only
safe forms: listing branches, creating one with `git switch -c` or
`git checkout -b`, fetching named remotes, adding, and committing. Anything
else, such as switching to an existing branch, asks first. A few deny rules
cover the allowed commands' dangerous arguments: extra flags after
`switch -c` or `checkout -b`, and `--output`, which makes `git diff` or
`git log` write a file. `git fetch` is allowed only in exact forms
(`git fetch`, `git fetch --all`, `git fetch <remote>`), since a fetch
refspec such as `+devel:main` overwrites a local branch; add a line to
`dev/claude-settings.json` for each remote the package uses, such as
`Bash(git fetch campbio)`. Leaving a command off the allow list only
makes it prompt in manual mode; in auto
mode the classifier may still approve it. So forced fetches are also
denied outright: a `+` refspec, and fetch's `-f`/`--force` flags.

**Checkpoints that hold in auto mode.** In auto mode a classifier approves
commands instead of asking you, so leaving a command out of the allow list
isn't enough to guarantee a prompt. Ask rules always prompt, even in auto
mode, so the shared settings list `git push`, `gh pr create`, and deleting a
branch as ask rules. That keeps the hand-off checkpoint: nothing leaves your
machine, and no branch disappears, without your approval. `make knit-article`
is an ask rule too, because it runs whatever code the article holds,
usually downloads a lot of data, and rewrites tracked files. If your own
`~/.claude/settings.json` allows `git push`, change it to an ask rule too.
Note that a rule ending in `:*` is read as a plain prefix, so a `*` earlier
in such a rule is taken literally; write wildcard rules with a trailing `*`
instead.

The two check levels reflect a common practice of checking in two rounds.
The quick check catches most problems fast. The full check also rebuilds
vignettes and runs examples wrapped in `\donttest{}`, which nothing else
exercises. `make check` and `make check-full` fail on any ERROR or WARNING.
`make bioccheck` fails on BiocCheck ERRORs only, so read its WARNINGs too.
The full check requires every package in Suggests to be installed, rather
than quietly skipping the tests and examples that need a missing one.
Bioconductor's builders install all Suggests, so this matches what they'll
see.

With the Bioconductor skills installed, **build-check-bioccheck** helps
interpret check output, sorting real problems from environment issues and
known false positives. **update-r-news** drafts NEWS entries from the
branch's commits.

## Writing code for novice users

Many people who use Bioconductor packages are new to R, and they learn by
copying code from package examples, vignettes, and tutorials. That code has
to run exactly as pasted, and it has to be easy to follow:

- One operation per line, with descriptively named intermediate objects and
  a short comment explaining each step. A novice can run it a line at a time
  and see what each step produces.
- Rely on default arguments, and set only the ones being demonstrated.
- Load packages with `library()` and call functions plainly, without `pkg::`
  prefixes, the way users will write their own scripts.
- Avoid long pipe chains, nested calls, `lapply`/`do.call`, closures, and
  small helper functions. They're compact but hard for beginners to read or
  change.
- Use bundled or simulated data, and call `set.seed()` before anything
  random so everyone gets the same results.
- Hide unavoidable setup in non-echoed chunks (`echo = FALSE`) or package
  functions, so readers see only what matters.
- Keep vignettes short and fast with small data. They're rebuilt on every
  Bioconductor build, which has time limits. End them with `sessionInfo()`
  for reproducibility. Full workflows on real data belong in pkgdown articles
  (`vignettes/articles/`).

  If an article is too slow or needs too much data to render in CI,
  precompute it: write `<name>.Rmd.orig`, knit it locally with
  `make knit-article FILTER=<name>`, and commit the source, the knitted
  `<name>.Rmd`, and its `<name>-figures/` folder. CI and pkgdown then
  render the results without running the code. State the package version in
  the article, so readers know what produced it. The target installs your
  checkout into a temporary library and runs the article against that, so
  the results can't come from an older installed copy, and your own library
  isn't changed. A package with compiled code is recompiled on every knit.
  It stops at the first chunk that fails, unless the chunk sets
  `error=TRUE`, so an error can't end up in the article unnoticed.
- Use `\donttest{}` rather than `\dontrun{}` for slow examples.
  `\donttest{}` examples still get run by the full check.
- When a change affects behavior, update the vignettes and articles that use
  it. Articles often catch problems the tests miss.

This applies only to code users read. Internal package code can use normal
R idioms.

## Package code conventions

- **Naming:** follow the package's existing conventions. Bioconductor
  packages often use camelCase, but some use snake_case. Consistency within
  a package matters more than any one style.
- **Files:** keep related functions together, with accessors and utilities
  in their own files, so others can find code quickly.
- **Small functions:** break long functions into small internal helpers, and
  never copy logic into a second place, because duplicated code drifts
  apart when one copy is fixed. Where a package prefixes internal helpers
  with `.`, do the same; it separates internal functions from exported ones
  at a glance.
- **Namespaces:** call other packages' functions as `pkg::fun()` or import
  them with `@importFrom`, so the right function is used even if another
  package has one with the same name.
- **Input checks:** check inputs at the start of exported functions, with
  error messages that name the argument and the problem.
- **Logical values:** use `TRUE` and `FALSE`, never `T` or `F`, which are
  ordinary variables that can be overwritten. Test flags with
  `if (isTRUE(flag))`. `if (1)` runs, while `if (isTRUE(1))` doesn't.
- **Accessors:** never read S4 slots with `@` outside class definitions.
  Slot layouts can change between releases, while accessor functions stay
  stable. Reuse Bioconductor classes such as SingleCellExperiment rather
  than inventing new containers, so the package works with the rest of
  Bioconductor.
- **Style:** follow BiocCheck and each repo's lintr settings: lines of at
  most 80 characters, indentation as the package's `.lintr` sets,
  `vapply` over `sapply`,
  `seq_len()` over `1:n`, and `message()` or `warning()` rather than
  `print()` or `cat()`. Run styler on new files only. Restyling existing
  code in a functional change buries the real change in the diff, so lint
  cleanup gets its own PR.
- **lintr settings:** each package has a `.lintr` file, which `make lint`
  and the after-edit lint hook both read. `templates/.lintr` sets 80
  columns, accepts camelCase or snake_case names, and turns off a few
  linters that are noisy in Bioconductor code. A package that uses only one
  naming style can narrow `object_name_linter` to it.
- **Indentation:** Bioconductor recommends 4 spaces, and BiocCheck raises a
  NOTE (not an error) for other indentation. Many existing packages use 2,
  so the indentation setting in `.lintr` matches the package's existing
  code: the template's 4 spaces for new packages, `indent = 2L` for a
  package written with 2. A lintr setting that fights the existing code
  makes every edit report hundreds of lints and pushes new code out of step
  with the lines around it. Converting a package from 2 to 4 spaces is the
  maintainer's call, done in its own PR, and in a 2-space package the
  BiocCheck indentation NOTE is expected.

## Documentation and data

- **Function docs:** every exported function has a roxygen title,
  description, `@param` for each argument (with its default), `@return`, and
  examples that run. Only functions users should call get `@export`.
- **Generated files:** the `.Rd` files in `man/`, `NAMESPACE`, Rcpp and
  Stan generated code, and the pkgdown site in `docs/` are all generated.
  Hand edits get overwritten, so edit the source and regenerate
  (`make docs`). Other files under `man/` are hand-written and fine to
  edit, such as example scripts pulled in with `@example man/examples/...`
  and README images in `man/figures/`.
- **Example data:** each dataset in `data/` has a script in `data-raw/` that
  recreates it with a fixed seed, so the data can be rebuilt or changed
  later. Datasets are documented in `R/data.R` with `@format`, plus
  `@source` if the data came from elsewhere.
- **NEWS:** add a NEWS.md entry with every user-facing change as you make
  it, rather than reconstructing the list at release time.
- **pkgdown:** new exports go in the `_pkgdown.yml` reference index; check
  with `make site-check`. Preview single pages locally.
  Render edited articles with `make article FILTER=<name>`, since R CMD
  check doesn't run them. It renders into a temporary folder, so a
  committed `docs/` isn't changed.
- **Full site builds** are for people or CI, never Claude. A build rewrites
  every page in `docs/`, often hundreds of generated files. In a fix PR
  that buries the real change, and nobody can review it properly. It also
  runs every article, which can take a long time and download a lot of
  data. Ideally, CI builds and deploys the site from a workflow, and
  `docs/` isn't committed. In a package that does commit `docs/` and has no
  such workflow, no CI rebuilds the site, so a maintainer runs `make site`
  and commits `docs/` on its own, separate from other changes.
- **Agent files and the site:** pkgdown turns every `.md` file at the
  package root and in `.github/` into a page, apart from a few names it
  knows, and has no setting to exclude others
  ([r-lib/pkgdown#3040](https://github.com/r-lib/pkgdown/issues/3040)).
  `.Rbuildignore` doesn't affect this. So `make site` moves `AGENTS.md`,
  `CLAUDE.md`, and `GEMINI.md` to a temporary folder during the build and
  puts them back afterwards, even if the build fails. A workflow that
  builds the site deletes them from its own checkout first (see
  ADOPTING.md). If pkgdown adds a setting, both steps can go. The PR
  template needs no such step as long as its file name is lowercase, which
  pkgdown skips.

## Testing

- Every bug fix starts with a test that reproduces the bug and fails. It
  keeps the bug from coming back.
- New functions get tests for correct results and for their error handling,
  checking that bad input gives the expected error message.
- The whole test suite must pass, not just tests near your change. Changes
  in one place often break code elsewhere.
- Keep test data tiny so the suite stays fast, and don't let test coverage
  go down. `make coverage` prints the overall and per-file percentages, so
  compare its output before and after a change.
- Tests that need optional software, such as Python packages used through
  reticulate, must skip cleanly when it isn't installed.

## Shiny apps

Claude may change a Shiny app in `inst/shiny` like any other package code,
through the same six steps. Many apps have little or no test coverage, so
every change to one needs a test, or a note in the hand-off saying why it
has none, which tells the reviewer to try it by hand. A package that wants
its app left alone says so in the "Overrides" section of its AGENTS.md.

The app contains no analysis logic. Its server code only connects inputs to
exported, tested package functions, and any new feature is written as a
package function first. R CMD check doesn't look inside `inst/`, so logic
kept in the app would go untested. Test the app's reactive logic with
`shiny::testServer()`, and check UI changes by running the app and taking a
screenshot. Give the package an `app` target that launches the app (for example
`Rscript -e 'shiny::runApp(system.file("shiny", package = "<pkg>"))'`), and
list it in AGENTS.md, so Claude has a sanctioned way to start it.

## Bioconductor versions and release fixes

**Version numbers** are x.y.z. The middle number is odd in devel and even in
release: a package at 1.23.z in devel is at 1.22.z in release. Bump the
last number by 1 for every change that goes to Bioconductor, because the
build system ignores changes without a version bump. Never change the first
two numbers yourself. Bioconductor does that at each release, in April and
October. The one exception is setting the middle number to 99 in devel,
when the maintainer decides on a major version bump.

**R versions:** Bioconductor devel is paired with a specific R version, and
the pairing changes during the year. The authoritative source is
<https://bioconductor.org/config.yaml>. Claude checks it and says so if your
local R doesn't match, since a mismatch produces misleading check results.

**Deprecation** takes two release cycles, so users have time to adapt. A
function first gives a warning (`.Deprecated()`), becomes an error in the
next release (`.Defunct()`), and is removed after that.

**Fixing bugs in a release:** most fixes go only to devel and reach users at
the next release. The release branch gets fixes only for serious problems:
wrong results, crashes in common workflows, or installation failures.
Claude recommends one or the other during evaluation, and the developer
decides. A release fix is made on its own branch from `RELEASE_X_Y`, by
cherry-picking only the fix, with its own version bump, and it goes through
the same hand-off. `devel` is never merged into a release branch, since
that would ship unfinished features to release users.

## Checks and releases

Any ERROR or WARNING from R CMD check or BiocCheck blocks a change. Each NOTE
is sorted into one of three kinds: a real defect, a problem with the local
environment, or a known false positive. For example, NOTEs about `.git`
folder size or the number of dependencies are usually fine. Real problems
are recorded as GitHub issues rather than fixed silently, and fixed in
focused PRs, so each fix is easy to review.

**Fixing several issues in one PR.** Most PRs fix one issue. An audit can
file dozens at once, though, and a PR for each would mean dozens of rounds
of spec approval, CI, and review, with the same lines conflicting again and
again. Group issues into one PR when they:

- share a root cause or a fix, such as one helper that fixes the same bug
  at several call sites;
- touch the same functions or file, so separate PRs would conflict;
- depend on each other, so the later fixes can't be tested alone;
- are the same mechanical change, such as replacing a deprecated function
  everywhere.

Keep them in separate PRs when:

- some change results (counts, estimates, p-values, plots) and others
  don't. The person filling in "Scientific correctness" then reviews only
  the ones that do, and reverting one doesn't undo unrelated fixes;
- a fix needs an ADR, which always goes in its own PR;
- the PR would mix bug fixes with refactoring or restyling;
- the diff gets too big to review in one sitting: roughly 500 changed lines
  of non-test code, or 10 issues.

A grouped PR has one spec, which lists every issue and how each is tested.
Each issue gets its own commit, naming the issue, so it can be reverted or
bisected alone, and its own regression test, which fails on its assertion
before the fix. (A mechanical change that doesn't alter behavior has
nothing new to test; the existing suite covers it.) The PR says `Fixes #N`
for every issue, so they all get closed, and NEWS.md has an entry for each
user-facing fix.

When an audit produces many issues, plan the groups first, in a tracking
issue that lists the planned PRs and their order, and have the developer
approve the grouping before work starts.

Bioconductor's nightly build report is the final word on whether a package
builds. GitHub Actions only gives an early warning.

Each package has its own release checklist in `dev/RELEASE.md`. Every
release also includes the following:

- Syncing with Bioconductor's devel branch before the freeze, so that the
  issue from the `freeze-sync.yaml` Action, if there is one, closes.
- Clean `make check-full` and `make bioccheck` runs.
- A source tarball under 10 MB, with no single file over 5 MB. BiocCheck
  enforces both, and `make bioccheck` prints the tarball's size.
- A complete NEWS.md.
- Advancing deprecations to the next stage.
- A `/security-review` of the release changes.

## Scope and safety

- **Keep changes focused.** Problems noticed along the way become issues
  rather than detours.
- **Structural changes** need a written decision record (ADR) in `dev/adr/`,
  proposed through an issue and approved first. These include splitting
  files, adding or removing dependencies, and redesigning classes. They
  affect everyone working on the package. `templates/dev/adr/` has an ADR
  template and a README explaining when one is needed. If the package uses
  renv, update its lockfile when dependencies change.
- **Guardrails:** Claude doesn't edit its own guardrails: the Claude
  settings and `dev/claude-settings.json`, the Makefile, the hooks,
  `.lintr`, the downloaded copies in `~/.cache/r-bioc-dev-standards/`, or
  these standards, and it doesn't run `make claude-setup`. It proposes
  changes instead, so rules can't be loosened by the agent they constrain.
  Nor does it work around a guard, for example by unsetting `CLAUDECODE`
  or wrapping a command in `bash -c` to avoid a permission rule.
- **Destructive commands:** Claude never deletes files or branches, runs
  `git clean`, or force-pushes. Anything destructive is done by a person.
- **Secrets:** never commit tokens, passwords, or paths specific to your
  computer.
- **Related packages:** when packages you maintain depend on each other or
  share code, list them in each package's AGENTS.md, on both sides and
  describing the relationship the same way. A change that could affect a
  related package is then flagged in the spec.
- **Maintainer docs**, such as release checklists, roadmaps, ADRs, and plans,
  live in `dev/`, which is excluded from the package build.

## Changing these standards

1. Open a PR in this repo. A rule change updates both `standards.md` and
   this README.
2. Try the change before merging by starting a session in any package that
   uses the standards, pointed at your branch. The hooks and `make` both
   read the same setting:
   `R_BIOC_STANDARDS_REF=<branch> claude`
3. Merge the PR. Nothing reaches packages yet.
4. Publish it by moving the `v1` tag to the merge commit:
   `git tag -f v1 <commit>` then `git push -f origin refs/tags/v1`.
   Only a repository admin can do this (the `v-tags` ruleset blocks
   everyone else), and only to a commit on `main`, which has been through
   a PR.
   Every package picks up the change at its next session start. GitHub's
   file cache can delay this by a few minutes.
5. A change that would break existing packages, such as renaming a make
   target they rely on or requiring a new input to a shared workflow, goes
   out as `v2` instead. Each package then moves to `v2` when it's ready.
6. Bump the version in `standards.md`'s title for meaningful changes.

A fork of this repo sets `R_BIOC_STANDARDS_BASE` (in the package Makefile
and the hook, or in the environment) to its own raw-file URL, and points
the package workflows' `uses:` lines at the fork.

Keep `standards.md` short. Explanations belong here, and rules for a single
package belong in that package's `AGENTS.md`.

## Sources

- [superbrainstorming](https://github.com/harrymunro/superbrainstorming):
  the brainstorming skill from Superpowers, without the rest of the workflow
- [mattpocock/skills](https://github.com/mattpocock/skills): source of the
  optional grill-me skill
- [Superpowers](https://github.com/obra/superpowers): the full workflow
  plugin the standards used before v1.1; optional
- ["Opus 5.5 - is the Superpowers skill still needed?"](https://www.reddit.com/r/ClaudeAI/comments/1wt84ix/opus_55_is_the_superpowers_skill_still_needed/)
  (r/ClaudeAI): the discussion behind the v1.1 workflow changes
- [Bioconductor ai-agent-skills](https://github.com/Bioconductor/ai-agent-skills):
  official Bioconductor skills
- [Bioconductor developer guide](https://contributions.bioconductor.org/):
  versioning, branches, and package guidelines
- [Adding code to an R package](https://www.camplab.net/adding-code-to-an-r-package/):
  a tutorial for new R package developers, with the
  [DevelExample](https://github.com/campbio/DevelExample) practice package
