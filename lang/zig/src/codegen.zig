//! the codegen kernels and their shared input data. each kernel mirrors
//! lang/c/kernels.c statement for statement, with runtime safety off, and
//! starts on a 64-byte boundary like the C side's -falign-functions=64

const common = @import("work/common.zig");

pub const N_SMALL = 65536;
pub const N_BYTES = 262144;
pub const MAT_N = 96;
pub const N_PART = 16384;
pub const N_SORT = 4096;
pub const SORT_BLOCK = 64;
pub const N_QUERY = 8192;
pub const NEEDLE_AT = 200000;
pub const NEEDLE_LEN = 8;
pub const N_LIMB = 32768;
pub const N_TREE = 16384;
pub const N_TEXT = 262144;

const Body = extern struct {
    x: f32,
    y: f32,
    z: f32,
    vx: f32,
    vy: f32,
    vz: f32,
    nx: f32,
    ny: f32,
    nz: f32,
};

const Node = extern struct {
    left: i32,
    right: i32,
    val: i32,
};

var f32_a: [N_SMALL]f32 = undefined;
var f32_b: [N_SMALL]f32 = undefined;
var f32_out: [N_SMALL]f32 = undefined;
var f64_a: [N_SMALL]f64 = undefined;
var f64_b: [N_SMALL]f64 = undefined;
var i32_a: [N_SMALL]i32 = undefined;
var i32_b: [N_SMALL]i32 = undefined;
var i64_out: [N_SMALL]i64 = undefined;
var u8_a: [N_BYTES]u8 = undefined;
var mat_a: [MAT_N * MAT_N]f32 = undefined;
var mat_b: [MAT_N * MAT_N]f32 = undefined;
var mat_out: [MAT_N * MAT_N]f32 = undefined;
var sortbuf: [N_SORT]i32 = undefined;
var sorted_a: [N_SMALL]i32 = undefined;
var needle: [NEEDLE_LEN]u8 = undefined;
var limb_a: [N_LIMB]u64 = undefined;
var limb_b: [N_LIMB]u64 = undefined;
var limb_out: [N_LIMB]u64 = undefined;
var u8_out: [N_BYTES]u8 = undefined;
var bodies: [N_PART]Body = undefined;
var nodes: [N_TREE]Node = undefined;
var tree_root: i32 = 0;
var text: [N_TEXT]u8 = undefined;

fn byte_f32(s: *u64) f32 {
    return @as(f32, @floatFromInt(common.rand(s) & 0xFF)) * (1.0 / 256.0);
}

fn byte_f64(s: *u64) f64 {
    return @as(f64, @floatFromInt(common.rand(s) & 0xFF)) * (1.0 / 256.0);
}

// the same draw order as bench_data_init in lang/c/kernels.c
pub fn init() void {
    var s: u64 = 0x9E3779B97F4A7C15;
    for (0..N_SMALL) |i| {
        f32_a[i] = byte_f32(&s);
        f32_b[i] = byte_f32(&s);
        f64_a[i] = byte_f64(&s);
        f64_b[i] = byte_f64(&s);
        i32_a[i] = @intCast(common.rand(&s) & 0xFF);
        i32_b[i] = @intCast(common.rand(&s) & 0xFF);
    }
    for (0..N_BYTES) |i| u8_a[i] = @truncate(common.rand(&s));
    for (0..MAT_N * MAT_N) |i| {
        mat_a[i] = byte_f32(&s);
        mat_b[i] = byte_f32(&s);
    }
    for (0..N_PART) |i| {
        bodies[i].x = byte_f32(&s);
        bodies[i].y = byte_f32(&s);
        bodies[i].z = byte_f32(&s);
        bodies[i].vx = byte_f32(&s);
        bodies[i].vy = byte_f32(&s);
        bodies[i].vz = byte_f32(&s);
    }
    for (0..N_SMALL) |i| sorted_a[i] = @intCast(2 * i);
    for (0..NEEDLE_LEN) |i| needle[i] = u8_a[NEEDLE_AT + i];
    for (0..N_LIMB) |i| {
        limb_a[i] = common.rand(&s);
        limb_b[i] = common.rand(&s);
    }

    for (0..N_TREE) |i| i64_out[i] = @intCast(i);
    var i: usize = N_TREE - 1;
    while (i > 0) : (i -= 1) {
        const j: usize = @intCast(common.rand(&s) % @as(u64, i + 1));
        const t = i64_out[i];
        i64_out[i] = i64_out[j];
        i64_out[j] = t;
    }
    for (0..N_TREE) |k| {
        const n: usize = @intCast(i64_out[k]);
        nodes[n].left = -1;
        nodes[n].right = -1;
        if (2 * k + 1 < N_TREE) nodes[n].left = @intCast(i64_out[2 * k + 1]);
        if (2 * k + 2 < N_TREE) nodes[n].right = @intCast(i64_out[2 * k + 2]);
        nodes[n].val = @intCast(common.rand(&s) & 0xFF);
    }
    tree_root = @intCast(i64_out[0]);

    var pos: usize = 0;
    while (pos + 7 <= N_TEXT) {
        const len = 1 + common.rand(&s) % 6;
        for (0..len) |_| {
            text[pos] = @intCast(48 + common.rand(&s) % 10);
            pos += 1;
        }
        text[pos] = 32;
        pos += 1;
    }
    while (pos < N_TEXT) : (pos += 1) text[pos] = 32;
}

