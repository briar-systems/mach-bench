# The language contract

A language is a directory, `lang/<name>/`, holding its kernels, its harness and
a manifest, `lang.toml`. The driver reads the manifest and nothing else about
the language. Adding a language never edits the driver.

The contract was designed against Go, the hardest member the suite expects. Go
has a garbage collector, no optimisation levels and bounds checks that cannot be
turned off, and it reads its instruction-set level from an environment variable
rather than a flag. Every axis below admits it.

## What a language provides

1. **Kernels.** The kernel set is listed in [kernels.md](kernels.md), with the
   C baseline's codegen kernels in `lang/c/kernels.c` and its workloads in
   `lang/c/work/`. A language either ports a kernel under the same name or
   declares it absent. Every language ports every workload.
2. **A harness.** This is a program that runs every kernel and speaks the result
   protocol below.
3. **A manifest.** `lang.toml` says how to find the compiler, how to build the
   harness, and which compiler configurations (variants) to measure.

## Tiers

Every kernel belongs to one tier.

- **`workload`**: a real program, written the way each language means it to
  be written, at its standard release settings with its safety defaults on.
  It uses the language's standard library where an idiomatic program would, so
  the library is part of what it measures. This is the headline number. mach's
  release profile leaves its run-time index checks off, which is its default,
  so mach measures that way.
- **`codegen`**: the same statements in every language, with checks off where
  the language allows. It measures code generation distance and is
  reported apart from the headline.

A language that cannot express a codegen kernel as the same statements
declares it absent, with the reason. That is a valid result, not a failure.

A language whose toolchain does not reach a host, or cannot build at an
instruction-set level, declares that too, and a run there records every kernel
of that language absent with the reason rather than failing. Hare is the
example: it targets neither darwin nor windows, and its backend emits the
architecture's baseline and nothing above it.

## The languages

C is the baseline and mach the subject. C++, Rust, Zig, Go and Hare are peers.
Each peer's `lang.toml` states its flags and the reason for each choice below.
CI installs the same pinned toolchains on every runner (`RUST_VERSION`,
`GO_VERSION` and `ZIG_VERSION` in `.github/workflows/ci.yml`), and builds Hare
from its pinned releases (`HARE_VERSION`, `HAREC_VERSION` and `QBE_VERSION`) on
the Linux runners, the only hosts it targets. C++ is the runner's own compiler
of the C column's family: a run sets `CXX` to `g++` beside `CC=gcc` and to
`clang++` beside `CC=clang`.

| language | build | workload tier | codegen tier | absent |
| --- | --- | --- | --- | --- |
| C | `cc -O3`, no LTO | libc, checks are not a C notion | the same build | none |
| mach | profile `release` | std, run-time index checks off, mach's default | the same build | none |
| C++ | `c++ -std=c++20 -O3 -DNDEBUG`, CMake's release flags, no LTO | the standard library (`std::vector`, `std::unordered_map` with its default `std::hash`, `std::sort`, `std::format_to`, `std::unique_ptr`), exceptions on, `operator[]` unchecked as the standard leaves it, each library's vendor-default hardening | C's statements, which are C++'s own unchecked spelling | none: `vec_saxpy` is the GCC vector extension, which g++ and clang++ take in C++, and a C++ function already has the platform convention, so `cb_crossed` and `cb_platform` are the same code, as in C |
| Rust | `rustc -C opt-level=3 -C codegen-units=16`, cargo's release profile written out, kernels in a crate of their own | std (`Vec`, `HashMap` with its default SipHash, `sort_by`, `write!`), bounds checks on | reads and writes through raw pointers, which is Rust's unchecked spelling | `vec_saxpy`: `std::simd` is unstable, and stable Rust has only per-architecture intrinsics |
| Zig | `zig build-exe -O ReleaseSafe`, with `-mcpu` always named since Zig otherwise builds for the host | std, safety checks on | `@setRuntimeSafety(false)` in each kernel | none |
| Go | `go build`, with `-gcflags=<codegen package>=-B` | std (`map`, `slices`, `fmt`), bounds checks on, `runtime.GC()` settles the collector before each timed repetition | the codegen package alone is built with `-B`, which turns its bounds checks off | `vec_saxpy`: Go has no vector type. `cb_crossed`, `cb_platform`: Go has no platform calling convention outside cgo |
| Hare | `hare build -R`, harec lowering to qbe, which has no optimisation levels and never inlines | stdlib (`sort::sort`, `fmt` into a `memio` stream, `math`), bounds and nil checks on. The stdlib has no hash map, so the two workloads that need one write their own table, as a Hare program does | indexing through unbounded array pointers, `*[*]T`, Hare's unchecked spelling | `vec_saxpy`: Hare has no vector type. Every kernel on darwin and windows, and at every level above `baseline` |

**Why Zig runs ReleaseSafe.** Zig has no single release mode. It offers
ReleaseFast, ReleaseSafe and ReleaseSmall, and a project chooses one. The
workload tier measures each language with its safety defaults on, so Zig runs
ReleaseSafe, its release mode that keeps the checks. A Zig program built
ReleaseFast would run faster than these rows show. The codegen kernels turn
safety off with `@setRuntimeSafety(false)`, so the codegen tier compares like
with like.

