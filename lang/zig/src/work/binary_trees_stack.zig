//! binary_trees_stack: binary_trees with every node bumped off a
//! std.heap.FixedBufferAllocator, a mark taken before each tree and released
//! after its check. the allocator has no mark call, so the mark is its saved
//! end_index and the release puts it back

const std = @import("std");
const common = @import("common.zig");

const BT_MIN_DEPTH = 4;
const BT_MAX_DEPTH = 12;

// enough for the stretch tree, or the long-lived tree under the deepest short one
const POOL_NODES = 1 << (BT_MAX_DEPTH + 2);

const Node = struct {
    left: ?*Node,
    right: ?*Node,
};

pub fn init() void {}

fn build(a: std.mem.Allocator, depth: u32) !*Node {
    const n = try a.create(Node);
    n.* = .{ .left = null, .right = null };
    if (depth > 0) {
        n.left = try build(a, depth - 1);
        n.right = try build(a, depth - 1);
    }
    return n;
}

fn check(n: *const Node) i64 {
    const l = n.left orelse return 1;
    return 1 + check(l) + check(n.right.?);
}

fn once(fba: *std.heap.FixedBufferAllocator, depth: u32) !i64 {
    const mark = fba.end_index;
    defer fba.end_index = mark;
    return check(try build(fba.allocator(), depth));
}

fn work(gpa: std.mem.Allocator) !i64 {
    const buffer = try gpa.alloc(Node, POOL_NODES);
    defer gpa.free(buffer);
    var fba = std.heap.FixedBufferAllocator.init(std.mem.sliceAsBytes(buffer));
    var total = try once(&fba, BT_MAX_DEPTH + 1);
    const long_lived = try build(fba.allocator(), BT_MAX_DEPTH);
    var depth: u32 = BT_MIN_DEPTH;
    while (depth <= BT_MAX_DEPTH) : (depth += 2) {
        const iterations = @as(i64, 1) << @intCast(BT_MAX_DEPTH - depth + BT_MIN_DEPTH);
        var sum: i64 = 0;
        var i: i64 = 0;
        while (i < iterations) : (i += 1) sum += try once(&fba, depth);
        total += sum * depth;
    }
    total += check(long_lived);
    return total;
}

pub fn run() f64 {
    const total = work(common.gpa) catch return -1.0;
    return @floatFromInt(total);
}
