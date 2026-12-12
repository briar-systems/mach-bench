// the codegen kernels, lang/c/kernels.c statement for statement. every array is
// read and written through an unbounded array pointer, *[*]T, which hare
// indexes without a bounds check: its unchecked spelling

export fn f32_saxpy() f64 = {
	const a = &f32_a: *[*]f32, b = &f32_b: *[*]f32, out = &f32_out: *[*]f32;
	const alpha = 1.0009765625f32;
	for (let i = 0z; i < N_SMALL; i += 1) {
		out[i] = alpha * a[i] + b[i];
	};
	return out[0]: f64 + out[N_SMALL / 2]: f64 + out[N_SMALL - 1]: f64;
};

export fn f64_dot() f64 = {
	const a = &f64_a: *[*]f64, b = &f64_b: *[*]f64;
	let acc = 0.0;
	for (let i = 0z; i < N_SMALL; i += 1) {
		acc += a[i] * b[i];
	};
	return acc;
};

export fn i32_madd() f64 = {
	const a = &i32_a: *[*]i32, b = &i32_b: *[*]i32;
	let acc = 0i64;
	for (let i = 0z; i < N_SMALL; i += 1) {
		acc += a[i]: i64 * b[i]: i64;
	};
	return acc: f64;
};

export fn u8_count() f64 = {
	const a = &u8_a: *[*]u8;
	let n = 0i64;
	for (let i = 0z; i < N_BYTES; i += 1) {
		if (a[i] > 127) n += 1;
	};
	return n: f64;
};

export fn u64_fnv1a() f64 = {
	const a = &u8_a: *[*]u8;
	let h: u64 = 0xCBF29CE484222325;
	for (let i = 0z; i < N_BYTES; i += 1) {
		h ^= a[i]: u64;
		h *= 0x100000001B3;
	};
	return (h % 1000000007): f64;
};

export fn i32_filter_sum() f64 = {
	const a = &i32_a: *[*]i32, b = &i32_b: *[*]i32;
	let acc = 0i64;
	for (let i = 0z; i < N_SMALL; i += 1) {
		if (a[i] > b[i]) acc += a[i];
	};
	return acc: f64;
};

export fn i64_prefix_sum() f64 = {
	const a = &i32_a: *[*]i32, out = &i64_out: *[*]i64;
	let run = 0i64;
	for (let i = 0z; i < N_SMALL; i += 1) {
		run += a[i];
		out[i] = run;
	};
	return out[N_SMALL - 1]: f64;
};

export fn f32_matmul() f64 = {
	const a = &mat_a: *[*]f32, b = &mat_b: *[*]f32, out = &mat_out: *[*]f32;
	for (let i = 0z; i < MAT_N * MAT_N; i += 1) out[i] = 0.0;
	for (let i = 0z; i < MAT_N; i += 1) {
		for (let k = 0z; k < MAT_N; k += 1) {
			const aik = a[i * MAT_N + k];
			for (let j = 0z; j < MAT_N; j += 1) {
				out[i * MAT_N + j] += aik * b[k * MAT_N + j];
			};
		};
	};
	return out[0]: f64 + out[MAT_N * MAT_N - 1]: f64;
};

export fn f32_stencil() f64 = {
	const a = &f32_a: *[*]f32, out = &f32_out: *[*]f32;
	for (let i = 1z; i < N_SMALL - 1; i += 1) {
		out[i] = (a[i - 1] + a[i]) + a[i + 1];
	};
	return out[1]: f64 + out[N_SMALL / 2]: f64 + out[N_SMALL - 2]: f64;
};

export fn u8_to_f32() f64 = {
	const a = &u8_a: *[*]u8, out = &f32_out: *[*]f32;
	for (let i = 0z; i < N_SMALL; i += 1) {
		out[i] = a[i]: f32 * (1.0f32 / 256.0f32);
	};
	return out[0]: f64 + out[N_SMALL / 2]: f64 + out[N_SMALL - 1]: f64;
};

export fn u8_sum() f64 = {
	const a = &u8_a: *[*]u8;
	let acc = 0i64;
	for (let i = 0z; i < N_BYTES; i += 1) {
		acc += a[i]: i64;
	};
	return acc: f64;
};

