// the codegen kernels and the registry, in their own translation unit so the
// timing loop in bench.cpp cannot inline through them or hoist them out.
// every kernel is lang/c/kernels.c statement for statement, so this tier is the
// same code with C++'s unchecked indexing. the workloads are under work/

#include "bench.hpp"
#include "work/work.hpp"

#include <cstddef>
#include <cstdint>

using std::int32_t;
using std::int64_t;
using std::uint64_t;
using std::uint8_t;

namespace codegen {

// working-set sizes, shared with lang/c/bench.h
constexpr int N_SMALL = 65536;
constexpr int N_BYTES = 262144;
constexpr int MAT_N = 96;
constexpr int N_PART = 16384;
constexpr int N_SORT = 4096;
constexpr int SORT_BLOCK = 64;
constexpr int N_QUERY = 8192;
constexpr int NEEDLE_AT = 200000;
constexpr int NEEDLE_LEN = 8;
constexpr int N_LIMB = 32768;
constexpr int N_TREE = 16384;
constexpr int N_TEXT = 262144;

// a particle with a slot for its next position, so an update stores back
// without changing its own inputs
struct body {
    float x, y, z;
    float vx, vy, vz;
    float nx, ny, nz;
};

// a binary tree node linked by index, -1 for no child
struct node {
    int32_t left, right;
    int32_t val;
};

// external linkage, as in C, so no kernel can prove anything about its inputs
float f32_a[N_SMALL];
float f32_b[N_SMALL];
float f32_out[N_SMALL];
double f64_a[N_SMALL];
double f64_b[N_SMALL];
int32_t i32_a[N_SMALL];
int32_t i32_b[N_SMALL];
int64_t i64_out[N_SMALL];
uint8_t u8_a[N_BYTES];
float mat_a[MAT_N * MAT_N];
float mat_b[MAT_N * MAT_N];
float mat_out[MAT_N * MAT_N];
int32_t sortbuf[N_SORT];
int32_t sorted_a[N_SMALL];
uint8_t needle[NEEDLE_LEN];
uint64_t limb_a[N_LIMB];
uint64_t limb_b[N_LIMB];
uint64_t limb_out[N_LIMB];
uint8_t u8_out[N_BYTES];
body bodies[N_PART];
node nodes[N_TREE];
int32_t tree_root;
uint8_t text[N_TEXT];

void init() {
    uint64_t s = 0x9E3779B97F4A7C15ULL;

    for (int i = 0; i < N_SMALL; i++) {
        f32_a[i] = static_cast<float>(bench::rand(s) & 0xFF) * (1.0f / 256.0f);
        f32_b[i] = static_cast<float>(bench::rand(s) & 0xFF) * (1.0f / 256.0f);
        f64_a[i] = static_cast<double>(bench::rand(s) & 0xFF) * (1.0 / 256.0);
        f64_b[i] = static_cast<double>(bench::rand(s) & 0xFF) * (1.0 / 256.0);
        i32_a[i] = static_cast<int32_t>(bench::rand(s) & 0xFF);
        i32_b[i] = static_cast<int32_t>(bench::rand(s) & 0xFF);
    }
    for (int i = 0; i < N_BYTES; i++) {
        u8_a[i] = static_cast<uint8_t>(bench::rand(s) & 0xFF);
    }
    for (int i = 0; i < MAT_N * MAT_N; i++) {
        mat_a[i] = static_cast<float>(bench::rand(s) & 0xFF) * (1.0f / 256.0f);
        mat_b[i] = static_cast<float>(bench::rand(s) & 0xFF) * (1.0f / 256.0f);
    }
    for (int i = 0; i < N_PART; i++) {
        bodies[i].x = static_cast<float>(bench::rand(s) & 0xFF) * (1.0f / 256.0f);
        bodies[i].y = static_cast<float>(bench::rand(s) & 0xFF) * (1.0f / 256.0f);
        bodies[i].z = static_cast<float>(bench::rand(s) & 0xFF) * (1.0f / 256.0f);
        bodies[i].vx = static_cast<float>(bench::rand(s) & 0xFF) * (1.0f / 256.0f);
        bodies[i].vy = static_cast<float>(bench::rand(s) & 0xFF) * (1.0f / 256.0f);
        bodies[i].vz = static_cast<float>(bench::rand(s) & 0xFF) * (1.0f / 256.0f);
    }

    for (int i = 0; i < N_SMALL; i++) sorted_a[i] = 2 * i;

    for (int i = 0; i < NEEDLE_LEN; i++) needle[i] = u8_a[NEEDLE_AT + i];

    for (int i = 0; i < N_LIMB; i++) {
        limb_a[i] = bench::rand(s);
        limb_b[i] = bench::rand(s);
    }

    // a complete binary tree stored in shuffled order, i64_out the permutation scratch
    for (int i = 0; i < N_TREE; i++) i64_out[i] = i;
    for (int i = N_TREE - 1; i > 0; i--) {
        int j = static_cast<int>(bench::rand(s) % static_cast<uint64_t>(i + 1));
        int64_t t = i64_out[i];
        i64_out[i] = i64_out[j];
        i64_out[j] = t;
    }
    for (int k = 0; k < N_TREE; k++) {
        int n = static_cast<int>(i64_out[k]);
        nodes[n].left = -1;
        nodes[n].right = -1;
        if (2 * k + 1 < N_TREE) nodes[n].left = static_cast<int32_t>(i64_out[2 * k + 1]);
        if (2 * k + 2 < N_TREE) nodes[n].right = static_cast<int32_t>(i64_out[2 * k + 2]);
        nodes[n].val = static_cast<int32_t>(bench::rand(s) & 0xFF);
    }
    tree_root = static_cast<int32_t>(i64_out[0]);

    // decimal integers of one to six digits, each followed by a space, then
    // spaces to the end
    int pos = 0;
    while (pos + 7 <= N_TEXT) {
        int len = 1 + static_cast<int>(bench::rand(s) % 6);
        for (int j = 0; j < len; j++) {
            text[pos] = static_cast<uint8_t>(48 + bench::rand(s) % 10);
            pos++;
        }
        text[pos] = 32;
        pos++;
    }
    while (pos < N_TEXT) {
        text[pos] = 32;
        pos++;
    }
}

double f32_saxpy() {
    const float alpha = 1.0009765625f;
    for (int i = 0; i < N_SMALL; i++) {
        f32_out[i] = alpha * f32_a[i] + f32_b[i];
    }
    return static_cast<double>(f32_out[0]) + static_cast<double>(f32_out[N_SMALL / 2]) +
           static_cast<double>(f32_out[N_SMALL - 1]);
}

double f64_dot() {
    double acc = 0.0;
    for (int i = 0; i < N_SMALL; i++) {
        acc += f64_a[i] * f64_b[i];
    }
    return acc;
}

double i32_madd() {
    int64_t acc = 0;
    for (int i = 0; i < N_SMALL; i++) {
        acc += static_cast<int64_t>(i32_a[i]) * static_cast<int64_t>(i32_b[i]);
    }
    return static_cast<double>(acc);
}

double u8_count() {
    int64_t n = 0;
    for (int i = 0; i < N_BYTES; i++) {
        if (u8_a[i] > 127) n++;
    }
    return static_cast<double>(n);
}

double u64_fnv1a() {
    uint64_t h = 0xCBF29CE484222325ULL;
    for (int i = 0; i < N_BYTES; i++) {
        h ^= static_cast<uint64_t>(u8_a[i]);
        h *= 0x100000001B3ULL;
    }
    return static_cast<double>(h % 1000000007ULL);
}

double i32_filter_sum() {
    int64_t acc = 0;
    for (int i = 0; i < N_SMALL; i++) {
        if (i32_a[i] > i32_b[i]) acc += i32_a[i];
    }
    return static_cast<double>(acc);
}

double i64_prefix_sum() {
    int64_t run = 0;
    for (int i = 0; i < N_SMALL; i++) {
        run += i32_a[i];
        i64_out[i] = run;
    }
    return static_cast<double>(i64_out[N_SMALL - 1]);
}

double f32_matmul() {
    for (int i = 0; i < MAT_N * MAT_N; i++) mat_out[i] = 0.0f;
    for (int i = 0; i < MAT_N; i++) {
        for (int k = 0; k < MAT_N; k++) {
            float aik = mat_a[i * MAT_N + k];
            for (int j = 0; j < MAT_N; j++) {
                mat_out[i * MAT_N + j] += aik * mat_b[k * MAT_N + j];
            }
        }
    }
    return static_cast<double>(mat_out[0]) + static_cast<double>(mat_out[MAT_N * MAT_N - 1]);
}

double f32_stencil() {
    for (int i = 1; i < N_SMALL - 1; i++) {
        f32_out[i] = (f32_a[i - 1] + f32_a[i]) + f32_a[i + 1];
    }
    return static_cast<double>(f32_out[1]) + static_cast<double>(f32_out[N_SMALL / 2]) +
           static_cast<double>(f32_out[N_SMALL - 2]);
}

double u8_to_f32() {
    for (int i = 0; i < N_SMALL; i++) {
        f32_out[i] = static_cast<float>(u8_a[i]) * (1.0f / 256.0f);
    }
    return static_cast<double>(f32_out[0]) + static_cast<double>(f32_out[N_SMALL / 2]) +
           static_cast<double>(f32_out[N_SMALL - 1]);
}

double u8_sum() {
    int64_t acc = 0;
    for (int i = 0; i < N_BYTES; i++) {
        acc += u8_a[i];
    }
    return static_cast<double>(acc);
}

double bulk_copy() {
    for (int i = 0; i < N_BYTES; i++) {
        u8_out[i] = u8_a[i];
    }
    return static_cast<double>(u8_out[0]) + static_cast<double>(u8_out[N_BYTES / 2]) +
           static_cast<double>(u8_out[N_BYTES - 1]);
}

double copy_short() {
    int64_t total = 0;
    for (int r = 0; r < N_BYTES / 64; r++) {
        int n = 8 + (u8_a[r] & 31);
        const uint8_t *src = &u8_a[r * 64];
        uint8_t *dst = &u8_out[r * 64];
        for (int j = 0; j < n; j++) {
            dst[j] = src[j];
        }
        total += n;
    }
    return static_cast<double>(total) + static_cast<double>(u8_out[N_BYTES - 64]);
}

double limb_add() {
    uint64_t carry = 0;
    uint64_t fold = 0;
    for (int i = 0; i < N_LIMB; i++) {
        uint64_t s = limb_a[i] + limb_b[i];
        uint64_t c1 = s < limb_a[i];
        uint64_t t = s + carry;
        uint64_t c2 = t < s;
        limb_out[i] = t;
        fold ^= t;
        carry = c1 | c2;
    }
    return static_cast<double>(fold % 1000000007ULL) + static_cast<double>(carry);
}

double hash_mix() {
    uint64_t h = 0x9E3779B97F4A7C15ULL;
    for (int i = 0; i < N_LIMB; i++) {
        uint64_t k = limb_a[i] * 0x87C37B91114253D5ULL;
        k = (k << 31) | (k >> 33);
        k = k * 0x4CF5AD432745937FULL;
        h = h ^ k;
        h = (h << 27) | (h >> 37);
        h = h * 5 + 0x52DCE729;
    }
    return static_cast<double>(h % 1000000007ULL);
}

using step_fn = int32_t (*)(int32_t);
static int32_t step_add(int32_t v) { return v + 1; }
static int32_t step_mul(int32_t v) { return v * 2; }
// external linkage so clang cannot prove the table is constant and devirtualise the call
step_fn steps[2] = {step_add, step_mul};

double call_indirect() {
    int64_t acc = 0;
    for (int i = 0; i < N_SMALL; i++) {
        acc += steps[i32_a[i] & 1](i32_a[i] & 0xFF);
    }
    return static_cast<double>(acc);
}

double sort_blocks() {
    for (int i = 0; i < N_SORT; i++) sortbuf[i] = i32_a[i];
    for (int b = 0; b < N_SORT; b += SORT_BLOCK) {
        for (int i = b + 1; i < b + SORT_BLOCK; i++) {
            int32_t v = sortbuf[i];
            int j = i - 1;
            while (j >= b && sortbuf[j] > v) {
                sortbuf[j + 1] = sortbuf[j];
                j--;
            }
            sortbuf[j + 1] = v;
        }
    }
    int64_t acc = 0;
    for (int i = 0; i < N_SORT; i++) acc += static_cast<int64_t>(i + 1) * sortbuf[i];
    return static_cast<double>(acc);
}

double str_search() {
    int64_t found = -1;
    for (int i = 0; i + NEEDLE_LEN <= N_BYTES; i++) {
        int k = 0;
        while (k < NEEDLE_LEN && u8_a[i + k] == needle[k]) k++;
        if (k == NEEDLE_LEN) {
            found = i;
            break;
        }
    }
    return static_cast<double>(found);
}

double binsearch() {
    int64_t acc = 0;
    for (int q = 0; q < N_QUERY; q++) {
        int32_t key = (i32_a[q] * 17 + q * 3) % (2 * N_SMALL);
        int lo = 0, hi = N_SMALL - 1, res = -1;
        while (lo <= hi) {
            int mid = (lo + hi) / 2;
            if (sorted_a[mid] == key) {
                res = mid;
                break;
            }
            if (sorted_a[mid] < key) lo = mid + 1;
            else hi = mid - 1;
        }
        acc += res;
    }
    return static_cast<double>(acc);
}

[[gnu::noinline]] static int32_t step_scale(int32_t v, int32_t k) { return v * k + 1; }

double call_direct() {
    int64_t acc = 0;
    for (int i = 0; i < N_SMALL; i++) {
        acc += step_scale(i32_a[i], i32_b[i]);
    }
    return static_cast<double>(acc);
}

// a C++ function already has the platform convention, so cb_crossed and
// cb_platform are the same code, as in C
using compare_fn = int (*)(const void *, const void *);
static int cmp_i32(const void *a, const void *b) {
    int32_t x = *static_cast<const int32_t *>(a), y = *static_cast<const int32_t *>(b);
    if (x < y) {
        return -1;
    } else if (x > y) {
        return 1;
    }
    return 0;
}
// read through a volatile so consume cannot be cloned for a known comparator and inlined
static compare_fn volatile cmp_ref = cmp_i32;
[[gnu::noinline]] static int64_t consume(compare_fn cmp, const int32_t *a, int64_t n) {
    int64_t acc = 0;
    for (int64_t i = 0; i + 1 < n; i++) {
        acc += static_cast<int64_t>(cmp(&a[i], &a[i + 1])) * (i & 7);
    }
    return acc;
}
double cb_crossed() { return static_cast<double>(consume(cmp_ref, i32_a, N_SMALL)); }
double cb_platform() { return static_cast<double>(consume(cmp_ref, i32_a, N_SMALL)); }

struct box {
    int64_t a, b, c, d, e;
};

[[gnu::noinline]] static box box_make(int32_t v) {
    box x = {static_cast<int64_t>(v), static_cast<int64_t>(v) * 2, static_cast<int64_t>(v + 3),
             static_cast<int64_t>(v ^ 5), 1};
    return x;
}

[[gnu::noinline]] static box box_step(box x) {
    box y = x;
    y.a = x.a + x.e;
    y.e = x.e + x.b;
    return y;
}

double rec_return() {
    int64_t acc = 0;
    for (int i = 0; i < N_SMALL; i++) {
        box b0 = box_make(i32_a[i]);
        box b1 = box_step(b0);
        box b2 = box_step(b1);
        acc += b2.a + b2.e;
    }
    return static_cast<double>(acc);
}

double rec_update() {
    const float dt = 0.00390625f;
    for (int i = 0; i < N_PART; i++) {
        bodies[i].nx = bodies[i].x + bodies[i].vx * dt;
        bodies[i].ny = bodies[i].y + bodies[i].vy * dt;
        bodies[i].nz = bodies[i].z + bodies[i].vz * dt;
    }
    return static_cast<double>(bodies[0].nx) + static_cast<double>(bodies[N_PART / 2].ny) +
           static_cast<double>(bodies[N_PART - 1].nz);
}

double op_dispatch() {
    int64_t acc = 0;
    int64_t reg = 1;
    for (int i = 0; i < N_BYTES; i++) {
        int op = u8_a[i] & 15;
        if (op == 0) {
            reg = (reg + 3) & 0xFFFFF;
        } else if (op == 1) {
            reg = reg ^ 0x5A;
        } else if (op == 2) {
            reg = (reg >> 1) + 1;
        } else if (op == 3) {
            acc = acc + (reg & 0xFF);
        } else if (op == 4) {
            reg = (reg * 3) & 0xFFFFF;
        } else if (op == 5) {
            reg = reg | 0x11;
        } else if (op == 6) {
            reg = reg & 0xFFF;
        } else if (op == 7) {
            acc = acc + (reg >> 12);
        } else if (op == 8) {
            reg = (reg + acc) & 0xFFFFF;
        } else if (op == 9) {
            acc = acc + 1;
        } else if (op == 10) {
            reg = (reg << 2) & 0xFFFFF;
        } else if (op == 11) {
            acc = acc + (reg & 0x0F);
        } else if (op == 12) {
            reg = reg ^ (reg >> 3);
        } else if (op == 13) {
            reg = (reg + 0x1234) & 0xFFFFF;
        } else if (op == 14) {
            acc = acc + ((reg >> 4) & 0x3F);
        } else {
            reg = (reg * 5 + 1) & 0xFFFFF;
        }
    }
    return static_cast<double>(acc);
}

double parse_ints() {
    int64_t sum = 0;
    int64_t count = 0;
    int i = 0;
    while (i < N_TEXT) {
        while (i < N_TEXT && text[i] == 32) {
            i++;
        }
        if (i >= N_TEXT) {
            break;
        }
        int64_t v = 0;
        while (i < N_TEXT && text[i] >= 48 && text[i] <= 57) {
            v = v * 10 + static_cast<int64_t>(text[i] - 48);
            i++;
        }
        sum += v;
        count++;
    }
    return static_cast<double>(sum + count);
}

static int64_t tree_walk(int32_t n) {
    if (n < 0) return 0;
    return static_cast<int64_t>(nodes[n].val) + tree_walk(nodes[n].left) + tree_walk(nodes[n].right);
}

double tree_sum() { return static_cast<double>(tree_walk(tree_root)); }

// four floats as one value, loadable at any element: the GCC vector extension,
// which g++ and clang++ take in C++ as gcc and clang take it in C
typedef float v4f __attribute__((vector_size(16), aligned(4), may_alias));

double vec_saxpy() {
    const v4f alpha = {1.0009765625f, 1.0009765625f, 1.0009765625f, 1.0009765625f};
    for (int i = 0; i < N_SMALL; i += 4) {
        v4f x = *reinterpret_cast<const v4f *>(&f32_a[i]);
        v4f y = *reinterpret_cast<const v4f *>(&f32_b[i]);
        *reinterpret_cast<v4f *>(&f32_out[i]) = alpha * x + y;
    }
    return static_cast<double>(f32_out[0]) + static_cast<double>(f32_out[N_SMALL / 2]) +
           static_cast<double>(f32_out[N_SMALL - 1]);
}

} // namespace codegen

