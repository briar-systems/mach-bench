# mach-bench

How fast is [Mach](https://github.com/briar-systems/mach)? mach-bench runs the
same kernels in Mach, C, C++, Rust, Zig, Go and Hare on the same data at the same
instruction-set level, and reports each language's time as a ratio against
C's. Lower is faster, and 1.00x is parity.

Every release of mach-bench, mach or mach-std runs the suite on each primary
GitHub-hosted runner against the newest mach and std. The headline is the
workload tier, each language's own way of doing the job at its standard release
settings. The codegen tier holds the same statements in every
language. The latest results are at
[machlang.org/performance](https://machlang.org/performance), and each release
attaches them, never binaries:

- `results.json`: every record of every run.
- `summary.md`: each tier's geomeans per host, and every run's full table.

## Running it

You need `mach` and a C compiler on `PATH`. C++ (`c++`), Rust (`rustc`), Zig
(`zig`), Go (`go`) and Hare (`hare`, with `harec` and `qbe`) are measured when
they are on `PATH` and skipped with a note when not. Hare targets Linux only,
so a run elsewhere records it absent.
A release measures the newest mach and std releases, resolved when it runs, and
pins the peer toolchains (see [doc/results.md](doc/results.md#releases) and
[doc/languages.md](doc/languages.md#the-languages)).

```sh
mach dep pull .
mach build .
mach run . -- --filter dot
```

That builds every language under `lang/`, runs the kernels interleaved, and
prints one table. Run it from the repository root. The first run also pulls the
dependencies of the Mach kernels.

| flag | effect |
| --- | --- |
| `--reps <n>` | timed repetitions per kernel, within one binary (default 7) |
| `--rounds <n>` | interleaved passes over every binary (default 3) |
| `--filter <substr>` | only show kernels whose name contains `<substr>` |
| `--isa <level>` | build every language at one level, as `x86-64-v3` (`x86-64-v2` to `-v4`) |
| `--native` | add `cc -O3 -march=native` (host ISA, not baseline), refused with `--isa` |
| `--fast-math` | compare `cc -O3 -ffast-math` against Mach's `reassoc` profile, both reassociating floats |
| `--asm` | also write assembly listings, and print where they are |
| `--check` | one rep and one round unless given, and exit 1 when a checksum disagrees beyond its tolerance or a kernel is unaccounted for |
| `--report json` | print the results as JSON records ([doc/results.md](doc/results.md)) instead of the table |
| `--lang <name>` | run only the named languages; C, the baseline, is always needed |
| `--variant <lang>.<id>` | run a language's named variants in place of its defaults, as `mach.reassoc` |
| `--set <lang>.<option>=<value>` | set a language option, as `mach.std=11.0.0` to build against another std release |
| `--host <label>`, `--cpu <name>` | describe the host in the results |

`CC`, `CXX`, `MACH`, `RUSTC`, `ZIG` and `GO` name the compilers. `mach run . -- render <results.json>...`
merges results files into a release's `results.json` and `summary.md`.

## More

- [doc/methodology.md](doc/methodology.md): how the numbers are made, and how to read the table.
- [doc/kernels.md](doc/kernels.md): every kernel, what it probes, and how to add one.
- [doc/languages.md](doc/languages.md): the language contract, and how to add a language.
- [doc/results.md](doc/results.md): the results format.

## Layout

```
src/            the driver: build, run interleaved, report, render
lang/c/         the C baseline: kernels, harness, lang.toml
lang/mach/      the Mach kernels as a project of their own, and lang.toml
lang/cpp/       the C++ peer: codegen kernels, workloads and harness
lang/rust/      the Rust peer: a kernels crate and its harness
lang/zig/       the Zig peer
lang/go/        the Go peer: a module with codegen and work packages
lang/hare/      the Hare peer: codegen, shared and work modules
doc/            methodology, kernels, the language contract, the results format
out/            build output and captured runs (not tracked)
```

## License

MIT. See [LICENSE](LICENSE).
