// json_parse: a JSON document of about 256 KB parsed into a tree of values,
// walked for a summary, and freed. strings are unescaped into their own
// allocations, arrays and objects grow as they fill

#include "work.h"

#define JSON_CAP (300 * 1024)
#define JSON_FILL (256 * 1024)

static char json_text[JSON_CAP];
static size_t json_len;

enum { J_NULL, J_BOOL, J_NUMBER, J_STRING, J_ARRAY, J_OBJECT };

typedef struct jvalue jvalue;
typedef struct jmember jmember;

struct jvalue {
    int kind;
    union {
        int boolean;
        int64_t number;
        struct {
            char *data;
            size_t len;
        } string;
        struct {
            jvalue *items;
            size_t len, cap;
        } array;
        struct {
            jmember *items;
            size_t len, cap;
        } object;
    } u;
};

struct jmember {
    char *key;
    size_t key_len;
    jvalue value;
};

static void put(const char *s) {
    while (*s) json_text[json_len++] = *s++;
}

static void put_int(int64_t v) {
    char tmp[24];
    int n = 0;
    uint64_t u = (uint64_t)v;
    if (v < 0) {
        json_text[json_len++] = '-';
        u = (uint64_t)0 - u;
    }
    do {
        tmp[n++] = (char)('0' + u % 10);
        u /= 10;
    } while (u != 0);
    while (n > 0) json_text[json_len++] = tmp[--n];
}

static void put_hex(uint64_t v, int digits) {
    static const char hex[] = "0123456789abcdef";
    for (int i = digits - 1; i >= 0; i--) json_text[json_len++] = hex[(v >> (4 * i)) & 15];
}

// a string of letters and spaces with an escape now and then: quotes,
// backslashes, control characters, and \u escapes that decode to two or three
// bytes of UTF-8
static void put_string(uint64_t *s) {
    json_text[json_len++] = '"';
    int len = 3 + (int)(bench_rand(s) % 14);
    for (int i = 0; i < len; i++) {
        uint64_t r = bench_rand(s) % 48;
        if (r < 26) {
            json_text[json_len++] = (char)('a' + r);
        } else if (r < 32) {
            json_text[json_len++] = ' ';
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
            put_hex(0xC0 + bench_rand(s) % 64, 4);
        } else if (r == 37) {
            put("\\u");
            put_hex(0x2000 + bench_rand(s) % 4096, 4);
        } else {
            json_text[json_len++] = (char)('A' + (r - 38));
        }
    }
    json_text[json_len++] = '"';
}

void w_json_parse_init(void) {
    uint64_t s = 0x4A534F4E5041ULL;
    json_len = 0;
    put("[\n");
    int64_t id = 0;
    while (json_len < JSON_FILL) {
        if (id > 0) put(",\n");
        put("  {\"id\": ");
        put_int(id);
        put(", \"name\": ");
        put_string(&s);
        put(", \"active\": ");
        put((bench_rand(&s) & 1) != 0 ? "true" : "false");
        put(", \"score\": ");
        put_int((int64_t)(bench_rand(&s) % 1000001) - 500000);
        put(", \"tags\": [");
        int tags = (int)(bench_rand(&s) % 5);
        for (int i = 0; i < tags; i++) {
            if (i > 0) put(", ");
            put_string(&s);
        }
        put("], \"pos\": {\"x\": ");
        put_int((int64_t)(bench_rand(&s) % 2001) - 1000);
        put(", \"y\": ");
        put_int((int64_t)(bench_rand(&s) % 2001) - 1000);
        put(", \"z\": ");
        put_int((int64_t)(bench_rand(&s) % 2001) - 1000);
        put("}, \"parent\": ");
        if (bench_rand(&s) % 3 == 0) {
            put("null");
        } else {
            put_int((int64_t)(bench_rand(&s) % (uint64_t)(id + 1)));
        }
        put(", \"history\": [");
        int history = (int)(bench_rand(&s) % 9);
        for (int i = 0; i < history; i++) {
            if (i > 0) put(",");
            put_int((int64_t)(bench_rand(&s) % 100000));
        }
        put("]}");
        id++;
    }
    put("\n]\n");
}

typedef struct {
    const char *p;
    const char *end;
} parser;

static void jfree(jvalue *v) {
    if (v->kind == J_STRING) {
        free(v->u.string.data);
    } else if (v->kind == J_ARRAY) {
        for (size_t i = 0; i < v->u.array.len; i++) jfree(&v->u.array.items[i]);
        free(v->u.array.items);
    } else if (v->kind == J_OBJECT) {
        for (size_t i = 0; i < v->u.object.len; i++) {
            free(v->u.object.items[i].key);
            jfree(&v->u.object.items[i].value);
        }
        free(v->u.object.items);
    }
    v->kind = J_NULL;
}

