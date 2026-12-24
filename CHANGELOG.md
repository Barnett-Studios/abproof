# Changelog

All notable changes to `abproof` are recorded here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versioning is
[SemVer](https://semver.org/), read under cargo's 0.x rule where the **minor** is the
breaking position (`0.2` and `0.3` are incompatible ranges).

This file starts at 0.4.0. Earlier releases are recoverable from the git history
(`git log --oneline --grep '^release:'`) and are not back-filled here rather than
reconstructed from memory.

It briefly started at 0.3.0, with the entries below sitting under a `## [0.3.0] —
unreleased` heading while 0.3.0 was on crates.io — so four entries, two of them breaking,
described behaviour the published artifact does not have, and the `— unreleased` marker
shipped inside the `v0.3.0` tag. They were always unreleased work, and under cargo's 0.x
rule stated above a breaking change is the minor position, so they belong to 0.4.0 (#23).
0.3.0 itself has no section here, which is the same policy as every release before it.

## [0.5.0] — 2026-12-24

### Changed — BREAKING

- `abproof --version` (and `-V`) as the first argument prints `abproof <version>` and exits `0`.
  Under 0.4.x, `--version` exited `64`.

## [0.4.3] — 2026-12-23

### Added

- Each release archive comes with a keyless cosign signature bundle
  (`<archive>.sigstore.json`), and each release with a `SHA256SUMS` over all archives.

### Security

- Released binaries and images are built with `serde_json` 1.0.157, which clears
  RUSTSEC-2026-0649, RUSTSEC-2026-0650 and RUSTSEC-2026-0659. No API change.

## [0.4.2] — 2026-10-24

### Security

- Replace the unmaintained `serde_yaml` (pulled `unsafe-libyaml`, RUSTSEC-2024-0449) with its
  maintained fork `serde_norway` (#42). No API change.

## [0.4.1] — 2026-10-03

### Fixed

- The README's docker install line mounts the corpus and sets `ABPROOF_CORPUS`; it previously
  always exited 1. An empty battery glob now says why when the corpus root is missing — whether
  `ABPROOF_CORPUS` is unset or set to a path that does not exist (#26). No API change.

## [0.4.0] — 2026-10-03

### Fixed

- `abproof --help` (and `-h`) prints usage and exits `0` again. The unrecognised-subcommand
  change below caught it, and `brew test abproof` runs exactly that — the Homebrew formula
  this repo generates asserts `abproof --help` succeeds, so the tap's test would have failed
  on the next release. `--version` deliberately still exits `64`: it is a real query this
  binary does not answer, and saying so is not the same as refusing a request for help. (#23)

### Changed — BREAKING

- **`--dry-run` exits `1` on a battery containing a node a run would refuse, where it
  previously exited `0` with a projection.** The pre-flight already loads every node to count
  `loop_runs`; it now applies the same `node.id` and `meta.files` rules `driver` and `worktree`
  apply, so a curation defect surfaces before anything is spent instead of when a paid run
  reaches the offending node. Listed as breaking on the same reasoning as the subcommand change
  below: a wrapper that dry-runs and reads `$?` sees `1` where it saw `0`. The predicates are
  shared, not copied, so a node refused at load and one refused at run cannot disagree. (#25)

- **An unrecognised subcommand exits `64` (usage) instead of `0`, and prints its diagnostic
  to stderr instead of stdout.** `0` is this tool's PASS code, so `abproof "$CMD" m.yaml
  --confirm && echo passed` printed `passed` whenever `$CMD` was stale, renamed, or
  misspelt — having measured nothing. A bare `abproof` with no arguments still prints usage
  on stdout and exits `0`; that one cannot be read as a verdict. `run-json` is untouched —
  ADR-0052 deliberately carries the decision in the envelope. (#21)

- **An underpowered battery reports `UNDERPOWERED` and exits `4`, where it previously
  exited `0`/PASS.** The exact two-sided sign-flip test has a hard floor of `2/2ⁿ` on `n`
  discordant pairs, so α = 0.05 is unreachable at `n ≤ 5`. A run under that threshold could
  not have failed its gate at any effect size, and reporting it as a pass says "we looked
  and found no regression" when it means "we could not have found one".

  **Consumers must handle exit `4`.** Anything treating non-zero as "regression" will now
  read an inconclusive run as a failing one. The guard is direction-blind on purpose: a
  battery with no power did not establish the absence of a regression just because its
  point estimate improved.

- `MetricRow.verdict` serialises as `"PASS" | "FAIL" | "UNDERPOWERED" | null` instead of a
  boolean. Consumers deserialising it as `Option<bool>` will fail.
- `WilcoxonResult` gains `min_attainable_p`; `score::gate` gains an `n_nonzero` parameter.
  Both break external callers at compile time.

- **`run-json` exits `0` on every error class, where it previously exited `1`** — including
  a merely malformed manifest inside a well-formed request. The exit code was never the
  contract: the decision (and any abort or setup fault) is carried entirely in the envelope's
  `status`, matching both the README and the dispatch-site comment, which already agreed with
  each other and not with the code. A panic inside `run_json` is now caught too, converted to
  the same error envelope rather than unwinding out with exit `101`.

  **`run-json` now requires `confirm: true` to execute** — the CLI's three states
  (`--dry-run` / `--confirm` / neither, where neither spends nothing) had only two on this
  surface, and `run-json` defaulted to the *executing* one: a request that simply omitted
  `dry_run` reached the execute branch with no opt-in at all. Omitting `confirm` now projects,
  exactly like `dry_run: true`. **Any caller that previously omitted both fields and supplied
  `baseline_json` to execute must now also set `confirm: true`**, or it will silently get a
  projection instead of a run. (#27)

- **`CorpusNode::seed` and `worktree::MaterializeSpec::files` change element type**, from
  `Vec<(String, String)>` to `Vec<worktree::SeedFile>` (`{path, content: Vec<u8>, executable:
  bool}`). 47 of 250 real corpus nodes — every Exercism java node, which ships a Gradle
  wrapper jar — could not be loaded at all: the old `String`-typed seed could not represent a
  binary asset, and `read_to_string` hard-failed on one. Seed content is bytes end to end now,
  and a seed file's executable bit (`gradlew` is `0755` in the corpus) survives materialization,
  where `fs::write` previously left every file at the umask default. Breaks any external caller
  matching on the old tuple shape at compile time. (#32)

### Added

- `score::GateOutcome`, `score::EXIT_UNDERPOWERED`, `stats::min_attainable_p`.
- Every result reports its discordant-pair count and power floor, whether or not the guard
  fires — the denominator a reader needs to tell "no regression" from "no power".
- `tests/power-guard/vectors.json`: the family's shared `(n_discordant, alpha) → verdict`
  corpus, byte-identical to the consumer's canonical copy and judged in CI here, so the two
  statistics twins cannot drift silently. Mirrors `tests/id-guard/vectors.json`.

- **A metric with no wired source reports `ABSENT` rather than a fabricated `0.0`.**
  `judge::AbsentJudge` is the shipped default and fails every call, so nothing enters the
  aggregate; `absent_metrics` names each declared-but-unmeasured dimension, derived from the
  rows actually emitted rather than a hand-kept list. A stub returning `0.0` is not merely
  wrong — it is a *number*, and consumers do arithmetic on numbers.

- **The report states its own gate scope.** A `Gate covers:` line names the gated metric and
  an `UNGATED (measured, never gated)` line names every dimension a regression in which does
  *not* fail the run. A PASS on one gated metric previously read as "nothing regressed". The
  two lists are a partition over what the run actually produced.

- **`UNGATED REGRESSION` alarm.** Fires only when an ungated dimension moved the wrong way by
  >= 5%, so it stays an alarm rather than a banner. It is a **materiality** threshold and is
  labelled as one — no ungated dimension has a paired-delta series in the record, so there is
  no significance test to run and none is claimed.

  A **zero baseline** is reported as unbounded (`from zero (unbounded)`) rather than skipped.
  Relative change is undefined at zero, but direction is not. This is load-bearing for cost: a
  free-local-baseline vs paid-treatment run has `baseline_cost_usd = 0` by construction, so the
  regression had nothing to divide by. Both metrics v1 emits as rows are lower-is-worse, where
  a zero baseline can only be an improvement.

### Fixed

- `cost_usd` is named as measured only when the run produced a cost figure — both that a paid
  call ran *and* that it could be priced. A call reporting `cost_usd=unknown` blanks the cost
  fields run-wide, so the previous predicate let one report call cost *measured* on the scope
  line and *unreported* in the footer two lines above.

### Why this needs a release, not just a merge

`dotclaude measure run` invokes abproof as a container and **fails open to its own in-tree
twin** when that is unavailable. A consumer pinned `abproof = "0.2"` keeps resolving 0.2.0
and keeps the fabricated PASS — the same consumption gap that left security fixes published
and unreceived across this family, closed only after ten issues read `closed` while the
vulnerable code was still what ran.