export fn bulk_copy() f64 = {
	const a = &u8_a: *[*]u8, out = &u8_out: *[*]u8;
	for (let i = 0z; i < N_BYTES; i += 1) {
		out[i] = a[i];
	};
	return out[0]: f64 + out[N_BYTES / 2]: f64 + out[N_BYTES - 1]: f64;
};

export fn copy_short() f64 = {
	const a = &u8_a: *[*]u8, out = &u8_out: *[*]u8;
	let total = 0i64;
	for (let r = 0z; r < N_BYTES / 64; r += 1) {
		const n = 8 + (a[r] & 31): size;
		const src = &a[r * 64]: *[*]u8;
		const dst = &out[r * 64]: *[*]u8;
		for (let j = 0z; j < n; j += 1) {
			dst[j] = src[j];
		};
		total += n: i64;
	};
	return total: f64 + out[N_BYTES - 64]: f64;
};

export fn limb_add() f64 = {
	const a = &limb_a: *[*]u64, b = &limb_b: *[*]u64, out = &limb_out: *[*]u64;
	let carry = 0u64;
	let fold = 0u64;
	for (let i = 0z; i < N_LIMB; i += 1) {
		const s = a[i] + b[i];
		const c1: u64 = if (s < a[i]) 1 else 0;
		const t = s + carry;
		const c2: u64 = if (t < s) 1 else 0;
		out[i] = t;
		fold ^= t;
		carry = c1 | c2;
	};
	return (fold % 1000000007): f64 + carry: f64;
};

export fn hash_mix() f64 = {
	const a = &limb_a: *[*]u64;
	let h: u64 = 0x9E3779B97F4A7C15;
	for (let i = 0z; i < N_LIMB; i += 1) {
		let k = a[i] * 0x87C37B91114253D5;
		k = (k << 31) | (k >> 33);
		k = k * 0x4CF5AD432745937F;
		h = h ^ k;
		h = (h << 27) | (h >> 37);
		h = h * 5 + 0x52DCE729;
	};
	return (h % 1000000007): f64;
};

type step_fn = fn(v: i32) i32;
fn step_add(v: i32) i32 = v + 1;
fn step_mul(v: i32) i32 = v * 2;
let steps: [2]*step_fn = [&step_add, &step_mul];

export fn call_indirect() f64 = {
	const a = &i32_a: *[*]i32, st = &steps: *[*]*step_fn;
	let acc = 0i64;
	for (let i = 0z; i < N_SMALL; i += 1) {
		acc += st[(a[i] & 1): size](a[i] & 0xFF);
	};
	return acc: f64;
};

export fn sort_blocks() f64 = {
	const a = &i32_a: *[*]i32, buf = &sortbuf: *[*]i32;
	for (let i = 0z; i < N_SORT; i += 1) buf[i] = a[i];
	for (let b = 0z; b < N_SORT; b += SORT_BLOCK) {
		for (let i = b + 1; i < b + SORT_BLOCK; i += 1) {
			const v = buf[i];
			let j = i: i64 - 1;
			for (j >= b: i64 && buf[j] > v) {
				buf[j + 1] = buf[j];
				j -= 1;
			};
			buf[j + 1] = v;
		};
	};
	let acc = 0i64;
	for (let i = 0z; i < N_SORT; i += 1) acc += (i + 1): i64 * buf[i];
	return acc: f64;
};

export fn str_search() f64 = {
	const a = &u8_a: *[*]u8, nd = &needle: *[*]u8;
	let found = -1i64;
	for (let i = 0z; i + NEEDLE_LEN <= N_BYTES; i += 1) {
		let k = 0z;
		for (k < NEEDLE_LEN && a[i + k] == nd[k]) k += 1;
		if (k == NEEDLE_LEN) {
			found = i: i64;
			break;
		};
	};
	return found: f64;
};

export fn binsearch() f64 = {
	const a = &i32_a: *[*]i32, sorted = &sorted_a: *[*]i32;
	let acc = 0i64;
	for (let q = 0z; q < N_QUERY; q += 1) {
		const key = (a[q] * 17 + q: i32 * 3) % (2 * N_SMALL): i32;
		let lo = 0i64, hi = N_SMALL: i64 - 1, res = -1i64;
		for (lo <= hi) {
			const mid = (lo + hi) / 2;
			if (sorted[mid] == key) {
				res = mid;
				break;
			};
			if (sorted[mid] < key) lo = mid + 1 else hi = mid - 1;
		};
		acc += res;
	};
	return acc: f64;
};