namespace {

namespace c = codegen;
namespace w = work;

constexpr const char *AL = "array loops";
constexpr const char *GC = "general codegen";
constexpr const char *CG = "codegen";
constexpr const char *WL = "workload";

constexpr bench::Kernel registry[] = {
    {"f32_saxpy", c::f32_saxpy, 100, 0.0, AL, CG},
    {"f64_dot", c::f64_dot, 100, 0.0, AL, CG},
    {"i32_madd", c::i32_madd, 100, 0.0, AL, CG},
    {"u8_count", c::u8_count, 50, 0.0, AL, CG},
    {"u64_fnv1a", c::u64_fnv1a, 10, 0.0, AL, CG},
    {"i32_filter_sum", c::i32_filter_sum, 100, 0.0, AL, CG},
    {"i64_prefix_sum", c::i64_prefix_sum, 100, 0.0, AL, CG},
    {"f32_matmul", c::f32_matmul, 10, 1e-4, AL, CG},
    {"f32_stencil", c::f32_stencil, 100, 0.0, AL, CG},
    {"u8_to_f32", c::u8_to_f32, 100, 0.0, AL, CG},
    {"u8_sum", c::u8_sum, 50, 0.0, AL, CG},
    {"bulk_copy", c::bulk_copy, 100, 0.0, AL, CG},
    {"copy_short", c::copy_short, 50, 0.0, AL, CG},
    {"limb_add", c::limb_add, 100, 0.0, AL, CG},
    {"hash_mix", c::hash_mix, 50, 0.0, AL, CG},
    {"vec_saxpy", c::vec_saxpy, 100, 0.0, AL, CG},

    {"call_indirect", c::call_indirect, 50, 0.0, GC, CG},
    {"sort_blocks", c::sort_blocks, 20, 0.0, GC, CG},
    {"str_search", c::str_search, 20, 0.0, GC, CG},
    {"binsearch", c::binsearch, 20, 0.0, GC, CG},
    {"call_direct", c::call_direct, 50, 0.0, GC, CG},
    {"rec_return", c::rec_return, 5, 0.0, GC, CG},
    {"rec_update", c::rec_update, 100, 0.0, GC, CG},
    {"op_dispatch", c::op_dispatch, 10, 0.0, GC, CG},
    {"parse_ints", c::parse_ints, 10, 0.0, GC, CG},
    {"tree_sum", c::tree_sum, 20, 0.0, GC, CG},
    {"cb_crossed", c::cb_crossed, 20, 0.0, GC, CG},
    {"cb_platform", c::cb_platform, 20, 0.0, GC, CG},

    {"json_parse", w::json_parse::run, 2, 0.0, "text", WL},
    {"regex_match", w::regex_match::run, 1, 0.0, "text", WL},
    {"word_freq", w::word_freq::run, 1, 0.0, "text", WL},
    {"text_format", w::text_format::run, 1, 0.0, "text", WL},
    {"lz_compress", w::lz_compress::run, 2, 0.0, "text", WL},
    {"hash_map", w::hash_map::run, 1, 0.0, "systems", WL},
    {"sort_records", w::sort_records::run, 1, 0.0, "systems", WL},
    {"binary_trees", w::binary_trees::run, 1, 0.0, "systems", WL},
    {"binary_trees_stack", w::binary_trees_stack::run, 1, 0.0, "systems", WL},
    {"bytecode_vm", w::bytecode_vm::run, 1, 0.0, "systems", WL},
    {"nbody", w::nbody::run, 2, 1e-9, "numeric", WL},
    {"ray_trace", w::ray_trace::run, 2, 1e-9, "numeric", WL},
    {"matrix_lu", w::matrix_lu::run, 10, 1e-9, "numeric", WL},
};

} // namespace

namespace bench {

std::span<const Kernel> kernels() { return registry; }

void init() {
    codegen::init();
    work::init();
}

} // namespace bench
