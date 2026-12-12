//! the codegen kernels: the statements of lang/c/kernels.c, one for one, over
//! the same global arrays. every element access goes through a raw pointer, so
//! no bounds check is made, which is the C and mach statement with checks off

#![allow(static_mut_refs)]

use crate::rand;
use std::ptr::read_volatile;

pub const N_SMALL: usize = 65536;
pub const N_BYTES: usize = 262144;
pub const MAT_N: usize = 96;
pub const N_PART: usize = 16384;
pub const N_SORT: usize = 4096;
pub const SORT_BLOCK: usize = 64;
pub const N_QUERY: usize = 8192;
pub const NEEDLE_AT: usize = 200000;
pub const NEEDLE_LEN: usize = 8;
pub const N_LIMB: usize = 32768;
pub const N_TREE: usize = 16384;
pub const N_TEXT: usize = 262144;

/// a particle with a slot for its next position
#[repr(C)]
#[derive(Clone, Copy)]
pub struct Body {
    x: f32, y: f32, z: f32,
    vx: f32, vy: f32, vz: f32,
    nx: f32, ny: f32, nz: f32,
}

/// a binary tree node linked by index, -1 for no child
#[repr(C)]
#[derive(Clone, Copy)]
pub struct Node {
    left: i32,
    right: i32,
    val: i32,
}

static mut F32_A: [f32; N_SMALL] = [0.0; N_SMALL];
static mut F32_B: [f32; N_SMALL] = [0.0; N_SMALL];
static mut F32_OUT: [f32; N_SMALL] = [0.0; N_SMALL];
static mut F64_A: [f64; N_SMALL] = [0.0; N_SMALL];
static mut F64_B: [f64; N_SMALL] = [0.0; N_SMALL];
static mut I32_A: [i32; N_SMALL] = [0; N_SMALL];
static mut I32_B: [i32; N_SMALL] = [0; N_SMALL];
static mut I64_OUT: [i64; N_SMALL] = [0; N_SMALL];
static mut U8_A: [u8; N_BYTES] = [0; N_BYTES];
static mut MAT_A: [f32; MAT_N * MAT_N] = [0.0; MAT_N * MAT_N];
static mut MAT_B: [f32; MAT_N * MAT_N] = [0.0; MAT_N * MAT_N];
static mut MAT_OUT: [f32; MAT_N * MAT_N] = [0.0; MAT_N * MAT_N];
static mut SORTBUF: [i32; N_SORT] = [0; N_SORT];
static mut SORTED_A: [i32; N_SMALL] = [0; N_SMALL];
static mut NEEDLE: [u8; NEEDLE_LEN] = [0; NEEDLE_LEN];
static mut LIMB_A: [u64; N_LIMB] = [0; N_LIMB];
static mut LIMB_B: [u64; N_LIMB] = [0; N_LIMB];
static mut LIMB_OUT: [u64; N_LIMB] = [0; N_LIMB];
static mut U8_OUT: [u8; N_BYTES] = [0; N_BYTES];
static mut BODIES: [Body; N_PART] = [Body { x: 0.0, y: 0.0, z: 0.0, vx: 0.0, vy: 0.0, vz: 0.0, nx: 0.0, ny: 0.0, nz: 0.0 }; N_PART];
static mut NODES: [Node; N_TREE] = [Node { left: 0, right: 0, val: 0 }; N_TREE];
static mut TREE_ROOT: i32 = 0;
static mut TEXT: [u8; N_TEXT] = [0; N_TEXT];

macro_rules! p {
    ($a:ident) => {
        (&raw const $a).cast()
    };
}
macro_rules! pm {
    ($a:ident) => {
        (&raw mut $a).cast()
    };
}