// harec and qbe inline nothing, so every call here is a real one
fn step_scale(v: i32, k: i32) i32 = v * k + 1;

export fn call_direct() f64 = {
	const a = &i32_a: *[*]i32, b = &i32_b: *[*]i32;
	let acc = 0i64;
	for (let i = 0z; i < N_SMALL; i += 1) {
		acc += step_scale(a[i], b[i]);
	};
	return acc: f64;
};

// a hare function has the platform's calling convention, so cb_crossed and
// cb_platform are the same code, as in C
type compare_fn = fn(a: const *opaque, b: const *opaque) int;

fn cmp_i32(a: const *opaque, b: const *opaque) int = {
	const x = *(a: const *i32), y = *(b: const *i32);
	if (x < y) {
		return -1;
	} else if (x > y) {
		return 1;
	};
	return 0;
};

let cmp_ref: *compare_fn = &cmp_i32;

fn consume(cmp: *compare_fn, a: *[*]i32, n: i64) i64 = {
	let acc = 0i64;
	for (let i = 0i64; i + 1 < n; i += 1) {
		acc += cmp(&a[i], &a[i + 1]): i64 * (i & 7);
	};
	return acc;
};

export fn cb_crossed() f64 = consume(cmp_ref, &i32_a: *[*]i32, N_SMALL: i64): f64;
export fn cb_platform() f64 = consume(cmp_ref, &i32_a: *[*]i32, N_SMALL: i64): f64;

type box = struct {
	a: i64,
	b: i64,
	c: i64,
	d: i64,
	e: i64,
};

fn box_make(v: i32) box = box {
	a = v: i64,
	b = v: i64 * 2,
	c = (v + 3): i64,
	d = (v ^ 5): i64,
	e = 1,
};

fn box_step(x: box) box = {
	let y = x;
	y.a = x.a + x.e;
	y.e = x.e + x.b;
	return y;
};

export fn rec_return() f64 = {
	const a = &i32_a: *[*]i32;
	let acc = 0i64;
	for (let i = 0z; i < N_SMALL; i += 1) {
		const b0 = box_make(a[i]);
		const b1 = box_step(b0);
		const b2 = box_step(b1);
		acc += b2.a + b2.e;
	};
	return acc: f64;
};

export fn rec_update() f64 = {
	const p = &bodies: *[*]body;
	const dt = 0.00390625f32;
	for (let i = 0z; i < N_PART; i += 1) {
		p[i].nx = p[i].x + p[i].vx * dt;
		p[i].ny = p[i].y + p[i].vy * dt;
		p[i].nz = p[i].z + p[i].vz * dt;
	};
	return p[0].nx: f64 + p[N_PART / 2].ny: f64 + p[N_PART - 1].nz: f64;
};

export fn op_dispatch() f64 = {
	const a = &u8_a: *[*]u8;
	let acc = 0i64;
	let reg = 1i64;
	for (let i = 0z; i < N_BYTES; i += 1) {
		const op = a[i] & 15;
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
		};
	};
	return acc: f64;
};

export fn parse_ints() f64 = {
	const t = &text: *[*]u8;
	let sum = 0i64;
	let count = 0i64;
	let i = 0z;
	for (i < N_TEXT) {
		for (i < N_TEXT && t[i] == 32) {
			i += 1;
		};
		if (i >= N_TEXT) {
			break;
		};
		let v = 0i64;
		for (i < N_TEXT && t[i] >= 48 && t[i] <= 57) {
			v = v * 10 + (t[i] - 48): i64;
			i += 1;
		};
		sum += v;
		count += 1;
	};
	return (sum + count): f64;
};

fn tree_walk(n: i32) i64 = {
	if (n < 0) return 0;
	const nd = &nodes: *[*]node;
	return nd[n].val: i64 + tree_walk(nd[n].left) + tree_walk(nd[n].right);
};

export fn tree_sum() f64 = tree_walk(tree_root): f64;
