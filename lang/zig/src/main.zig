//! the zig harness: runs every kernel and writes one line per kernel in the
//! result protocol of doc/languages.md

const std = @import("std");
const Io = std.Io;
const common = @import("work/common.zig");
const codegen = @import("codegen.zig");
const json_parse = @import("work/json_parse.zig");
const regex_match = @import("work/regex_match.zig");
const word_freq = @import("work/word_freq.zig");
const text_format = @import("work/text_format.zig");
const lz_compress = @import("work/lz_compress.zig");
const hash_map = @import("work/hash_map.zig");
const sort_records = @import("work/sort_records.zig");
const binary_trees = @import("work/binary_trees.zig");
const binary_trees_stack = @import("work/binary_trees_stack.zig");
const bytecode_vm = @import("work/bytecode_vm.zig");
const nbody = @import("work/nbody.zig");
const ray_trace = @import("work/ray_trace.zig");
const matrix_lu = @import("work/matrix_lu.zig");

const Kernel = common.Kernel;

const workloads = [_]Kernel{
    .{ .name = "json_parse", .run = json_parse.run, .iters = 2, .tol = 0, .group = "text", .tier = "workload" },
    .{ .name = "regex_match", .run = regex_match.run, .iters = 1, .tol = 0, .group = "text", .tier = "workload" },
    .{ .name = "word_freq", .run = word_freq.run, .iters = 1, .tol = 0, .group = "text", .tier = "workload" },
    .{ .name = "text_format", .run = text_format.run, .iters = 1, .tol = 0, .group = "text", .tier = "workload" },
    .{ .name = "lz_compress", .run = lz_compress.run, .iters = 2, .tol = 0, .group = "text", .tier = "workload" },
    .{ .name = "hash_map", .run = hash_map.run, .iters = 1, .tol = 0, .group = "systems", .tier = "workload" },
    .{ .name = "sort_records", .run = sort_records.run, .iters = 1, .tol = 0, .group = "systems", .tier = "workload" },
    .{ .name = "binary_trees", .run = binary_trees.run, .iters = 1, .tol = 0, .group = "systems", .tier = "workload" },
    .{ .name = "binary_trees_stack", .run = binary_trees_stack.run, .iters = 1, .tol = 0, .group = "systems", .tier = "workload" },
    .{ .name = "bytecode_vm", .run = bytecode_vm.run, .iters = 1, .tol = 0, .group = "systems", .tier = "workload" },
    .{ .name = "nbody", .run = nbody.run, .iters = 2, .tol = 1e-9, .group = "numeric", .tier = "workload" },
    .{ .name = "ray_trace", .run = ray_trace.run, .iters = 2, .tol = 1e-9, .group = "numeric", .tier = "workload" },
    .{ .name = "matrix_lu", .run = matrix_lu.run, .iters = 10, .tol = 1e-9, .group = "numeric", .tier = "workload" },
};

// zig compiles one unit, so the table is a var: the timing loop reaches every
// kernel through a pointer it cannot resolve, and inlines none of them
var registry = codegen.kernels ++ workloads;

// keeps the optimiser from discarding kernel results
var sink: f64 = 0;

fn time_kernel(io: Io, k: *const Kernel, checksum: *f64) i64 {
    var acc: f64 = 0;
    var last: f64 = 0;
    const t0 = Io.Clock.awake.now(io);
    for (0..k.iters) |_| {
        last = k.run();
        acc += last;
    }
    const t1 = Io.Clock.awake.now(io);
    std.mem.doNotOptimizeAway(acc);
    sink = acc;
    checksum.* = last;
    return @intCast(t1.nanoseconds - t0.nanoseconds);
}

pub fn main(init: std.process.Init) !void {
    const io = init.io;

    var reps: u32 = 7;
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    if (args.len > 1) {
        const n = std.fmt.parseInt(u32, args[1], 10) catch 0;
        if (n >= 1) reps = n;
    }

    codegen.init();
    json_parse.init();
    regex_match.init();
    word_freq.init();
    text_format.init();
    lz_compress.init();
    hash_map.init();
    sort_records.init();
    binary_trees.init();
    binary_trees_stack.init();
    bytecode_vm.init();
    nbody.init();
    ray_trace.init();
    matrix_lu.init();

    var buf: [4096]u8 = undefined;
    var stdout = Io.File.stdout().writerStreaming(io, &buf);
    const out = &stdout.interface;

    for (&registry) |*k| {
        var checksum: f64 = 0;
        _ = time_kernel(io, k, &checksum);
        var best: i64 = 0;
        for (0..reps) |r| {
            const ns = time_kernel(io, k, &checksum);
            if (r == 0 or ns < best) best = ns;
        }
        try out.print("{s}\t{d}\t{d}\t{d}\t{d}\t{s}\t{s}\n", .{ k.name, best, k.iters, checksum, k.tol, k.group, k.tier });
        try out.flush();
    }
}