/// fill every codegen input from the fixed seed, in the shared draw order
pub fn init() {
    let mut s: u64 = 0x9E3779B97F4A7C15;
    let r = |s: &mut u64| rand(s);
    unsafe {
        let (f32_a, f32_b, f64_a, f64_b, i32_a, i32_b) =
            (&mut F32_A, &mut F32_B, &mut F64_A, &mut F64_B, &mut I32_A, &mut I32_B);
        for i in 0..N_SMALL {
            f32_a[i] = (r(&mut s) & 0xFF) as f32 * (1.0f32 / 256.0);
            f32_b[i] = (r(&mut s) & 0xFF) as f32 * (1.0f32 / 256.0);
            f64_a[i] = (r(&mut s) & 0xFF) as f64 * (1.0 / 256.0);
            f64_b[i] = (r(&mut s) & 0xFF) as f64 * (1.0 / 256.0);
            i32_a[i] = (r(&mut s) & 0xFF) as i32;
            i32_b[i] = (r(&mut s) & 0xFF) as i32;
        }
        for b in U8_A.iter_mut() {
            *b = (r(&mut s) & 0xFF) as u8;
        }
        for i in 0..MAT_N * MAT_N {
            MAT_A[i] = (r(&mut s) & 0xFF) as f32 * (1.0f32 / 256.0);
            MAT_B[i] = (r(&mut s) & 0xFF) as f32 * (1.0f32 / 256.0);
        }
        for b in BODIES.iter_mut() {
            b.x = (r(&mut s) & 0xFF) as f32 * (1.0f32 / 256.0);
            b.y = (r(&mut s) & 0xFF) as f32 * (1.0f32 / 256.0);
            b.z = (r(&mut s) & 0xFF) as f32 * (1.0f32 / 256.0);
            b.vx = (r(&mut s) & 0xFF) as f32 * (1.0f32 / 256.0);
            b.vy = (r(&mut s) & 0xFF) as f32 * (1.0f32 / 256.0);
            b.vz = (r(&mut s) & 0xFF) as f32 * (1.0f32 / 256.0);
        }
        for i in 0..N_SMALL {
            SORTED_A[i] = 2 * i as i32;
        }
        for i in 0..NEEDLE_LEN {
            NEEDLE[i] = U8_A[NEEDLE_AT + i];
        }
        for i in 0..N_LIMB {
            LIMB_A[i] = r(&mut s);
            LIMB_B[i] = r(&mut s);
        }

        // a complete tree stored at shuffled indices; i64_out is the scratch
        for i in 0..N_TREE {
            I64_OUT[i] = i as i64;
        }
        for i in (1..N_TREE).rev() {
            let j = (r(&mut s) % (i as u64 + 1)) as usize;
            I64_OUT.swap(i, j);
        }
        for k in 0..N_TREE {
            let n = I64_OUT[k] as usize;
            NODES[n].left = -1;
            NODES[n].right = -1;
            if 2 * k + 1 < N_TREE {
                NODES[n].left = I64_OUT[2 * k + 1] as i32;
            }
            if 2 * k + 2 < N_TREE {
                NODES[n].right = I64_OUT[2 * k + 2] as i32;
            }
            NODES[n].val = (r(&mut s) & 0xFF) as i32;
        }
        TREE_ROOT = I64_OUT[0] as i32;

        // decimal integers of one to six digits, each followed by a space
        let mut pos = 0;
        while pos + 7 <= N_TEXT {
            let len = 1 + (r(&mut s) % 6) as usize;
            for _ in 0..len {
                TEXT[pos] = (48 + r(&mut s) % 10) as u8;
                pos += 1;
            }
            TEXT[pos] = 32;
            pos += 1;
        }
        while pos < N_TEXT {
            TEXT[pos] = 32;
            pos += 1;
        }
    }
}

pub fn f32_saxpy() -> f64 {
    let (a, b, out): (*const f32, *const f32, *mut f32) = (p!(F32_A), p!(F32_B), pm!(F32_OUT));
    let alpha = 1.0009765625f32;
    unsafe {
        for i in 0..N_SMALL {
            *out.add(i) = alpha * *a.add(i) + *b.add(i);
        }
        *out as f64 + *out.add(N_SMALL / 2) as f64 + *out.add(N_SMALL - 1) as f64
    }
}

