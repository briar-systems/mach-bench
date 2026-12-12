//! json_parse: a JSON document of about 256 KB parsed into a tree of values,
//! walked for a summary, and freed. strings are unescaped into their own
//! allocations, arrays and objects grow as they fill

const std = @import("std");
const common = @import("common.zig");

const JSON_CAP = 300 * 1024;
const JSON_FILL = 256 * 1024;

var json_text: [JSON_CAP]u8 = undefined;
var json_len: usize = 0;

fn put(s: []const u8) void {
    @memcpy(json_text[json_len..][0..s.len], s);
    json_len += s.len;
}

fn put_int(v: i64) void {
    var tmp: [24]u8 = undefined;
    const s = std.fmt.bufPrint(&tmp, "{d}", .{v}) catch unreachable;
    put(s);
}

fn put_hex(v: u64) void {
    var tmp: [4]u8 = undefined;
    const s = std.fmt.bufPrint(&tmp, "{x:0>4}", .{v}) catch unreachable;
    put(s);
}

// letters and spaces with an escape now and then, as lang/c/work/json_parse.c
fn put_string(s: *u64) void {
    put("\"");
    const len = 3 + common.rand(s) % 14;
    for (0..len) |_| {
        const r = common.rand(s) % 48;
        if (r < 26) {
            put(&.{@intCast('a' + r)});
        } else if (r < 32) {
            put(" ");
        } else if (r == 32) {
            put("\\\"");
        } else if (r == 33) {
            put("\\\\");
        } else if (r == 34) {
            put("\\n");
        } else if (r == 35) {
            put("\\t");
        } else if (r == 36) {
            put("\\u");
            put_hex(0xC0 + common.rand(s) % 64);
        } else if (r == 37) {
            put("\\u");
            put_hex(0x2000 + common.rand(s) % 4096);
        } else {
            put(&.{@intCast('A' + (r - 38))});
        }
    }
    put("\"");
}

pub fn init() void {
    var s: u64 = 0x4A534F4E5041;
    json_len = 0;
    put("[\n");
    var id: i64 = 0;
    while (json_len < JSON_FILL) {
        if (id > 0) put(",\n");
        put("  {\"id\": ");
        put_int(id);
        put(", \"name\": ");
        put_string(&s);
        put(", \"active\": ");
        put(if (common.rand(&s) & 1 != 0) "true" else "false");
        put(", \"score\": ");
        put_int(@as(i64, @intCast(common.rand(&s) % 1000001)) - 500000);
        put(", \"tags\": [");
        const tags = common.rand(&s) % 5;
        for (0..tags) |i| {
            if (i > 0) put(", ");
            put_string(&s);
        }
        put("], \"pos\": {\"x\": ");
        put_int(@as(i64, @intCast(common.rand(&s) % 2001)) - 1000);
        put(", \"y\": ");
        put_int(@as(i64, @intCast(common.rand(&s) % 2001)) - 1000);
        put(", \"z\": ");
        put_int(@as(i64, @intCast(common.rand(&s) % 2001)) - 1000);
        put("}, \"parent\": ");
        if (common.rand(&s) % 3 == 0) {
            put("null");
        } else {
            put_int(@intCast(common.rand(&s) % @as(u64, @intCast(id + 1))));
        }
        put(", \"history\": [");
        const history = common.rand(&s) % 9;
        for (0..history) |i| {
            if (i > 0) put(",");
            put_int(@intCast(common.rand(&s) % 100000));
        }
        put("]}");
        id += 1;
    }
    put("\n]\n");
}

const Member = struct {
    key: []u8,
    value: Value,
};

const Value = union(enum) {
    null,
    boolean: bool,
    number: i64,
    string: []u8,
    array: std.ArrayList(Value),
    object: std.ArrayList(Member),

    fn deinit(v: *Value, gpa: std.mem.Allocator) void {
        switch (v.*) {
            .string => |s| gpa.free(s),
            .array => |*a| {
                for (a.items) |*item| item.deinit(gpa);
                a.deinit(gpa);
            },
            .object => |*o| {
                for (o.items) |*m| {
                    gpa.free(m.key);
                    m.value.deinit(gpa);
                }
                o.deinit(gpa);
            },
            else => {},
        }
        v.* = .null;
    }
};

const ParseError = error{ Syntax, OutOfMemory };

