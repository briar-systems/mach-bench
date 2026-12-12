//! what every kernel shares: the kernel record, the shared generator, the
//! hash each workload folds its output into, and the allocator they use

const std = @import("std");

pub const Kernel = struct {
    name: []const u8,
    run: *const fn () f64,
    iters: u32,
    tol: f64,
    group: []const u8,
    tier: []const u8,
};

// std's general-purpose allocator for multithreaded release builds. main's
// init.gpa in ReleaseSafe is the leak-checking SafeAllocator, which a release
// program replaces
pub const gpa: std.mem.Allocator = std.heap.smp_allocator;

// xorshift64*, the shared generator every language implements alike
pub fn rand(state: *u64) u64 {
    var x = state.*;
    x ^= x >> 12;
    x ^= x << 25;
    x ^= x >> 27;
    state.* = x;
    return x *% 0x2545F4914F6CDD1D;
}

pub const FNV_BASIS: u64 = 0xCBF29CE484222325;

pub fn fnv1a(h0: u64, data: []const u8) u64 {
    var h = h0;
    for (data) |b| h = (h ^ b) *% 0x100000001B3;
    return h;
}
