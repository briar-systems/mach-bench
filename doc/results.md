# Results

`mach run . -- --report json` prints a run's results, and `render` reads any
number of them. A release attaches the merged file as `results.json`.

The document is `{"schema": 1, "records": [...]}`. Each record stands for one
kernel, host, language and variant, and carries everything needed to read it
alone. Merging results means concatenating their records. A ratio is taken only
between records with the same `run`.

| field | meaning |
| --- | --- |
| `run` | names the interleaved run: host, C compiler, level and, when not `default`, mode |
| `host` | the runner label, or the host target when none was given |
| `target` | the host as `<sys>-<arch>` |
| `cpu` | the processor, or `null` |
| `level` | `baseline` or the named instruction-set level every language was built at |
| `mode` | `default`, `native` or `fast-math` |
| `reps`, `rounds` | timed repetitions per binary, and interleaved passes |
| `lang`, `title`, `role` | the language's directory, display name and role (`baseline`, `subject`, `peer`) |
| `variant`, `label`, `note` | the variant's id, column heading and description |
| `reference` | `true` on the baseline variant every ratio is drawn against |
| `toolchain` | the compiler's version, or `null` when the language sat the run out |
| `components` | versions of further measured parts, as `{"std": "10.9.1"}` for mach |
| `tiers` | the tiers the variant serves |
| `kernel`, `group`, `tier` | the kernel, its table group, and `workload` or `codegen` |
| `absent` | `true` when the language declares it cannot express the kernel, or has no build on the run's host or at its level. `ns`, `spread` and `checksum` are then `null` |
| `reason` | why the kernel is absent, from the language's manifest, or `null` when it is not |
| `iters` | kernel calls per timed repetition |
| `ns` | the fastest per-call time across rounds, in nanoseconds |
| `spread` | slowest over fastest across rounds. Above 1.25 the machine was busy |
| `checksum` | the kernel's result |
| `tol` | the relative checksum difference the kernel permits |

## Releases

The installer and `mach dep update` resolve the latest compatible Mach and
std releases from the root `mach.toml` when a release run starts. Every host
uses the same pair. The driver stages a separate copy of the Mach kernels
for the chosen std release, leaving the development pin in
`lang/mach/mach.toml` intact. Local runs and ordinary CI use that pin by
default. Each Mach record carries the compiler version in `toolchain` and
the std version and commit in `components`.

Two events start a run.

- A code release, a `v*` tag such as `v0.8.1` pushed for new kernels or
  languages, always runs and publishes on its own tag.
- A release of mach or mach-std. The last step of each one's `cd.yml`, once
  the release has published, dispatches this repository's `cd.yml` on main.
  The dispatch carries no versions. The run resolves the newest itself and
  compares them with the versions the latest release's `results.json`
  measured. When both match it stops after a few seconds. Otherwise it runs
  the suite on every host and publishes on main's head under semver build
  metadata naming both versions, as `v0.8.1+mach.8.2.0.std.10.10.0`, titled
  with the versions measured. A dispatch by hand from the Actions tab does the
  same.

Two dispatched runs never overlap, nor do two runs of one tag, and a dispatch
never cancels a code release. A release that lands mid-run is picked
up by its own dispatch once the run ends. Either kind attaches `results.json`
and `summary.md`, and the newest is the latest release, which is what
[machlang.org/performance](https://machlang.org/performance) draws. A
dispatched run that finishes after a code release of newer code still
publishes, but leaves that code release latest.

## Rendering

`mach run . -- render <results.json>... --out <dir>` writes:

- `results.json`: every input merged.
- `summary.md`: each tier's geomean of each language against C, per run and
  per group, and every run's full table.
