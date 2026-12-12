// json_parse: a JSON document of about 256 KB parsed into a tree of values,
// walked for a summary, and destroyed. a value is a std::variant, strings are
// unescaped into std::strings of their own, arrays and objects are
// std::vectors that grow as they fill, and a malformed document throws

#include "work.hpp"

#include <algorithm>
#include <cstdint>
#include <format>
#include <iterator>
#include <stdexcept>
#include <string>
#include <string_view>
#include <utility>
#include <variant>
#include <vector>

namespace work::json_parse {

namespace {

constexpr std::size_t JSON_FILL = 256 * 1024;

std::string text;

struct Member;

struct Value {
    std::variant<std::nullptr_t, bool, std::int64_t, std::string, std::vector<Value>, std::vector<Member>> v;
};

struct Member {
    std::string key;
    Value value;
};

// letters and spaces with an escape now and then: quotes, backslashes,
// control characters, and \u escapes that decode to two or three bytes
void put_string(std::string &out, std::uint64_t &s) {
    out += '"';
    int len = 3 + static_cast<int>(bench::rand(s) % 14);
    for (int i = 0; i < len; i++) {
        std::uint64_t r = bench::rand(s) % 48;
        if (r < 26) {
            out += static_cast<char>('a' + r);
        } else if (r < 32) {
            out += ' ';
        } else if (r == 32) {
            out += "\\\"";
        } else if (r == 33) {
            out += "\\\\";
        } else if (r == 34) {
            out += "\\n";
        } else if (r == 35) {
            out += "\\t";
        } else if (r == 36) {
            std::format_to(std::back_inserter(out), "\\u{:04x}", 0xC0 + bench::rand(s) % 64);
        } else if (r == 37) {
            std::format_to(std::back_inserter(out), "\\u{:04x}", 0x2000 + bench::rand(s) % 4096);
        } else {
            out += static_cast<char>('A' + (r - 38));
        }
    }
    out += '"';
}

struct ParseError : std::runtime_error {
    ParseError() : std::runtime_error("malformed json") {}
};

class Parser {
  public:
    explicit Parser(std::string_view text) : text_(text) {}

    Value value() {
        skip_ws();
        if (at_ >= text_.size()) throw ParseError();
        char c = text_[at_];
        if (c == '{') return object();
        if (c == '[') return array();
        if (c == '"') return Value{string()};
        if (c == 't') return literal("true", Value{true});
        if (c == 'f') return literal("false", Value{false});
        if (c == 'n') return literal("null", Value{nullptr});
        if (c == '-' || (c >= '0' && c <= '9')) return Value{number()};
        throw ParseError();
    }

  private:
    std::string_view text_;
    std::size_t at_ = 0;

    bool peek(char c) const { return at_ < text_.size() && text_[at_] == c; }

    void skip_ws() {
        while (at_ < text_.size() && (text_[at_] == ' ' || text_[at_] == '\n' || text_[at_] == '\r' || text_[at_] == '\t'))
            at_++;
    }

    static int hex_digit(char c) {
        if (c >= '0' && c <= '9') return c - '0';
        if (c >= 'a' && c <= 'f') return c - 'a' + 10;
        if (c >= 'A' && c <= 'F') return c - 'A' + 10;
        throw ParseError();
    }

    static void put_utf8(std::string &out, std::uint32_t cp) {
        if (cp < 0x80) {
            out += static_cast<char>(cp);
        } else if (cp < 0x800) {
            out += static_cast<char>(0xC0 | (cp >> 6));
            out += static_cast<char>(0x80 | (cp & 0x3F));
        } else {
            out += static_cast<char>(0xE0 | (cp >> 12));
            out += static_cast<char>(0x80 | ((cp >> 6) & 0x3F));
            out += static_cast<char>(0x80 | (cp & 0x3F));
        }
    }

    // a string's escapes never decode longer than they are written, so the
    // raw span bounds the allocation
    std::string string() {
        at_++;
        std::size_t start = at_;
        while (at_ < text_.size() && text_[at_] != '"') {
            if (text_[at_] == '\\') at_++;
            at_++;
        }
        if (at_ >= text_.size()) throw ParseError();
        std::string_view raw = text_.substr(start, at_ - start);
        at_++;
        std::string out;
        out.reserve(raw.size());
        for (std::size_t q = 0; q < raw.size(); q++) {
            if (raw[q] != '\\') {
                out += raw[q];
                continue;
            }
            q++;
            switch (raw[q]) {
            case '"': out += '"'; break;
            case '\\': out += '\\'; break;
            case '/': out += '/'; break;
            case 'b': out += '\b'; break;
            case 'f': out += '\f'; break;
            case 'n': out += '\n'; break;
            case 'r': out += '\r'; break;
            case 't': out += '\t'; break;
            case 'u': {
                if (raw.size() - q < 5) throw ParseError();
                std::uint32_t cp = 0;
                for (std::size_t k = 1; k <= 4; k++) cp = cp * 16 + static_cast<std::uint32_t>(hex_digit(raw[q + k]));
                q += 4;
                put_utf8(out, cp);
                break;
            }
            default: throw ParseError();
            }
        }
        return out;
    }

