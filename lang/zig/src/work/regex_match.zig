//! regex_match: Kernighan and Pike's regular expression matcher (The Practice
//! of Programming, chapter 9) run with ten patterns over 4000 lines of text,
//! counting the lines each pattern matches. it handles c . ^ $ and *

const common = @import("common.zig");

const RX_LINES = 4000;
const RX_CAP = RX_LINES * 128;

var rx_text: [RX_CAP]u8 = undefined;
var rx_line: [RX_LINES]usize = undefined;

const rx_patterns = [_][:0]const u8{ "the", "^qu", "ing$", "re.*st", "a.*e.*o", "x.*z", "ma*n", "^st.*er$", "o.o", "q.i" };

const rx_syllables = [_][]const u8{
    "the", "qu", "ing", "a", "e",  "an", "re", "st", "o",  "ma",
    "n",   "is", "x",   "z", "er", "in", "on", "i",  "mo", "aan",
};

pub fn init() void {
    var s: u64 = 0x5245474558;
    var pos: usize = 0;
    for (0..RX_LINES) |l| {
        rx_line[l] = pos;
        const words = 4 + common.rand(&s) % 9;
        for (0..words) |w| {
            if (w > 0) {
                rx_text[pos] = ' ';
                pos += 1;
            }
            const syllables = 1 + common.rand(&s) % 3;
            for (0..syllables) |_| {
                const syl = rx_syllables[common.rand(&s) % rx_syllables.len];
                @memcpy(rx_text[pos..][0..syl.len], syl);
                pos += syl.len;
            }
        }
        rx_text[pos] = 0;
        pos += 1;
    }
}

// patterns and lines are sentinel-terminated, as the original's C strings
fn matchstar(c: u8, re: [*:0]const u8, text: [*:0]const u8) bool {
    var t = text;
    while (true) {
        if (matchhere(re, t)) return true;
        if (t[0] == 0) return false;
        const ch = t[0];
        t += 1;
        if (ch != c and c != '.') return false;
    }
}

fn matchhere(re: [*:0]const u8, text: [*:0]const u8) bool {
    if (re[0] == 0) return true;
    if (re[1] == '*') return matchstar(re[0], re + 2, text);
    if (re[0] == '$' and re[1] == 0) return text[0] == 0;
    if (text[0] != 0 and (re[0] == '.' or re[0] == text[0])) return matchhere(re + 1, text + 1);
    return false;
}

fn match(re: [*:0]const u8, text: [*:0]const u8) bool {
    if (re[0] == '^') return matchhere(re + 1, text);
    var t = text;
    while (true) {
        if (matchhere(re, t)) return true;
        if (t[0] == 0) return false;
        t += 1;
    }
}

pub fn run() f64 {
    var total: i64 = 0;
    for (rx_patterns, 0..) |p, i| {
        var count: i64 = 0;
        for (rx_line) |at| {
            const line: [*:0]const u8 = @ptrCast(&rx_text[at]);
            if (match(p, line)) count += 1;
        }
        total += count * @as(i64, @intCast(i + 1));
    }
    return @floatFromInt(total);
}
