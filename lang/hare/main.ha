// the hare harness: runs every registered kernel and writes one line per
// kernel in the result protocol of doc/languages.md
//
//	<name>\t<best_ns>\t<iters>\t<checksum>\t<tol>\t<group>\t<tier>
//
// the kernels are modules of their own, and neither harec nor qbe inlines a
// call, so the timing loop never sees through one

use bufio;
use codegen;
use fmt;
use os;
use strconv;
use time;
use work::binary_trees;
use work::binary_trees_stack;
use work::bytecode_vm;
use work::hash_map;
use work::json_parse;
use work::lz_compress;
use work::matrix_lu;
use work::nbody;
use work::ray_trace;
use work::regex_match;
use work::sort_records;
use work::text_format;
use work::word_freq;

def DEFAULT_REPS: int = 7;

type kernel = struct {
	name: str,
	run: *fn() f64,
	iters: int,
	tol: f64,
	group: str,
	tier: str,
};

def AL: str = "array loops";
def GC: str = "general codegen";
def CG: str = "codegen";
def WL: str = "workload";

// vec_saxpy is absent: hare has no vector type
const kernels: [_]kernel = [
	kernel { name = "f32_saxpy", run = &codegen::f32_saxpy, iters = 100, tol = 0.0, group = AL, tier = CG },
	kernel { name = "f64_dot", run = &codegen::f64_dot, iters = 100, tol = 0.0, group = AL, tier = CG },
	kernel { name = "i32_madd", run = &codegen::i32_madd, iters = 100, tol = 0.0, group = AL, tier = CG },
	kernel { name = "u8_count", run = &codegen::u8_count, iters = 50, tol = 0.0, group = AL, tier = CG },
	kernel { name = "u64_fnv1a", run = &codegen::u64_fnv1a, iters = 10, tol = 0.0, group = AL, tier = CG },
	kernel { name = "i32_filter_sum", run = &codegen::i32_filter_sum, iters = 100, tol = 0.0, group = AL, tier = CG },
	kernel { name = "i64_prefix_sum", run = &codegen::i64_prefix_sum, iters = 100, tol = 0.0, group = AL, tier = CG },
	kernel { name = "f32_matmul", run = &codegen::f32_matmul, iters = 10, tol = 1.0e-4, group = AL, tier = CG },
	kernel { name = "f32_stencil", run = &codegen::f32_stencil, iters = 100, tol = 0.0, group = AL, tier = CG },
	kernel { name = "u8_to_f32", run = &codegen::u8_to_f32, iters = 100, tol = 0.0, group = AL, tier = CG },
	kernel { name = "u8_sum", run = &codegen::u8_sum, iters = 50, tol = 0.0, group = AL, tier = CG },
	kernel { name = "bulk_copy", run = &codegen::bulk_copy, iters = 100, tol = 0.0, group = AL, tier = CG },
	kernel { name = "copy_short", run = &codegen::copy_short, iters = 50, tol = 0.0, group = AL, tier = CG },
	kernel { name = "limb_add", run = &codegen::limb_add, iters = 100, tol = 0.0, group = AL, tier = CG },
	kernel { name = "hash_mix", run = &codegen::hash_mix, iters = 50, tol = 0.0, group = AL, tier = CG },

	kernel { name = "call_indirect", run = &codegen::call_indirect, iters = 50, tol = 0.0, group = GC, tier = CG },
	kernel { name = "sort_blocks", run = &codegen::sort_blocks, iters = 20, tol = 0.0, group = GC, tier = CG },
	kernel { name = "str_search", run = &codegen::str_search, iters = 20, tol = 0.0, group = GC, tier = CG },
	kernel { name = "binsearch", run = &codegen::binsearch, iters = 20, tol = 0.0, group = GC, tier = CG },
	kernel { name = "call_direct", run = &codegen::call_direct, iters = 50, tol = 0.0, group = GC, tier = CG },
	kernel { name = "rec_return", run = &codegen::rec_return, iters = 5, tol = 0.0, group = GC, tier = CG },
	kernel { name = "rec_update", run = &codegen::rec_update, iters = 100, tol = 0.0, group = GC, tier = CG },
	kernel { name = "op_dispatch", run = &codegen::op_dispatch, iters = 10, tol = 0.0, group = GC, tier = CG },
	kernel { name = "parse_ints", run = &codegen::parse_ints, iters = 10, tol = 0.0, group = GC, tier = CG },
	kernel { name = "tree_sum", run = &codegen::tree_sum, iters = 20, tol = 0.0, group = GC, tier = CG },
	kernel { name = "cb_crossed", run = &codegen::cb_crossed, iters = 20, tol = 0.0, group = GC, tier = CG },
	kernel { name = "cb_platform", run = &codegen::cb_platform, iters = 20, tol = 0.0, group = GC, tier = CG },

	kernel { name = "json_parse", run = &json_parse::run, iters = 2, tol = 0.0, group = "text", tier = WL },
	kernel { name = "regex_match", run = &regex_match::run, iters = 1, tol = 0.0, group = "text", tier = WL },
	kernel { name = "word_freq", run = &word_freq::run, iters = 1, tol = 0.0, group = "text", tier = WL },
	kernel { name = "text_format", run = &text_format::run, iters = 1, tol = 0.0, group = "text", tier = WL },
	kernel { name = "lz_compress", run = &lz_compress::run, iters = 2, tol = 0.0, group = "text", tier = WL },
	kernel { name = "hash_map", run = &hash_map::run, iters = 1, tol = 0.0, group = "systems", tier = WL },
	kernel { name = "sort_records", run = &sort_records::run, iters = 1, tol = 0.0, group = "systems", tier = WL },
	kernel { name = "binary_trees", run = &binary_trees::run, iters = 1, tol = 0.0, group = "systems", tier = WL },
	kernel { name = "binary_trees_stack", run = &binary_trees_stack::run, iters = 1, tol = 0.0, group = "systems", tier = WL },
	kernel { name = "bytecode_vm", run = &bytecode_vm::run, iters = 1, tol = 0.0, group = "systems", tier = WL },
	kernel { name = "nbody", run = &nbody::run, iters = 2, tol = 1.0e-9, group = "numeric", tier = WL },
	kernel { name = "ray_trace", run = &ray_trace::run, iters = 2, tol = 1.0e-9, group = "numeric", tier = WL },
	kernel { name = "matrix_lu", run = &matrix_lu::run, iters = 10, tol = 1.0e-9, group = "numeric", tier = WL },
];

