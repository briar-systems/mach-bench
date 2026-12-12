//! json_parse: a JSON document of about 256 KB parsed into a tree of values,
//! walked for a summary, and dropped. strings are unescaped into Strings of
//! their own, arrays and objects are Vecs that grow as they fill

use super::{fnv1a, FNV_BASIS};
use crate::rand;
use std::sync::OnceLock;

const JSON_FILL: usize = 256 * 1024;

static TEXT: OnceLock<Vec<u8>> = OnceLock::new();

enum Value {
    Null,
    Bool(bool),
    Number(i64),
    Str(String),
    Array(Vec<Value>),
    Object(Vec<(String, Value)>),
}

fn put_int(out: &mut Vec<u8>, v: i64) {
    out.extend_from_slice(v.to_string().as_bytes());
}

fn put_hex(out: &mut Vec<u8>, v: u64) {
    out.extend_from_slice(format!("{v:04x}").as_bytes());
}

// letters and spaces with an escape now and then: quotes, backslashes,
// control characters, and \u escapes that decode to two or three bytes
fn put_string(out: &mut Vec<u8>, s: &mut u64) {
    out.push(b'"');
    let len = 3 + rand(s) % 14;
    for _ in 0..len {
        let r = rand(s) % 48;
        match r {
            0..26 => out.push(b'a' + r as u8),
            26..32 => out.push(b' '),
            32 => out.extend_from_slice(b"\\\""),
            33 => out.extend_from_slice(b"\\\\"),
            34 => out.extend_from_slice(b"\\n"),
            35 => out.extend_from_slice(b"\\t"),
            36 => {
                out.extend_from_slice(b"\\u");
                put_hex(out, 0xC0 + rand(s) % 64);
            }
            37 => {
                out.extend_from_slice(b"\\u");
                put_hex(out, 0x2000 + rand(s) % 4096);
            }
            _ => out.push(b'A' + (r - 38) as u8),
        }
    }
    out.push(b'"');
}

pub fn init() {
    let mut s: u64 = 0x4A534F4E5041;
    let mut out = Vec::with_capacity(300 * 1024);
    out.extend_from_slice(b"[\n");
    let mut id: i64 = 0;
    while out.len() < JSON_FILL {
        if id > 0 {
            out.extend_from_slice(b",\n");
        }
        out.extend_from_slice(b"  {\"id\": ");
        put_int(&mut out, id);
        out.extend_from_slice(b", \"name\": ");
        put_string(&mut out, &mut s);
        out.extend_from_slice(b", \"active\": ");
        out.extend_from_slice(if rand(&mut s) & 1 != 0 { b"true" } else { b"false" });
        out.extend_from_slice(b", \"score\": ");
        put_int(&mut out, (rand(&mut s) % 1000001) as i64 - 500000);
        out.extend_from_slice(b", \"tags\": [");
        let tags = rand(&mut s) % 5;
        for i in 0..tags {
            if i > 0 {
                out.extend_from_slice(b", ");
            }
            put_string(&mut out, &mut s);
        }
        out.extend_from_slice(b"], \"pos\": {\"x\": ");
        put_int(&mut out, (rand(&mut s) % 2001) as i64 - 1000);
        out.extend_from_slice(b", \"y\": ");
        put_int(&mut out, (rand(&mut s) % 2001) as i64 - 1000);
        out.extend_from_slice(b", \"z\": ");
        put_int(&mut out, (rand(&mut s) % 2001) as i64 - 1000);
        out.extend_from_slice(b"}, \"parent\": ");
        if rand(&mut s) % 3 == 0 {
            out.extend_from_slice(b"null");
        } else {
            put_int(&mut out, (rand(&mut s) % (id as u64 + 1)) as i64);
        }
        out.extend_from_slice(b", \"history\": [");
        let history = rand(&mut s) % 9;
        for i in 0..history {
            if i > 0 {
                out.push(b',');
            }
            put_int(&mut out, (rand(&mut s) % 100000) as i64);
        }
        out.extend_from_slice(b"]}");
        id += 1;
    }
    out.extend_from_slice(b"\n]\n");
    TEXT.set(out).ok();
}

#[derive(Debug)]
struct Error;

struct Parser<'a> {
    text: &'a [u8],
    at: usize,
}

