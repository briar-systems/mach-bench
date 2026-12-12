# Kernels

Kernels are reported in three groups, each with its own geometric mean, and
each kernel belongs to a tier (see [languages.md](languages.md#tiers)). For now
every kernel in `array loops` and `general codegen` is `codegen`, and the
`idioms` group is `workload`. A separate change revisits the set itself.

**array loops** (tier `codegen`): tight numeric loops over flat arrays. This is the group that
moves when vectorisation, unrolling, or address-generation changes.

| kernel | shape | what it probes |
| --- | --- | --- |
| `f32_saxpy` | elementwise f32 | the textbook autovectorisation target |
| `f64_dot` | f64 reduction | reduction vectorisation, which requires reassociation |
| `f32_norm` | f32 reduction | the same at f32 width, where reassociation is visible in the result |
| `i32_madd` | i32 reduction | integer SIMD |
| `u8_count` | u8 compare-and-count | byte-width packed compare |
| `u64_fnv1a` | serial u64 chain | **control**: a true dependency chain must stay scalar |
| `i32_filter_sum` | data-dependent branch | predication versus a mispredicting branch |
| `i64_prefix_sum` | loop-carried dependency | scan-shaped dependency |
| `f32_matmul` | 96×96 nested loops | inner-loop vectorisation and hoisting |
| `stream_triad` | 24 MB streaming | memory bandwidth; should converge toward parity |
| `f32_stencil` | three-point stencil | vectorisation with the index offset by one either way |
| `u8_to_f32` | bytes to scaled floats | unsigned to float at mixed lane widths |
| `u8_sum` | bytes summed into an `i64` | the plain widening reduction |
| `bulk_copy` | byte copy, 256 KB | what each compiler makes of a copy loop |
| `bulk_fill` | byte fill, 256 KB | what each compiler makes of a fill loop |
| `copy_short` | 4096 copies of 8 to 39 bytes | short copies whose length comes from the data |
| `limb_add` | multi-limb `u64` add | carry written as compares |
| `hash_mix` | serial mixer | rotates written as shift pairs |

**general codegen** (tier `codegen`): everything a program does that is not a numeric array
loop: calls, records, branches, recursion, and error handling.

| kernel | shape | what it probes |
| --- | --- | --- |
| `call_indirect` | indirect call | call overhead with inlining taken off the table |
| `rec_particle` | AoS record walk | field access at a 24-byte stride |
| `list_walk` | pointer chase | memory latency with prefetching defeated |
| `branch_dispatch` | if/else chain | unpredictable branches |
| `sort_blocks` | insertion sort | compare, branch and shift heavy |
| `recurse_fib` | naive recursion | call overhead and stack traffic |
| `str_search` | substring search | nested loop with an early exit |
| `binsearch` | binary search | unpredictable branches over a large working set |
| `call_direct` | direct call, never inlined | call overhead with nothing to rewrite |
| `rec_return` | 40-byte record by value, never inlined | what an aggregate costs to move across a call |
| `rec_update` | AoS record update | field stores at a 36-byte stride |
| `op_dispatch` | sixteen-way if/else chain | a long chain over an unpredictable opcode stream |
| `parse_ints` | decimal integers from bytes | short data-dependent loops and byte compares |
| `tree_sum` | recursive tree walk | recursion whose shape comes from the data |
| `cb_crossed` | mach comparator handed to a platform callback | the cost of crossing from mach's convention to the platform's |
| `cb_platform` | the same comparator marked platform | the same callback with no crossing |

**idioms** (tier `workload`): rows where the languages do not share one way of
writing the thing, so each side uses its own. Their geomean is the workload
geomean, and they are kept out of the codegen one.

| kernel | Mach | C |
| --- | --- | --- |
| `result_chain` | `res[i64, StepError]`, inlinable | `int` status plus out-parameter, inlinable |
| `result_wide` | `res[i64, Fault]` with a three-word error, never inlined | status plus two out-parameters, never inlined |
| `tag_dispatch` | an array of a `tag` read with `sel` | a tagged union read with `switch` |
| `vec_saxpy` | `f32x4` over array windows | GCC vector extension over unaligned loads |

`u64_fnv1a` is the honesty check. Nothing can vectorise it, so both sides should
land on top of each other. If that row drifts far from `1.00x`, suspect the
harness before believing any other row.

`call_indirect` goes through an exported table of data-dependent function
pointers so neither GCC nor Clang devirtualises it. `branch_dispatch` and
`op_dispatch` use an `if`/`else` chain on
both sides because Mach has no `switch`. `call_direct`, `rec_return` and
`result_wide` mark their callees never-inline on both sides
(`#[inline("never")]` and `__attribute__((noinline))`), so the call is a real
one.

`cb_crossed` and `cb_platform` hand a comparator to a never-inlined consumer
whose parameter is a `#[convention("platform")]` function type, 65535 calls a
run. Where the target places the comparator's signature alike under mach's
convention and the platform's, mach names the function directly and the two
rows are the same code. Where it does not, as on windows-x86_64, `cb_crossed`
goes through a compiler-made `$platform` entry. The C side reads its
comparator through a volatile so the call stays indirect.

`recurse_fib` and `tree_sum` measure a recursion rewrite GCC has and Mach does
not: GCC turns one of the two recursive calls into a loop with an accumulator
and inlines the other several levels deep. Nearly all of those two rows is that
rewrite, not codegen distance. Building the C side with
`-fno-inline -fno-optimize-sibling-calls` turns it off, and on one machine
(GCC 16.2.1, mach 7.0.0, a Ryzen 7 5800X3D) `tree_sum` then reads about 1.10x
and `recurse_fib` about 1.22x.

## Adding a kernel

Kernels are registered in a table on each side; the driver has no per-kernel
knowledge and needs no changes. Every other language either ports the kernel
or lists it under `absent` in its `lang.toml`.

1. Write the kernel in `lang/c/kernels.c` and mirror it statement-for-statement in
   `lang/mach/src/kernels.mach`. Mach has no `switch` and no compound assignment (`+=`);
   `else`/`else if` are spelled `or`, and `break`/`continue` are `brk`/`cnt`.
2. Add an entry to both registries with the **same name, same `iters`, same
   `tol`, same `group`, same `tier`**. Bump `REGISTRY_LEN` in
   `lang/mach/src/kernels.mach` (the C side sizes itself). The tier is `codegen`
   when the sides are the same statements and `workload` when each does the
   job its own way. The driver refuses a row whose group or tier differs
   between languages.
3. If it needs new input arrays, declare them in `lang/c/bench.h` + `lang/c/kernels.c` and
   `lang/mach/src/data.mach`, and extend both `init` routines **in the same draw order**,
   after every existing draw — otherwise the two sides see different data and
   every checksum breaks.
4. Run `mach run . -- --filter <yourkernel>` and confirm `chk` is `=`.

Pick `iters` so one repetition lands in the low milliseconds. Leave `tol` at `0`
unless the kernel is an f32 reduction, where vectorising legitimately changes the
result.
