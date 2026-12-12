// text_format: a 20000-line report formatted into one growing memio::dynamic
// buffer with fmt::fprintf, zero-padded and left-aligned fields included

use fmt;
use io;
use memio;
use shared;

def ROWS: size = 20000;

const names: [_]str = [
	"alder", "birch", "cedar", "dogwood", "elm", "fir", "ginkgo", "hazel",
	"ironwood", "juniper", "kapok", "larch", "maple", "nutmeg", "oak", "poplar",
];

type row = struct {
	name: size,
	qty: i64,
	price: i64,
};

let rows: []row = [];

export fn init() void = {
	let s: u64 = 0x464F524D4154;
	rows = alloc([], ROWS)!;
	for (let i = 0z; i < ROWS; i += 1) {
		const name = (shared::rand(&s) % 16): size;
		const qty = (shared::rand(&s) % 1000): i64;
		const price = (shared::rand(&s) % 10000000): i64;
		append(rows, row { name = name, qty = qty, price = price })!;
	};
};

fn report(out: *memio::stream) (void | io::error) = {
	for (let i = 0z; i < len(rows); i += 1) {
		const r = rows[i];
		const total = r.qty * r.price;
		fmt::fprintf(out, "{:.6} {:-10} qty={} total={}.{:.2}\n", i, names[r.name], r.qty, total / 100, total % 100)?;
	};
};

export fn run() f64 = {
	let out = memio::dynamic();
	defer io::close(&out)!;
	match (report(&out)) {
	case void => void;
	case io::error =>
		return -1.0;
	};
	const buf = memio::buffer(&out);
	const h = shared::fnv1a(shared::FNV_BASIS, buf);
	return len(buf): f64 + (h % 1000003): f64;
};
