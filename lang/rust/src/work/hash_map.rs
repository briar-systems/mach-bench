//! hash_map: std's HashMap from u64 to u64 put through a mix of work: 40000
//! inserts, 80000 lookups that hit half the time, a third of the keys removed,
//! the lookups again, the removed keys put back, and a walk over what is left

use crate::rand;
use std::collections::HashMap;
use std::sync::OnceLock;

const KEYS: usize = 40000;
const QUERIES: usize = 80000;

struct Input {
    keys: Vec<u64>,
    queries: Vec<u64>,
}

static INPUT: OnceLock<Input> = OnceLock::new();

pub fn init() {
    let mut s: u64 = 0x484153484D4150;
    let keys: Vec<u64> = (0..KEYS).map(|_| rand(&mut s)).collect();
    let queries = (0..QUERIES)
        .map(|_| {
            let r = rand(&mut s);
            if r & 1 != 0 { keys[((r >> 1) % KEYS as u64) as usize] } else { rand(&mut s) }
        })
        .collect();
    INPUT.set(Input { keys, queries }).ok();
}

pub fn run() -> f64 {
    let input = INPUT.get().unwrap();
    let mut m: HashMap<u64, u64> = HashMap::new();
    let mut total: i64 = 0;
    for (i, &k) in input.keys.iter().enumerate() {
        m.insert(k, i as u64);
    }
    for round in 1..=2i64 {
        let (mut hits, mut sum) = (0i64, 0i64);
        for q in &input.queries {
            if let Some(&v) = m.get(q) {
                hits += 1;
                sum += v as i64;
            }
        }
        total += hits * round + sum * (round + 2);
        if round == 1 {
            for k in input.keys.iter().step_by(3) {
                total += m.remove(k).is_some() as i64;
            }
        }
    }
    for (i, &k) in input.keys.iter().enumerate().step_by(3) {
        m.insert(k, i as u64 * 2);
    }
    let left: i64 = m.values().map(|&v| v as i64).sum();
    total += m.len() as i64 * 11 + left * 13;
    total as f64
}