// keeps the results alive: nothing in harec or qbe removes a call whose
// value is stored to a global
let sink: f64 = 0.0;

fn time_kernel(run: *fn() f64, iters: int, checksum: *f64) i64 = {
	let acc = 0.0, last = 0.0;
	const t0 = time::now(time::clock::MONOTONIC);
	for (let i = 0; i < iters; i += 1) {
		last = run();
		acc += last;
	};
	const elapsed = time::diff(t0, time::now(time::clock::MONOTONIC));
	// acc only keeps the calls alive; the checksum is the last call's own value
	sink = acc;
	*checksum = last;
	return elapsed;
};

export fn main() void = {
	let reps = DEFAULT_REPS;
	if (len(os::args) > 1) {
		match (strconv::stoi(os::args[1])) {
		case let n: int =>
			if (n >= 1) reps = n;
		case => void;
		};
	};

	codegen::init();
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

	let wbuf: [4096]u8 = [0...];
	let out = bufio::init(os::stdout, [], wbuf);
	for (let k .. kernels) {
		let checksum = 0.0;
		// one untimed warmup pass to fault in pages and settle the caches
		time_kernel(k.run, k.iters, &checksum);
		let best = 0i64;
		for (let r = 0; r < reps; r += 1) {
			const ns = time_kernel(k.run, k.iters, &checksum);
			if (r == 0 || ns < best) best = ns;
		};
		fmt::fprintf(&out, "{}\t{}\t{}\t{}\t{}\t{}\t{}\n", k.name, best, k.iters, checksum, k.tol, k.group, k.tier)!;
	};
	bufio::flush(&out)!;
};