pub fn f64_dot() -> f64 {
    let (a, b): (*const f64, *const f64) = (p!(F64_A), p!(F64_B));
    let mut acc = 0.0;
    unsafe {
        for i in 0..N_SMALL {
            acc += *a.add(i) * *b.add(i);
        }
    }
    acc
}

pub fn i32_madd() -> f64 {
    let (a, b): (*const i32, *const i32) = (p!(I32_A), p!(I32_B));
    let mut acc: i64 = 0;
    unsafe {
        for i in 0..N_SMALL {
            acc += *a.add(i) as i64 * *b.add(i) as i64;
        }
    }
    acc as f64
}

pub fn u8_count() -> f64 {
    let a: *const u8 = p!(U8_A);
    let mut n: i64 = 0;
    unsafe {
        for i in 0..N_BYTES {
            if *a.add(i) > 127 {
                n += 1;
            }
        }
    }
    n as f64
}

pub fn u64_fnv1a() -> f64 {
    let a: *const u8 = p!(U8_A);
    let mut h: u64 = 0xCBF29CE484222325;
    unsafe {
        for i in 0..N_BYTES {
            h ^= *a.add(i) as u64;
            h = h.wrapping_mul(0x100000001B3);
        }
    }
    (h % 1000000007) as f64
}

pub fn i32_filter_sum() -> f64 {
    let (a, b): (*const i32, *const i32) = (p!(I32_A), p!(I32_B));
    let mut acc: i64 = 0;
    unsafe {
        for i in 0..N_SMALL {
            if *a.add(i) > *b.add(i) {
                acc += *a.add(i) as i64;
            }
        }
    }
    acc as f64
}

pub fn i64_prefix_sum() -> f64 {
    let (a, out): (*const i32, *mut i64) = (p!(I32_A), pm!(I64_OUT));
    let mut run: i64 = 0;
    unsafe {
        for i in 0..N_SMALL {
            run += *a.add(i) as i64;
            *out.add(i) = run;
        }
        *out.add(N_SMALL - 1) as f64
    }
}

pub fn f32_matmul() -> f64 {
    let (a, b, out): (*const f32, *const f32, *mut f32) = (p!(MAT_A), p!(MAT_B), pm!(MAT_OUT));
    unsafe {
        for i in 0..MAT_N * MAT_N {
            *out.add(i) = 0.0;
        }
        for i in 0..MAT_N {
            for k in 0..MAT_N {
                let aik = *a.add(i * MAT_N + k);
                for j in 0..MAT_N {
                    *out.add(i * MAT_N + j) += aik * *b.add(k * MAT_N + j);
                }
            }
        }
        *out as f64 + *out.add(MAT_N * MAT_N - 1) as f64
    }
}

pub fn f32_stencil() -> f64 {
    let (a, out): (*const f32, *mut f32) = (p!(F32_A), pm!(F32_OUT));
    unsafe {
        for i in 1..N_SMALL - 1 {
            *out.add(i) = (*a.add(i - 1) + *a.add(i)) + *a.add(i + 1);
        }
        *out.add(1) as f64 + *out.add(N_SMALL / 2) as f64 + *out.add(N_SMALL - 2) as f64
    }
}

pub fn u8_to_f32() -> f64 {
    let (a, out): (*const u8, *mut f32) = (p!(U8_A), pm!(F32_OUT));
    unsafe {
        for i in 0..N_SMALL {
            *out.add(i) = *a.add(i) as f32 * (1.0f32 / 256.0);
        }
        *out as f64 + *out.add(N_SMALL / 2) as f64 + *out.add(N_SMALL - 1) as f64
    }
}

pub fn u8_sum() -> f64 {
    let a: *const u8 = p!(U8_A);
    let mut acc: i64 = 0;
    unsafe {
        for i in 0..N_BYTES {
            acc += *a.add(i) as i64;
        }
    }
    acc as f64
}

