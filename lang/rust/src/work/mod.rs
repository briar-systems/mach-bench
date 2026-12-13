//! the workload tier: one ordinary Rust program per module, each with an init
//! that builds its input from its own seed and a run that does the whole job.
//! see doc/kernels.md

pub mod binary_trees;
pub mod binary_trees_stack;
pub mod bytecode_vm;
pub mod hash_map;
pub mod json_parse;
pub mod lz_compress;
pub mod matrix_lu;
pub mod nbody;
pub mod ray_trace;
pub mod regex_match;
pub mod sort_records;
pub mod text_format;
pub mod word_freq;

/// the 64-bit FNV-1a offset basis
pub const FNV_BASIS: u64 = 0xCBF29CE484222325;

/// FNV-1a over bytes, the hash each workload folds its output into
pub fn fnv1a(h: u64, data: &[u8]) -> u64 {
    data.iter().fold(h, |h, &b| (h ^ b as u64).wrapping_mul(0x100000001B3))
}

pub fn init() {
    json_parse::init();
    regex_match::init();
    word_freq::init();
    text_format::init();
    lz_compress::init();
    hash_map::init();
    sort_records::init();
    binary_trees::init();
    binary_trees_stack::init();
    bytecode_vm::init();
    nbody::init();
    ray_trace::init();
    matrix_lu::init();
}
