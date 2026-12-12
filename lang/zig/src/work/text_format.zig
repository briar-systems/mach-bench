//! text_format: a 20000-line report formatted into one growing buffer with
//! std's formatted printing, zero-padded and left-aligned fields included.
//! the fields are unsigned, since zig's formatter signs a padded signed integer

const std = @import("std");
const common = @import("common.zig");

const TF_ROWS = 20000;

const tf_names = [_][]const u8{
    "alder",    "birch",   "cedar", "dogwood", "elm",   "fir",    "ginkgo", "hazel",
    "ironwood", "juniper", "kapok", "larch",   "maple", "nutmeg", "oak",    "poplar",
};

var tf_name: [TF_ROWS]u32 = undefined;
var tf_qty: [TF_ROWS]u64 = undefined;
var tf_price: [TF_ROWS]u64 = undefined;

pub fn init() void {
    var s: u64 = 0x464F524D4154;
    for (0..TF_ROWS) |i| {
        tf_name[i] = @intCast(common.rand(&s) % 16);
        tf_qty[i] = common.rand(&s) % 1000;
        tf_price[i] = common.rand(&s) % 10000000;
    }
}

fn report(out: *std.Io.Writer) !void {
    for (0..TF_ROWS) |i| {
        const total = tf_qty[i] * tf_price[i];
        try out.print("{d:0>6} {s:<10} qty={d} total={d}.{d:0>2}\n", .{
            i, tf_names[tf_name[i]], tf_qty[i], total / 100, total % 100,
        });
    }
}

pub fn run() f64 {
    var buf = std.Io.Writer.Allocating.initCapacity(common.gpa, 4096) catch return -1.0;
    defer buf.deinit();
    report(&buf.writer) catch return -1.0;
    const text = buf.written();
    const h = common.fnv1a(common.FNV_BASIS, text);
    return @as(f64, @floatFromInt(text.len)) + @as(f64, @floatFromInt(h % 1000003));
}
