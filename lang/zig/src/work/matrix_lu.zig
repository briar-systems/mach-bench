//! matrix_lu: a small linear-algebra pipeline on 96x96 f64 matrices. a product
//! of two inputs is made symmetric and diagonally dominant, factored by LU with
//! partial pivoting, and solved against a right-hand side. every matrix is
//! allocated for the call

const std = @import("std");
const common = @import("common.zig");

const LU_N = 96;

var lu_a: [LU_N * LU_N]f64 = undefined;
var lu_b: [LU_N * LU_N]f64 = undefined;
var lu_rhs: [LU_N]f64 = undefined;

pub fn init() void {
    var s: u64 = 0x4C554D4154;
    for (0..LU_N * LU_N) |i| {
        lu_a[i] = @as(f64, @floatFromInt(common.rand(&s) % 2001)) / 1000.0 - 1.0;
        lu_b[i] = @as(f64, @floatFromInt(common.rand(&s) % 2001)) / 1000.0 - 1.0;
    }
    for (&lu_rhs) |*r| r.* = @as(f64, @floatFromInt(common.rand(&s) % 1001)) / 100.0;
}

fn solve(gpa: std.mem.Allocator) !f64 {
    const n = LU_N;
    const m = try gpa.alloc(f64, n * n);
    defer gpa.free(m);
    @memset(m, 0);
    const s = try gpa.alloc(f64, n * n);
    defer gpa.free(s);
    const x = try gpa.alloc(f64, n);
    defer gpa.free(x);
    const perm = try gpa.alloc(usize, n);
    defer gpa.free(perm);

    for (0..n) |i| {
        for (0..n) |k| {
            const aik = lu_a[i * n + k];
            for (0..n) |j| m[i * n + j] += aik * lu_b[k * n + j];
        }
    }
    for (0..n) |i| {
        for (0..n) |j| s[i * n + j] = m[i * n + j] + m[j * n + i];
        s[i * n + i] += 4.0 * n;
    }

    for (perm, 0..) |*p, i| p.* = i;
    for (0..n) |k| {
        var p = k;
        var big = @abs(s[k * n + k]);
        for (k + 1..n) |i| {
            const v = @abs(s[i * n + k]);
            if (v > big) {
                big = v;
                p = i;
            }
        }
        if (p != k) {
            for (0..n) |j| std.mem.swap(f64, &s[k * n + j], &s[p * n + j]);
            std.mem.swap(usize, &perm[k], &perm[p]);
        }
        for (k + 1..n) |i| {
            const f = s[i * n + k] / s[k * n + k];
            s[i * n + k] = f;
            for (k + 1..n) |j| s[i * n + j] -= f * s[k * n + j];
        }
    }

    for (0..n) |i| {
        var v = lu_rhs[perm[i]];
        for (0..i) |j| v -= s[i * n + j] * x[j];
        x[i] = v;
    }
    var i: usize = n;
    while (i > 0) {
        i -= 1;
        var v = x[i];
        for (i + 1..n) |j| v -= s[i * n + j] * x[j];
        x[i] = v / s[i * n + i];
    }

    var sum: f64 = 0;
    for (x, 0..) |xi, k| sum += xi * @as(f64, @floatFromInt(k + 1));
    return sum;
}

pub fn run() f64 {
    return solve(common.gpa) catch -1.0;
}