const Parser = struct {
    text: []const u8,
    p: usize,
    gpa: std.mem.Allocator,

    fn peek(ps: *const Parser) ?u8 {
        return if (ps.p < ps.text.len) ps.text[ps.p] else null;
    }

    fn skip_ws(ps: *Parser) void {
        while (ps.p < ps.text.len) : (ps.p += 1) {
            switch (ps.text[ps.p]) {
                ' ', '\n', '\r', '\t' => {},
                else => return,
            }
        }
    }

    // escapes never decode longer than they are written, so the raw span
    // bounds the allocation
    fn string(ps: *Parser) ParseError![]u8 {
        ps.p += 1;
        const start = ps.p;
        while (ps.p < ps.text.len and ps.text[ps.p] != '"') {
            if (ps.text[ps.p] == '\\') ps.p += 1;
            ps.p += 1;
        }
        if (ps.p >= ps.text.len) return error.Syntax;
        const raw = ps.text[start..ps.p];
        const buf = try ps.gpa.alloc(u8, raw.len);
        errdefer ps.gpa.free(buf);
        var n: usize = 0;
        var q: usize = 0;
        while (q < raw.len) : (q += 1) {
            if (raw[q] != '\\') {
                buf[n] = raw[q];
                n += 1;
                continue;
            }
            q += 1;
            const c: u8 = switch (raw[q]) {
                '"' => '"',
                '\\' => '\\',
                '/' => '/',
                'b' => 0x08,
                'f' => 0x0C,
                'n' => '\n',
                'r' => '\r',
                't' => '\t',
                'u' => {
                    if (raw.len - q < 5) return error.Syntax;
                    const cp = std.fmt.parseInt(u21, raw[q + 1 .. q + 5], 16) catch return error.Syntax;
                    q += 4;
                    n += std.unicode.utf8Encode(cp, buf[n..]) catch return error.Syntax;
                    continue;
                },
                else => return error.Syntax,
            };
            buf[n] = c;
            n += 1;
        }
        ps.p += 1;
        // a zig slice frees at the length it was allocated, so trim to what decoded
        if (n == buf.len) return buf;
        return ps.gpa.realloc(buf, n);
    }

    fn number(ps: *Parser) ParseError!i64 {
        var neg = false;
        if (ps.text[ps.p] == '-') {
            neg = true;
            ps.p += 1;
        }
        const c = ps.peek() orelse return error.Syntax;
        if (c < '0' or c > '9') return error.Syntax;
        var v: i64 = 0;
        while (ps.peek()) |d| {
            if (d < '0' or d > '9') break;
            v = v * 10 + (d - '0');
            ps.p += 1;
        }
        return if (neg) -v else v;
    }

    fn literal(ps: *Parser, word: []const u8) ParseError!void {
        if (!std.mem.startsWith(u8, ps.text[ps.p..], word)) return error.Syntax;
        ps.p += word.len;
    }

    fn array(ps: *Parser) ParseError!Value {
        ps.p += 1;
        var out: Value = .{ .array = .empty };
        errdefer out.deinit(ps.gpa);
        ps.skip_ws();
        if (ps.peek() == ']') {
            ps.p += 1;
            return out;
        }
        while (true) {
            var v = try ps.value();
            out.array.append(ps.gpa, v) catch |e| {
                v.deinit(ps.gpa);
                return e;
            };
            ps.skip_ws();
            const c = ps.peek() orelse return error.Syntax;
            ps.p += 1;
            if (c == ',') continue;
            if (c == ']') return out;
            return error.Syntax;
        }
    }

    fn object(ps: *Parser) ParseError!Value {
        ps.p += 1;
        var out: Value = .{ .object = .empty };
        errdefer out.deinit(ps.gpa);
        ps.skip_ws();
        if (ps.peek() == '}') {
            ps.p += 1;
            return out;
        }
        while (true) {
            if (ps.peek() != '"') return error.Syntax;
            const key = try ps.string();
            errdefer ps.gpa.free(key);
            ps.skip_ws();
            if (ps.peek() != ':') return error.Syntax;
            ps.p += 1;
            var v = try ps.value();
            out.object.append(ps.gpa, .{ .key = key, .value = v }) catch |e| {
                v.deinit(ps.gpa);
                return e;
            };
            ps.skip_ws();
            const c = ps.peek() orelse return error.Syntax;
            ps.p += 1;
            if (c == ',') {
                ps.skip_ws();
                continue;
            }
            if (c == '}') return out;
            return error.Syntax;
        }
    }

    fn value(ps: *Parser) ParseError!Value {
        ps.skip_ws();
        const c = ps.peek() orelse return error.Syntax;
        switch (c) {
            '{' => return ps.object(),
            '[' => return ps.array(),
            '"' => return .{ .string = try ps.string() },
            't' => {
                try ps.literal("true");
                return .{ .boolean = true };
            },
            'f' => {
                try ps.literal("false");
                return .{ .boolean = false };
            },
            'n' => {
                try ps.literal("null");
                return .null;
            },
            '-', '0'...'9' => return .{ .number = try ps.number() },
            else => return error.Syntax,
        }
    }
};

const Summary = struct {
    nodes: i64 = 0,
    numbers: i64 = 0,
    strings: i64 = 0,
    str_bytes: i64 = 0,
    key_bytes: i64 = 0,
    trues: i64 = 0,
    depth: i64 = 0,
    hash: u64 = common.FNV_BASIS,
};

fn walk(v: *const Value, depth: i64, st: *Summary) void {
    st.nodes += 1;
    if (depth > st.depth) st.depth = depth;
    switch (v.*) {
        .null => {},
        .boolean => |b| {
            if (b) st.trues += 1;
        },
        .number => |n| st.numbers += n,
        .string => |s| {
            st.strings += 1;
            st.str_bytes += @intCast(s.len);
            st.hash = common.fnv1a(st.hash, s);
        },
        .array => |a| for (a.items) |*item| walk(item, depth + 1, st),
        .object => |o| for (o.items) |*m| {
            st.key_bytes += @intCast(m.key.len);
            st.hash = common.fnv1a(st.hash, m.key);
            walk(&m.value, depth + 1, st);
        },
    }
}

pub fn run() f64 {
    var ps: Parser = .{ .text = json_text[0..json_len], .p = 0, .gpa = common.gpa };
    var root = ps.value() catch return -1.0;
    var st: Summary = .{};
    walk(&root, 0, &st);
    root.deinit(common.gpa);
    const total = st.nodes + st.strings * 3 + st.str_bytes * 5 + st.key_bytes * 7 + st.trues * 11 + st.depth * 13 +
        st.numbers + @as(i64, @intCast(st.hash % 1000003));
    return @floatFromInt(total);
}