**Allocators.** Each workload allocates from the general-purpose allocator a
release program in its language uses, and never from a debugging or
instrumented default.

| language | allocator | why |
| --- | --- | --- |
| C | `malloc` | the platform's allocator |
| mach | one `std.allocator.heap`, made before the first kernel | std's general-purpose heap |
| C++ | the default `operator new` and the standard containers' default `std::allocator` | what a C++ program gets, which takes from the platform's `malloc` |
| Rust | the default global allocator (`System`, the platform's `malloc`) | what a Rust program gets unless it opts into another |
| Zig | `std.heap.smp_allocator` | std's release allocator. In ReleaseSafe, the allocator `main` is handed is the leak-checking `SafeAllocator`, a debugging aid that release code replaces |
| Go | the runtime's allocator and collector, at the default `GOGC` | Go has no other. The harness runs `runtime.GC()` before each timed repetition and never disables collection |
| Hare | the runtime's `rt::malloc` | a Hare program links no libc unless it asks to, so this is the allocator it gets. It poisons a freed block and checks the poison when it hands the block out again, which is part of how Hare ships |

No peer builds with any other instrumentation either: no race detector or
coverage in Go, and no debug assertions or overflow checks in Rust, which
rustc leaves off above `opt-level=0`.

**Placement.** C, C++ and mach start every codegen function on a 64-byte
boundary, and Zig does the same with `align(64)`. Stable Rust, Go and Hare have
no way to align a function, so their codegen rows carry whatever placement the
toolchain gives them. See [methodology.md](methodology.md).

## The result protocol

The harness takes one argument, the number of timed repetitions, and writes one
line per kernel to stdout:

```
<name>\t<best_ns>\t<iters>\t<checksum>\t<tol>\t<group>\t<tier>
```

| field | meaning |
| --- | --- |
| `name` | the kernel's name, shared by every language |
| `best_ns` | the fastest of the repetitions, in whole nanoseconds. One repetition is `iters` back-to-back calls of the kernel, after one untimed warmup repetition |
| `iters` | calls per repetition |
| `checksum` | the kernel's own return value from the last call, written so it reads back exactly (`%.17g` in C) |
| `tol` | the relative checksum difference the kernel permits against the baseline |
| `group` | the table section the kernel is reported under |
| `tier` | `workload` or `codegen` |

Lines end in `\n`. A harness on Windows writes no `\r`, though the driver
tolerates one. Anything else on stdout is refused.

What the timed region may contain:

- **The kernel calls and nothing else.** Input data is generated before the
  first kernel runs, by the shared xorshift64\* sequence in the shared draw
  order ([methodology.md](methodology.md)), so every language sees
  bit-identical inputs.
- **The language's runtime as it is.** A garbage collector, bounds checks and
  the like are part of what the language costs, and are not switched off for a
  workload kernel. A harness may settle its runtime before a timed repetition,
  for example by calling `runtime.GC()` in Go, but may not disable it.
- **No allocation in a codegen kernel** unless the kernel is about allocation.
  A workload allocates as the program would, through the language's own
  allocator, and says what it allocates in its comment. A workload starts each
  call from its input and frees what it made before it returns, so every call
  does the same work.
- **Every input made before the clock starts.** Each workload builds its input
  in an init the harness runs once, from a seed of its own.
- **A result the optimiser must keep.** The harness accumulates every call's
  result into a sink it cannot prove unused, and the kernels sit in a separate
  compilation unit from the timing loop wherever the language allows.

Each binary must report the same nonempty set of kernels once per round.
The iteration count, group, tier, tolerance and checksum must repeat exactly.
Checksums and tolerances must be finite. Tolerance applies only between
implementations. The driver rejects inconsistent runs before publishing times.

## The manifest

`lang/<name>/lang.toml` is TOML. Commands are arrays of arguments run directly,
never through a shell, so they behave the same on every host. A string in a
manifest may hold placeholders (see below).

### `[lang]`

| key | meaning |
| --- | --- |
| `title` | the display name (default: the directory name) |
| `role` | `baseline`, `subject` or `peer` (default `peer`). Exactly one language is the baseline, and every ratio is against it. At most one is the subject, which the table's bar follows and summary.md lists first |

### `[absent]`

Each key is a kernel the language declares it cannot express, and its value is
the reason, which every absent record carries:

```toml
[absent]
vec_saxpy = "hare has no vector type to write four lanes with"
```

### `[compiler]`

| key | meaning |
| --- | --- |
| `env` | a variable that names the compiler when it is set, as `CC` |
| `probe` | names tried on `PATH` in order when the variable is unset |
| `version` | a command whose first non-empty line of output is the compiler's version |
| `toolchain` | how records spell the version (default `{version}`), as `mach {version}` |

A peer whose compiler is not found is skipped with a note. A baseline or
subject without one is refused.

### `[component.<name>]`

These are further parts measured along with the compiler, recorded with every
record, as mach's std. `file` is a TOML file and `key` the dotted key that holds
the version. Both are read after the build, so a dependency the build fetched is
already in place.

### `[prepare]`

`run` is a list of commands to run once before the first build, unless the
path `unless` exists, as `mach dep pull` on a fresh clone.

### `[build]`

`run` is a list of commands that build one variant's harness. `exe` is the path
it builds. `dir`, when given, is the directory the commands run in, for a
toolchain that finds a program's modules under its working directory, as Hare
does. The driver runs the build once per variant, with `{variant.*}` and
`{level.*}` set.

### `[asm]`

These keys apply only under `--asm`.

| key | meaning |
| --- | --- |
| `args` | arguments `{asm.args}` expands to in the build command. Without `--asm`, `{asm.args}` is empty |
| `run` | further commands to run after the build |
| `out` | where the listing lands, printed after the table |

### `[level.<name>]`

There is one table per instruction-set level the language can build at.
`baseline` is required and means the architecture's baseline ISA. A named level,
such as `x86-64-v3`, is what `--isa <level>` asks for, and a language with no
table for it is refused rather than built at another level. The table's keys
are free: the build reads them as `{level.<key>}`. An `env` table inside it
sets environment variables for the build, which is how Go would take
`GOAMD64 = "v3"`.

A level the language cannot build at is declared with an `absent` key holding
the reason. A run at that level then records the language's kernels absent
with that reason instead of refusing the run.

### `[target.<sys>-<arch>]`

A host the language's toolchain does not reach, named as the driver spells it
(`darwin-aarch64`, `windows-x86_64` and so on), is declared with an `absent`
key holding the reason. A run on that host records the language's kernels
absent with that reason, without looking for its compiler. The baseline may
declare neither kind of absence, since every ratio is against it.

### `[variant.<id>]`

A variant is one compiler configuration and one column of results. Its keys
are free for the build to read as `{variant.<key>}`, apart from these:

| key | meaning |
| --- | --- |
| `label` | the column heading, naming the compiler and its setting as the build invokes them, as `{word} -O3` or `zig ReleaseSafe`. Placeholders are expanded, and it is unique within the language (default: the id) |
| `note` | a few words on what it is, shown in the table's header |
| `when` | `default`, `native` (added under `--native`), `fast-math` (the set under `--fast-math`, replacing the default) or `explicit` (only when named with `--variant <lang>.<id>`). The default is `default` |
| `tiers` | the tiers it serves (default both). A language that builds its workload kernels at one setting and its codegen kernels at another, such as Rust with and without bounds checks, declares two variants of one tier each |
| `reference` | on the baseline, the variant every ratio is drawn against |
| `env` | environment variables for its build |

A mode with no variant in a language leaves that language out of the run. Go
has nothing to offer `--fast-math`, so a `--fast-math` run has no Go column.

### `[option.<name>]`

An option is a value given on the command line as
`--set <lang>.<name>=<value>` and read as `{option.<name>}`.

| key | meaning |
| --- | --- |
| `help` | what it does |
| `stage` | entries of the language directory to copy into `out/bench/<lang>/stage` and build from instead, so the option never edits the checkout |
| `run` | commands that apply it, run once before `[prepare]` |

mach's `std` option is the example. `--set mach.std=10.9.0` builds a copy of
`lang/mach` against that std release, so a regression can be split between the
compiler and std.

### Placeholders

`{name}` in a string is replaced before the command runs. A list value stands
alone as an argument and is spliced in. An unknown name is refused.

| placeholder | value |
| --- | --- |
| `{compiler}` | the compiler, resolved to a path |
| `{word}` | the compiler's bare name, as `gcc` or `clang`: the name it was found by without directory or `.exe`, or the first probe when the language sits out |
| `{src}` | the language directory, or its staged copy |
| `{work}` | `out/bench/<lang>/<variant>`, a directory of the variant's own |
| `{exe}` | the host's executable suffix, `.exe` on Windows |
| `{sys}`, `{arch}` | the host as mach spells it: `linux`, `darwin` or `windows`, and `x86_64` or `aarch64` |
| `{level}`, `{variant}` | the selected level's name and the variant's id |
| `{version}` | the compiler's version line |
| `{level.<key>}`, `{variant.<key>}` | a key of the selected level or variant table |
| `{asm.<key>}` | a key of `[asm]`, empty without `--asm` |
| `{option.<name>}` | a `--set` value |

## Adding a language

1. Make `lang/<name>/`, with a harness that speaks the protocol and kernels
   under the shared names.
2. Write `lang.toml` with `role = "peer"`, a `baseline` level, any raised levels
   it can build at, and at least one variant per tier it serves.
3. List the codegen kernels it cannot express under `[absent]`, each with its
   reason, and any host or level it cannot build for as an `absent` key of
   `[target.<sys>-<arch>]` or `[level.<name>]`.
4. Run `mach run . -- --check --lang c --lang <name>` and confirm every row is
   `=` or `~`.
5. Install its toolchain in `.github/workflows/ci.yml`'s bench job, so releases
   measure it.