static void skip_ws(parser *ps) {
    while (ps->p < ps->end && (*ps->p == ' ' || *ps->p == '\n' || *ps->p == '\r' || *ps->p == '\t')) ps->p++;
}

static int hex_digit(char c) {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
}

static size_t utf8_put(char *out, uint32_t cp) {
    if (cp < 0x80) {
        out[0] = (char)cp;
        return 1;
    }
    if (cp < 0x800) {
        out[0] = (char)(0xC0 | (cp >> 6));
        out[1] = (char)(0x80 | (cp & 0x3F));
        return 2;
    }
    out[0] = (char)(0xE0 | (cp >> 12));
    out[1] = (char)(0x80 | ((cp >> 6) & 0x3F));
    out[2] = (char)(0x80 | (cp & 0x3F));
    return 3;
}

// a string's escapes never decode longer than they are written, so the raw
// span bounds the allocation
static int parse_string(parser *ps, char **data, size_t *len) {
    ps->p++;
    const char *start = ps->p;
    while (ps->p < ps->end && *ps->p != '"') {
        if (*ps->p == '\\') ps->p++;
        ps->p++;
    }
    if (ps->p >= ps->end) return 1;
    size_t raw = (size_t)(ps->p - start);
    char *buf = malloc(raw > 0 ? raw : 1);
    if (buf == NULL) return 1;
    size_t n = 0;
    for (const char *q = start; q < ps->p; q++) {
        if (*q != '\\') {
            buf[n++] = *q;
            continue;
        }
        q++;
        switch (*q) {
        case '"': buf[n++] = '"'; break;
        case '\\': buf[n++] = '\\'; break;
        case '/': buf[n++] = '/'; break;
        case 'b': buf[n++] = '\b'; break;
        case 'f': buf[n++] = '\f'; break;
        case 'n': buf[n++] = '\n'; break;
        case 'r': buf[n++] = '\r'; break;
        case 't': buf[n++] = '\t'; break;
        case 'u': {
            if (ps->p - q < 5) {
                free(buf);
                return 1;
            }
            uint32_t cp = 0;
            for (int k = 1; k <= 4; k++) {
                int d = hex_digit(q[k]);
                if (d < 0) {
                    free(buf);
                    return 1;
                }
                cp = cp * 16 + (uint32_t)d;
            }
            q += 4;
            n += utf8_put(buf + n, cp);
            break;
        }
        default:
            free(buf);
            return 1;
        }
    }
    ps->p++;
    *data = buf;
    *len = n;
    return 0;
}

static int parse_number(parser *ps, int64_t *out) {
    int neg = 0;
    if (*ps->p == '-') {
        neg = 1;
        ps->p++;
    }
    if (ps->p >= ps->end || *ps->p < '0' || *ps->p > '9') return 1;
    int64_t v = 0;
    while (ps->p < ps->end && *ps->p >= '0' && *ps->p <= '9') {
        v = v * 10 + (*ps->p - '0');
        ps->p++;
    }
    *out = neg ? -v : v;
    return 0;
}

static int literal(parser *ps, const char *word) {
    size_t n = strlen(word);
    if ((size_t)(ps->end - ps->p) < n || memcmp(ps->p, word, n) != 0) return 1;
    ps->p += n;
    return 0;
}

static int parse_value(parser *ps, jvalue *out);

static int parse_array(parser *ps, jvalue *out) {
    ps->p++;
    out->kind = J_ARRAY;
    out->u.array.items = NULL;
    out->u.array.len = 0;
    out->u.array.cap = 0;
    skip_ws(ps);
    if (ps->p < ps->end && *ps->p == ']') {
        ps->p++;
        return 0;
    }
    for (;;) {
        jvalue v;
        if (parse_value(ps, &v) != 0) {
            jfree(out);
            return 1;
        }
        if (out->u.array.len == out->u.array.cap) {
            size_t cap = out->u.array.cap > 0 ? out->u.array.cap * 2 : 4;
            jvalue *items = realloc(out->u.array.items, cap * sizeof *items);
            if (items == NULL) {
                jfree(&v);
                jfree(out);
                return 1;
            }
            out->u.array.items = items;
            out->u.array.cap = cap;
        }
        out->u.array.items[out->u.array.len++] = v;
        skip_ws(ps);
        if (ps->p < ps->end && *ps->p == ',') {
            ps->p++;
            continue;
        }
        if (ps->p < ps->end && *ps->p == ']') {
            ps->p++;
            return 0;
        }
        jfree(out);
        return 1;
    }
}

