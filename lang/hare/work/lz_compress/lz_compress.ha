// lz_compress: an LZ77 compressor in the style of LZ4's fast mode, a hash of
// the next four bytes finding the last place they occurred, then the matching
// decompressor, over 256 KB of text in slices. the round trip is checked byte
// for byte

use bytes;
use shared;

def LEN: size = 256 * 1024;
def HASH_BITS: u32 = 14;
def MIN_MATCH: size = 4;
def MAX_MATCH: size = MIN_MATCH + 127;
def MAX_RUN: size = 128;
def WINDOW: size = 65535;

let input: []u8 = [];

export fn init() void = {
	let s: u64 = 0x4C5A3737;
	let vocab: [512][]u8 = [[]...];
	for (let v = 0z; v < len(vocab); v += 1) {
		const n = 1 + shared::rand(&s) % 9;
		for (let k = 0u64; k < n; k += 1) append(vocab[v], 'a' + (shared::rand(&s) % 26): u8)!;
	};
	defer for (let w .. vocab) free(w);
	input = alloc([], LEN)!;
	for (len(input) < LEN) {
		const r = shared::rand(&s);
		const word = vocab[((r & 511) * ((r >> 16) & 511)) >> 9];
		for (let k = 0z; k < len(word) && len(input) < LEN; k += 1) append(input, word[k])!;
		if (len(input) < LEN) append(input, if ((r >> 40) % 16 == 0) '\n' else ' ')!;
	};
};

// literal runs are a token of length - 1 below 0x80 and the bytes; a match is
// 0x80 | (length - 4) and a little-endian 16-bit distance back
fn emit_literals(in: []u8, from: size, to: size, out: *[]u8) (void | nomem) = {
	for (from < to) {
		const run = if (to - from < MAX_RUN) to - from else MAX_RUN;
		append(out, (run - 1): u8)?;
		append(out, in[from..from + run]...)?;
		from += run;
	};
};

fn compress(in: []u8) ([]u8 | nomem) = {
	let out: []u8 = alloc([], len(in) + len(in) / MAX_RUN + 16)?;
	let ok = false;
	defer if (!ok) free(out);
	let head: [1 << HASH_BITS]u32 = [0...];
	const n = len(in);
	let ip = 0z, lit = 0z;
	for (ip + MIN_MATCH <= n) {
		const seq = in[ip]: u32 | in[ip + 1]: u32 << 8 | in[ip + 2]: u32 << 16 | in[ip + 3]: u32 << 24;
		const h = (seq * 2654435761) >> (32 - HASH_BITS);
		const cand = head[h]: size;
		head[h] = ip: u32 + 1;
		if (cand != 0) {
			const c = cand - 1;
			if (ip - c <= WINDOW && bytes::equal(in[c..c + MIN_MATCH], in[ip..ip + MIN_MATCH])) {
				let n_ = MIN_MATCH;
				for (ip + n_ < n && n_ < MAX_MATCH && in[c + n_] == in[ip + n_]) n_ += 1;
				emit_literals(in, lit, ip, &out)?;
				const dist = ip - c;
				append(out, (0x80 | (n_ - MIN_MATCH)): u8)?;
				append(out, (dist & 0xFF): u8)?;
				append(out, (dist >> 8): u8)?;
				ip += n_;
				lit = ip;
				continue;
			};
		};
		ip += 1;
	};
	emit_literals(in, lit, n, &out)?;
	ok = true;
	return out;
};

fn decompress(in: []u8, n: size) ([]u8 | nomem) = {
	let out: []u8 = alloc([], n)?;
	let ok = false;
	defer if (!ok) free(out);
	let ip = 0z;
	for (ip < len(in)) {
		const t = in[ip];
		ip += 1;
		if (t < 0x80) {
			const run = t: size + 1;
			append(out, in[ip..ip + run]...)?;
			ip += run;
		} else {
			const n_ = (t & 0x7F): size + MIN_MATCH;
			const dist = in[ip]: size | in[ip + 1]: size << 8;
			ip += 2;
			for (let k = 0z; k < n_; k += 1) append(out, out[len(out) - dist])?;
		};
	};
	ok = true;
	return out;
};

fn roundtrip() (f64 | nomem) = {
	const packed = compress(input)?;
	defer free(packed);
	const unpacked = decompress(packed, len(input))?;
	defer free(unpacked);
	if (!bytes::equal(unpacked, input)) return -2.0;
	const h = shared::fnv1a(shared::FNV_BASIS, packed);
	return len(packed): f64 + (h % 1000003): f64;
};

export fn run() f64 = {
	match (roundtrip()) {
	case let v: f64 =>
		return v;
	case nomem =>
		return -1.0;
	};
};
