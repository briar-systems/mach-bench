# Methodology

**Ratios, within one run.** Every number the suite publishes is a ratio: a
language's time for a kernel over the C reference's (`cc -O3`), measured in the
same interleaved run on the same host. No absolute time is compared across
hosts, and no ratio is taken between runs. A release runs the suite on every
primary hosted runner, at each C compiler the runner ships and at the baseline
and `x86-64-v3` levels where it can, and each of those is a run of its own.

**Same ISA.** The Mach target is `arch = "x86_64"` and names no `isa`, which is
the baseline, so C is compiled at the baseline x86-64 ISA (SSE2) with no `-march`
flag. Comparing against
`-march=native` would hand C an instruction set the Mach build is not allowed to
emit. `--native` adds that column anyway when you want the host-ISA ceiling, but
it is not a like-for-like number.

`--isa <level>` measures every language at one raised level instead, such as
`x86-64-v3`. Each language's manifest says what the level means to it (C reads
`-march=<level>`, and Mach reads a target of the host whose `ext` names the
level, as `linux-x86_64-v3`). A language whose manifest has no table for the
level is refused naming the table to add. The table header names the level, so
a raised table cannot be read as a baseline one. `--isa` and `--native` are
refused together, since `--isa` already raises every side.

**Same data.** Every language generates its inputs with the same xorshift64\*
sequence, in the same draw order, from the same seed, so the inputs are
bit-identical. This is what makes the checksums comparable at all. The codegen
kernels share one sequence, and inputs added later are drawn after every earlier
one. Each workload seeds a sequence of its own in its own init, so adding,
changing or removing a workload never moves another's input.

**Checksums, not trust.** Every kernel returns a checksum, and the driver
compares every language's with the baseline's. Inputs are exact multiples of 1/256, which keeps the integer
kernels and `f64_dot` exactly order-independent, and those demand bit-identical
results. The f32 reductions cannot be exact under reassociation, so they declare
a tolerance next to the kernel rather than the driver special-casing them. The
floating-point workloads (`nbody`, `ray_trace`, `matrix_lu`) declare `1e-9`:
they use nothing past `+ - * /` and `sqrt`, which are correctly rounded
everywhere, but a C compiler may fuse a multiply and an add where the level has
FMA (clang does by default), which moves the last bits.

**Timing.** Each measurement is the minimum of `--reps` repetitions (default 7),
each repetition being N back-to-back invocations, after one untimed warmup pass.
The minimum is used because the fastest observed run is the one least polluted by
scheduling noise.

**Geomeans over what was measured.** A group's or a tier's geomean covers the
kernels both columns measured. A language that declares kernels absent is
averaged over fewer of them, and summary.md says so as `(n of m)`
rather than comparing means over different sets as if they were alike.

**Interleaving.** The binaries are run round-robin for `--rounds` passes (default
3) rather than each being run to completion in turn, and the reported time is the
best across rounds. Background load drifts over the length of a run; a
block-sequential schedule charges that drift to whichever binary happened to be
running, which corrupts the *ratios* and not merely the absolute times. On a
machine under load this was worth a factor of two. If the round-to-round spread
exceeds 1.25x the run prints a note naming the worst kernel. Treat the absolute
numbers from such a run as unusable and re-run idle.

**Placement.** Where a loop lands in memory moves its time: the same
instructions have measured a third apart at different starts inside one 64-byte
line. All kernels share one binary per side, so without care a kernel's time
would depend on whatever is linked ahead of it. Every codegen kernel function,
and every function one calls, therefore starts on a 64-byte boundary where
the language can say so (`#[align(64)]` in `lang/mach/src/kernels.mach`,
`-falign-functions=64` for C and C++, `align(64)` in Zig), and adding or changing one
kernel does not move another's code. Stable Rust, Go and Hare cannot align a
function, so their codegen rows carry the toolchain's own placement. The
workloads are built as ordinary programs, with no alignment asked for: a
workload is many functions, and how a compiler lays them out is part of what it
measures.

Two things are left to the compilers on purpose, because they are part of what a
row measures. The loop's position inside its function is the compiler's own
output. The data arrays sit wherever each compiler's default layout puts them,
and adding an array can move the ones declared after it. Treat a row that
changes with no change to its own code or compiler as placement before anything
else.

**No cheating by the optimiser.** Kernels live in separate translation units
(C) and separate modules (Mach) from the timing loop, and the C side is built
without LTO, so neither compiler can inline through a kernel or hoist it out of
the loop. Results are accumulated into a sink so they cannot be discarded as
dead.

Note that GCC enables vectorisation at `-O2` these days, so `cc -O2` and `cc -O3`
often land close together. Both columns are kept because the gap is occasionally
informative.

## Reading the table

The rows below are a **format illustration**, not a published result. Run the
suite to get numbers for your machine and toolchain.

```
  kernel                gcc -O2    gcc -O3  mach -p release     vs O2     vs O3    faster │ slower   chk
  ------------------------------------------------------------------------------------------------------
  array loops
    f32_saxpy           9.23 us    9.35 us         98.32 us    10.65x    10.51x           │███████▸    =
    u64_fnv1a         309.56 us  309.45 us        309.59 us     1.00x     1.00x           │            =
    copy_short         77.25 us   77.28 us         21.85 us     0.28x     0.28x   ▐███████│            =
    geomean                                                     1.44x     1.43x           │██
```

- Times are **per kernel invocation**, one full pass over that kernel's inputs.
- `vs <variant>` is `mach / C`. **Lower is better; 1.00x is parity.**
- Each group gets its own `geomean`, with `geomean (workload)` and
  `geomean (codegen)` at the foot. All of them are geometric means over the
  kernels actually shown, so they respect `--filter`. Each foot line covers one
  tier (see [languages.md](languages.md#tiers)).
- The bar draws one ratio per row around the parity axis, left of it when Mach
  is the faster side. It tracks `vs O3` where `-O3` is in the comparison, and
  the only column there is otherwise, and the legend under the table says
  which. The scale is logarithmic at four cells a doubling, so 0.5x and 2x are
  the same length, a row within about 4% of parity draws nothing, and a ratio
  past 4x ends in an arrow.
- `standouts` repeats the three rows furthest from parity on each side, in
  order of ratio. A table of six rows or fewer leaves it out.
- `chk` compares every other language's checksums with every C column's: `=`
  bit-identical, `~` within the tolerance that kernel declares, `!` a real
  disagreement (the run prints a warning, and the timings should not be
  trusted).
- A cell reads `absent` where the language declares it cannot express the
  kernel, or cannot build on the run's host or at its level, and `-` where a
  column does not serve the kernel's tier. A language that sat the whole run
  out shows its reason in place of its toolchain.
