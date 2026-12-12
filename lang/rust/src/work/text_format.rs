//! text_format: a 20000-line report formatted into one growing String with
//! std's formatting, zero-padded and left-aligned fields included

use super::{fnv1a, FNV_BASIS};
use crate::rand;
use std::fmt::Write;
use std::sync::OnceLock;

const ROWS: usize = 20000;

const NAMES: [&str; 16] = [
    "alder", "birch", "cedar", "dogwood", "elm", "fir", "ginkgo", "hazel", "ironwood", "juniper", "kapok", "larch",
    "maple", "nutmeg", "oak", "poplar",
];

struct Row {
    name: usize,
    qty: i64,
    price: i64,
}

static ROWS_IN: OnceLock<Vec<Row>> = OnceLock::new();

pub fn init() {
    let mut s: u64 = 0x464F524D4154;
    let rows = (0..ROWS)
        .map(|_| Row {
            name: (rand(&mut s) % 16) as usize,
            qty: (rand(&mut s) % 1000) as i64,
            price: (rand(&mut s) % 10000000) as i64,
        })
        .collect();
    ROWS_IN.set(rows).ok();
}

pub fn run() -> f64 {
    let mut out = String::with_capacity(4096);
    for (i, r) in ROWS_IN.get().unwrap().iter().enumerate() {
        let total = r.qty * r.price;
        writeln!(out, "{:06} {:<10} qty={} total={}.{:02}", i, NAMES[r.name], r.qty, total / 100, total % 100).unwrap();
    }
    let h = fnv1a(FNV_BASIS, out.as_bytes());
    out.len() as f64 + (h % 1000003) as f64
}
