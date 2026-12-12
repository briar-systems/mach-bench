// the codegen inputs, filled by the shared generator in the shared draw order
// of lang/c/kernels.c, so every language sees bit-identical inputs

use shared;

// working-set sizes, shared with lang/c/bench.h
def N_SMALL: size = 65536;
def N_BYTES: size = 262144;
def MAT_N: size = 96;
def N_PART: size = 16384;
def N_SORT: size = 4096;
def SORT_BLOCK: size = 64;
def N_QUERY: size = 8192;
def NEEDLE_AT: size = 200000;
def NEEDLE_LEN: size = 8;
def N_LIMB: size = 32768;
def N_TREE: size = 16384;
def N_TEXT: size = 262144;

// a particle with a slot for its next position, so an update stores back
// without changing its own inputs
type body = struct {
	x: f32, y: f32, z: f32,
	vx: f32, vy: f32, vz: f32,
	nx: f32, ny: f32, nz: f32,
};

// a binary tree node linked by index, -1 for no child
type node = struct {
	left: i32,
	right: i32,
	val: i32,
};

let f32_a: [N_SMALL]f32 = [0.0...];
let f32_b: [N_SMALL]f32 = [0.0...];
let f32_out: [N_SMALL]f32 = [0.0...];
let f64_a: [N_SMALL]f64 = [0.0...];
let f64_b: [N_SMALL]f64 = [0.0...];
let i32_a: [N_SMALL]i32 = [0...];
let i32_b: [N_SMALL]i32 = [0...];
let i64_out: [N_SMALL]i64 = [0...];
let u8_a: [N_BYTES]u8 = [0...];
let mat_a: [MAT_N * MAT_N]f32 = [0.0...];
let mat_b: [MAT_N * MAT_N]f32 = [0.0...];
let mat_out: [MAT_N * MAT_N]f32 = [0.0...];
let sortbuf: [N_SORT]i32 = [0...];
let sorted_a: [N_SMALL]i32 = [0...];
let needle: [NEEDLE_LEN]u8 = [0...];
let limb_a: [N_LIMB]u64 = [0...];
let limb_b: [N_LIMB]u64 = [0...];
let limb_out: [N_LIMB]u64 = [0...];
let u8_out: [N_BYTES]u8 = [0...];
let bodies: [N_PART]body = [body { ... }...];
let nodes: [N_TREE]node = [node { ... }...];
let tree_root: i32 = 0;
let text: [N_TEXT]u8 = [0...];

fn byte(s: *u64) u64 = shared::rand(s) & 0xFF;

// fill every input from the fixed seed
export fn init() void = {
	let s: u64 = 0x9E3779B97F4A7C15;

	for (let i = 0z; i < N_SMALL; i += 1) {
		f32_a[i] = byte(&s): f32 * (1.0f32 / 256.0f32);
		f32_b[i] = byte(&s): f32 * (1.0f32 / 256.0f32);
		f64_a[i] = byte(&s): f64 * (1.0 / 256.0);
		f64_b[i] = byte(&s): f64 * (1.0 / 256.0);
		i32_a[i] = byte(&s): i32;
		i32_b[i] = byte(&s): i32;
	};
	for (let i = 0z; i < N_BYTES; i += 1) {
		u8_a[i] = byte(&s): u8;
	};
	for (let i = 0z; i < MAT_N * MAT_N; i += 1) {
		mat_a[i] = byte(&s): f32 * (1.0f32 / 256.0f32);
		mat_b[i] = byte(&s): f32 * (1.0f32 / 256.0f32);
	};
	for (let i = 0z; i < N_PART; i += 1) {
		bodies[i].x = byte(&s): f32 * (1.0f32 / 256.0f32);
		bodies[i].y = byte(&s): f32 * (1.0f32 / 256.0f32);
		bodies[i].z = byte(&s): f32 * (1.0f32 / 256.0f32);
		bodies[i].vx = byte(&s): f32 * (1.0f32 / 256.0f32);
		bodies[i].vy = byte(&s): f32 * (1.0f32 / 256.0f32);
		bodies[i].vz = byte(&s): f32 * (1.0f32 / 256.0f32);
	};

	for (let i = 0z; i < N_SMALL; i += 1) {
		sorted_a[i] = 2 * i: i32;
	};

	for (let i = 0z; i < NEEDLE_LEN; i += 1) {
		needle[i] = u8_a[NEEDLE_AT + i];
	};

	for (let i = 0z; i < N_LIMB; i += 1) {
		limb_a[i] = shared::rand(&s);
		limb_b[i] = shared::rand(&s);
	};

	// a complete binary tree stored in shuffled order, i64_out the
	// permutation scratch
	for (let i = 0z; i < N_TREE; i += 1) {
		i64_out[i] = i: i64;
	};
	for (let i = N_TREE - 1; i > 0; i -= 1) {
		const j = (shared::rand(&s) % (i + 1): u64): size;
		const t = i64_out[i];
		i64_out[i] = i64_out[j];
		i64_out[j] = t;
	};
	for (let k = 0z; k < N_TREE; k += 1) {
		const n = i64_out[k]: size;
		nodes[n].left = -1;
		nodes[n].right = -1;
		if (2 * k + 1 < N_TREE) nodes[n].left = i64_out[2 * k + 1]: i32;
		if (2 * k + 2 < N_TREE) nodes[n].right = i64_out[2 * k + 2]: i32;
		nodes[n].val = byte(&s): i32;
	};
	tree_root = i64_out[0]: i32;

	// decimal integers of one to six digits, each followed by a space, then
	// spaces to the end
	let pos = 0z;
	for (pos + 7 <= N_TEXT) {
		const n = 1 + (shared::rand(&s) % 6): size;
		for (let j = 0z; j < n; j += 1) {
			text[pos] = (48 + shared::rand(&s) % 10): u8;
			pos += 1;
		};
		text[pos] = 32;
		pos += 1;
	};
	for (pos < N_TEXT) {
		text[pos] = 32;
		pos += 1;
	};
};
