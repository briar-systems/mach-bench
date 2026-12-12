//! the Rust harness: runs every registered kernel and writes one line per
//! kernel in the result protocol of doc/languages.md
//!
//!     <name>\t<best_ns>\t<iters>\t<checksum>\t<tol>\t<group>\t<tier>

use std::hint::black_box;
use std::io::Write;
use std::time::Instant;

const DEFAULT_REPS: u32 = 7;

fn time_kernel(run: fn() -> f64, iters: u32, checksum: &mut f64) -> u128 {
    let mut acc = 0.0;
    let mut last = 0.0;
    let t0 = Instant::now();
    for _ in 0..iters {
        last = run();
        acc += last;
    }
    let elapsed = t0.elapsed().as_nanos();
    // acc only keeps the calls alive; the checksum is the last call's own value
    black_box(acc);
    *checksum = last;
    elapsed
}

fn main() {
    let reps = std::env::args()
        .nth(1)
        .and_then(|a| a.parse::<u32>().ok())
        .filter(|&n| n >= 1)
        .unwrap_or(DEFAULT_REPS);

    kernels::init();

    let mut out = std::io::stdout().lock();
    for k in kernels::KERNELS {
        // read the pointer opaquely so the call is never resolved at compile time
        let run = black_box(k.run);
        let mut checksum = 0.0;
        // one untimed warmup pass to fault in pages and settle the caches
        time_kernel(run, k.iters, &mut checksum);
        let mut best = u128::MAX;
        for _ in 0..reps {
            best = best.min(time_kernel(run, k.iters, &mut checksum));
        }
        write!(out, "{}\t{}\t{}\t{:?}\t{:?}\t{}\t{}\n", k.name, best, k.iters, checksum, k.tol, k.group, k.tier).unwrap();
    }
    out.flush().unwrap();
}
