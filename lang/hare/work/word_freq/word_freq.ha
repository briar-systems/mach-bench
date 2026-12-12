// word_freq: the classic word count. 60000 words of text are split into
// words, lowercased, and counted in a hash table keyed by the word, then the
// table is sorted with sort::sort by count and then by word, and the top of
// the list is read. hare's library has no hash table, so this is the one a
// hare programmer writes: open addressing, linear probing, a power-of-two
// capacity, keyed by hash::fnv::string

use hash::fnv;
use shared;
use sort;
use strings;

def VOCAB: size = 4096;
def WORDS: size = 60000;
def TOP: size = 64;
def MAX_WORD: size = 32;

let text: []u8 = [];

export fn init() void = {
	let s: u64 = 0x574F524446;
	let vocab: [][]u8 = alloc([], VOCAB)!;
	defer {
		for (let w .. vocab) free(w);
		free(vocab);
	};
	for (let v = 0z; v < VOCAB; v += 1) {
		const n = 2 + shared::rand(&s) % 8;
		let word: []u8 = [];
		for (let k = 0u64; k < n; k += 1) append(word, 'a' + (shared::rand(&s) % 26): u8)!;
		append(vocab, word)!;
	};
	// the product of two uniform draws leans toward the front of the
	// vocabulary, so a few words are common and most are rare
	text = alloc([], WORDS * 12)!;
	for (let w = 0z; w < WORDS; w += 1) {
		const r = shared::rand(&s);
		const idx = ((r & 4095) * ((r >> 20) & 4095)) >> 12;
		const cap = shared::rand(&s) % 8;
		const punct = shared::rand(&s) % 12;
		const sep = shared::rand(&s) % 10;
		const word = vocab[idx];
		for (let k = 0z; k < len(word); k += 1) {
			let c = word[k];
			if (k == 0 && cap == 0) c = c - 'a' + 'A';
			append(text, c)!;
		};
		if (punct == 0) append(text, ',')!;
		if (punct == 1) append(text, '.')!;
		append(text, if (sep == 0) '\n' else ' ')!;
	};
};

type entry = struct {
	word: str,
	count: i64,
};

type table = struct {
	slots: []entry,
	used: size,
};

fn grow(t: *table) (void | nomem) = {
	const cap = len(t.slots) * 2;
	let slots: []entry = alloc([entry { word = "", count = 0 }...], cap)?;
	for (let e .. t.slots) {
		if (len(e.word) == 0) continue;
		let at = fnv::string(e.word) & (cap - 1);
		for (len(slots[at].word) != 0) at = (at + 1) & (cap - 1);
		slots[at] = e;
	};
	free(t.slots);
	t.slots = slots;
};

fn count_word(t: *table, word: []u8) (void | nomem) = {
	if ((t.used + 1) * 4 > len(t.slots) * 3) grow(t)?;
	const key = strings::fromutf8_unsafe(word);
	let at = fnv::string(key) & (len(t.slots) - 1);
	for (len(t.slots[at].word) != 0) {
		if (t.slots[at].word == key) {
			t.slots[at].count += 1;
			return;
		};
		at = (at + 1) & (len(t.slots) - 1);
	};
	t.slots[at] = entry { word = strings::dup(key)?, count = 1 };
	t.used += 1;
};

fn by_count(a: const *opaque, b: const *opaque) int = {
	const x = a: const *entry, y = b: const *entry;
	if (x.count != y.count) return if (x.count > y.count) -1 else 1;
	return strings::compare(x.word, y.word);
};

fn finish(t: *table) void = {
	for (let e .. t.slots) free(e.word);
	free(t.slots);
};

fn is_letter(c: u8) bool = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z');

fn count(t: *table) (void | nomem) = {
	let word: [MAX_WORD]u8 = [0...];
	let i = 0z;
	for (i < len(text)) {
		for (i < len(text) && !is_letter(text[i])) i += 1;
		let n = 0z;
		for (i < len(text) && is_letter(text[i])) {
			let c = text[i];
			i += 1;
			if (c <= 'Z') c = c - 'A' + 'a';
			if (n + 1 < MAX_WORD) {
				word[n] = c;
				n += 1;
			};
		};
		if (n == 0) break;
		count_word(t, word[..n])?;
	};
};

fn tally() (f64 | nomem) = {
	let t = table { slots = alloc([entry { word = "", count = 0 }...], 1024)?, used = 0 };
	defer finish(&t);
	count(&t)?;

	let list: []entry = alloc([], t.used)?;
	defer free(list);
	for (let e .. t.slots) {
		if (len(e.word) != 0) append(list, e)?;
	};
	sort::sort(list, size(entry), &by_count)?;

	let total = len(list): i64;
	let h = shared::FNV_BASIS;
	for (let k = 0z; k < TOP && k < len(list); k += 1) {
		total += list[k].count * (k + 1): i64;
		h = shared::fnv1a(h, strings::toutf8(list[k].word));
	};
	return (total + (h % 1000003): i64): f64;
};

export fn run() f64 = {
	match (tally()) {
	case let v: f64 =>
		return v;
	case nomem =>
		return -1.0;
	};
};
