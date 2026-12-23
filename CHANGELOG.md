# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.10.0] - 2026-12-22

### Changed

- **Breaking:** the std dependency moves to `^11.0.0`, so a project that also depends on std moves with it. Building needs mach 8.23.0 or later.
- json `^0.5.0`, toml `^0.2.0`, math `^0.3.0` are required.

## [0.9.0] - 2026-12-12

### Added
- C++ ports of every kernel, built with `g++` or `clang++` at `-std=c++20 -O3`
  beside the matching C compiler (#80).
- Hare ports of 39 kernels, built with `hare build -R` (`vec_saxpy` is absent,
  as Hare has no vector type). Hare targets only Linux and the BSDs at the
  architecture baseline, so it sits out macOS, Windows and higher levels (#81).
- A language may sit out a host or a level with a reason, under
  `[target.<sys>-<arch>]` or `[level.<name>]`, and every kernel absence carries
  a reason. Records gain `reason`, and `toolchain` is null for a language that
  sat a run out (#81).
- Labels expand `{word}`, the compiler's bare name, so a C or C++ column reads
  `gcc -O3` or `clang -O3` by the compiler the run used.

### Changed
- Every variant's label names its compiler and optimisation setting as the
  build invokes them: `mach -p release`, `rustc opt-level=3`,
  `zig ReleaseSafe`, `go build`, `hare build -R`. Labels are unique within a
  language, and the text table sizes each column from its heading.
- C and C++ build with Visual Studio's own clang on Windows, since the runner's
  standalone clang is too old for its C++ standard library (#80).
- The driver and mach kernels take mach-json 0.2.0.

## [0.8.2] - 2026-12-12

### Changed
- mach's kernels and the driver build against std 10.10.0, which gives each
  thread heap spans of its own, formats integers by a constant radix with
  staged output, and compares strings a word at a time with str keys that keep
  their hashes (mach-std#1233, mach-std#1234, mach-std#1235). Results move with
  it, most of all `binary_trees`, `text_format` and `word_freq`.

## [0.8.1] - 2026-12-12

### Fixed
- Zig's workloads allocate from `std.heap.smp_allocator`, std's release
  allocator, rather than the leak-checking `SafeAllocator` that ReleaseSafe
  hands to `main`, which made Zig read about 7x C on `binary_trees`. Every
  peer's allocator and the reason for it are recorded in its `lang.toml` and
  doc/languages.md (#77).

## [0.8.0] - 2026-12-12

### Added
- Rust, Zig and Go are measured beside C and mach as peers. Each sits in
  `lang/<name>/` with all twelve workloads and the codegen kernels it can
  write as the same statements (#66).
  - Rust builds with rustc at cargo's release settings. Its codegen kernels
    go through raw pointers.
  - Zig builds with ReleaseSafe, its release mode that keeps safety on. Its
    codegen kernels turn safety off with `@setRuntimeSafety(false)`.
  - Go builds with `go build`, and only its codegen package is built with
    `-B`.
  - Absent: `vec_saxpy` in Rust and Go, and `cb_crossed` and `cb_platform`
    in Go. doc/languages.md gives each language's settings and the reason for
    each absence.
- CI and CD install Rust 1.96.0, Go 1.27.4 and Zig 0.17.1 on every runner.
  The suite names every language, so a missing toolchain fails the run (#66).

### Fixed
- The driver refuses a harness that reports a 0 ns repetition, which used to
  produce an `inf` spread and an invalid results file (#66).

## [0.7.0] - 2026-12-12

### Added
- The workload tier, the headline, is twelve real programs written the way
  each language means them to be written, over its standard library:
  `json_parse`, `regex_match`, `word_freq`, `text_format` and `lz_compress`
  (text), `hash_map`, `sort_records`, `binary_trees` and `bytecode_vm`
  (systems), and `nbody`, `ray_trace` and `matrix_lu` (numeric). Each seeds its
  own input, so none moves when another changes. doc/kernels.md gives the
  reason for each (#67).

### Changed
- `vec_saxpy` moves to the codegen tier's array loops, since both sides write
  the same explicit vector statements (#67).
- The C workloads build with `-fno-math-errno`, so `sqrt` needs no libm (#67).
- The mach kernels build against std 10.9.1 (#67).

### Removed
- The idiom rows `result_chain`, `result_wide` and `tag_dispatch`, which were
  not programs. The workloads now measure `res` and `tag` (#67).
- The codegen near-duplicates `f32_norm`, `bulk_fill`, `branch_dispatch`,
  `rec_particle` and `recurse_fib`, and `stream_triad` and `list_walk`, which
  are bound by memory rather than the compiler (#67).

## [0.6.1] - 2026-12-12

### Changed
- `cb_crossed` and `cb_platform` compare with an `if`/`or` chain in mach and
  an `if`/`else if` chain in C, so the kernel is the same statements on both
  sides. C used the branchless `(x > y) - (x < y)` before (#63).
- The README summarizes the tiers and links
  [machlang.org/performance](https://machlang.org/performance) in place of an
  embedded chart, which GitHub could not display from a release asset (#70).

### Removed
- The SVG charts and their release assets. `render` merges results files into
  `results.json` and `summary.md`, the two assets a release attaches (#70).

## [0.6.0] - 2026-12-12

### Added
- A mach driver at the repository root replaces `bench.sh`
  (`mach run . -- ...`). It keeps `--reps`, `--rounds`, `--filter`, `--isa`,
  `--native`, `--fast-math`, `--asm`, `--check` and the human table (#65).
- A language contract: `lang/<name>/` holds a language's kernels, a
  `lang.toml` build recipe with its compiler variants, and the shared result
  protocol. C and mach are the first members, documented in
  `doc/languages.md` (#65).
- Kernel tiers: `workload` kernels are each language's own way of doing the
  job, and `codegen` kernels are the same statements in every language. Every
  current kernel is `codegen` except the `idioms` group. A language may
  declare a kernel absent (#65).
- `--report json` writes flat records that name each compiler and the std
  version, and `render` turns merged records into `results.json`,
  `summary.svg`, `codegen.svg`, per-group charts and `summary.md` (#65).
- `--set mach.std=<version>` builds the mach side against a chosen std (#65).
- Each release runs the bench on every primary hosted runner and attaches
  the rendered results as release assets (#65).

### Changed
- `--profile` is now `--variant mach.<id>`, with `release`, `reassoc` and
  `debug` declared (#65).
- The README leads with the latest release's summary chart, and the
  methodology and kernel tables move to `doc/` (#65).

### Removed
- `bench.sh`, and the release's packaged binaries (#65).

## [0.5.2] - 2026-12-11

### Added
- `cb_crossed` and `cb_platform` in `general codegen`: a qsort-style
  comparator handed to a consumer that takes a `#[convention("platform")]`
  function type, once as plain mach code and once marked platform, so a row
  shows what crossing mach's own convention costs at a callback (#58).

## [0.5.1] - 2026-12-11

### Changed
- Builds with mach `^8` and std `^10.9.0`, and dependencies are pinned in
  `mach.toml`, with `dep/` no longer tracked (mach#5311).

### Fixed
- `--asm` reads mach's listing at `asm/mach-bench/bench/kernels.masc`, where
  mach 8 writes each artifact's views as a subtree of their own (#60).

## [0.5.0] - 2026-11-28

### Added
- A diverging bar per table row, drawn around the parity axis and left of it
  when Mach is the faster side. The scale is logarithmic at four cells a
  doubling, a row near parity draws nothing, and a ratio past 4x ends in an
  arrow. Group geomeans and `geomean (like)` carry the same bar. It tracks
  `vs O3` where `-O3` is in the comparison and the only column otherwise
  (#49).
- A `standouts` footer repeating the three rows furthest from parity on each
  side, in order of ratio, left out when six rows or fewer are shown (#49).

### Fixed
- Sized the table's label column from the longest kernel name. It was
  hard-coded at 16 characters, so `branch_dispatch` sat one character to the
  right of every other row (#48).

## [0.4.1] - 2026-11-28

### Changed
- Requires Mach 7.3.0 or later. `mach.toml` declares `mach = "^7.3"` and
  CI/CD pin `MACH_VERSION: 7.3.1`.

### Fixed
- `bench.sh` reads the host target and the compiler version from the `host`
  record of `mach info --report lines`. It matched `host:` in the human page,
  which Mach 7.2.0 reformatted without the colon, so every run stopped at
  `reported no host target`.

## [0.4.0] - 2026-11-23

### Added
- Seventeen new kernels (`f32_stencil`, `u8_to_f32`, `u8_sum`, `bulk_copy`,
  `bulk_fill`, `copy_short`, `limb_add`, `hash_mix`, `call_direct`,
  `rec_return`, `rec_update`, `op_dispatch`, `parse_ints`, `tree_sum`,
  `result_wide`, `tag_dispatch`, `vec_saxpy`), bringing the suite to 36
  kernels (#36).
- Per-kernel `basis` (`like` vs `idiom`) in both registries, grouping idiom
  rows separately and keeping `geomean (like)` over statement-identical rows
  only (#36).

### Changed
- Requires Mach 7.0.0 or later and std 10.0.0. `mach.toml` declares
  `mach = "^7"` and `[dep.std]` declares `version = "^10.0"` pinned at
  v10.0.0, the entry moves to `src/bin/main.mach`, `bench.sh` reads Mach 7
  profile keys, and CI/CD pin `MACH_VERSION: 7.0.0` (#44).
- Aligned every kernel function and helper callee to 64 bytes on both sides
  (`#[align(64)]` in Mach, `-falign-functions=64` in C) so link placement of
  one kernel does not shift another (#38).
- Documented what `recurse_fib` and `tree_sum` measure under GCC's recursion
  rewrites (#40).
- Replaced the shared toolkit pipeline with repository-owned `ci.yml` and
  `cd.yml` workflows and enforced LF line endings via `.gitattributes`.

### Fixed
- Grouped the `rec_particle` sum in `src/kernels.mach` to match C's
  floating-point evaluation order (#34).
- Exported the `steps` function-pointer table in `c/kernels.c` and
  `src/kernels.mach` so Clang cannot devirtualize and vectorize
  `call_indirect` (#42).

## [0.3.0] - 2026-09-26

### Changed
- Requires mach 6.3.0 or later and std 9.0.0. `mach.toml` declares
  `mach = "^6.3"` and `[dep.std]` declares `version = "^9.0"` with the
  gitlink pinned at v9.0.0, the first std line that accepts mach 6. No
  source site changed shape. CI seeds mach v6.3.0 in place of the family
  pin (#30).

## [0.2.0] - 2026-09-19

### Added
- An MIT `LICENSE`, copyright Briar Systems LLC, linked from the README
  (#18).

### Changed
- Requires mach 5.9.0 or later and std 6.0.0. `[dep.std]` declares
  `version = "^6.0"` with the gitlink pinned at v6.0.0. The harness times
  kernels on the monotonic `time.instant` and `time.elapsed`, since std 5.0
  removed `time.monotonic`, `time.Clock` and `time.time_sub` (#26).
- `cd.yml` (formerly `release.yml`) serializes runs per tag with a `concurrency` group, as the
  shared release workflow now requires (#22), and carries the family's name
  for the tag-triggered workflow (#24).
- `mach.toml` declares the compiler range `mach = "^5.3"`, so mach 5.3 and
  later no longer warn on every build (#20).
- Releases run through the family's shared release workflow. A pushed `v*`
  tag checks the tag against the manifest version and the CHANGELOG, runs
  every CI leg, and publishes the GitHub release with the CHANGELOG section
  as its notes (#16).

## [0.1.1] - 2026-09-16

### Changed
- Requires mach 5.2.0 or later and std 4.0.0. `dep/std` is pinned to
  `tag/v4.0.0`, and the clock failure message now comes from
  `std.system.os.message`, which replaces the removed `io.error.message`
  (#11).

## [0.1.0] - 2026-09-16

First release.

### Added
- A Mach-vs-C codegen benchmark. Paired kernels run over identical,
  deterministically generated data at the same baseline x86-64 ISA, and
  `./bench.sh` builds both sides, runs them, and prints one comparison table.
- Ten array-loop kernels (`f32_saxpy`, `f64_dot`, `f32_norm`, `i32_madd`,
  `u8_count`, `u64_fnv1a`, `i32_filter_sum`, `i64_prefix_sum`, `f32_matmul`,
  `stream_triad`) and nine general-codegen kernels (`call_indirect`,
  `rec_particle`, `list_walk`, `branch_dispatch`, `sort_blocks`,
  `recurse_fib`, `str_search`, `binsearch`, `result_chain`), each group with
  its own geometric mean.
- Per-kernel checksums with a declared tolerance, compared on every run.
- Interleaved round-robin scheduling (`--rounds`) with a note when the
  round-to-round spread shows a busy machine.
- `--native`, `--fast-math`, `--asm` and `--filter` options.
- A `reassoc` profile, so `--fast-math` compares reassociating C against
  reassociating Mach.
- `--check` runs one rep and one round and exits 1 when a kernel's checksums
  disagree beyond its tolerance or a kernel is registered on one side only
  (#3).
- CI on the family contract in briar-systems/.github: x86_64 linux, windows
  and darwin legs over the debug, release and reassoc profiles, with
  `bench.sh --check` as the verify hook on linux and darwin. Timings are never
  judged in CI (#3).

### Changed
- Requires mach 5.1.0 or later and std 3.2.0. std is a gitlink under `dep/std`
  pinned to `tag/v3.2.0` (#1, #7).
- The release profile is the default and vectorizes (#1).

### Fixed
- `bench.sh` runs the host target's binary rather than whichever target's
  binary it found first, so a tree holding an `--all-targets` build no longer
  runs a darwin binary on linux (#3).

[Unreleased]: https://github.com/briar-systems/mach-bench/compare/v0.7.0...HEAD
[0.7.0]: https://github.com/briar-systems/mach-bench/compare/v0.6.1...v0.7.0
[0.6.1]: https://github.com/briar-systems/mach-bench/compare/v0.6.0...v0.6.1
[0.6.0]: https://github.com/briar-systems/mach-bench/compare/v0.5.2...v0.6.0
[0.5.2]: https://github.com/briar-systems/mach-bench/compare/v0.5.1...v0.5.2
[0.5.1]: https://github.com/briar-systems/mach-bench/compare/v0.5.0...v0.5.1
[0.5.0]: https://github.com/briar-systems/mach-bench/compare/v0.4.1...v0.5.0
[0.4.1]: https://github.com/briar-systems/mach-bench/compare/v0.4.0...v0.4.1
[0.4.0]: https://github.com/briar-systems/mach-bench/compare/v0.3.0...v0.4.0
[0.3.0]: https://github.com/briar-systems/mach-bench/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/briar-systems/mach-bench/compare/v0.1.1...v0.2.0
[0.1.1]: https://github.com/briar-systems/mach-bench/compare/v0.1.0...v0.1.1
[0.1.0]: https://github.com/briar-systems/mach-bench/releases/tag/v0.1.0
