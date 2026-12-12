//! word_freq: the classic word count. 60000 words of text are split into
//! words, lowercased, and counted in std's StringHashMap keyed by the word,
//! then sorted by count and then by word, and the top of the list is read

const std = @import("std");
const common = @import("common.zig");

const WF_VOCAB = 4096;
const WF_WORDS = 60000;
const WF_CAP = WF_WORDS * 12;
const WF_TOP = 64;
const WF_MAX_WORD = 32;

var wf_text: [WF_CAP]u8 = undefined;
var wf_len: usize = 0;

pub fn init() void {
    var s: u64 = 0x574F524446;
    var vocab: [WF_VOCAB][]const u8 = undefined;
    var store: [WF_VOCAB][12]u8 = undefined;
    for (0..WF_VOCAB) |v| {
        const len = 2 + common.rand(&s) % 8;
        for (0..len) |k| store[v][k] = @intCast('a' + common.rand(&s) % 26);
        vocab[v] = store[v][0..len];
    }
    // the product of two uniform draws leans toward the front of the
    // vocabulary, so a few words are common and most are rare
    wf_len = 0;
    for (0..WF_WORDS) |_| {
        const r = common.rand(&s);
        const idx = ((r & 4095) * ((r >> 20) & 4095)) >> 12;
        const cap = common.rand(&s) % 8;
        const punct = common.rand(&s) % 12;
        const sep = common.rand(&s) % 10;
        for (vocab[idx], 0..) |c0, k| {
            var c = c0;
            if (k == 0 and cap == 0) c = c - 'a' + 'A';
            wf_text[wf_len] = c;
            wf_len += 1;
        }
        if (punct == 0) {
            wf_text[wf_len] = ',';
            wf_len += 1;
        }
        if (punct == 1) {
            wf_text[wf_len] = '.';
            wf_len += 1;
        }
        wf_text[wf_len] = if (sep == 0) '\n' else ' ';
        wf_len += 1;
    }
}

const Entry = struct {
    word: []const u8,
    count: i64,
};

fn by_count(_: void, x: Entry, y: Entry) bool {
    if (x.count != y.count) return x.count > y.count;
    return std.mem.lessThan(u8, x.word, y.word);
}

fn count_words(gpa: std.mem.Allocator, table: *std.StringHashMap(i64)) !void {
    const text = wf_text[0..wf_len];
    var word: [WF_MAX_WORD]u8 = undefined;
    var i: usize = 0;
    while (i < text.len) {
        while (i < text.len and !std.ascii.isAlphabetic(text[i])) i += 1;
        var n: usize = 0;
        while (i < text.len and std.ascii.isAlphabetic(text[i])) : (i += 1) {
            if (n + 1 < WF_MAX_WORD) {
                word[n] = std.ascii.toLower(text[i]);
                n += 1;
            }
        }
        if (n == 0) break;
        const got = try table.getOrPut(word[0..n]);
        if (got.found_existing) {
            got.value_ptr.* += 1;
        } else {
            got.key_ptr.* = gpa.dupe(u8, word[0..n]) catch |e| {
                table.removeByPtr(got.key_ptr);
                return e;
            };
            got.value_ptr.* = 1;
        }
    }
}

fn free_table(gpa: std.mem.Allocator, table: *std.StringHashMap(i64)) void {
    var it = table.keyIterator();
    while (it.next()) |k| gpa.free(k.*);
    table.deinit();
}

pub fn run() f64 {
    const gpa = common.gpa;
    var table = std.StringHashMap(i64).init(gpa);
    defer free_table(gpa, &table);
    count_words(gpa, &table) catch return -1.0;

    var list = std.ArrayList(Entry).initCapacity(gpa, table.count()) catch return -1.0;
    defer list.deinit(gpa);
    var it = table.iterator();
    while (it.next()) |e| list.appendAssumeCapacity(.{ .word = e.key_ptr.*, .count = e.value_ptr.* });
    std.mem.sort(Entry, list.items, {}, by_count);

    var total: i64 = @intCast(list.items.len);
    var h: u64 = common.FNV_BASIS;
    for (list.items[0..@min(WF_TOP, list.items.len)], 0..) |e, k| {
        total += e.count * @as(i64, @intCast(k + 1));
        h = common.fnv1a(h, e.word);
    }
    return @floatFromInt(total + @as(i64, @intCast(h % 1000003)));
}