pub fn bulk_copy() -> f64 {
    let (a, out): (*const u8, *mut u8) = (p!(U8_A), pm!(U8_OUT));
    unsafe {
        for i in 0..N_BYTES {
            *out.add(i) = *a.add(i);
        }
        *out as f64 + *out.add(N_BYTES / 2) as f64 + *out.add(N_BYTES - 1) as f64
    }
}

pub fn copy_short() -> f64 {
    let (a, out): (*const u8, *mut u8) = (p!(U8_A), pm!(U8_OUT));
    let mut total: i64 = 0;
    unsafe {
        for r in 0..N_BYTES / 64 {
            let n = 8 + (*a.add(r) & 31) as usize;
            let src = a.add(r * 64);
            let dst = out.add(r * 64);
            for j in 0..n {
                *dst.add(j) = *src.add(j);
            }
            total += n as i64;
        }
        total as f64 + *out.add(N_BYTES - 64) as f64
    }
}

pub fn limb_add() -> f64 {
    let (a, b, out): (*const u64, *const u64, *mut u64) = (p!(LIMB_A), p!(LIMB_B), pm!(LIMB_OUT));
    let mut carry: u64 = 0;
    let mut fold: u64 = 0;
    unsafe {
        for i in 0..N_LIMB {
            let s = (*a.add(i)).wrapping_add(*b.add(i));
            let c1 = (s < *a.add(i)) as u64;
            let t = s.wrapping_add(carry);
            let c2 = (t < s) as u64;
            *out.add(i) = t;
            fold ^= t;
            carry = c1 | c2;
        }
    }
    (fold % 1000000007) as f64 + carry as f64
}

pub fn hash_mix() -> f64 {
    let a: *const u64 = p!(LIMB_A);
    let mut h: u64 = 0x9E3779B97F4A7C15;
    unsafe {
        for i in 0..N_LIMB {
            let mut k = (*a.add(i)).wrapping_mul(0x87C37B91114253D5);
            k = (k << 31) | (k >> 33);
            k = k.wrapping_mul(0x4CF5AD432745937F);
            h ^= k;
            h = (h << 27) | (h >> 37);
            h = h.wrapping_mul(5).wrapping_add(0x52DCE729);
        }
    }
    (h % 1000000007) as f64
}

fn step_add(v: i32) -> i32 {
    v.wrapping_add(1)
}
fn step_mul(v: i32) -> i32 {
    v.wrapping_mul(2)
}
// mutable, so the table cannot be proven constant and the call devirtualised
static mut STEPS: [fn(i32) -> i32; 2] = [step_add, step_mul];

pub fn call_indirect() -> f64 {
    let a: *const i32 = p!(I32_A);
    let steps: *const fn(i32) -> i32 = p!(STEPS);
    let mut acc: i64 = 0;
    unsafe {
        for i in 0..N_SMALL {
            let v = *a.add(i);
            acc += (*steps.add((v & 1) as usize))(v & 0xFF) as i64;
        }
    }
    acc as f64
}

pub fn sort_blocks() -> f64 {
    let (a, buf): (*const i32, *mut i32) = (p!(I32_A), pm!(SORTBUF));
    unsafe {
        for i in 0..N_SORT {
            *buf.add(i) = *a.add(i);
        }
        let mut b = 0isize;
        while b < N_SORT as isize {
            for i in b + 1..b + SORT_BLOCK as isize {
                let v = *buf.offset(i);
                let mut j = i - 1;
                while j >= b && *buf.offset(j) > v {
                    *buf.offset(j + 1) = *buf.offset(j);
                    j -= 1;
                }
                *buf.offset(j + 1) = v;
            }
            b += SORT_BLOCK as isize;
        }
        let mut acc: i64 = 0;
        for i in 0..N_SORT {
            acc += (i as i64 + 1) * *buf.add(i) as i64;
        }
        acc as f64
    }
}

