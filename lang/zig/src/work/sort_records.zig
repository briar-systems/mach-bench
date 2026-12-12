//! sort_records: 20000 records sorted by score, highest first, then by name,
//! then by id, with std's sort and a comparator. each call sorts a fresh copy
//! of the same input

const std = @import("std");
const common = @import("common.zig");

const SR_ROWS = 20000;

const Record = struct {
    name: [16]u8,
    age: i32,
    id: i32,
    score: i64,
};

var sr_input: [SR_ROWS]Record = undefined;
var sr_work: [SR_ROWS]Record = undefined;

pub fn init() void {
    var s: u64 = 0x534F5254;
    for (&sr_input, 0..) |*r, i| {
        r.name = @splat(0);
        const len = 3 + common.rand(&s) % 10;
        for (0..len) |k| r.name[k] = @intCast('a' + common.rand(&s) % 4);
        r.age = @intCast(18 + common.rand(&s) % 80);
        r.id = @intCast(i);
        r.score = @intCast(common.rand(&s) % 1000);
    }
}

fn by_score(_: void, x: Record, y: Record) bool {
    if (x.score != y.score) return x.score > y.score;
    switch (std.mem.order(u8, std.mem.sliceTo(&x.name, 0), std.mem.sliceTo(&y.name, 0))) {
        .lt => return true,
        .gt => return false,
        .eq => return x.id < y.id,
    }
}

pub fn run() f64 {
    sr_work = sr_input;
    std.mem.sort(Record, &sr_work, {}, by_score);
    var total: i64 = 0;
    for (sr_work, 0..) |r, i| total += @as(i64, @intCast(i + 1)) * (r.id + r.age);
    return @floatFromInt(total);
}
