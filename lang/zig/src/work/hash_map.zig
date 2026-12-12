//! hash_map: std's AutoHashMap from u64 to u64 put through a mix of work:
//! 40000 inserts, 80000 lookups that hit half the time, a third of the keys
//! removed, the lookups again, the removed keys put back, and a walk over what
//! is left

const std = @import("std");
const common = @import("common.zig");

const HM_KEYS = 40000;
const HM_QUERIES = 80000;

var hm_keys: [HM_KEYS]u64 = undefined;
var hm_queries: [HM_QUERIES]u64 = undefined;

pub fn init() void {
    var s: u64 = 0x484153484D4150;
    for (&hm_keys) |*k| k.* = common.rand(&s);
    for (&hm_queries) |*q| {
        const r = common.rand(&s);
        q.* = if (r & 1 != 0) hm_keys[(r >> 1) % HM_KEYS] else common.rand(&s);
    }
}

fn work(m: *std.AutoHashMap(u64, u64)) !i64 {
    var total: i64 = 0;
    for (hm_keys, 0..) |k, i| try m.put(k, i);
    var round: i64 = 1;
    while (round <= 2) : (round += 1) {
        var hits: i64 = 0;
        var sum: i64 = 0;
        for (hm_queries) |q| {
            if (m.get(q)) |v| {
                hits += 1;
                sum += @intCast(v);
            }
        }
        total += hits * round + sum * (round + 2);
        if (round == 1) {
            var i: usize = 0;
            while (i < HM_KEYS) : (i += 3) total += @intFromBool(m.remove(hm_keys[i]));
        }
    }
    var i: usize = 0;
    while (i < HM_KEYS) : (i += 3) try m.put(hm_keys[i], i * 2);
    var left: i64 = 0;
    var it = m.valueIterator();
    while (it.next()) |v| left += @intCast(v.*);
    total += @as(i64, m.count()) * 11 + left * 13;
    return total;
}

pub fn run() f64 {
    var m = std.AutoHashMap(u64, u64).init(common.gpa);
    defer m.deinit();
    const total = work(&m) catch return -1.0;
    return @floatFromInt(total);
}