fn f32_saxpy() align(64) f64 {
    @setRuntimeSafety(false);
    const alpha: f32 = 1.0009765625;
    for (0..N_SMALL) |i| {
        f32_out[i] = alpha * f32_a[i] + f32_b[i];
    }
    return @as(f64, f32_out[0]) + @as(f64, f32_out[N_SMALL / 2]) + @as(f64, f32_out[N_SMALL - 1]);
}

fn f64_dot() align(64) f64 {
    @setRuntimeSafety(false);
    var acc: f64 = 0.0;
    for (0..N_SMALL) |i| {
        acc += f64_a[i] * f64_b[i];
    }
    return acc;
}

fn i32_madd() align(64) f64 {
    @setRuntimeSafety(false);
    var acc: i64 = 0;
    for (0..N_SMALL) |i| {
        acc += @as(i64, i32_a[i]) * @as(i64, i32_b[i]);
    }
    return @floatFromInt(acc);
}

fn u8_count() align(64) f64 {
    @setRuntimeSafety(false);
    var n: i64 = 0;
    for (0..N_BYTES) |i| {
        if (u8_a[i] > 127) n += 1;
    }
    return @floatFromInt(n);
}

fn u64_fnv1a() align(64) f64 {
    @setRuntimeSafety(false);
    var h: u64 = 0xCBF29CE484222325;
    for (0..N_BYTES) |i| {
        h ^= @as(u64, u8_a[i]);
        h *%= 0x100000001B3;
    }
    return @floatFromInt(h % 1000000007);
}

fn i32_filter_sum() align(64) f64 {
    @setRuntimeSafety(false);
    var acc: i64 = 0;
    for (0..N_SMALL) |i| {
        if (i32_a[i] > i32_b[i]) acc += i32_a[i];
    }
    return @floatFromInt(acc);
}

fn i64_prefix_sum() align(64) f64 {
    @setRuntimeSafety(false);
    var run: i64 = 0;
    for (0..N_SMALL) |i| {
        run += i32_a[i];
        i64_out[i] = run;
    }
    return @floatFromInt(i64_out[N_SMALL - 1]);
}

fn f32_matmul() align(64) f64 {
    @setRuntimeSafety(false);
    for (0..MAT_N * MAT_N) |i| mat_out[i] = 0.0;
    for (0..MAT_N) |i| {
        for (0..MAT_N) |k| {
            const aik = mat_a[i * MAT_N + k];
            for (0..MAT_N) |j| {
                mat_out[i * MAT_N + j] += aik * mat_b[k * MAT_N + j];
            }
        }
    }
    return @as(f64, mat_out[0]) + @as(f64, mat_out[MAT_N * MAT_N - 1]);
}

fn f32_stencil() align(64) f64 {
    @setRuntimeSafety(false);
    for (1..N_SMALL - 1) |i| {
        f32_out[i] = (f32_a[i - 1] + f32_a[i]) + f32_a[i + 1];
    }
    return @as(f64, f32_out[1]) + @as(f64, f32_out[N_SMALL / 2]) + @as(f64, f32_out[N_SMALL - 2]);
}

