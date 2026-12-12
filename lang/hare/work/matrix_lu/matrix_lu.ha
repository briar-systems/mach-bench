// matrix_lu: a small linear-algebra pipeline on 96x96 f64 matrices. a product
// of two inputs is made symmetric and diagonally dominant, factored by LU with
// partial pivoting, and solved against a right-hand side. every matrix is a
// slice allocated for the call

use math;
use shared;

def N: size = 96;

let lu_a: []f64 = [];
let lu_b: []f64 = [];
let lu_rhs: []f64 = [];

export fn init() void = {
	let s: u64 = 0x4C554D4154;
	lu_a = alloc([0.0...], N * N)!;
	lu_b = alloc([0.0...], N * N)!;
	for (let i = 0z; i < N * N; i += 1) {
		lu_a[i] = (shared::rand(&s) % 2001): f64 / 1000.0 - 1.0;
		lu_b[i] = (shared::rand(&s) % 2001): f64 / 1000.0 - 1.0;
	};
	lu_rhs = alloc([0.0...], N)!;
	for (let i = 0z; i < N; i += 1) lu_rhs[i] = (shared::rand(&s) % 1001): f64 / 100.0;
};

fn solve() (f64 | nomem) = {
	const n = N;
	let m: []f64 = alloc([0.0...], n * n)?;
	defer free(m);
	let s: []f64 = alloc([0.0...], n * n)?;
	defer free(s);
	let x: []f64 = alloc([0.0...], n)?;
	defer free(x);
	let perm: []size = alloc([0...], n)?;
	defer free(perm);

	for (let i = 0z; i < n; i += 1) {
		for (let k = 0z; k < n; k += 1) {
			const aik = lu_a[i * n + k];
			for (let j = 0z; j < n; j += 1) m[i * n + j] += aik * lu_b[k * n + j];
		};
	};
	for (let i = 0z; i < n; i += 1) {
		for (let j = 0z; j < n; j += 1) s[i * n + j] = m[i * n + j] + m[j * n + i];
		s[i * n + i] += 4.0 * n: f64;
	};

	for (let i = 0z; i < n; i += 1) perm[i] = i;
	for (let k = 0z; k < n; k += 1) {
		let p = k;
		let big = math::absf64(s[k * n + k]);
		for (let i = k + 1; i < n; i += 1) {
			const v = math::absf64(s[i * n + k]);
			if (v > big) {
				big = v;
				p = i;
			};
		};
		if (p != k) {
			for (let j = 0z; j < n; j += 1) {
				const t = s[k * n + j];
				s[k * n + j] = s[p * n + j];
				s[p * n + j] = t;
			};
			const t = perm[k];
			perm[k] = perm[p];
			perm[p] = t;
		};
		for (let i = k + 1; i < n; i += 1) {
			const f = s[i * n + k] / s[k * n + k];
			s[i * n + k] = f;
			for (let j = k + 1; j < n; j += 1) s[i * n + j] -= f * s[k * n + j];
		};
	};

	for (let i = 0z; i < n; i += 1) {
		let v = lu_rhs[perm[i]];
		for (let j = 0z; j < i; j += 1) v -= s[i * n + j] * x[j];
		x[i] = v;
	};
	for (let i = n; i > 0; i -= 1) {
		const r = i - 1;
		let v = x[r];
		for (let j = r + 1; j < n; j += 1) v -= s[r * n + j] * x[j];
		x[r] = v / s[r * n + r];
	};

	let sum = 0.0;
	for (let i = 0z; i < n; i += 1) sum += x[i] * (i + 1): f64;
	return sum;
};

export fn run() f64 = {
	match (solve()) {
	case let v: f64 =>
		return v;
	case nomem =>
		return -1.0;
	};
};
