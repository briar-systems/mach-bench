//! word_freq: the classic word count. 60000 words of text are split into
//! words, lowercased, and counted in std's HashMap keyed by the word, then the
//! counts are sorted by count and then by word, and the top of the list is read

use super::{fnv1a, FNV_BASIS};
use crate::rand;
use std::collections::HashMap;
use std::sync::OnceLock;

const VOCAB: usize = 4096;
const WORDS: usize = 60000;
const TOP: usize = 64;
const MAX_WORD: usize = 32;

static TEXT: OnceLock<String> = OnceLock::new();

pub fn init() {
    let mut s: u64 = 0x574F524446;
    let mut vocab = Vec::with_capacity(VOCAB);
    for _ in 0..VOCAB {
        let len = 2 + rand(&mut s) % 8;
        let word: String = (0..len).map(|_| (b'a' + (rand(&mut s) % 26) as u8) as char).collect();
        vocab.push(word);
    }
    // the product of two uniform draws leans toward the front of the
    // vocabulary, so a few words are common and most are rare
    let mut text = String::with_capacity(WORDS * 12);
    for _ in 0..WORDS {
        let r = rand(&mut s);
        let idx = (((r & 4095) * ((r >> 20) & 4095)) >> 12) as usize;
        let cap = rand(&mut s) % 8;
        let punct = rand(&mut s) % 12;
        let sep = rand(&mut s) % 10;
        for (k, c) in vocab[idx].chars().enumerate() {
            text.push(if k == 0 && cap == 0 { c.to_ascii_uppercase() } else { c });
        }
        if punct == 0 {
            text.push(',');
        }
        if punct == 1 {
            text.push('.');
        }
        text.push(if sep == 0 { '\n' } else { ' ' });
    }
    TEXT.set(text).ok();
}

pub fn run() -> f64 {
    let text = TEXT.get().unwrap();
    let mut counts: HashMap<String, i64> = HashMap::new();
    for word in text.split(|c: char| !c.is_ascii_alphabetic()).filter(|w| !w.is_empty()) {
        let mut lower = word.to_ascii_lowercase();
        lower.truncate(MAX_WORD - 1);
        match counts.get_mut(&lower) {
            Some(n) => *n += 1,
            None => {
                counts.insert(lower, 1);
            }
        }
    }

    let mut list: Vec<(&String, &i64)> = counts.iter().collect();
    list.sort_by(|a, b| b.1.cmp(a.1).then_with(|| a.0.cmp(b.0)));

    let mut total = list.len() as i64;
    let mut h = FNV_BASIS;
    for (k, (word, count)) in list.iter().take(TOP).enumerate() {
        total += **count * (k as i64 + 1);
        h = fnv1a(h, word.as_bytes());
    }
    (total + (h % 1000003) as i64) as f64
}
