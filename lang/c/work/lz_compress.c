// lz_compress: an LZ77 compressor in the style of LZ4's fast mode, a hash of
// the next four bytes finding the last place they occurred, then the matching
// decompressor, over 256 KB of text. the round trip is checked byte for byte

#include "work.h"

#define LZ_LEN (256 * 1024)
#define LZ_HASH_BITS 14
#define LZ_MIN_MATCH 4
#define LZ_MAX_MATCH (LZ_MIN_MATCH + 127)
#define LZ_MAX_RUN 128
#define LZ_WINDOW 65535

static uint8_t lz_input[LZ_LEN];

void w_lz_compress_init(void) {
    uint64_t s = 0x4C5A3737ULL;
    static uint8_t vocab[512][10];
    static int vocab_len[512];
    for (int v = 0; v < 512; v++) {
        vocab_len[v] = 1 + (int)(bench_rand(&s) % 9);
        for (int k = 0; k < vocab_len[v]; k++) vocab[v][k] = (uint8_t)('a' + bench_rand(&s) % 26);
    }
    int pos = 0;
    while (pos < LZ_LEN) {
        uint64_t r = bench_rand(&s);
        int v = (int)(((r & 511) * ((r >> 16) & 511)) >> 9);
        for (int k = 0; k < vocab_len[v] && pos < LZ_LEN; k++) lz_input[pos++] = vocab[v][k];
        if (pos < LZ_LEN) lz_input[pos++] = (r >> 40) % 16 == 0 ? '\n' : ' ';
    }
}

// literal runs are a token of length - 1 below 0x80 and the bytes; a match is
// 0x80 | (length - 4) and a little-endian 16-bit distance back
static size_t emit_literals(const uint8_t *in, size_t from, size_t to, uint8_t *out, size_t op) {
    while (from < to) {
        size_t run = to - from < LZ_MAX_RUN ? to - from : LZ_MAX_RUN;
        out[op++] = (uint8_t)(run - 1);
        memcpy(out + op, in + from, run);
        op += run;
        from += run;
    }
    return op;
}

static size_t compress(const uint8_t *in, size_t n, uint8_t *out) {
    uint32_t head[1 << LZ_HASH_BITS];
    memset(head, 0, sizeof head);
    size_t ip = 0, op = 0, lit = 0;
    while (ip + LZ_MIN_MATCH <= n) {
        uint32_t seq = (uint32_t)in[ip] | (uint32_t)in[ip + 1] << 8 | (uint32_t)in[ip + 2] << 16 |
                       (uint32_t)in[ip + 3] << 24;
        uint32_t h = (seq * 2654435761u) >> (32 - LZ_HASH_BITS);
        size_t cand = head[h];
        head[h] = (uint32_t)ip + 1;
        if (cand != 0) {
            size_t c = cand - 1;
            if (ip - c <= LZ_WINDOW && memcmp(in + c, in + ip, LZ_MIN_MATCH) == 0) {
                size_t len = LZ_MIN_MATCH;
                while (ip + len < n && len < LZ_MAX_MATCH && in[c + len] == in[ip + len]) len++;
                op = emit_literals(in, lit, ip, out, op);
                size_t dist = ip - c;
                out[op++] = (uint8_t)(0x80 | (len - LZ_MIN_MATCH));
                out[op++] = (uint8_t)(dist & 0xFF);
                out[op++] = (uint8_t)(dist >> 8);
                ip += len;
                lit = ip;
                continue;
            }
        }
        ip++;
    }
    return emit_literals(in, lit, n, out, op);
}

static size_t decompress(const uint8_t *in, size_t n, uint8_t *out) {
    size_t ip = 0, op = 0;
    while (ip < n) {
        uint8_t t = in[ip++];
        if (t < 0x80) {
            size_t run = (size_t)t + 1;
            memcpy(out + op, in + ip, run);
            ip += run;
            op += run;
        } else {
            size_t len = (size_t)(t & 0x7F) + LZ_MIN_MATCH;
            size_t dist = (size_t)in[ip] | (size_t)in[ip + 1] << 8;
            ip += 2;
            for (size_t k = 0; k < len; k++) {
                out[op] = out[op - dist];
                op++;
            }
        }
    }
    return op;
}

double w_lz_compress(void) {
    uint8_t *packed = malloc(LZ_LEN + LZ_LEN / LZ_MAX_RUN + 16);
    uint8_t *unpacked = malloc(LZ_LEN);
    if (packed == NULL || unpacked == NULL) {
        free(packed);
        free(unpacked);
        return -1.0;
    }
    size_t packed_len = compress(lz_input, LZ_LEN, packed);
    size_t unpacked_len = decompress(packed, packed_len, unpacked);
    int same = unpacked_len == LZ_LEN && memcmp(unpacked, lz_input, LZ_LEN) == 0;
    uint64_t h = fnv1a(FNV_BASIS, packed, packed_len);
    free(packed);
    free(unpacked);
    if (!same) return -2.0;
    return (double)packed_len + (double)(h % 1000003);
}
