//! the kernels and the registry, a crate of their own so the timing loop in
//! main.rs cannot inline through them. built without LTO for the same reason.
//! the codegen kernels are in codegen.rs and the workloads under work/

pub mod codegen;
pub mod work;

/// xorshift64*, the shared generator every language implements
#[inline]
pub fn rand(state: &mut u64) -> u64 {
    let mut x = *state;
    x ^= x >> 12;
    x ^= x << 25;
    x ^= x >> 27;
    *state = x;
    x.wrapping_mul(0x2545F4914F6CDD1D)
}

/// a registered kernel: the same name, iters, tol, group and tier on every side
pub struct Kernel {
    pub name: &'static str,
    pub run: fn() -> f64,
    pub iters: u32,
    pub tol: f64,
    pub group: &'static str,
    pub tier: &'static str,
}

const fn k(name: &'static str, run: fn() -> f64, iters: u32, tol: f64, group: &'static str, tier: &'static str) -> Kernel {
    Kernel { name, run, iters, tol, group, tier }
}

const AL: &str = "array loops";
const GC: &str = "general codegen";
const CG: &str = "codegen";
const WL: &str = "workload";

use codegen as c;
use work as w;

pub static KERNELS: &[Kernel] = &[
    k("f32_saxpy", c::f32_saxpy, 100, 0.0, AL, CG),
    k("f64_dot", c::f64_dot, 100, 0.0, AL, CG),
    k("i32_madd", c::i32_madd, 100, 0.0, AL, CG),
    k("u8_count", c::u8_count, 50, 0.0, AL, CG),
    k("u64_fnv1a", c::u64_fnv1a, 10, 0.0, AL, CG),
    k("i32_filter_sum", c::i32_filter_sum, 100, 0.0, AL, CG),
    k("i64_prefix_sum", c::i64_prefix_sum, 100, 0.0, AL, CG),
    k("f32_matmul", c::f32_matmul, 10, 1e-4, AL, CG),
    k("f32_stencil", c::f32_stencil, 100, 0.0, AL, CG),
    k("u8_to_f32", c::u8_to_f32, 100, 0.0, AL, CG),
    k("u8_sum", c::u8_sum, 50, 0.0, AL, CG),
    k("bulk_copy", c::bulk_copy, 100, 0.0, AL, CG),
    k("copy_short", c::copy_short, 50, 0.0, AL, CG),
    k("limb_add", c::limb_add, 100, 0.0, AL, CG),
    k("hash_mix", c::hash_mix, 50, 0.0, AL, CG),
    k("call_indirect", c::call_indirect, 50, 0.0, GC, CG),
    k("sort_blocks", c::sort_blocks, 20, 0.0, GC, CG),
    k("str_search", c::str_search, 20, 0.0, GC, CG),
    k("binsearch", c::binsearch, 20, 0.0, GC, CG),
    k("call_direct", c::call_direct, 50, 0.0, GC, CG),
    k("rec_return", c::rec_return, 5, 0.0, GC, CG),
    k("rec_update", c::rec_update, 100, 0.0, GC, CG),
    k("op_dispatch", c::op_dispatch, 10, 0.0, GC, CG),
    k("parse_ints", c::parse_ints, 10, 0.0, GC, CG),
    k("tree_sum", c::tree_sum, 20, 0.0, GC, CG),
    k("cb_crossed", c::cb_crossed, 20, 0.0, GC, CG),
    k("cb_platform", c::cb_platform, 20, 0.0, GC, CG),
    k("json_parse", w::json_parse::run, 2, 0.0, "text", WL),
    k("regex_match", w::regex_match::run, 1, 0.0, "text", WL),
    k("word_freq", w::word_freq::run, 1, 0.0, "text", WL),
    k("text_format", w::text_format::run, 1, 0.0, "text", WL),
    k("lz_compress", w::lz_compress::run, 2, 0.0, "text", WL),
    k("hash_map", w::hash_map::run, 1, 0.0, "systems", WL),
    k("sort_records", w::sort_records::run, 1, 0.0, "systems", WL),
    k("binary_trees", w::binary_trees::run, 1, 0.0, "systems", WL),
    k("binary_trees_stack", w::binary_trees_stack::run, 1, 0.0, "systems", WL),
    k("bytecode_vm", w::bytecode_vm::run, 1, 0.0, "systems", WL),
    k("nbody", w::nbody::run, 2, 1e-9, "numeric", WL),
    k("ray_trace", w::ray_trace::run, 2, 1e-9, "numeric", WL),
    k("matrix_lu", w::matrix_lu::run, 10, 1e-9, "numeric", WL),
];

/// fill every input, the codegen arrays first, then each workload from its own seed
pub fn init() {
    codegen::init();
    work::init();
}