    std::int64_t number() {
        bool neg = peek('-');
        if (neg) at_++;
        std::size_t start = at_;
        std::int64_t v = 0;
        while (at_ < text_.size() && text_[at_] >= '0' && text_[at_] <= '9') {
            v = v * 10 + (text_[at_] - '0');
            at_++;
        }
        if (at_ == start) throw ParseError();
        return neg ? -v : v;
    }

    Value literal(std::string_view word, Value v) {
        if (!text_.substr(at_).starts_with(word)) throw ParseError();
        at_ += word.size();
        return v;
    }

    Value array() {
        at_++;
        std::vector<Value> items;
        skip_ws();
        if (peek(']')) {
            at_++;
            return Value{std::move(items)};
        }
        for (;;) {
            items.push_back(value());
            skip_ws();
            if (peek(',')) {
                at_++;
            } else if (peek(']')) {
                at_++;
                return Value{std::move(items)};
            } else {
                throw ParseError();
            }
        }
    }

    Value object() {
        at_++;
        std::vector<Member> members;
        skip_ws();
        if (peek('}')) {
            at_++;
            return Value{std::move(members)};
        }
        for (;;) {
            if (!peek('"')) throw ParseError();
            std::string key = string();
            skip_ws();
            if (!peek(':')) throw ParseError();
            at_++;
            members.push_back(Member{std::move(key), value()});
            skip_ws();
            if (peek(',')) {
                at_++;
                skip_ws();
            } else if (peek('}')) {
                at_++;
                return Value{std::move(members)};
            } else {
                throw ParseError();
            }
        }
    }
};

struct Summary {
    std::int64_t nodes = 0, numbers = 0, strings = 0, str_bytes = 0, key_bytes = 0, trues = 0, depth = 0;
    std::uint64_t hash = FNV_BASIS;
};

template <class... Ts> struct overloaded : Ts... {
    using Ts::operator()...;
};

void walk(const Value &v, std::int64_t depth, Summary &st) {
    st.nodes++;
    st.depth = std::max(st.depth, depth);
    std::visit(overloaded{
                   [](std::nullptr_t) {},
                   [&](bool b) { st.trues += b; },
                   [&](std::int64_t n) { st.numbers += n; },
                   [&](const std::string &s) {
                       st.strings++;
                       st.str_bytes += static_cast<std::int64_t>(s.size());
                       st.hash = fnv1a(st.hash, s);
                   },
                   [&](const std::vector<Value> &items) {
                       for (const Value &item : items) walk(item, depth + 1, st);
                   },
                   [&](const std::vector<Member> &members) {
                       for (const Member &m : members) {
                           st.key_bytes += static_cast<std::int64_t>(m.key.size());
                           st.hash = fnv1a(st.hash, m.key);
                           walk(m.value, depth + 1, st);
                       }
                   },
               },
               v.v);
}

} // namespace

void init() {
    std::uint64_t s = 0x4A534F4E5041ULL;
    text.reserve(300 * 1024);
    text += "[\n";
    std::int64_t id = 0;
    while (text.size() < JSON_FILL) {
        if (id > 0) text += ",\n";
        text += "  {\"id\": ";
        text += std::to_string(id);
        text += ", \"name\": ";
        put_string(text, s);
        text += ", \"active\": ";
        text += (bench::rand(s) & 1) != 0 ? "true" : "false";
        text += ", \"score\": ";
        text += std::to_string(static_cast<std::int64_t>(bench::rand(s) % 1000001) - 500000);
        text += ", \"tags\": [";
        int tags = static_cast<int>(bench::rand(s) % 5);
        for (int i = 0; i < tags; i++) {
            if (i > 0) text += ", ";
            put_string(text, s);
        }
        text += "], \"pos\": {\"x\": ";
        text += std::to_string(static_cast<std::int64_t>(bench::rand(s) % 2001) - 1000);
        text += ", \"y\": ";
        text += std::to_string(static_cast<std::int64_t>(bench::rand(s) % 2001) - 1000);
        text += ", \"z\": ";
        text += std::to_string(static_cast<std::int64_t>(bench::rand(s) % 2001) - 1000);
        text += "}, \"parent\": ";
        if (bench::rand(s) % 3 == 0) {
            text += "null";
        } else {
            text += std::to_string(static_cast<std::int64_t>(bench::rand(s) % static_cast<std::uint64_t>(id + 1)));
        }
        text += ", \"history\": [";
        int history = static_cast<int>(bench::rand(s) % 9);
        for (int i = 0; i < history; i++) {
            if (i > 0) text += ',';
            text += std::to_string(static_cast<std::int64_t>(bench::rand(s) % 100000));
        }
        text += "]}";
        id++;
    }
    text += "\n]\n";
}

double run() {
    Summary st;
    try {
        Value root = Parser(text).value();
        walk(root, 0, st);
    } catch (const ParseError &) {
        return -1.0;
    }
    std::int64_t total = st.nodes + st.strings * 3 + st.str_bytes * 5 + st.key_bytes * 7 + st.trues * 11 +
                         st.depth * 13 + st.numbers + static_cast<std::int64_t>(st.hash % 1000003);
    return static_cast<double>(total);
}

} // namespace work::json_parse
