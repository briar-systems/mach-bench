//! matrix_lu: a small linear-algebra pipeline on 96x96 f64 matrices. a product
//! of two inputs is made symmetric and diagonally dominant, factored by LU with
//! partial pivoting, and solved against a right-hand side. every matrix is a
//! Vec allocated for the call

use crate::rand;
use std::sync::OnceLock;

const N: usize = 96;

struct Input {
    a: Vec<f64>,
    b: Vec<f64>,
    rhs: Vec<f64>,
}

static INPUT: OnceLock<Input> = OnceLock::new();

pub fn init() {
    let mut s: u64 = 0x4C554D4154;
    let mut a = vec![0.0; N * N];
    let mut b = vec![0.0; N * N];
    for i in 0..N * N {
        a[i] = (rand(&mut s) % 2001) as f64 / 1000.0 - 1.0;
        b[i] = (rand(&mut s) % 2001) as f64 / 1000.0 - 1.0;
    }
    let rhs = (0..N).map(|_| (rand(&mut s) % 1001) as f64 / 100.0).collect();
    INPUT.set(Input { a, b, rhs }).ok();
}

pub fn run() -> f64 {
    let input = INPUT.get().unwrap();
    let n = N;
    let mut m = vec![0.0; n * n];
    let mut s = vec![0.0; n * n];
    let mut x = vec![0.0; n];
    let mut perm: Vec<usize> = (0..n).collect();

    for i in 0..n {
        for k in 0..n {
            let aik = input.a[i * n + k];
            for j in 0..n {
                m[i * n + j] += aik * input.b[k * n + j];
            }
        }
    }
    for i in 0..n {
        for j in 0..n {
            s[i * n + j] = m[i * n + j] + m[j * n + i];
        }
        s[i * n + i] += 4.0 * n as f64;
    }

    for k in 0..n {
        let mut p = k;
        let mut big = s[k * n + k].abs();
        for i in k + 1..n {
            let v = s[i * n + k].abs();
            if v > big {
                big = v;
                p = i;
            }
        }
        if p != k {
            for j in 0..n {
                s.swap(k * n + j, p * n + j);
            }
            perm.swap(k, p);
        }
        for i in k + 1..n {
            let f = s[i * n + k] / s[k * n + k];
            s[i * n + k] = f;
            for j in k + 1..n {
                s[i * n + j] -= f * s[k * n + j];
            }
        }
    }

    for i in 0..n {
        let mut v = input.rhs[perm[i]];
        for j in 0..i {
            v -= s[i * n + j] * x[j];
        }
        x[i] = v;
    }
    for i in (0..n).rev() {
        let mut v = x[i];
        for j in i + 1..n {
            v -= s[i * n + j] * x[j];
        }
        x[i] = v / s[i * n + i];
    }

    x.iter().enumerate().map(|(i, v)| v * (i + 1) as f64).fold(0.0, |a, b| a + b)
}
