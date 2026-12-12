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
| `toolchain` | the compiler's version |
| `components` | versions of further measured parts, as `{"std": "10.9.1"}` for mach |
| `tiers` | the tiers the variant serves |
| `kernel`, `group`, `tier` | the kernel, its table group, and `workload` or `codegen` |
| `absent` | `true` when the language declares it cannot express the kernel. `ns`, `spread` and `checksum` are then `null` |
| `iters` | kernel calls per timed repetition |
| `ns` | the fastest per-call time across rounds, in nanoseconds |
| `spread` | slowest over fastest across rounds. Above 1.25 the machine was busy |
| `checksum` | the kernel's result |
| `tol` | the relative checksum difference the kernel permits |

## Releases

A release measures the newest mach release in `mach.toml`'s `mach` range and
the newest std release in `lang/mach`'s `dep.std` range. Both are resolved when
the run starts, by the installer and `mach dep update`, and are never
committed: the pin in `lang/mach/mach.toml` is what a local run and CI build
against, not what a release measures. Every host of one run measures the same
two versions, and each mach record names them in `toolchain` and `components`.

A code release, a `v*` tag such as `v0.8.1` pushed for new kernels or
languages, publishes its results on its own tag. A run that measures a newer
mach or std with the same code publishes on main's head under semver build
metadata naming both, as `v0.8.1+mach.8.2.0.std.10.10.0`, titled with the
versions measured. Either kind attaches `results.json` and `summary.md`, and
the newest is the latest release, which is what
[machlang.org/performance](https://machlang.org/performance) draws.

## Rendering

`mach run . -- render <results.json>... --out <dir>` writes:

- `results.json`: every input merged.
- `summary.md`: each tier's geomean of each language against C, per run and
  per group, and every run's full table.