fn u8_to_f32() align(64) f64 {
    @setRuntimeSafety(false);
    for (0..N_SMALL) |i| {
        f32_out[i] = @as(f32, @floatFromInt(u8_a[i])) * (1.0 / 256.0);
    }
    return @as(f64, f32_out[0]) + @as(f64, f32_out[N_SMALL / 2]) + @as(f64, f32_out[N_SMALL - 1]);
}

fn u8_sum() align(64) f64 {
    @setRuntimeSafety(false);
    var acc: i64 = 0;
    for (0..N_BYTES) |i| {
        acc += u8_a[i];
    }
    return @floatFromInt(acc);
}

fn bulk_copy() align(64) f64 {
    @setRuntimeSafety(false);
    for (0..N_BYTES) |i| {
        u8_out[i] = u8_a[i];
    }
    return @as(f64, @floatFromInt(u8_out[0])) + @as(f64, @floatFromInt(u8_out[N_BYTES / 2])) + @as(f64, @floatFromInt(u8_out[N_BYTES - 1]));
}

fn copy_short() align(64) f64 {
    @setRuntimeSafety(false);
    var total: i64 = 0;
    for (0..N_BYTES / 64) |r| {
        const n: usize = 8 + (u8_a[r] & 31);
        const src: [*]const u8 = u8_a[r * 64 ..].ptr;
        const dst: [*]u8 = u8_out[r * 64 ..].ptr;
        for (0..n) |j| {
            dst[j] = src[j];
        }
        total += @intCast(n);
    }
    return @as(f64, @floatFromInt(total)) + @as(f64, @floatFromInt(u8_out[N_BYTES - 64]));
}

fn limb_add() align(64) f64 {
    @setRuntimeSafety(false);
    var carry: u64 = 0;
    var fold: u64 = 0;
    for (0..N_LIMB) |i| {
        const s = limb_a[i] +% limb_b[i];
        const c1: u64 = @intFromBool(s < limb_a[i]);
        const t = s +% carry;
        const c2: u64 = @intFromBool(t < s);
        limb_out[i] = t;
        fold ^= t;
        carry = c1 | c2;
    }
    return @as(f64, @floatFromInt(fold % 1000000007)) + @as(f64, @floatFromInt(carry));
}

fn hash_mix() align(64) f64 {
    @setRuntimeSafety(false);
    var h: u64 = 0x9E3779B97F4A7C15;
    for (0..N_LIMB) |i| {
        var k = limb_a[i] *% 0x87C37B91114253D5;
        k = (k << 31) | (k >> 33);
        k = k *% 0x4CF5AD432745937F;
        h = h ^ k;
        h = (h << 27) | (h >> 37);
        h = h *% 5 +% 0x52DCE729;
    }
    return @floatFromInt(h % 1000000007);
}

fn step_add(v: i32) align(64) i32 {
    @setRuntimeSafety(false);
    return v +% 1;
}

fn step_mul(v: i32) align(64) i32 {
    @setRuntimeSafety(false);
    return v *% 2;
}

// a var so the compiler cannot prove the table constant and devirtualise
var steps = [2]*const fn (i32) i32{ step_add, step_mul };

fn call_indirect() align(64) f64 {
    @setRuntimeSafety(false);
    var acc: i64 = 0;
    for (0..N_SMALL) |i| {
        acc += steps[@intCast(i32_a[i] & 1)](i32_a[i] & 0xFF);
    }
    return @floatFromInt(acc);
}

fn sort_blocks() align(64) f64 {
    @setRuntimeSafety(false);
    for (0..N_SORT) |i| sortbuf[i] = i32_a[i];
    var b: isize = 0;
    while (b < N_SORT) : (b += SORT_BLOCK) {
        var i: isize = b + 1;
        while (i < b + SORT_BLOCK) : (i += 1) {
            const v = sortbuf[@intCast(i)];
            var j: isize = i - 1;
            while (j >= b and sortbuf[@intCast(j)] > v) {
                sortbuf[@intCast(j + 1)] = sortbuf[@intCast(j)];
                j -= 1;
            }
            sortbuf[@intCast(j + 1)] = v;
        }
    }
    var acc: i64 = 0;
    for (0..N_SORT) |i| acc += @as(i64, @intCast(i + 1)) * sortbuf[i];
    return @floatFromInt(acc);
}

