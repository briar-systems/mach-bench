//! regex_match: Kernighan and Pike's regular expression matcher (The Practice
//! of Programming, chapter 9) run with ten patterns over 4000 lines of text,
//! counting the lines each pattern matches. it handles c . ^ $ and *

use crate::rand;
use std::sync::OnceLock;

const LINES: usize = 4000;

const PATTERNS: [&str; 10] = ["the", "^qu", "ing$", "re.*st", "a.*e.*o", "x.*z", "ma*n", "^st.*er$", "o.o", "q.i"];

const SYLLABLES: [&str; 20] = [
    "the", "qu", "ing", "a", "e", "an", "re", "st", "o", "ma", "n", "is", "x", "z", "er", "in", "on", "i", "mo", "aan",
];

static TEXT: OnceLock<Vec<String>> = OnceLock::new();

pub fn init() {
    let mut s: u64 = 0x5245474558;
    let mut lines = Vec::with_capacity(LINES);
    for _ in 0..LINES {
        let mut line = String::new();
        let words = 4 + rand(&mut s) % 9;
        for w in 0..words {
            if w > 0 {
                line.push(' ');
            }
            let syllables = 1 + rand(&mut s) % 3;
            for _ in 0..syllables {
                line.push_str(SYLLABLES[(rand(&mut s) % 20) as usize]);
            }
        }
        lines.push(line);
    }
    TEXT.set(lines).ok();
}

fn match_star(c: u8, re: &[u8], text: &[u8]) -> bool {
    let mut t = text;
    loop {
        if match_here(re, t) {
            return true;
        }
        match t.split_first() {
            Some((&h, rest)) if h == c || c == b'.' => t = rest,
            _ => return false,
        }
    }
}

fn match_here(re: &[u8], text: &[u8]) -> bool {
    match re {
        [] => true,
        [c, b'*', rest @ ..] => match_star(*c, rest, text),
        [b'$'] => text.is_empty(),
        [c, rest @ ..] => match text.split_first() {
            Some((&h, t)) if *c == b'.' || *c == h => match_here(rest, t),
            _ => false,
        },
    }
}

fn is_match(re: &[u8], text: &[u8]) -> bool {
    if let [b'^', rest @ ..] = re {
        return match_here(rest, text);
    }
    let mut t = text;
    loop {
        if match_here(re, t) {
            return true;
        }
        match t.split_first() {
            Some((_, rest)) => t = rest,
            None => return false,
        }
    }
}

pub fn run() -> f64 {
    let lines = TEXT.get().unwrap();
    let mut total: i64 = 0;
    for (p, re) in PATTERNS.iter().enumerate() {
        let count = lines.iter().filter(|l| is_match(re.as_bytes(), l.as_bytes())).count() as i64;
        total += count * (p as i64 + 1);
    }
    total as f64
}
