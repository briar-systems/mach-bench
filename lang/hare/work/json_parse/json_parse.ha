// json_parse: a JSON document of about 256 KB parsed into a tree of values,
// walked for a summary, and freed. a value is a tagged union, strings are
// unescaped into strs of their own, arrays and objects are slices that grow
// as they fill, and a malformed document is an error value

use encoding::utf8;
use shared;
use strconv;
use strings;

def JSON_FILL: size = 256 * 1024;

let text: []u8 = [];

type member = (str, value);
type value = (void | bool | i64 | str | []value | []member);

type invalid = !void;

fn put(s: str) void = {
	append(text, strings::toutf8(s)...)!;
};

fn put_hex(v: u64) void = {
	static const digits: [16]u8 = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'a', 'b', 'c', 'd', 'e', 'f'];
	for (let i = 3i64; i >= 0; i -= 1) {
		append(text, digits[(v >> (4 * i: u64)) & 15])!;
	};
};

// letters and spaces with an escape now and then: quotes, backslashes,
// control characters, and \u escapes that decode to two or three bytes
fn put_string(s: *u64) void = {
	put("\"");
	const n = 3 + shared::rand(s) % 14;
	for (let i = 0u64; i < n; i += 1) {
		const r = shared::rand(s) % 48;
		if (r < 26) {
			append(text, 'a' + r: u8)!;
		} else if (r < 32) {
			put(" ");
		} else if (r == 32) {
			put("\\\"");
		} else if (r == 33) {
			put("\\\\");
		} else if (r == 34) {
			put("\\n");
		} else if (r == 35) {
			put("\\t");
		} else if (r == 36) {
			put("\\u");
			put_hex(0xC0 + shared::rand(s) % 64);
		} else if (r == 37) {
			put("\\u");
			put_hex(0x2000 + shared::rand(s) % 4096);
		} else {
			append(text, 'A' + (r - 38): u8)!;
		};
	};
	put("\"");
};

export fn init() void = {
	let s: u64 = 0x4A534F4E5041;
	text = alloc([], 300 * 1024)!;
	put("[\n");
	let id = 0i64;
	for (len(text) < JSON_FILL) {
		if (id > 0) put(",\n");
		put("  {\"id\": ");
		put(strconv::i64tos(id));
		put(", \"name\": ");
		put_string(&s);
		put(", \"active\": ");
		put(if (shared::rand(&s) & 1 != 0) "true" else "false");
		put(", \"score\": ");
		put(strconv::i64tos((shared::rand(&s) % 1000001): i64 - 500000));
		put(", \"tags\": [");
		const tags = shared::rand(&s) % 5;
		for (let i = 0u64; i < tags; i += 1) {
			if (i > 0) put(", ");
			put_string(&s);
		};
		put("], \"pos\": {\"x\": ");
		put(strconv::i64tos((shared::rand(&s) % 2001): i64 - 1000));
		put(", \"y\": ");
		put(strconv::i64tos((shared::rand(&s) % 2001): i64 - 1000));
		put(", \"z\": ");
		put(strconv::i64tos((shared::rand(&s) % 2001): i64 - 1000));
		put("}, \"parent\": ");
		if (shared::rand(&s) % 3 == 0) {
			put("null");
		} else {
			put(strconv::i64tos((shared::rand(&s) % (id + 1): u64): i64));
		};
		put(", \"history\": [");
		const history = shared::rand(&s) % 9;
		for (let i = 0u64; i < history; i += 1) {
			if (i > 0) put(",");
			put(strconv::i64tos((shared::rand(&s) % 100000): i64));
		};
		put("]}");
		id += 1;
	};
	put("\n]\n");
};

type parser = struct {
	text: []u8,
	at: size,
};

fn peek(p: *parser, c: u8) bool = p.at < len(p.text) && p.text[p.at] == c;

fn skip_ws(p: *parser) void = {
	for (p.at < len(p.text)) {
		switch (p.text[p.at]) {
		case ' ', '\n', '\r', '\t' =>
			p.at += 1;
		case =>
			break;
		};
	};
};

fn hex_digit(c: u8) (u32 | invalid) = {
	if (c >= '0' && c <= '9') return c - '0';
	if (c >= 'a' && c <= 'f') return c - 'a' + 10;
	if (c >= 'A' && c <= 'F') return c - 'A' + 10;
	return invalid;
};

// a string's escapes never decode longer than they are written, so the raw
// span bounds the allocation
fn parse_string(p: *parser) (str | invalid | nomem) = {
	p.at += 1;
	const start = p.at;
	for (p.at < len(p.text) && p.text[p.at] != '"') {
		if (p.text[p.at] == '\\') p.at += 1;
		p.at += 1;
	};
	if (p.at >= len(p.text)) return invalid;
	const raw = p.text[start..p.at];
	p.at += 1;
	let out: []u8 = alloc([], len(raw))?;
	let ok = false;
	defer if (!ok) free(out);
	for (let q = 0z; q < len(raw); q += 1) {
		if (raw[q] != '\\') {
			append(out, raw[q])?;
			continue;
		};
		q += 1;
		switch (raw[q]) {
		case '"' => append(out, '"')?;
		case '\\' => append(out, '\\')?;
		case '/' => append(out, '/')?;
		case 'b' => append(out, 0x08)?;
		case 'f' => append(out, 0x0C)?;
		case 'n' => append(out, '\n')?;
		case 'r' => append(out, '\r')?;
		case 't' => append(out, '\t')?;
		case 'u' =>
			if (len(raw) - q < 5) return invalid;
			let cp = 0u32;
			for (let k = 1z; k <= 4; k += 1) {
				cp = cp * 16 + hex_digit(raw[q + k])?;
			};
			q += 4;
			append(out, utf8::encoderune(cp: rune)...)?;
		case =>
			return invalid;
		};
	};
	ok = true;
	return strings::fromutf8_unsafe(out);
};

