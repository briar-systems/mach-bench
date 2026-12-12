// regex_match: Kernighan and Pike's regular expression matcher (The Practice
// of Programming, chapter 9) run with ten patterns over 4000 lines of text,
// counting the lines each pattern matches. it handles c . ^ $ and *, over
// byte slices, where the book walks terminated strings

use shared;
use strings;

def LINES: size = 4000;

const patterns: [_]str = [
	"the", "^qu", "ing$", "re.*st", "a.*e.*o", "x.*z", "ma*n", "^st.*er$", "o.o", "q.i",
];

const syllables: [_]str = [
	"the", "qu", "ing", "a", "e", "an", "re", "st", "o", "ma",
	"n", "is", "x", "z", "er", "in", "on", "i", "mo", "aan",
];

let lines: [][]u8 = [];

export fn init() void = {
	let s: u64 = 0x5245474558;
	for (let l = 0z; l < LINES; l += 1) {
		let line: []u8 = [];
		const words = 4 + shared::rand(&s) % 9;
		for (let w = 0u64; w < words; w += 1) {
			if (w > 0) append(line, ' ')!;
			const n = 1 + shared::rand(&s) % 3;
			for (let k = 0u64; k < n; k += 1) {
				const syl = syllables[(shared::rand(&s) % len(syllables): u64): size];
				append(line, strings::toutf8(syl)...)!;
			};
		};
		append(lines, line)!;
	};
};

fn matchstar(c: u8, re: []u8, text: []u8) bool = {
	for (true) {
		if (matchhere(re, text)) return true;
		if (len(text) == 0 || (text[0] != c && c != '.')) return false;
		text = text[1..];
	};
};

fn matchhere(re: []u8, text: []u8) bool = {
	if (len(re) == 0) return true;
	if (len(re) > 1 && re[1] == '*') return matchstar(re[0], re[2..], text);
	if (re[0] == '$' && len(re) == 1) return len(text) == 0;
	if (len(text) > 0 && (re[0] == '.' || re[0] == text[0])) return matchhere(re[1..], text[1..]);
	return false;
};

fn search(re: []u8, text: []u8) bool = {
	if (len(re) > 0 && re[0] == '^') return matchhere(re[1..], text);
	for (true) {
		if (matchhere(re, text)) return true;
		if (len(text) == 0) return false;
		text = text[1..];
	};
};

export fn run() f64 = {
	let total = 0i64;
	for (let p = 0z; p < len(patterns); p += 1) {
		const re = strings::toutf8(patterns[p]);
		let count = 0i64;
		for (let line .. lines) {
			if (search(re, line)) count += 1;
		};
		total += count * (p + 1): i64;
	};
	return total: f64;
};