pub fn str_search() -> f64 {
    let (a, needle): (*const u8, *const u8) = (p!(U8_A), p!(NEEDLE));
    let mut found: i64 = -1;
    unsafe {
        let mut i = 0;
        while i + NEEDLE_LEN <= N_BYTES {
            let mut k = 0;
            while k < NEEDLE_LEN && *a.add(i + k) == *needle.add(k) {
                k += 1;
            }
            if k == NEEDLE_LEN {
                found = i as i64;
                break;
            }
            i += 1;
        }
    }
    found as f64
}

pub fn binsearch() -> f64 {
    let (a, sorted): (*const i32, *const i32) = (p!(I32_A), p!(SORTED_A));
    let mut acc: i64 = 0;
    unsafe {
        for q in 0..N_QUERY as i32 {
            let key = (*a.add(q as usize) * 17 + q * 3) % (2 * N_SMALL as i32);
            let (mut lo, mut hi, mut res) = (0i32, N_SMALL as i32 - 1, -1i32);
            while lo <= hi {
                let mid = (lo + hi) / 2;
                let m = *sorted.add(mid as usize);
                if m == key {
                    res = mid;
                    break;
                }
                if m < key {
                    lo = mid + 1;
                } else {
                    hi = mid - 1;
                }
            }
            acc += res as i64;
        }
    }
    acc as f64
}

#[inline(never)]
fn step_scale(v: i32, k: i32) -> i32 {
    v.wrapping_mul(k).wrapping_add(1)
}

pub fn call_direct() -> f64 {
    let (a, b): (*const i32, *const i32) = (p!(I32_A), p!(I32_B));
    let mut acc: i64 = 0;
    unsafe {
        for i in 0..N_SMALL {
            acc += step_scale(*a.add(i), *b.add(i)) as i64;
        }
    }
    acc as f64
}

type CompareFn = extern "C" fn(*const i32, *const i32) -> i32;

// the comparator in the platform convention, the cb_platform side
extern "C" fn cmp_platform(a: *const i32, b: *const i32) -> i32 {
    let (x, y) = unsafe { (*a, *b) };
    if x < y {
        -1
    } else if x > y {
        1
    } else {
        0
    }
}

// the same comparator in Rust's own convention, reached through a
// platform-convention shim, the cb_crossed side
fn cmp_rust(a: *const i32, b: *const i32) -> i32 {
    let (x, y) = unsafe { (*a, *b) };
    if x < y {
        -1
    } else if x > y {
        1
    } else {
        0
    }
}
extern "C" fn cmp_crossed(a: *const i32, b: *const i32) -> i32 {
    cmp_rust(a, b)
}

// read through a volatile so consume cannot be cloned for a known comparator
static mut CMP_PLATFORM: CompareFn = cmp_platform;
static mut CMP_CROSSED: CompareFn = cmp_crossed;

#[inline(never)]
fn consume(cmp: CompareFn, a: *const i32, n: i64) -> i64 {
    let mut acc: i64 = 0;
    let mut i: i64 = 0;
    while i + 1 < n {
        unsafe {
            acc += cmp(a.offset(i as isize), a.offset(i as isize + 1)) as i64 * (i & 7);
        }
        i += 1;
    }
    acc
}

pub fn cb_crossed() -> f64 {
    let cmp = unsafe { read_volatile(&raw const CMP_CROSSED) };
    consume(cmp, p!(I32_A), N_SMALL as i64) as f64
}

pub fn cb_platform() -> f64 {
    let cmp = unsafe { read_volatile(&raw const CMP_PLATFORM) };
    consume(cmp, p!(I32_A), N_SMALL as i64) as f64
}

// a 40-byte record; c and d are only carried, as in C
#[allow(dead_code)]
#[derive(Clone, Copy)]
struct Box5 {
    a: i64,
    b: i64,
    c: i64,
    d: i64,
    e: i64,
}

