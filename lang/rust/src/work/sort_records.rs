//! sort_records: 20000 records sorted by score, highest first, then by name,
//! then by id, with std's sort_by and a comparator. each call sorts a fresh
//! copy of the same input

use crate::rand;
use std::sync::OnceLock;

const ROWS: usize = 20000;

#[derive(Clone)]
struct Record {
    name: [u8; 16],
    age: i32,
    id: i32,
    score: i64,
}

static INPUT: OnceLock<Vec<Record>> = OnceLock::new();

pub fn init() {
    let mut s: u64 = 0x534F5254;
    let rows = (0..ROWS)
        .map(|i| {
            let mut name = [0u8; 16];
            let len = 3 + rand(&mut s) % 10;
            for k in 0..len as usize {
                name[k] = b'a' + (rand(&mut s) % 4) as u8;
            }
            let age = (18 + rand(&mut s) % 80) as i32;
            let score = (rand(&mut s) % 1000) as i64;
            Record { name, age, id: i as i32, score }
        })
        .collect();
    INPUT.set(rows).ok();
}

pub fn run() -> f64 {
    let mut rows = INPUT.get().unwrap().clone();
    rows.sort_by(|x, y| y.score.cmp(&x.score).then_with(|| x.name.cmp(&y.name)).then_with(|| x.id.cmp(&y.id)));
    let total: i64 = rows.iter().enumerate().map(|(i, r)| (i as i64 + 1) * (r.id + r.age) as i64).sum();
    total as f64
}