static int parse_object(parser *ps, jvalue *out) {
    ps->p++;
    out->kind = J_OBJECT;
    out->u.object.items = NULL;
    out->u.object.len = 0;
    out->u.object.cap = 0;
    skip_ws(ps);
    if (ps->p < ps->end && *ps->p == '}') {
        ps->p++;
        return 0;
    }
    for (;;) {
        jmember m;
        if (ps->p >= ps->end || *ps->p != '"' || parse_string(ps, &m.key, &m.key_len) != 0) {
            jfree(out);
            return 1;
        }
        skip_ws(ps);
        if (ps->p >= ps->end || *ps->p != ':') {
            free(m.key);
            jfree(out);
            return 1;
        }
        ps->p++;
        if (parse_value(ps, &m.value) != 0) {
            free(m.key);
            jfree(out);
            return 1;
        }
        if (out->u.object.len == out->u.object.cap) {
            size_t cap = out->u.object.cap > 0 ? out->u.object.cap * 2 : 4;
            jmember *items = realloc(out->u.object.items, cap * sizeof *items);
            if (items == NULL) {
                free(m.key);
                jfree(&m.value);
                jfree(out);
                return 1;
            }
            out->u.object.items = items;
            out->u.object.cap = cap;
        }
        out->u.object.items[out->u.object.len++] = m;
        skip_ws(ps);
        if (ps->p < ps->end && *ps->p == ',') {
            ps->p++;
            skip_ws(ps);
            continue;
        }
        if (ps->p < ps->end && *ps->p == '}') {
            ps->p++;
            return 0;
        }
        jfree(out);
        return 1;
    }
}

static int parse_value(parser *ps, jvalue *out) {
    out->kind = J_NULL;
    skip_ws(ps);
    if (ps->p >= ps->end) return 1;
    char c = *ps->p;
    if (c == '{') return parse_object(ps, out);
    if (c == '[') return parse_array(ps, out);
    if (c == '"') {
        if (parse_string(ps, &out->u.string.data, &out->u.string.len) != 0) return 1;
        out->kind = J_STRING;
        return 0;
    }
    if (c == 't') {
        out->kind = J_BOOL;
        out->u.boolean = 1;
        return literal(ps, "true");
    }
    if (c == 'f') {
        out->kind = J_BOOL;
        out->u.boolean = 0;
        return literal(ps, "false");
    }
    if (c == 'n') return literal(ps, "null");
    if (c == '-' || (c >= '0' && c <= '9')) {
        out->kind = J_NUMBER;
        return parse_number(ps, &out->u.number);
    }
    return 1;
}

typedef struct {
    int64_t nodes, numbers, strings, str_bytes, key_bytes, trues, depth;
    uint64_t hash;
} summary;

static void walk(const jvalue *v, int64_t depth, summary *st) {
    st->nodes++;
    if (depth > st->depth) st->depth = depth;
    switch (v->kind) {
    case J_BOOL:
        if (v->u.boolean) st->trues++;
        break;
    case J_NUMBER:
        st->numbers += v->u.number;
        break;
    case J_STRING:
        st->strings++;
        st->str_bytes += (int64_t)v->u.string.len;
        st->hash = fnv1a(st->hash, v->u.string.data, v->u.string.len);
        break;
    case J_ARRAY:
        for (size_t i = 0; i < v->u.array.len; i++) walk(&v->u.array.items[i], depth + 1, st);
        break;
    case J_OBJECT:
        for (size_t i = 0; i < v->u.object.len; i++) {
            st->key_bytes += (int64_t)v->u.object.items[i].key_len;
            st->hash = fnv1a(st->hash, v->u.object.items[i].key, v->u.object.items[i].key_len);
            walk(&v->u.object.items[i].value, depth + 1, st);
        }
        break;
    }
}

double w_json_parse(void) {
    parser ps = {json_text, json_text + json_len};
    jvalue root;
    if (parse_value(&ps, &root) != 0) return -1.0;
    summary st = {0, 0, 0, 0, 0, 0, 0, FNV_BASIS};
    walk(&root, 0, &st);
    jfree(&root);
    int64_t total = st.nodes + st.strings * 3 + st.str_bytes * 5 + st.key_bytes * 7 + st.trues * 11 + st.depth * 13 +
                    st.numbers + (int64_t)(st.hash % 1000003);
    return (double)total;
}
