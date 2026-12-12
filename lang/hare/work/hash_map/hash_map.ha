// hash_map: a hash table from u64 to u64 put through a mix of work: 40000
// inserts, 80000 lookups that hit half the time, a third of the keys removed,
// the lookups again, the removed keys put back, and a walk over what is left.
// hare's library has no hash table, so this is the one a hare programmer
// writes: open addressing, linear probing, tombstones, a power-of-two
// capacity, slots in a slice

use shared;

def KEYS: size = 40000;
def QUERIES: size = 80000;

let keys: []u64 = [];
let queries: []u64 = [];

export fn init() void = {
	let s: u64 = 0x484153484D4150;
	keys = alloc([], KEYS)!;
	for (let i = 0z; i < KEYS; i += 1) append(keys, shared::rand(&s))!;
	queries = alloc([], QUERIES)!;
	for (let i = 0z; i < QUERIES; i += 1) {
		const r = shared::rand(&s);
		append(queries, if (r & 1 != 0) keys[((r >> 1) % KEYS: u64): size] else shared::rand(&s))!;
	};
};

type state = enum u8 {
	EMPTY,
	FULL,
	DELETED,
};

type slot = struct {
	key: u64,
	value: u64,
	state: state,
};

type map = struct {
	slots: []slot,
	used: size,
	deleted: size,
};

fn mix(x: u64) u64 = {
	x ^= x >> 33;
	x *= 0xFF51AFD7ED558CCD;
	x ^= x >> 33;
	x *= 0xC4CEB9FE1A85EC53;
	x ^= x >> 33;
	return x;
};

fn empty_slots(n: size) ([]slot | nomem) =
	alloc([slot { key = 0, value = 0, state = state::EMPTY }...], n);

fn rehash(m: *map, cap: size) (void | nomem) = {
	let slots = empty_slots(cap)?;
	for (let s .. m.slots) {
		if (s.state != state::FULL) continue;
		let at = mix(s.key): size & (cap - 1);
		for (slots[at].state == state::FULL) at = (at + 1) & (cap - 1);
		slots[at] = s;
	};
	free(m.slots);
	m.slots = slots;
	m.deleted = 0;
};

fn put(m: *map, key: u64, value: u64) (void | nomem) = {
	if ((m.used + m.deleted + 1) * 8 > len(m.slots) * 7) {
		const cap = if ((m.used + 1) * 2 > len(m.slots)) len(m.slots) * 2 else len(m.slots);
		rehash(m, cap)?;
	};
	const mask = len(m.slots) - 1;
	let at = mix(key): size & mask;
	let tomb: (size | void) = void;
	for (m.slots[at].state != state::EMPTY) {
		if (m.slots[at].state == state::FULL && m.slots[at].key == key) {
			m.slots[at].value = value;
			return;
		};
		if (m.slots[at].state == state::DELETED && tomb is void) tomb = at;
		at = (at + 1) & mask;
	};
	match (tomb) {
	case let t: size =>
		at = t;
		m.deleted -= 1;
	case void => void;
	};
	m.slots[at] = slot { key = key, value = value, state = state::FULL };
	m.used += 1;
};

fn find(m: *map, key: u64) nullable *slot = {
	const mask = len(m.slots) - 1;
	let at = mix(key): size & mask;
	for (m.slots[at].state != state::EMPTY) {
		if (m.slots[at].state == state::FULL && m.slots[at].key == key) return &m.slots[at];
		at = (at + 1) & mask;
	};
	return null;
};

fn del(m: *map, key: u64) bool = {
	match (find(m, key)) {
	case null =>
		return false;
	case let s: *slot =>
		s.state = state::DELETED;
		m.used -= 1;
		m.deleted += 1;
		return true;
	};
};

fn exercise(m: *map) (i64 | nomem) = {
	let total = 0i64;
	for (let i = 0z; i < len(keys); i += 1) put(m, keys[i], i: u64)?;
	for (let round = 1i64; round <= 2; round += 1) {
		let hits = 0i64, sum = 0i64;
		for (let q .. queries) {
			match (find(m, q)) {
			case null => void;
			case let s: *slot =>
				hits += 1;
				sum += s.value: i64;
			};
		};
		total += hits * round + sum * (round + 2);
		if (round == 1) {
			for (let i = 0z; i < len(keys); i += 3) {
				if (del(m, keys[i])) total += 1;
			};
		};
	};
	for (let i = 0z; i < len(keys); i += 3) put(m, keys[i], i: u64 * 2)?;
	let left = 0i64;
	for (let s .. m.slots) {
		if (s.state == state::FULL) left += s.value: i64;
	};
	return total + m.used: i64 * 11 + left * 13;
};

export fn run() f64 = {
	let m = map { slots = empty_slots(16)!, used = 0, deleted = 0 };
	defer free(m.slots);
	match (exercise(&m)) {
	case let total: i64 =>
		return total: f64;
	case nomem =>
		return -1.0;
	};
};
