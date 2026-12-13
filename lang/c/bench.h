// shared contract between the C harness and its kernels
//
// the Mach side mirrors every constant and data-generation rule in this file.
// both implementations must produce bit-identical input arrays so that the
// reported checksums are directly comparable.

#ifndef BENCH_H
#define BENCH_H

#include <stddef.h>
#include <stdint.h>

// working-set sizes, shared with lang/mach/src/data.mach
#define N_SMALL 65536   // 256 KB as f32 -- L2 resident
#define N_BYTES 262144  // 256 KB as u8
#define MAT_N 96        // 96x96 f32 matmul
#define N_PART 16384    // bodies, 36 bytes each
#define N_SORT 4096     // sort scratch, sorted in blocks
#define SORT_BLOCK 64   // insertion-sort block length
#define N_QUERY 8192    // binary-search queries
#define NEEDLE_AT 200000 // offset in u8_a the search needle is copied from
#define NEEDLE_LEN 8
#define N_LIMB 32768    // u64 limbs, 256 KB per array
#define N_TREE 16384    // tree nodes, 12 bytes each
#define N_TEXT 262144   // decimal text, 256 KB

// a particle with a slot for its next position, so an update stores back
// without changing its own inputs
typedef struct {
    float x, y, z;
    float vx, vy, vz;
    float nx, ny, nz;
} body;

// a binary tree node linked by index, -1 for no child
typedef struct {
    int32_t left, right;
    int32_t val;
} node;

// deterministic input data, generated once at startup
extern float f32_a[N_SMALL];
extern float f32_b[N_SMALL];
extern float f32_out[N_SMALL];
extern double f64_a[N_SMALL];
extern double f64_b[N_SMALL];
extern int32_t i32_a[N_SMALL];
extern int32_t i32_b[N_SMALL];
extern int64_t i64_out[N_SMALL];
extern uint8_t u8_a[N_BYTES];
extern float mat_a[MAT_N * MAT_N];
extern float mat_b[MAT_N * MAT_N];
extern float mat_out[MAT_N * MAT_N];
extern int32_t sortbuf[N_SORT];  // scratch, refilled by the sort kernel
extern int32_t sorted_a[N_SMALL]; // strictly ascending: sorted_a[i] == 2*i
extern uint8_t needle[NEEDLE_LEN];
extern uint64_t limb_a[N_LIMB];
extern uint64_t limb_b[N_LIMB];
extern uint64_t limb_out[N_LIMB];
extern uint8_t u8_out[N_BYTES];
extern body bodies[N_PART];
extern node nodes[N_TREE];  // a complete tree stored in shuffled order
extern int32_t tree_root;
extern uint8_t text[N_TEXT]; // space-separated decimal integers

// xorshift64* -- the shared PRNG; the Mach side implements the same recurrence
uint64_t bench_rand(uint64_t *state);

// fill every input array from the fixed seed
void bench_data_init(void);

// a kernel runs its loop once over its inputs and returns a checksum.
// checksums are f64 so one comparison rule covers both integer and float
// kernels; integer kernels keep their value under 2^53 so it stays exact.
typedef double (*kernel_fn)(void);

// tol is the relative difference permitted between the C and Mach checksums.
// most kernels are exactly order-independent on this input data and demand a
// bit-identical result (tol 0); the exceptions are f32 reductions, where
// vectorising reassociates the sum and f32's 24-bit mantissa cannot absorb the
// difference. a kernel's tolerance is declared next to the kernel so the
// runner needs no per-kernel knowledge.
//
// group is the table section the kernel is reported under.
//
// tier says what the row measures: "codegen" is the same statements in every
// language, "workload" is each language's ordinary way of writing the thing.
// see doc/languages.md.
typedef struct {
    const char *name;
    kernel_fn fn;
    int iters; // inner invocations per timed rep
    double tol;
    const char *group;
    const char *tier;
} kernel;

extern const kernel kernels[];
extern const int kernel_count;

// the workload tier: one program per file under work/, each with an init that
// builds its own input from its own seed and a run that does the whole job.
// see doc/kernels.md
#define WORKLOADS(X) \
    X(json_parse)         \
    X(regex_match)        \
    X(word_freq)          \
    X(text_format)        \
    X(lz_compress)        \
    X(hash_map)           \
    X(sort_records)       \
    X(binary_trees)       \
    X(binary_trees_stack) \
    X(bytecode_vm)        \
    X(nbody)              \
    X(ray_trace)          \
    X(matrix_lu)

#define DECLARE_WORKLOAD(name) \
    void w_##name##_init(void); \
    double w_##name(void);
WORKLOADS(DECLARE_WORKLOAD)
#undef DECLARE_WORKLOAD

#endif
