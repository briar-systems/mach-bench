// sort_records: 20000 records sorted by score, highest first, then by name,
// then by id, with sort::sort and a comparator. each call sorts a fresh copy
// of the same input

use shared;
use sort;

def ROWS: size = 20000;

type record = struct {
	name: [16]u8,
	age: i32,
	id: i32,
	score: i64,
};

let input: []record = [];

export fn init() void = {
	let s: u64 = 0x534F5254;
	input = alloc([], ROWS)!;
	for (let i = 0z; i < ROWS; i += 1) {
		let r = record { name = [0...], age = 0, id = i: i32, score = 0 };
		const n = 3 + shared::rand(&s) % 10;
		for (let k = 0u64; k < n; k += 1) r.name[k] = 'a' + (shared::rand(&s) % 4): u8;
		r.age = (18 + shared::rand(&s) % 80): i32;
		r.score = (shared::rand(&s) % 1000): i64;
		append(input, r)!;
	};
};

// names are zero-padded, so a byte compare orders them as their text
fn by_score(a: const *opaque, b: const *opaque) int = {
	const x = a: const *record, y = b: const *record;
	if (x.score != y.score) return if (x.score > y.score) -1 else 1;
	for (let i = 0z; i < len(x.name); i += 1) {
		if (x.name[i] != y.name[i]) return if (x.name[i] < y.name[i]) -1 else 1;
	};
	return if (x.id < y.id) -1 else if (x.id > y.id) 1 else 0;
};

export fn run() f64 = {
	let rows = match (alloc(input...)) {
	case let rows: []record =>
		yield rows;
	case nomem =>
		return -1.0;
	};
	defer free(rows);
	match (sort::sort(rows, size(record), &by_score)) {
	case void => void;
	case nomem =>
		return -1.0;
	};
	let total = 0i64;
	for (let i = 0z; i < len(rows); i += 1) total += (i + 1): i64 * (rows[i].id + rows[i].age): i64;
	return total: f64;
};
