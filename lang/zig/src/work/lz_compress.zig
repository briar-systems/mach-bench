//! lz_compress: an LZ77 compressor in the style of LZ4's fast mode, a hash of
//! the next four bytes finding the last place they occurred, then the matching
//! decompressor, over 256 KB of text. the round trip is checked byte for byte

const std = @import("std");
const common = @import("common.zig");

const LZ_LEN = 256 * 1024;
const LZ_HASH_BITS = 14;
const LZ_MIN_MATCH = 4;
const LZ_MAX_MATCH = LZ_MIN_MATCH + 127;
const LZ_MAX_RUN = 128;
const LZ_WINDOW = 65535;

var lz_input: [LZ_LEN]u8 = undefined;

pub fn init() void {
    var s: u64 = 0x4C5A3737;
    var vocab: [512][10]u8 = undefined;
    var vocab_len: [512]usize = undefined;
    for (0..512) |v| {
        vocab_len[v] = 1 + common.rand(&s) % 9;
        for (0..vocab_len[v]) |k| vocab[v][k] = @intCast('a' + common.rand(&s) % 26);
    }
    var pos: usize = 0;
    while (pos < LZ_LEN) {
        const r = common.rand(&s);
        const v = ((r & 511) * ((r >> 16) & 511)) >> 9;
        var k: usize = 0;
        while (k < vocab_len[v] and pos < LZ_LEN) : (k += 1) {
            lz_input[pos] = vocab[v][k];
            pos += 1;
        }
        if (pos < LZ_LEN) {
            lz_input[pos] = if ((r >> 40) % 16 == 0) '\n' else ' ';
            pos += 1;
        }
    }
}

// literal runs are a token of length - 1 below 0x80 and the bytes; a match is
// 0x80 | (length - 4) and a little-endian 16-bit distance back
fn emit_literals(in: []const u8, from0: usize, to: usize, out: []u8, op0: usize) usize {
    var from = from0;
    var op = op0;
    while (from < to) {
        const run_len = @min(to - from, LZ_MAX_RUN);
        out[op] = @intCast(run_len - 1);
        op += 1;
        @memcpy(out[op..][0..run_len], in[from..][0..run_len]);
        op += run_len;
        from += run_len;
    }
    return op;
}

fn compress(in: []const u8, out: []u8) usize {
    var head: [1 << LZ_HASH_BITS]u32 = @splat(0);
    const n = in.len;
    var ip: usize = 0;
    var op: usize = 0;
    var lit: usize = 0;
    while (ip + LZ_MIN_MATCH <= n) {
        const seq = std.mem.readInt(u32, in[ip..][0..4], .little);
        const h = (seq *% 2654435761) >> (32 - LZ_HASH_BITS);
        const cand: usize = head[h];
        head[h] = @intCast(ip + 1);
        if (cand != 0) {
            const c = cand - 1;
            if (ip - c <= LZ_WINDOW and std.mem.eql(u8, in[c..][0..LZ_MIN_MATCH], in[ip..][0..LZ_MIN_MATCH])) {
                var len: usize = LZ_MIN_MATCH;
                while (ip + len < n and len < LZ_MAX_MATCH and in[c + len] == in[ip + len]) len += 1;
                op = emit_literals(in, lit, ip, out, op);
                const dist = ip - c;
                out[op] = @intCast(0x80 | (len - LZ_MIN_MATCH));
                out[op + 1] = @intCast(dist & 0xFF);
                out[op + 2] = @intCast(dist >> 8);
                op += 3;
                ip += len;
                lit = ip;
                continue;
            }
        }
        ip += 1;
    }
    return emit_literals(in, lit, n, out, op);
}

fn decompress(in: []const u8, out: []u8) usize {
    var ip: usize = 0;
    var op: usize = 0;
    while (ip < in.len) {
        const t = in[ip];
        ip += 1;
        if (t < 0x80) {
            const run_len = @as(usize, t) + 1;
            @memcpy(out[op..][0..run_len], in[ip..][0..run_len]);
            ip += run_len;
            op += run_len;
        } else {
            const len = @as(usize, t & 0x7F) + LZ_MIN_MATCH;
            const dist = @as(usize, in[ip]) | @as(usize, in[ip + 1]) << 8;
            ip += 2;
            for (0..len) |_| {
                out[op] = out[op - dist];
                op += 1;
            }
        }
    }
    return op;
}

pub fn run() f64 {
    const gpa = common.gpa;
    const packed_buf = gpa.alloc(u8, LZ_LEN + LZ_LEN / LZ_MAX_RUN + 16) catch return -1.0;
    defer gpa.free(packed_buf);
    const unpacked = gpa.alloc(u8, LZ_LEN) catch return -1.0;
    defer gpa.free(unpacked);
    const packed_len = compress(&lz_input, packed_buf);
    const unpacked_len = decompress(packed_buf[0..packed_len], unpacked);
    const same = unpacked_len == LZ_LEN and std.mem.eql(u8, unpacked, &lz_input);
    const h = common.fnv1a(common.FNV_BASIS, packed_buf[0..packed_len]);
    if (!same) return -2.0;
    return @as(f64, @floatFromInt(packed_len)) + @as(f64, @floatFromInt(h % 1000003));
}