fn parse_number(p: *parser) (i64 | invalid) = {
	const neg = peek(p, '-');
	if (neg) p.at += 1;
	const start = p.at;
	let v = 0i64;
	for (p.at < len(p.text) && p.text[p.at] >= '0' && p.text[p.at] <= '9') {
		v = v * 10 + (p.text[p.at] - '0'): i64;
		p.at += 1;
	};
	if (p.at == start) return invalid;
	return if (neg) -v else v;
};

fn literal(p: *parser, word: str, v: value) (value | invalid) = {
	const w = strings::toutf8(word);
	if (len(p.text) - p.at < len(w)) return invalid;
	for (let i = 0z; i < len(w); i += 1) {
		if (p.text[p.at + i] != w[i]) return invalid;
	};
	p.at += len(w);
	return v;
};

fn parse_array(p: *parser) (value | invalid | nomem) = {
	p.at += 1;
	let items: []value = [];
	let ok = false;
	defer if (!ok) finish(items);
	skip_ws(p);
	if (peek(p, ']')) {
		p.at += 1;
		ok = true;
		return items;
	};
	for (true) {
		const v = parse_value(p)?;
		match (append(items, v)) {
		case void => void;
		case nomem =>
			finish(v);
			return nomem;
		};
		skip_ws(p);
		if (peek(p, ',')) {
			p.at += 1;
		} else if (peek(p, ']')) {
			p.at += 1;
			ok = true;
			return items;
		} else {
			return invalid;
		};
	};
};

fn parse_object(p: *parser) (value | invalid | nomem) = {
	p.at += 1;
	let members: []member = [];
	let ok = false;
	defer if (!ok) finish(members);
	skip_ws(p);
	if (peek(p, '}')) {
		p.at += 1;
		ok = true;
		return members;
	};
	for (true) {
		if (!peek(p, '"')) return invalid;
		const key = parse_string(p)?;
		skip_ws(p);
		if (!peek(p, ':')) {
			free(key);
			return invalid;
		};
		p.at += 1;
		const v = match (parse_value(p)) {
		case let v: value =>
			yield v;
		case invalid =>
			free(key);
			return invalid;
		case nomem =>
			free(key);
			return nomem;
		};
		match (append(members, (key, v))) {
		case void => void;
		case nomem =>
			free(key);
			finish(v);
			return nomem;
		};
		skip_ws(p);
		if (peek(p, ',')) {
			p.at += 1;
			skip_ws(p);
		} else if (peek(p, '}')) {
			p.at += 1;
			ok = true;
			return members;
		} else {
			return invalid;
		};
	};
};

fn parse_value(p: *parser) (value | invalid | nomem) = {
	skip_ws(p);
	if (p.at >= len(p.text)) return invalid;
	switch (p.text[p.at]) {
	case '{' => return parse_object(p);
	case '[' => return parse_array(p);
	case '"' => return parse_string(p)?;
	case 't' => return literal(p, "true", true);
	case 'f' => return literal(p, "false", false);
	case 'n' => return literal(p, "null", void);
	case '-', '0', '1', '2', '3', '4', '5', '6', '7', '8', '9' =>
		return parse_number(p)?;
	case => return invalid;
	};
};

// free a value and everything it holds
fn finish(v: value) void = {
	match (v) {
	case let s: str =>
		free(s);
	case let items: []value =>
		for (let item .. items) finish(item);
		free(items);
	case let members: []member =>
		for (let m .. members) {
			free(m.0);
			finish(m.1);
		};
		free(members);
	case => void;
	};
};

type summary = struct {
	nodes: i64,
	numbers: i64,
	strings: i64,
	str_bytes: i64,
	key_bytes: i64,
	trues: i64,
	depth: i64,
	hash: u64,
};

fn walk(v: *value, depth: i64, st: *summary) void = {
	st.nodes += 1;
	if (depth > st.depth) st.depth = depth;
	match (*v) {
	case let b: bool =>
		if (b) st.trues += 1;
	case let n: i64 =>
		st.numbers += n;
	case let s: str =>
		st.strings += 1;
		st.str_bytes += len(s): i64;
		st.hash = shared::fnv1a(st.hash, strings::toutf8(s));
	case let items: []value =>
		for (let item &.. items) walk(item, depth + 1, st);
	case let members: []member =>
		for (let m &.. members) {
			st.key_bytes += len(m.0): i64;
			st.hash = shared::fnv1a(st.hash, strings::toutf8(m.0));
			walk(&m.1, depth + 1, st);
		};
	case void => void;
	};
};

export fn run() f64 = {
	let p = parser { text = text, at = 0 };
	let root = match (parse_value(&p)) {
	case let v: value =>
		yield v;
	case (invalid | nomem) =>
		return -1.0;
	};
	let st = summary { hash = shared::FNV_BASIS, ... };
	walk(&root, 0, &st);
	finish(root);
	const total = st.nodes + st.strings * 3 + st.str_bytes * 5 + st.key_bytes * 7 + st.trues * 11
		+ st.depth * 13 + st.numbers + (st.hash % 1000003): i64;
	return total: f64;
};