impl Parser<'_> {
    fn peek(&self) -> Option<u8> {
        self.text.get(self.at).copied()
    }

    fn skip_ws(&mut self) {
        while let Some(b' ' | b'\n' | b'\r' | b'\t') = self.peek() {
            self.at += 1;
        }
    }

    // a string's escapes never decode longer than they are written, so the
    // raw span bounds the allocation
    fn string(&mut self) -> Result<String, Error> {
        self.at += 1;
        let start = self.at;
        loop {
            match self.peek() {
                None => return Err(Error),
                Some(b'"') => break,
                Some(b'\\') => self.at += 2,
                Some(_) => self.at += 1,
            }
        }
        let raw = &self.text[start..self.at];
        self.at += 1;
        let mut out = String::with_capacity(raw.len());
        let mut q = 0;
        while q < raw.len() {
            let c = raw[q];
            q += 1;
            if c != b'\\' {
                out.push(c as char);
                continue;
            }
            let e = *raw.get(q).ok_or(Error)?;
            q += 1;
            match e {
                b'"' => out.push('"'),
                b'\\' => out.push('\\'),
                b'/' => out.push('/'),
                b'b' => out.push('\u{8}'),
                b'f' => out.push('\u{c}'),
                b'n' => out.push('\n'),
                b'r' => out.push('\r'),
                b't' => out.push('\t'),
                b'u' => {
                    let hex = raw.get(q..q + 4).ok_or(Error)?;
                    let hex = std::str::from_utf8(hex).map_err(|_| Error)?;
                    let cp = u32::from_str_radix(hex, 16).map_err(|_| Error)?;
                    out.push(char::from_u32(cp).ok_or(Error)?);
                    q += 4;
                }
                _ => return Err(Error),
            }
        }
        Ok(out)
    }

    fn number(&mut self) -> Result<i64, Error> {
        let neg = self.peek() == Some(b'-');
        if neg {
            self.at += 1;
        }
        let start = self.at;
        let mut v: i64 = 0;
        while let Some(c @ b'0'..=b'9') = self.peek() {
            v = v * 10 + (c - b'0') as i64;
            self.at += 1;
        }
        if self.at == start {
            return Err(Error);
        }
        Ok(if neg { -v } else { v })
    }

    fn literal(&mut self, word: &[u8], v: Value) -> Result<Value, Error> {
        if !self.text[self.at..].starts_with(word) {
            return Err(Error);
        }
        self.at += word.len();
        Ok(v)
    }

    fn array(&mut self) -> Result<Value, Error> {
        self.at += 1;
        let mut items = Vec::new();
        self.skip_ws();
        if self.peek() == Some(b']') {
            self.at += 1;
            return Ok(Value::Array(items));
        }
        loop {
            items.push(self.value()?);
            self.skip_ws();
            match self.peek() {
                Some(b',') => self.at += 1,
                Some(b']') => {
                    self.at += 1;
                    return Ok(Value::Array(items));
                }
                _ => return Err(Error),
            }
        }
    }

    fn object(&mut self) -> Result<Value, Error> {
        self.at += 1;
        let mut members = Vec::new();
        self.skip_ws();
        if self.peek() == Some(b'}') {
            self.at += 1;
            return Ok(Value::Object(members));
        }
        loop {
            if self.peek() != Some(b'"') {
                return Err(Error);
            }
            let key = self.string()?;
            self.skip_ws();
            if self.peek() != Some(b':') {
                return Err(Error);
            }
            self.at += 1;
            let v = self.value()?;
            members.push((key, v));
            self.skip_ws();
            match self.peek() {
                Some(b',') => {
                    self.at += 1;
                    self.skip_ws();
                }
                Some(b'}') => {
                    self.at += 1;
                    return Ok(Value::Object(members));
                }
                _ => return Err(Error),
            }
        }
    }

    fn value(&mut self) -> Result<Value, Error> {
        self.skip_ws();
        match self.peek().ok_or(Error)? {
            b'{' => self.object(),
            b'[' => self.array(),
            b'"' => Ok(Value::Str(self.string()?)),
            b't' => self.literal(b"true", Value::Bool(true)),
            b'f' => self.literal(b"false", Value::Bool(false)),
            b'n' => self.literal(b"null", Value::Null),
            b'-' | b'0'..=b'9' => Ok(Value::Number(self.number()?)),
            _ => Err(Error),
        }
    }
}

#[derive(Default)]
struct Summary {
    nodes: i64,
    numbers: i64,
    strings: i64,
    str_bytes: i64,
    key_bytes: i64,
    trues: i64,
    depth: i64,
    hash: u64,
}

fn walk(v: &Value, depth: i64, st: &mut Summary) {
    st.nodes += 1;
    st.depth = st.depth.max(depth);
    match v {
        Value::Null => {}
        Value::Bool(b) => st.trues += *b as i64,
        Value::Number(n) => st.numbers += n,
        Value::Str(s) => {
            st.strings += 1;
            st.str_bytes += s.len() as i64;
            st.hash = fnv1a(st.hash, s.as_bytes());
        }
        Value::Array(items) => items.iter().for_each(|i| walk(i, depth + 1, st)),
        Value::Object(members) => {
            for (k, v) in members {
                st.key_bytes += k.len() as i64;
                st.hash = fnv1a(st.hash, k.as_bytes());
                walk(v, depth + 1, st);
            }
        }
    }
}

pub fn run() -> f64 {
    let mut p = Parser { text: TEXT.get().unwrap(), at: 0 };
    let Ok(root) = p.value() else { return -1.0 };
    let mut st = Summary { hash: FNV_BASIS, ..Default::default() };
    walk(&root, 0, &mut st);
    drop(root);
    let total = st.nodes + st.strings * 3 + st.str_bytes * 5 + st.key_bytes * 7 + st.trues * 11 + st.depth * 13
        + st.numbers
        + (st.hash % 1000003) as i64;
    total as f64
}