fn str_search() align(64) f64 {
    @setRuntimeSafety(false);
    var found: i64 = -1;
    var i: usize = 0;
    while (i + NEEDLE_LEN <= N_BYTES) : (i += 1) {
        var k: usize = 0;
        while (k < NEEDLE_LEN and u8_a[i + k] == needle[k]) k += 1;
        if (k == NEEDLE_LEN) {
            found = @intCast(i);
            break;
        }
    }
    return @floatFromInt(found);
}

fn binsearch() align(64) f64 {
    @setRuntimeSafety(false);
    var acc: i64 = 0;
    for (0..N_QUERY) |q| {
        const key: i32 = @rem(i32_a[q] * 17 + @as(i32, @intCast(q)) * 3, 2 * N_SMALL);
        var lo: i32 = 0;
        var hi: i32 = N_SMALL - 1;
        var res: i32 = -1;
        while (lo <= hi) {
            const mid = @divTrunc(lo + hi, 2);
            if (sorted_a[@intCast(mid)] == key) {
                res = mid;
                break;
            }
            if (sorted_a[@intCast(mid)] < key) lo = mid + 1 else hi = mid - 1;
        }
        acc += res;
    }
    return @floatFromInt(acc);
}

noinline fn step_scale(v: i32, k: i32) align(64) i32 {
    @setRuntimeSafety(false);
    return v *% k +% 1;
}

fn call_direct() align(64) f64 {
    @setRuntimeSafety(false);
    var acc: i64 = 0;
    for (0..N_SMALL) |i| {
        acc += step_scale(i32_a[i], i32_b[i]);
    }
    return @floatFromInt(acc);
}

const CompareFn = *const fn (?*const anyopaque, ?*const anyopaque) callconv(.c) c_int;

// the comparator in zig's own convention, and the platform-convention shim a
// platform callback needs to reach it: the crossing cb_crossed measures
fn cmp_i32(x: i32, y: i32) align(64) c_int {
    @setRuntimeSafety(false);
    if (x < y) {
        return -1;
    } else if (x > y) {
        return 1;
    }
    return 0;
}

fn cmp_crossed(a: ?*const anyopaque, b: ?*const anyopaque) align(64) callconv(.c) c_int {
    @setRuntimeSafety(false);
    const x: *const i32 = @ptrCast(@alignCast(a));
    const y: *const i32 = @ptrCast(@alignCast(b));
    return cmp_i32(x.*, y.*);
}

// the same comparator written in the platform convention, no crossing
fn cmp_platform(a: ?*const anyopaque, b: ?*const anyopaque) align(64) callconv(.c) c_int {
    @setRuntimeSafety(false);
    const x = @as(*const i32, @ptrCast(@alignCast(a))).*;
    const y = @as(*const i32, @ptrCast(@alignCast(b))).*;
    if (x < y) {
        return -1;
    } else if (x > y) {
        return 1;
    }
    return 0;
}

// read through a volatile so consume cannot be cloned for a known comparator
var crossed_ref: CompareFn = cmp_crossed;
var platform_ref: CompareFn = cmp_platform;

noinline fn consume(cmp: CompareFn, a: [*]const i32, n: i64) align(64) i64 {
    @setRuntimeSafety(false);
    var acc: i64 = 0;
    var i: i64 = 0;
    while (i + 1 < n) : (i += 1) {
        const u: usize = @intCast(i);
        acc += @as(i64, cmp(&a[u], &a[u + 1])) * (i & 7);
    }
    return acc;
}

fn cb_crossed() align(64) f64 {
    @setRuntimeSafety(false);
    const cmp = @as(*volatile CompareFn, &crossed_ref).*;
    return @floatFromInt(consume(cmp, &i32_a, N_SMALL));
}

fn cb_platform() align(64) f64 {
    @setRuntimeSafety(false);
    const cmp = @as(*volatile CompareFn, &platform_ref).*;
    return @floatFromInt(consume(cmp, &i32_a, N_SMALL));
}

const Box = extern struct {
    a: i64,
    b: i64,
    c: i64,
    d: i64,
    e: i64,
};

noinline fn box_make(v: i32) align(64) Box {
    @setRuntimeSafety(false);
    return .{ .a = v, .b = @as(i64, v) * 2, .c = v + 3, .d = v ^ 5, .e = 1 };
}