#[inline(never)]
fn box_make(v: i32) -> Box5 {
    Box5 { a: v as i64, b: v as i64 * 2, c: (v + 3) as i64, d: (v ^ 5) as i64, e: 1 }
}

#[inline(never)]
fn box_step(x: Box5) -> Box5 {
    let mut y = x;
    y.a = x.a + x.e;
    y.e = x.e + x.b;
    y
}

pub fn rec_return() -> f64 {
    let a: *const i32 = p!(I32_A);
    let mut acc: i64 = 0;
    unsafe {
        for i in 0..N_SMALL {
            let b0 = box_make(*a.add(i));
            let b1 = box_step(b0);
            let b2 = box_step(b1);
            acc += b2.a + b2.e;
        }
    }
    acc as f64
}

pub fn rec_update() -> f64 {
    let bodies: *mut Body = pm!(BODIES);
    let dt = 0.00390625f32;
    unsafe {
        for i in 0..N_PART {
            let b = bodies.add(i);
            (*b).nx = (*b).x + (*b).vx * dt;
            (*b).ny = (*b).y + (*b).vy * dt;
            (*b).nz = (*b).z + (*b).vz * dt;
        }
        (*bodies).nx as f64 + (*bodies.add(N_PART / 2)).ny as f64 + (*bodies.add(N_PART - 1)).nz as f64
    }
}

pub fn op_dispatch() -> f64 {
    let a: *const u8 = p!(U8_A);
    let mut acc: i64 = 0;
    let mut reg: i64 = 1;
    unsafe {
        for i in 0..N_BYTES {
            let op = *a.add(i) & 15;
            if op == 0 {
                reg = (reg + 3) & 0xFFFFF;
            } else if op == 1 {
                reg ^= 0x5A;
            } else if op == 2 {
                reg = (reg >> 1) + 1;
            } else if op == 3 {
                acc += reg & 0xFF;
            } else if op == 4 {
                reg = (reg * 3) & 0xFFFFF;
            } else if op == 5 {
                reg |= 0x11;
            } else if op == 6 {
                reg &= 0xFFF;
            } else if op == 7 {
                acc += reg >> 12;
            } else if op == 8 {
                reg = (reg + acc) & 0xFFFFF;
            } else if op == 9 {
                acc += 1;
            } else if op == 10 {
                reg = (reg << 2) & 0xFFFFF;
            } else if op == 11 {
                acc += reg & 0x0F;
            } else if op == 12 {
                reg ^= reg >> 3;
            } else if op == 13 {
                reg = (reg + 0x1234) & 0xFFFFF;
            } else if op == 14 {
                acc += (reg >> 4) & 0x3F;
            } else {
                reg = (reg * 5 + 1) & 0xFFFFF;
            }
        }
    }
    acc as f64
}

pub fn parse_ints() -> f64 {
    let text: *const u8 = p!(TEXT);
    let mut sum: i64 = 0;
    let mut count: i64 = 0;
    let mut i = 0;
    unsafe {
        while i < N_TEXT {
            while i < N_TEXT && *text.add(i) == 32 {
                i += 1;
            }
            if i >= N_TEXT {
                break;
            }
            let mut v: i64 = 0;
            while i < N_TEXT && *text.add(i) >= 48 && *text.add(i) <= 57 {
                v = v * 10 + (*text.add(i) - 48) as i64;
                i += 1;
            }
            sum += v;
            count += 1;
        }
    }
    (sum + count) as f64
}

fn tree_walk(nodes: *const Node, n: i32) -> i64 {
    if n < 0 {
        return 0;
    }
    let node = unsafe { *nodes.add(n as usize) };
    node.val as i64 + tree_walk(nodes, node.left) + tree_walk(nodes, node.right)
}

pub fn tree_sum() -> f64 {
    tree_walk(p!(NODES), unsafe { TREE_ROOT }) as f64
}
