# abproof

[![CI](https://github.com/Barnett-Studios/abproof/actions/workflows/ci.yml/badge.svg)](https://github.com/Barnett-Studios/abproof/actions/workflows/ci.yml)
[![Crates.io](https://img.shields.io/crates/v/abproof)](https://crates.io/crates/abproof)
[![Downloads](https://img.shields.io/crates/d/abproof)](https://crates.io/crates/abproof)
[![License](https://img.shields.io/badge/license-MIT%20OR%20Apache--2.0-blue.svg)](#license)

**Oracle / evidence plane · Stable** — feature-complete; maintenance only. The scope is finished,
not abandoned. See the [component map](https://github.com/Barnett-Studios) for how this fits the rest.

**Offline A/B testing for changes to an agentic coding harness: the same executor runs the same
tasks with and without your change, and only a statistically significant regression fails.**

abproof answers one question: *did this change to your agent setup actually make it better?* It runs
the **same executor** twice — baseline vs. treatment — over a corpus of tasks that each start
with a failing (RED) test, pairing the two on the same seeds. It fails a run only when the
regression is both beyond tolerance and statistically significant (paired Wilcoxon, α = 0.05 by
default), not on a bare point estimate. A worse-but-noisy result exits PASS; a run too small to
reach α exits [`UNDERPOWERED`](#underpowered-is-not-a-pass) instead.

Unlike a prompt-eval framework, abproof A/Bs the **whole assembly running a real loop**, not a
single model call.

> Part of the Barnett Studios agentic-harness toolkit → cxpak · commitward · **abproof** · …

## What it looks like

A dry run says what an experiment will cost before anything executes. This `experiment.yaml` compares
a model without and with cxpak (the toolkit's code-context server) on six
[corpus](https://github.com/Barnett-Studios/corpus) tasks, five reps each:

```yaml
name: cxpak-context-ab
reps: 5
seed_base: 1
battery: [python-affine-cipher, python-beer-song, python-book-store, python-bottle-song, python-bowling, python-connect]
baseline:  {loop: execute-node, model: claude-haiku-5-5, context: none,  backend: claude-cli}
treatment: {loop: execute-node, model: claude-haiku-5-5, context: cxpak, backend: claude-cli}
metrics:   {node_pass_rate: gated}
tolerance: {node_pass_rate: 0.0}
```

Six tasks is the smallest battery that can fail the gate, and only if all six differ between the arms.
Use more in a real experiment ([why](#underpowered-is-not-a-pass)).

```console
$ export ABPROOF_CORPUS=/path/to/corpus/red-baseline
$ abproof run experiment.yaml --dry-run
run: single-backend A/B manifest
dry-run projection:
  loop_runs:              60
  judge_calls:            0
  est_minutes:            120.0
  projected_claude_calls: 120
  baseline:               claude-haiku-5-5 context:none
  treatment:              claude-haiku-5-5 context:cxpak
  (cost measured live, bounded by --max-cost if set)
```

## Install

```sh
brew install Barnett-Studios/tap/abproof   # macOS/Linux
cargo install abproof                      # any platform
docker run --rm -v "$PWD:/repo" -v "/path/to/corpus/red-baseline:/corpus:ro" \
  -e ABPROOF_CORPUS=/corpus ghcr.io/barnett-studios/abproof run experiment.yaml --dry-run
```

Linux release binaries (`x86_64`/`aarch64-unknown-linux-gnu`) target **glibc 2.28+** — Debian 10+,
Ubuntu 18.04+, RHEL 8+, Amazon Linux 2023, built with [`cargo-zigbuild`](https://github.com/rust-cross/cargo-zigbuild)
so the floor is pinned rather than inherited from whatever the CI runner's own glibc happens to be
(.github#20).

## Run

```sh
# project the cost/shape of an experiment (no execution)
abproof run experiment.yaml --dry-run

# execute the A/B (bounded), print the R-table + gate verdict
abproof run experiment.yaml --confirm --max-cost 5.00 --max-calls 200
```

For programmatic consumers, `abproof run-json` speaks a JSON envelope: a
request on **stdin** (`{manifest_yaml, baseline_json?, dry_run?, confirm?, max_cost?,
max_calls?}`), a `{schema_version, status, body}` envelope on **stdout**, exit 0 always — the
verdict, and any abort or setup fault, is carried entirely in the envelope. Mirrors the CLI's three
states: `dry_run: true` projects explicitly; omitting `confirm` also projects — nothing is spent by
default; only `confirm: true` (with `dry_run` not set) executes, and still requires `baseline_json`.
An aborted experiment is reported as `status: error` so a consumer falls open rather than trusting
an invalid PASS.

```sh
echo '{"manifest_yaml":"...","dry_run":true}' | abproof run-json
```

abproof needs two things at run time. A **standalone install sets these via env**; an in-tree/dev
checkout resolves them by walking up from the CWD.

| Env | What | Resolution |
|---|---|---|
| `ABPROOF_CORPUS` | the RED-baseline corpus dir | standalone: point at the [corpus](https://github.com/Barnett-Studios/corpus) repo's `red-baseline/`; dev checkout: walked up as `measurement/corpus/red-baseline` |
| `ABPROOF_EXECUTE_NODE` | the execute-node loop (`execute_node.py`) | standalone: your executor's `execute_node.py`; dev checkout: walked up as `skills/execute-node/execute_node.py` |
| `ABPROOF_RESULTS` | where `--out`-less results are written | `./measurement/experiments` (any writable dir) |

The corpus is a **separate component** (the *Corpus* slot) — abproof ships none. The reference
RED-baseline corpus is Exercism-derived and must be license-scrubbed + attributed before
redistribution (that is the Corpus component's job, not abproof's).

## The manifest

An experiment is a YAML manifest: `{name, battery:[task-ids], reps, seed_base, baseline:{loop,
model, context, backend}, treatment:{…}, metrics:{…}, tolerance:{…}}`. Baseline outcomes live
beside it as `<stem>.baseline.json`. `abproof run --dry-run` prints the projected loop-runs,
judge-calls, minutes, and claude-cli calls before you spend anything.

## Exit codes (fail-loud on measurement integrity)

| Code | Meaning |
|---|---|
| `0` | projection/dry-run printed, the gate PASSED, or `--help` / `--version` (`-V`) answered |
| `1` | setup error (bad manifest, missing baseline, unreadable corpus) |
| `3` | experiment **aborted** — an invalid measurement (local runtime unavailable, cost cap hit mid-battery); never presented as a result |
| `4` | **UNDERPOWERED** — the battery ran and is internally valid, but `alpha` was unreachable, so it could not have failed its own gate. Not a PASS |
| gate | on `--confirm`, the process exits with the statistical gate's own code (non-zero = FAIL) |
| `64` | usage error |

### Underpowered is not a pass

With `n` discordant (non-zero) paired deltas, the exact two-sided sign-flip test has a hard
floor of `2/2ⁿ`: only the all-positive and all-negative assignments reach the extreme, out of
`2ⁿ`. So `α = 0.05` is unreachable at `n ≤ 5` (floor `0.0625`) and reachable from `n = 6`
(floor `0.03125`). A battery below that threshold **cannot** fail its own gate whatever the
data say — reporting PASS there means "we couldn't have found a regression", not "we looked
and found none". abproof reports such a run as `UNDERPOWERED` with its own exit code.

The guard is deliberately **direction-blind**: a battery with no power to detect a regression
did not establish its absence just because the point estimate happened to improve. Every
result carries `n_discordant` and `min_attainable_p` so the power denominator is never hidden
— that is how underpowered nulls get misread as evidence of no effect. The node
is the unit of replication, so power comes from a **larger battery** with more *discordant* nodes;
`reps` only sharpen each node's rate.

abproof is deliberately **fail-loud**, not fail-open: an offline oracle that silently returned a
green verdict on a broken run would be worse than useless. (It still stays out of the way —
offline, never in the live agent loop; "absent abproof" simply means your setup goes
unmeasured.)

See [`CONTRACT.md`](CONTRACT.md) for the full interface.

## Verify a download

Releases after v0.4.2 carry, for each archive, a keyless [cosign](https://github.com/sigstore/cosign)
signature bundle (`<archive>.sigstore.json`), and one `SHA256SUMS` over all archives. v0.4.2 and
earlier have neither.

With cosign 3, download an archive and its bundle from the release page, then:

```sh
cosign verify-blob abproof-x86_64-unknown-linux-gnu.tar.gz \
  --bundle abproof-x86_64-unknown-linux-gnu.tar.gz.sigstore.json \
  --certificate-identity-regexp '^https://github\.com/Barnett-Studios/abproof/\.github/workflows/release\.yml@refs/tags/v' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
```

`Verified OK` means this repository's release workflow signed exactly that file on a `v*` tag. The
bundle carries the transparency-log proof, but cosign still fetches Sigstore's trust root. To verify
without a network, run `cosign initialize` once while online, then add
`--trusted-root ~/.sigstore/root/tuf-repo-cdn.sigstore.dev/targets/trusted_root.json`.

`SHA256SUMS` on its own detects a corrupted download, not a replaced one.

## License

Licensed under either of [MIT](LICENSE-MIT) or [Apache-2.0](LICENSE-APACHE) at your option.
Unless you explicitly state otherwise, any contribution you intentionally submit for
inclusion in the work shall be dual-licensed as above, without any additional terms.

---

Built by [Barnett Studios](https://barnett-studios.com/) — part of the agentic-harness
toolkit: [cxpak](https://github.com/Barnett-Studios/cxpak) ·
[commitward](https://github.com/Barnett-Studios/commitward) ·
[cascadr](https://github.com/Barnett-Studios/cascadr) · **abproof** ·
[cordon](https://github.com/Barnett-Studios/cordon) ·
[slicr](https://github.com/Barnett-Studios/slicr).
