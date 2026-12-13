# Kernels

Every kernel belongs to one of two tiers (see
[languages.md](languages.md#tiers)), and each tier is reported in groups, each
group with its own geometric mean.

- The **workload** tier is the headline. It holds real programs, each written
  the way its language means it to be written and built at the language's
  standard release settings. A workload uses the language's standard library
  where an idiomatic program would, so mach's std is part of what it measures.
- The **codegen** tier holds single-loop probes. Every language writes the
  same statements, so the ratio is the code generator's alone.

## The workload tier

Twelve programs, chosen to cover what programs spend their time on: parsing
and scanning text, building and formatting output, hash tables, sorting,
allocation-heavy data structures, interpreter dispatch, and floating-point
numerics, and one region variant of them. Most have well-known reference
implementations in C, Rust, Zig and Go (the benchmarks game's `nbody` and
`binary-trees`, Kernighan and Pike's matcher, LZ4's fast mode), so a port can
follow a shape its language's community already accepts as fair.

The list was fixed, and each side's allocation discipline settled, before any
ratio was read. No workload is tuned or dropped for its number.

**text**

| kernel | the program | C uses | mach uses |
| --- | --- | --- | --- |
| `json_parse` | parse a 256 KB JSON document into a tree, walk it, free it. Strings are unescaped, `\u` escapes encoded as UTF-8 | `malloc`, `realloc`, `free` | `Vector`, `A.allocate`, `utf8.encode`, `res` errors |
| `regex_match` | Kernighan and Pike's matcher (`c . ^ $ *`), ten patterns over 4000 lines | nothing | nothing |
| `word_freq` | split 60000 words, lowercase them, count them in a table keyed by the word, sort by count then word, read the top 64 | its own string-keyed table, `strcmp`, `qsort` | `Map[str, i64]`, `str_copy`, `sort_by`, `str_compare` |
| `text_format` | format a 20000-line report, zero-padded and left-aligned fields, into one growing buffer | `snprintf`, `realloc` | `format.format` into a growing memory writer |
| `lz_compress` | LZ77 in the style of LZ4's fast mode over 256 KB of text, then decompress and check the round trip | `memcpy`, `memcmp` | `memory.copy`, `memory.equal` |

**systems**

| kernel | the program | C uses | mach uses |
| --- | --- | --- | --- |
| `hash_map` | 40000 inserts, 80000 lookups at half hits, a third removed, the lookups again, the removed put back, a walk | its own open-addressing table | `Map[u64, u64]` |
| `sort_records` | sort 20000 32-byte records by score descending, then name, then id | `qsort` | `sort_by` |
| `binary_trees` | the benchmarks game's binary-trees at depth 12, one allocation a node | `malloc`, `free` | the std heap's `allocate`, `deallocate` |
| `binary_trees_stack` | `binary_trees` with each tree in a region: a mark before it, one release after its check | a pool of nodes, a top index, a saved top | `std.allocator.stack`'s `allocate`, `mark`, `release` |
| `bytecode_vm` | a stack-machine interpreter: a prime sieve below 30000, then Collatz step counts below 1000 | `switch` over an opcode byte | a `tag` instruction read with `sel` |

**numeric**

| kernel | the program | C uses | mach uses |
| --- | --- | --- | --- |
| `nbody` | the benchmarks game's n-body, 20000 steps | `sqrt` | `float.sqrt_f64` |
| `ray_trace` | a Whitted-style tracer at 160x120: five spheres, hard shadows, two mirror bounces | `sqrt` | `float.sqrt_f64` |
| `matrix_lu` | a 96x96 product made symmetric, LU with partial pivoting, a solve. Every matrix allocated per call | `calloc`, `fabs` | `A.zallocate`, `float.abs_f64` |

Each workload is one file per language: `lang/c/work/<name>.c`,
`lang/mach/src/work/<name>.mach`, `lang/cpp/work/<name>.cpp`,
`lang/rust/src/work/<name>.rs`, `lang/zig/src/work/<name>.zig`,
`lang/go/work/<name>.go` and `lang/hare/work/<name>/<name>.ha`. The peers use
their own std the same way: C++ `std::vector`, `std::unordered_map`,
`std::sort` and `std::format_to`, Rust `Vec`, `HashMap` and `sort_by`, Zig
`ArrayList`, its hash maps and `std.sort`, Go slices, `map` and
`slices.SortFunc`, Hare slices, `sort::sort` and `fmt`. Hare's stdlib has no
hash map, so its `word_freq` and `hash_map` write their own open-addressed
tables. A file holds an `init`, which builds the
input from the workload's own seed before anything is timed, and the run,
which does the whole job and frees what it made.

**Allocation.** mach allocates from one general-purpose heap
(`std.allocator.heap`), made once before the first kernel. C allocates with
`malloc`. Both are the general-purpose allocator a program reaches for, so
neither side gets an arena where the other has per-object allocation.

`binary_trees_stack` is the one row where every language takes a region
instead, so a region allocator is measured against the others like for like.
Each tree is bumped off the region after a mark and freed by one release after
its check, the long-lived tree staying underneath the short-lived ones. The
region is made at the start of each run and given back at its end. A language
uses its standard library's region where it has one: C++ a
`std::pmr::monotonic_buffer_resource` (which has no mark, so the short-lived
trees share one released after each check, and the long-lived tree has its
own), Zig a `std.heap.FixedBufferAllocator` whose `end_index` is the mark.
C, Rust, Go and Hare have none, so each writes the same pool: one block of
nodes, a top index, and a mark that is a saved top (Rust links its nodes by
index in a `Vec`, truncated to the mark). The row was added after the list was
fixed, as the measurement of mach's stack allocator.

**Where C is structurally different.** C's library has no hash table, so
`hash_map` and `word_freq` carry the table a C programmer writes: open
addressing, linear probing and a power-of-two capacity. mach uses std's `Map`.
`qsort` calls its comparator through a pointer on every compare and cannot
inline it, while std's `sort_by` does the same, so `sort_records` is a fair
pair. `text_format` measures std's formatter against the platform libc's
`snprintf`, which differs from host to host.

**std is measured.** Every record names the std version it was built with.
When a workload moves, `--set mach.std=<version>` builds the mach side against
another std release with the same compiler, which says whether the change came
from the compiler or from std.

**Build settings.** The C workloads build at the variant's flags plus
`-fno-math-errno`, so `sqrt` is the instruction on every host without linking
libm (clang already builds that way on darwin and windows). mach builds its
`release` profile as it is: run-time checks are off by default when optimising,
and that default is what mach ships.

## The codegen tier

**array loops**: tight numeric loops over flat arrays. This is the group that
moves when vectorisation, unrolling, or address-generation changes.

| kernel | shape | what it probes |
| --- | --- | --- |
| `f32_saxpy` | elementwise f32 | the textbook autovectorisation target |
| `f64_dot` | f64 reduction | reduction vectorisation, which requires reassociation |
| `i32_madd` | i32 reduction | integer SIMD |
| `u8_count` | u8 compare-and-count | byte-width packed compare |
| `u64_fnv1a` | serial u64 chain | **control**: a true dependency chain must stay scalar |
| `i32_filter_sum` | data-dependent branch | predication versus a mispredicting branch |
| `i64_prefix_sum` | loop-carried dependency | scan-shaped dependency |
| `f32_matmul` | 96x96 nested loops | inner-loop vectorisation and hoisting |
| `f32_stencil` | three-point stencil | vectorisation with the index offset by one either way |
| `u8_to_f32` | bytes to scaled floats | unsigned to float at mixed lane widths |
| `u8_sum` | bytes summed into an `i64` | the plain widening reduction |
| `bulk_copy` | byte copy, 256 KB | what each compiler makes of a copy loop |
| `copy_short` | 4096 copies of 8 to 39 bytes | short copies whose length comes from the data |
| `limb_add` | multi-limb `u64` add | carry written as compares |
| `hash_mix` | serial mixer | rotates written as shift pairs |
| `vec_saxpy` | saxpy in explicit four-lane vectors | vector lowering with the autovectoriser out of it |

**general codegen**: everything a program does that is not a numeric array
loop: calls, records, branches and recursion.

| kernel | shape | what it probes |
| --- | --- | --- |
| `call_indirect` | indirect call | call overhead with inlining taken off the table |
| `sort_blocks` | insertion sort | compare, branch and shift heavy |
| `str_search` | substring search | nested loop with an early exit |
| `binsearch` | binary search | unpredictable branches over a large working set |
| `call_direct` | direct call, never inlined | call overhead with nothing to rewrite |
| `rec_return` | 40-byte record by value, never inlined | what an aggregate costs to move across a call |
| `rec_update` | AoS record update | field reads and stores at a 36-byte stride |
| `op_dispatch` | sixteen-way if/else chain | a long chain over an unpredictable opcode stream |
| `parse_ints` | decimal integers from bytes | short data-dependent loops and byte compares |
| `tree_sum` | recursive tree walk | recursion whose shape comes from the data |
| `cb_crossed` | mach comparator handed to a platform callback | the cost of crossing from mach's convention to the platform's |
| `cb_platform` | the same comparator marked platform | the same callback with no crossing |

`u64_fnv1a` is the honesty check. Nothing can vectorise it, so both sides should
land on top of each other. If that row drifts far from `1.00x`, suspect the
harness before believing any other row.

`vec_saxpy` writes `f32x4` over array windows in mach and the GCC vector
extension over unaligned loads in C. A language with no explicit vector type,
such as Go or Hare, declares it absent.

`call_indirect` goes through an exported table of data-dependent function
pointers so neither GCC nor Clang devirtualises it. `op_dispatch` uses an
`if`/`else` chain on both sides because mach has no `switch`. `call_direct` and
`rec_return` mark their callees never-inline on both sides
(`#[inline("never")]` and `__attribute__((noinline))`), so the call is a real
one.

`cb_crossed` and `cb_platform` hand a comparator to a never-inlined consumer
whose parameter is a `#[convention("platform")]` function type, 65535 calls a
run. Where the target places the comparator's signature alike under mach's
convention and the platform's, mach names the function directly and the two
rows are the same code. Where it does not, as on windows-x86_64, `cb_crossed`
goes through a compiler-made `$platform` entry. The C side reads its
comparator through a volatile so the call stays indirect.

`tree_sum` measures a recursion rewrite GCC has and mach does not: GCC turns one
of the two recursive calls into a loop with an accumulator and inlines the other
several levels deep. Nearly all of that row is the rewrite, not codegen
distance. Building the C side with `-fno-inline -fno-optimize-sibling-calls`
turns it off, and on one machine (GCC 16.2.1, mach 7.0.0, a Ryzen 7 5800X3D) it
then reads about 1.10x.

## What 0.7.0 changed

The workload tier used to be four idiom rows. None was a program, so none
stays in the headline. The codegen tier lost its near-duplicates and the rows
that measure the machine rather than the compiler.

| kernel | now | why |
| --- | --- | --- |
| `result_chain`, `result_wide` | culled | error propagation by `res` is measured where programs do it, in `json_parse` |
| `tag_dispatch` | culled | a `tag` read with `sel` is measured where programs do it, in `bytecode_vm` and `json_parse` |
| `vec_saxpy` | moved to codegen | both sides write the same explicit vector statements |
| `f32_norm` | culled | `f64_dot` is the same float reduction |
| `stream_triad` | culled | bound by memory bandwidth, so it converges on parity whatever the compiler does |
| `list_walk` | culled | bound by memory latency, for the same reason |
| `bulk_fill` | culled | `bulk_copy` is the same loop-to-library-call recognition |
| `branch_dispatch` | culled | `op_dispatch` is the same chain, four times longer |
| `rec_particle` | culled | `rec_update` walks an array of records the same way, and stores as well |
| `recurse_fib` | culled | `tree_sum` measures the same GCC recursion rewrite, over data |

## Adding a kernel

Kernels are registered in a table on each side. The driver has no per-kernel
knowledge and needs no changes. Every other language either ports the kernel
or lists it under `[absent]` in its `lang.toml` with the reason (a codegen
kernel only).

Every kernel's entry in both registries has the **same name, same `iters`,
same `tol`, same `group`, same `tier`**, and `REGISTRY_LEN` in
`lang/mach/src/kernels.mach` counts them (the C side sizes itself). The driver
refuses a row whose group or tier differs between languages. Pick `iters` so
one repetition lands in the low milliseconds.

**A codegen kernel.**

1. Write it in `lang/c/kernels.c` and mirror it statement for statement in
   `lang/mach/src/kernels.mach`. mach has no `switch` and no compound
   assignment (`+=`). `else` is spelled `or`, and `break` and `continue` are
   `brk` and `cnt`.
2. If it needs new input arrays, declare them in `lang/c/bench.h` and
   `lang/c/kernels.c` and in `lang/mach/src/data.mach`, and extend both `init`
   routines **in the same draw order**, after every existing draw.
3. Leave `tol` at `0` unless the kernel is an f32 reduction, where vectorising
   legitimately changes the result.

**A workload.**

1. Write the program in `lang/c/work/<name>.c`, with `w_<name>_init` and
   `w_<name>`, add it to `WORKLOADS` in `lang/c/bench.h` and to the build in
   `lang/c/lang.toml`.
2. Write it in `lang/mach/src/work/<name>.mach`, with `init` and `run`, and
   call its `init` from the end of `init` in `lang/mach/src/data.mach`.
3. Seed its input from a constant of its own, never the codegen sequence.
4. Keep the checksum exact: fold integers and hashes, and keep floating point
   to `+ - * /` and `sqrt`, with a `tol` of `1e-9` for contraction.

A kernel of either tier is then ported to every peer under `lang/cpp/`,
`lang/rust/`, `lang/zig/`, `lang/go/` and `lang/hare/`, under the same name with
the same `iters`, `tol`, `group` and `tier`. A codegen kernel a peer cannot
write as the same statements goes in its `[absent]` table instead
([languages.md](languages.md#the-languages)).

Then run `mach run . -- --check --filter <name>` and confirm `chk` is `=`, and
`--variant mach.debug` once, which turns on mach's run-time index checks.