noinline fn box_step(x: Box) align(64) Box {
    @setRuntimeSafety(false);
    var y = x;
    y.a = x.a + x.e;
    y.e = x.e + x.b;
    return y;
}

fn rec_return() align(64) f64 {
    @setRuntimeSafety(false);
    var acc: i64 = 0;
    for (0..N_SMALL) |i| {
        const b0 = box_make(i32_a[i]);
        const b1 = box_step(b0);
        const b2 = box_step(b1);
        acc += b2.a + b2.e;
    }
    return @floatFromInt(acc);
}

fn rec_update() align(64) f64 {
    @setRuntimeSafety(false);
    const dt: f32 = 0.00390625;
    for (0..N_PART) |i| {
        bodies[i].nx = bodies[i].x + bodies[i].vx * dt;
        bodies[i].ny = bodies[i].y + bodies[i].vy * dt;
        bodies[i].nz = bodies[i].z + bodies[i].vz * dt;
    }
    return @as(f64, bodies[0].nx) + @as(f64, bodies[N_PART / 2].ny) + @as(f64, bodies[N_PART - 1].nz);
}

fn op_dispatch() align(64) f64 {
    @setRuntimeSafety(false);
    var acc: i64 = 0;
    var reg: i64 = 1;
    for (0..N_BYTES) |i| {
        const op = u8_a[i] & 15;
        if (op == 0) {
            reg = (reg + 3) & 0xFFFFF;
        } else if (op == 1) {
            reg = reg ^ 0x5A;
        } else if (op == 2) {
            reg = (reg >> 1) + 1;
        } else if (op == 3) {
            acc = acc + (reg & 0xFF);
        } else if (op == 4) {
            reg = (reg * 3) & 0xFFFFF;
        } else if (op == 5) {
            reg = reg | 0x11;
        } else if (op == 6) {
            reg = reg & 0xFFF;
        } else if (op == 7) {
            acc = acc + (reg >> 12);
        } else if (op == 8) {
            reg = (reg + acc) & 0xFFFFF;
        } else if (op == 9) {
            acc = acc + 1;
        } else if (op == 10) {
            reg = (reg << 2) & 0xFFFFF;
        } else if (op == 11) {
            acc = acc + (reg & 0x0F);
        } else if (op == 12) {
            reg = reg ^ (reg >> 3);
        } else if (op == 13) {
            reg = (reg + 0x1234) & 0xFFFFF;
        } else if (op == 14) {
            acc = acc + ((reg >> 4) & 0x3F);
        } else {
            reg = (reg * 5 + 1) & 0xFFFFF;
        }
    }
    return @floatFromInt(acc);
}

fn parse_ints() align(64) f64 {
    @setRuntimeSafety(false);
    var sum: i64 = 0;
    var count: i64 = 0;
    var i: usize = 0;
    while (i < N_TEXT) {
        while (i < N_TEXT and text[i] == 32) {
            i += 1;
        }
        if (i >= N_TEXT) {
            break;
        }
        var v: i64 = 0;
        while (i < N_TEXT and text[i] >= 48 and text[i] <= 57) {
            v = v * 10 + @as(i64, text[i] - 48);
            i += 1;
        }
        sum += v;
        count += 1;
    }
    return @floatFromInt(sum + count);
}

fn tree_walk(n: i32) align(64) i64 {
    @setRuntimeSafety(false);
    if (n < 0) return 0;
    const u: usize = @intCast(n);
    return @as(i64, nodes[u].val) + tree_walk(nodes[u].left) + tree_walk(nodes[u].right);
}

fn tree_sum() align(64) f64 {
    @setRuntimeSafety(false);
    return @floatFromInt(tree_walk(tree_root));
}

const V4f = @Vector(4, f32);

fn vec_saxpy() align(64) f64 {
    @setRuntimeSafety(false);
    const alpha: V4f = @splat(1.0009765625);
    var i: usize = 0;
    while (i < N_SMALL) : (i += 4) {
        const x: V4f = f32_a[i..][0..4].*;
        const y: V4f = f32_b[i..][0..4].*;
        f32_out[i..][0..4].* = alpha * x + y;
    }
    return @as(f64, f32_out[0]) + @as(f64, f32_out[N_SMALL / 2]) + @as(f64, f32_out[N_SMALL - 1]);
}

