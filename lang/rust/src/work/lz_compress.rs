//! lz_compress: an LZ77 compressor in the style of LZ4's fast mode, a hash of
//! the next four bytes finding the last place they occurred, then the matching
//! decompressor, over 256 KB of text. the round trip is checked byte for byte

use super::{fnv1a, FNV_BASIS};
use crate::rand;
use std::sync::OnceLock;

const LEN: usize = 256 * 1024;
const HASH_BITS: u32 = 14;
const MIN_MATCH: usize = 4;
const MAX_MATCH: usize = MIN_MATCH + 127;
const MAX_RUN: usize = 128;
const WINDOW: usize = 65535;

static INPUT: OnceLock<Vec<u8>> = OnceLock::new();

pub fn init() {
    let mut s: u64 = 0x4C5A3737;
    let vocab: Vec<Vec<u8>> = (0..512)
        .map(|_| {
            let len = 1 + rand(&mut s) % 9;
            (0..len).map(|_| b'a' + (rand(&mut s) % 26) as u8).collect()
        })
        .collect();
    let mut input = Vec::with_capacity(LEN);
    while input.len() < LEN {
        let r = rand(&mut s);
        let v = (((r & 511) * ((r >> 16) & 511)) >> 9) as usize;
        for &b in &vocab[v] {
            if input.len() == LEN {
                break;
            }
            input.push(b);
        }
        if input.len() < LEN {
            input.push(if (r >> 40) % 16 == 0 { b'\n' } else { b' ' });
        }
    }
    INPUT.set(input).ok();
}

// literal runs are a token of length - 1 below 0x80 and the bytes; a match is
// 0x80 | (length - 4) and a little-endian 16-bit distance back
fn emit_literals(lits: &[u8], out: &mut Vec<u8>) {
    for run in lits.chunks(MAX_RUN) {
        out.push((run.len() - 1) as u8);
        out.extend_from_slice(run);
    }
}

fn compress(input: &[u8], out: &mut Vec<u8>) {
    let mut head = vec![0u32; 1 << HASH_BITS];
    let n = input.len();
    let (mut ip, mut lit) = (0, 0);
    while ip + MIN_MATCH <= n {
        let seq = u32::from_le_bytes(input[ip..ip + 4].try_into().unwrap());
        let h = (seq.wrapping_mul(2654435761) >> (32 - HASH_BITS)) as usize;
        let cand = head[h] as usize;
        head[h] = ip as u32 + 1;
        if cand != 0 {
            let c = cand - 1;
            if ip - c <= WINDOW && input[c..c + MIN_MATCH] == input[ip..ip + MIN_MATCH] {
                let mut len = MIN_MATCH;
                while ip + len < n && len < MAX_MATCH && input[c + len] == input[ip + len] {
                    len += 1;
                }
                emit_literals(&input[lit..ip], out);
                let dist = ip - c;
                out.push((0x80 | (len - MIN_MATCH)) as u8);
                out.extend_from_slice(&(dist as u16).to_le_bytes());
                ip += len;
                lit = ip;
                continue;
            }
        }
        ip += 1;
    }
    emit_literals(&input[lit..], out);
}

fn decompress(input: &[u8], out: &mut Vec<u8>) {
    let mut ip = 0;
    while ip < input.len() {
        let t = input[ip];
        ip += 1;
        if t < 0x80 {
            let run = t as usize + 1;
            out.extend_from_slice(&input[ip..ip + run]);
            ip += run;
        } else {
            let len = (t & 0x7F) as usize + MIN_MATCH;
            let dist = u16::from_le_bytes([input[ip], input[ip + 1]]) as usize;
            ip += 2;
            // the match may overlap what it copies, so byte by byte
            let from = out.len() - dist;
            for k in 0..len {
                let b = out[from + k];
                out.push(b);
            }
        }
    }
}

pub fn run() -> f64 {
    let input = INPUT.get().unwrap();
    let mut packed = Vec::with_capacity(LEN + LEN / MAX_RUN + 16);
    let mut unpacked = Vec::with_capacity(LEN);
    compress(input, &mut packed);
    decompress(&packed, &mut unpacked);
    if unpacked != *input {
        return -2.0;
    }
    let h = fnv1a(FNV_BASIS, &packed);
    packed.len() as f64 + (h % 1000003) as f64
}
