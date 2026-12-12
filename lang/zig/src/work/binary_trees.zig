//! binary_trees: the benchmarks game's binary-trees at depth 12, every node its
//! own allocation. a stretch tree, a long-lived tree, then many short-lived
//! trees of each even depth, built bottom up, checked, and freed

const std = @import("std");
const common = @import("common.zig");

const BT_MIN_DEPTH = 4;
const BT_MAX_DEPTH = 12;

const Node = struct {
    left: ?*Node,
    right: ?*Node,
};

pub fn init() void {}

fn build(gpa: std.mem.Allocator, depth: u32) !*Node {
    const n = try gpa.create(Node);
    n.* = .{ .left = null, .right = null };
    if (depth > 0) {
        errdefer release(gpa, n);
        n.left = try build(gpa, depth - 1);
        n.right = try build(gpa, depth - 1);
    }
    return n;
}

fn check(n: *const Node) i64 {
    const l = n.left orelse return 1;
    return 1 + check(l) + check(n.right.?);
}

fn release(gpa: std.mem.Allocator, n: *Node) void {
    if (n.left) |l| release(gpa, l);
    if (n.right) |r| release(gpa, r);
    gpa.destroy(n);
}

fn once(gpa: std.mem.Allocator, depth: u32) !i64 {
    const t = try build(gpa, depth);
    defer release(gpa, t);
    return check(t);
}

fn work(gpa: std.mem.Allocator) !i64 {
    var total = try once(gpa, BT_MAX_DEPTH + 1);
    const long_lived = try build(gpa, BT_MAX_DEPTH);
    defer release(gpa, long_lived);
    var depth: u32 = BT_MIN_DEPTH;
    while (depth <= BT_MAX_DEPTH) : (depth += 2) {
        const iterations = @as(i64, 1) << @intCast(BT_MAX_DEPTH - depth + BT_MIN_DEPTH);
        var sum: i64 = 0;
        var i: i64 = 0;
        while (i < iterations) : (i += 1) sum += try once(gpa, depth);
        total += sum * depth;
    }
    total += check(long_lived);
    return total;
}

pub fn run() f64 {
    const total = work(common.gpa) catch return -1.0;
    return @floatFromInt(total);
}