pub const Kernel = common.Kernel;

pub const kernels = [_]Kernel{
    .{ .name = "f32_saxpy", .run = f32_saxpy, .iters = 100, .tol = 0, .group = "array loops", .tier = "codegen" },
    .{ .name = "f64_dot", .run = f64_dot, .iters = 100, .tol = 0, .group = "array loops", .tier = "codegen" },
    .{ .name = "i32_madd", .run = i32_madd, .iters = 100, .tol = 0, .group = "array loops", .tier = "codegen" },
    .{ .name = "u8_count", .run = u8_count, .iters = 50, .tol = 0, .group = "array loops", .tier = "codegen" },
    .{ .name = "u64_fnv1a", .run = u64_fnv1a, .iters = 10, .tol = 0, .group = "array loops", .tier = "codegen" },
    .{ .name = "i32_filter_sum", .run = i32_filter_sum, .iters = 100, .tol = 0, .group = "array loops", .tier = "codegen" },
    .{ .name = "i64_prefix_sum", .run = i64_prefix_sum, .iters = 100, .tol = 0, .group = "array loops", .tier = "codegen" },
    .{ .name = "f32_matmul", .run = f32_matmul, .iters = 10, .tol = 1e-4, .group = "array loops", .tier = "codegen" },
    .{ .name = "f32_stencil", .run = f32_stencil, .iters = 100, .tol = 0, .group = "array loops", .tier = "codegen" },
    .{ .name = "u8_to_f32", .run = u8_to_f32, .iters = 100, .tol = 0, .group = "array loops", .tier = "codegen" },
    .{ .name = "u8_sum", .run = u8_sum, .iters = 50, .tol = 0, .group = "array loops", .tier = "codegen" },
    .{ .name = "bulk_copy", .run = bulk_copy, .iters = 100, .tol = 0, .group = "array loops", .tier = "codegen" },
    .{ .name = "copy_short", .run = copy_short, .iters = 50, .tol = 0, .group = "array loops", .tier = "codegen" },
    .{ .name = "limb_add", .run = limb_add, .iters = 100, .tol = 0, .group = "array loops", .tier = "codegen" },
    .{ .name = "hash_mix", .run = hash_mix, .iters = 50, .tol = 0, .group = "array loops", .tier = "codegen" },
    .{ .name = "vec_saxpy", .run = vec_saxpy, .iters = 100, .tol = 0, .group = "array loops", .tier = "codegen" },

    .{ .name = "call_indirect", .run = call_indirect, .iters = 50, .tol = 0, .group = "general codegen", .tier = "codegen" },
    .{ .name = "sort_blocks", .run = sort_blocks, .iters = 20, .tol = 0, .group = "general codegen", .tier = "codegen" },
    .{ .name = "str_search", .run = str_search, .iters = 20, .tol = 0, .group = "general codegen", .tier = "codegen" },
    .{ .name = "binsearch", .run = binsearch, .iters = 20, .tol = 0, .group = "general codegen", .tier = "codegen" },
    .{ .name = "call_direct", .run = call_direct, .iters = 50, .tol = 0, .group = "general codegen", .tier = "codegen" },
    .{ .name = "rec_return", .run = rec_return, .iters = 5, .tol = 0, .group = "general codegen", .tier = "codegen" },
    .{ .name = "rec_update", .run = rec_update, .iters = 100, .tol = 0, .group = "general codegen", .tier = "codegen" },
    .{ .name = "op_dispatch", .run = op_dispatch, .iters = 10, .tol = 0, .group = "general codegen", .tier = "codegen" },
    .{ .name = "parse_ints", .run = parse_ints, .iters = 10, .tol = 0, .group = "general codegen", .tier = "codegen" },
    .{ .name = "tree_sum", .run = tree_sum, .iters = 20, .tol = 0, .group = "general codegen", .tier = "codegen" },
    .{ .name = "cb_crossed", .run = cb_crossed, .iters = 20, .tol = 0, .group = "general codegen", .tier = "codegen" },
    .{ .name = "cb_platform", .run = cb_platform, .iters = 20, .tol = 0, .group = "general codegen", .tier = "codegen" },
};
