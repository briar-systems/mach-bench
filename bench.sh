#!/bin/sh
# build and run the Mach-vs-C benchmark suite, then print a comparison table.
#
# usage: ./bench.sh [options]
#   --profile <name>  mach profile to build (default: release)
#   --reps <n>        timed repetitions per kernel, within one binary (default: 7)
#   --rounds <n>      interleaved passes over every binary (default: 3)
#   --filter <substr> only report kernels whose name contains <substr>
#   --isa <level>     build both sides at one instruction-set level, as
#                     x86-64-v3: C at `-march=<level>`, Mach at the declared
#                     target of the host whose `ext` names the level
#   --native          add a `cc -O3 -march=native` column (host ISA, not baseline);
#                     refused with --isa, which already raises both sides
#   --fast-math       compare with FP reassociation on both sides: C at
#                     `-O3 -ffast-math` against the mach `reassoc` profile
#   --asm             also emit assembly for both sides, for inspecting codegen
#   --check           correctness only: one rep, one round, and exit 1 when any
#                     kernel's checksums disagree beyond its tolerance
#   --help            show this message

set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
OUT="$ROOT/out"
MACH=${MACH:-mach}

# the C compiler: $CC when set, else the first of cc, clang and gcc on PATH
if [ -z "${CC:-}" ]; then
    for c in cc clang gcc; do
        if command -v "$c" >/dev/null 2>&1; then CC=$c; break; fi
    done
    [ -n "${CC:-}" ] || { echo "bench.sh: no C compiler found -- set CC or put cc, clang or gcc on PATH" >&2; exit 1; }
fi

PROFILE=
REPS=
ROUNDS=
FILTER=
ISA=
WANT_NATIVE=0
WANT_FAST=0
WANT_ASM=0
WANT_CHECK=0

usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }

while [ $# -gt 0 ]; do
    case $1 in
        --profile) PROFILE=$2; shift 2 ;;
        --reps)    REPS=$2; shift 2 ;;
        --rounds)  ROUNDS=$2; shift 2 ;;
        --filter)  FILTER=$2; shift 2 ;;
        --isa)     ISA=$2; shift 2 ;;
        --native)  WANT_NATIVE=1; shift ;;
        --fast-math) WANT_FAST=1; shift ;;
        --asm)     WANT_ASM=1; shift ;;
        --check)   WANT_CHECK=1; shift ;;
        --help|-h) usage; exit 0 ;;
        *) echo "bench.sh: unknown option '$1'" >&2; usage >&2; exit 2 ;;
    esac
done

# C variants are compiled at the architecture's baseline ISA (SSE2 on x86-64) to
# match the Mach target, which names no `isa` and so builds for the baseline --
# comparing against -march=native would hand C an instruction set the Mach
# build is not allowed to emit. --isa raises both sides to one level.
#
# every function starts on a 64-byte boundary, as every kernel function does on
# the Mach side, so where a kernel lands does not depend on the code linked
# ahead of it.
CFLAGS_COMMON="-std=c11 -Wall -Wextra -falign-functions=64"
if [ -n "$ISA" ]; then
    if [ "$WANT_NATIVE" -eq 1 ]; then
        echo "bench.sh: --isa and --native are two different questions; --isa already raises both sides" >&2
        exit 2
    fi
    CFLAGS_COMMON="$CFLAGS_COMMON -march=$ISA"
fi
VARIANTS="O2 O3"
flags_for() {
    case $1 in
        O2)     echo "-O2" ;;
        O3)     echo "-O3" ;;
        native) echo "-O3 -march=native" ;;
        fast)   echo "-O3 -ffast-math" ;;
    esac
}
label_for() {
    case $1 in
        O2)     echo "cc -O2" ;;
        O3)     echo "cc -O3" ;;
        native) echo "cc native" ;;
        fast)   echo "cc fast" ;;
    esac
}

[ "$WANT_NATIVE" -eq 1 ] && VARIANTS="$VARIANTS native"

# a reassociating C build is only comparable to a reassociating mach build, so
# --fast-math swaps the whole comparison rather than adding a lopsided column
if [ "$WANT_FAST" -eq 1 ]; then
    VARIANTS="fast"
    [ -n "$PROFILE" ] || PROFILE=reassoc
fi
[ -n "$PROFILE" ] || PROFILE=release

# a check run wants the checksums, not the timings
if [ "$WANT_CHECK" -eq 1 ]; then
    [ -n "$REPS" ] || REPS=1
    [ -n "$ROUNDS" ] || ROUNDS=1
fi
[ -n "$REPS" ] || REPS=7
[ -n "$ROUNDS" ] || ROUNDS=3

# dependencies are gitlinks under dep/, pinned by the commit git records
if [ ! -d "$ROOT/dep/std" ]; then
    echo "bench.sh: dependencies not present -- run '$MACH dep pull $ROOT' first" >&2
    exit 1
fi

mkdir -p "$OUT/c" "$OUT/run"

# the simd mode recorded for the selected profile, shown in the header so a
# saved table always says which codegen mode produced it
profile_key() {
    awk -v p="[profile.$PROFILE]" -v k="$1" '
        $0 == p { inp = 1; next }
        /^\[/   { inp = 0 }
        inp && $1 == k { gsub(/.*=[ \t]*"?|"[ \t]*$/, ""); print; exit }
    ' "$ROOT/mach.toml"
}
SIMD=$(profile_key simd)
[ -n "$SIMD" ] || SIMD="?"
# what the profile relaxes, as `float-reassoc`; a profile with no `relax` key
# relaxes nothing
RELAX=$(profile_key relax | tr -d '[]" ')
[ -n "$RELAX" ] || RELAX="none"

ASM_FLAG=
[ "$WANT_ASM" -eq 1 ] && ASM_FLAG="--emit asm --emit exe"
# the host target by name: out/ can also hold other targets' binaries from a
# multi-target build, and those do not run here
# the `host` record is the contract here (mach 7.3+), and records go to stderr
HOST_REC=$($MACH info --report lines 2>&1) || { printf '%s\n' "$HOST_REC" >&2; exit 1; }
host_field() {
    printf '%s\n' "$HOST_REC" | awk -F'\t' -v k="$1" '
        $1 == "host" { for (i = 2; i <= NF; i++) if (index($i, k "=") == 1) { print substr($i, length(k) + 2); exit } }'
}
HOST=$(host_field name)
[ -n "$HOST" ] || { echo "bench.sh: '$MACH info' reported no host target" >&2; exit 1; }
ARCH=$(host_field arch)
# executables carry the host's suffix, on both sides
EXE=
[ "$(host_field sys)" = windows ] && EXE=.exe

# the target built: the host's own, or under --isa the declared target named
# for the host whose ext is exactly the level, so the manifest states what runs
TARGET=$HOST
LEVEL="baseline $(printf '%s' "$ARCH" | tr _ -)"
if [ -n "$ISA" ]; then
    TARGET=$(awk -v host="$HOST" -v want="[\"$ISA\"]" '
        /^\[target\./ { name = $0; sub(/^\[target\./, "", name); sub(/\].*/, "", name); next }
        /^\[/          { name = ""; next }
        name != "" && $1 == "ext" {
            v = $0; sub(/^[^=]*=[ \t]*/, "", v); gsub(/[ \t]/, "", v)
            if (v == want && index(name, host "-") == 1) { print name; exit }
        }
    ' "$ROOT/mach.toml")
    if [ -z "$TARGET" ]; then
        echo "bench.sh: mach.toml declares no target of $HOST with ext = [\"$ISA\"]; add a [target.$HOST-<suffix>] for it" >&2
        exit 2
    fi
    LEVEL=$ISA
fi

for v in $VARIANTS; do
    # kernels and harness stay separate translation units, and no LTO, so the
    # timing loop cannot inline through a kernel or hoist it out of the loop
    # shellcheck disable=SC2046
    $CC $CFLAGS_COMMON $(flags_for "$v") -c "$ROOT/c/kernels.c" -o "$OUT/c/kernels-$v.o"
    # shellcheck disable=SC2046
    $CC $CFLAGS_COMMON $(flags_for "$v") -c "$ROOT/c/bench.c" -o "$OUT/c/bench-$v.o"
    $CC "$OUT/c/kernels-$v.o" "$OUT/c/bench-$v.o" -o "$OUT/c/bench-$v$EXE"
done

# shellcheck disable=SC2086
$MACH build "$ROOT" --target "$TARGET" --profile "$PROFILE" $ASM_FLAG

if [ "$WANT_ASM" -eq 1 ]; then
    for v in $VARIANTS; do
        # shellcheck disable=SC2046
        $CC $CFLAGS_COMMON $(flags_for "$v") -S "$ROOT/c/kernels.c" -o "$OUT/c/kernels-$v.s"
    done
fi

MACH_BIN="$OUT/$TARGET/$PROFILE/bin/mach-bench$EXE"
[ -x "$MACH_BIN" ] || { echo "bench.sh: mach binary not found at $MACH_BIN" >&2; exit 1; }

# interleave the binaries round-robin rather than running each to completion in
# turn. background load drifts over the length of a run, and a block-sequential
# schedule charges that drift to whichever binary happened to be running --
# corrupting the ratios, not just the absolute times. round-robin exposes every
# binary to the same conditions; the reported time is the min across rounds.
rd=1
while [ "$rd" -le "$ROUNDS" ]; do
    for v in $VARIANTS; do
        "$OUT/c/bench-$v$EXE" "$REPS" > "$OUT/run/$v.$rd.tsv"
    done
    "$MACH_BIN" "$REPS" > "$OUT/run/mach.$rd.tsv"
    rd=$((rd + 1))
done

MACH_VER="mach $(host_field mach)"
CC_VER=$($CC --version 2>/dev/null | head -1)

# shellcheck disable=SC2086
awk -v variants="$VARIANTS" -v outdir="$OUT/run" -v filter="$FILTER" \
    -v rounds="$ROUNDS" -v machver="$MACH_VER" -v ccver="$CC_VER" -v host="$HOST" \
    -v profile="$PROFILE" -v simd="$SIMD" -v relax="$RELAX" -v reps="$REPS" \
    -v check="$WANT_CHECK" -v level="$LEVEL" '
function human(ns,   u) {
    if (ns < 1000)    { return sprintf("%.1f ns", ns) }
    if (ns < 1000000) { return sprintf("%.2f us", ns / 1000) }
    return sprintf("%.2f ms", ns / 1000000)
}
function rel(a, b) {
    if (a == b) return 0
    if (a == 0 || b == 0) return 1
    return (a > b ? a - b : b - a) / (a > b ? a : b)
}
function rep(s, c,   o) { o = ""; while (c-- > 0) o = o s; return o }
# a bar of 2 * BN + 1 cells around the parity axis, left of it when mach is the
# faster side. log scale in half cells, BN / 2 cells a doubling, so 0.5x and 2x
# are the same length, and a ratio past the last cell ends in an arrow. padded
# by hand: awks disagree on whether a width counts bytes or characters
function bar(ratio,   v, steps, over, full, half) {
    v = log(ratio) / log(2)
    steps = int((v < 0 ? -v : v) * BN + 0.5)
    over = steps > 2 * BN
    if (over) steps = 2 * BN
    full = int(steps / 2); half = steps % 2
    if (v < 0)
        return rep(" ", BN - full - half) (over ? "◂" rep("█", full - 1) : (half ? "▐" : "") rep("█", full)) "│" rep(" ", BN)
    return rep(" ", BN) "│" (over ? rep("█", full - 1) "▸" : rep("█", full) (half ? "▌" : "")) rep(" ", BN - full - half)
}
function geobar(sum, cnt,   s) {
    if (!cnt) return ""
    s = "   " bar(exp(sum / cnt))
    sub(/ +$/, "", s)
    return s
}
function subtotal(g,   i, s) {
    s = sprintf("  %-*s", w, "  geomean")
    for (i = 1; i <= nv; i++) s = s sprintf("%11s", "")
    s = s sprintf("%11s", "")
    for (i = 1; i <= nv; i++)
        s = s sprintf("%10s", ggn[g, vs[i]] ? sprintf("%.2fx", exp(ggsum[g, vs[i]] / ggn[g, vs[i]])) : "-")
    print s geobar(ggsum[g, ref], ggn[g, ref])
}
function label(v) {
    if (v == "O2") return "cc -O2"
    if (v == "O3") return "cc -O3"
    if (v == "native") return "cc native"
    if (v == "fast") return "cc fast"
    return v
}
BEGIN {
    nv = split(variants, vs, " ")

    # the bar tracks one C build: -O3 where it is in the comparison, the like
    # for like optimizing baseline, else the only one there is
    BN = 8
    ref = vs[1]
    for (i = 1; i <= nv; i++) if (vs[i] == "O3") ref = vs[i]

    # read every round of every C variant, then the mach rounds, keeping the
    # fastest observation per kernel. the first variant of round 1 fixes row
    # order. spread (slowest/fastest across rounds) flags a contaminated run.
    for (i = 1; i <= nv; i++) {
        for (rd = 1; rd <= rounds; rd++) {
            f = outdir "/" vs[i] "." rd ".tsv"
            while ((getline line < f) > 0) {
                split(line, a, "\t")
                per = a[2] / a[3]
                key = vs[i] SUBSEP a[1]
                if (!(key in t) || per < t[key]) t[key] = per
                if (per > tmax[key]) tmax[key] = per
                chk[key] = a[4] + 0
                if (i == 1 && rd == 1) {
                    order[++n] = a[1]; tol[a[1]] = a[5] + 0; grp[a[1]] = a[6]; basis[a[1]] = a[7]
                }
            }
            close(f)
        }
    }
    for (rd = 1; rd <= rounds; rd++) {
        f = outdir "/mach." rd ".tsv"
        while ((getline line < f) > 0) {
            split(line, a, "\t")
            per = a[2] / a[3]
            if (!(a[1] in mt) || per < mt[a[1]]) mt[a[1]] = per
            if (per > mtmax[a[1]]) mtmax[a[1]] = per
            mchk[a[1]] = a[4] + 0
            mbasis[a[1]] = a[7]
        }
        close(f)
    }

    # a kernel registered on only one side has nothing to be compared against, and
    # must be found before the table reads mt[] and creates the missing keys
    for (r = 1; r <= n; r++) if (!(order[r] in mt)) { missing = missing " " order[r]; lone++ }
    for (k in mt) if (!(k in tol)) { missing = missing " " k; lone++ }

    # the basis of a row decides whether it is scored, so the two registries
    # must agree on it and it must be one this script knows
    for (r = 1; r <= n; r++) {
        k = order[r]
        if (basis[k] != "like" && basis[k] != "idiom") { badbasis = badbasis " " k; lone++ }
        else if ((k in mbasis) && mbasis[k] != basis[k]) { badbasis = badbasis " " k; lone++ }
    }

    printf "\n  mach-bench  ·  %s  ·  %s  ·  %s\n", machver, ccver, host
    printf "  profile %s (simd=%s, relax=%s)  ·  best of %s rounds x %s reps  ·  both at %s\n\n", profile, simd, relax, rounds, reps, level

    # the label column is as wide as its longest row, a kernel name under its indent
    w = length("geomean (like)")
    for (r = 1; r <= n; r++) if (length(order[r]) + 2 > w) w = length(order[r]) + 2
    line = sprintf("  %-*s", w, "kernel")
    for (i = 1; i <= nv; i++) line = line sprintf("%11s", label(vs[i]))
    line = line sprintf("%11s", "mach")
    for (i = 1; i <= nv; i++) line = line sprintf("%10s", "vs " vs[i])
    line = line "   " rep(" ", BN - 7) "faster │ slower" rep(" ", BN - 7)
    line = line sprintf("%5s", "chk")
    print line

    rulew = 2 + w + nv * 11 + 11 + nv * 10 + 3 + 2 * BN + 1 + 5
    rule = ""
    for (i = 0; i < rulew; i++) rule = rule "-"
    print "  " rule

    prevgrp = ""
    for (r = 1; r <= n; r++) {
        k = order[r]
        if (filter != "" && index(k, filter) == 0) continue
        shown++

        if (grp[k] != prevgrp) {
            if (prevgrp != "") { subtotal(prevgrp); print "" }
            printf "  %s\n", grp[k]
            prevgrp = grp[k]
        }

        line = sprintf("  %-*s", w, "  " k)
        for (i = 1; i <= nv; i++) line = line sprintf("%11s", human(t[vs[i], k]))
        line = line sprintf("%11s", human(mt[k]))
        for (i = 1; i <= nv; i++) {
            ratio = mt[k] / t[vs[i], k]
            line = line sprintf("%10s", sprintf("%.2fx", ratio))
            # an idiom row compares two different programs, so it is shown and
            # subtotalled with its group but kept out of the overall geomean
            if (basis[k] == "like") { gsum[vs[i]] += log(ratio); gn[vs[i]]++ }
            ggsum[grp[k], vs[i]] += log(ratio); ggn[grp[k], vs[i]]++
        }
        refratio = mt[k] / t[ref, k]
        line = line "   " bar(refratio)

        # = bit-identical, ~ within the declared per-kernel tolerance, ! beyond
        worst = 0
        for (i = 1; i <= nv; i++) {
            d = rel(mchk[k], chk[vs[i], k])
            if (d > worst) worst = d
        }
        mark = (worst == 0) ? "=" : (worst <= tol[k] ? "~" : "!")
        if (mark == "!") bad++
        line = line sprintf("%5s", mark)
        print line
        srow[shown] = line; sratio[shown] = refratio; sidx[shown] = shown

        # widest round-to-round spread seen on any binary for this kernel
        sp = mtmax[k] / mt[k]
        for (i = 1; i <= nv; i++) {
            s2 = tmax[vs[i], k] / t[vs[i], k]
            if (s2 > sp) sp = s2
        }
        if (sp > noisy) { noisy = sp; noisy_k = k }
    }

    if (prevgrp != "") subtotal(prevgrp)

    print "  " rule
    line = sprintf("  %-*s", w, "geomean (like)")
    for (i = 1; i <= nv; i++) line = line sprintf("%11s", "")
    line = line sprintf("%11s", "")
    for (i = 1; i <= nv; i++)
        line = line sprintf("%10s", gn[vs[i]] ? sprintf("%.2fx", exp(gsum[vs[i]] / gn[vs[i]])) : "-")
    print line geobar(gsum[ref], gn[ref])

    # the rows furthest from parity either way, repeated in order of ratio. a
    # table short enough to take in whole has no use for it
    SN = 3
    if (shown > 2 * SN) {
        for (i = 2; i <= shown; i++) {
            x = sidx[i]
            for (j = i - 1; j >= 1 && sratio[sidx[j]] > sratio[x]; j--) sidx[j + 1] = sidx[j]
            sidx[j + 1] = x
        }
        printf "\n  standouts (vs %s)\n", ref
        for (i = 1; i <= SN; i++) print srow[sidx[i]]
        for (i = shown - SN + 1; i <= shown; i++) print srow[sidx[i]]
    }

    printf "\n  ratio = mach / C  ·  lower is better  ·  1.00x is parity\n"
    printf "  bar: mach against %s  ·  log scale, %d cells a doubling  ·  an arrow runs past %dx\n", label(ref), BN / 2, 4
    printf "  chk: = bit-identical   ~ within kernel tolerance   ! disagreement\n"
    printf "  geomean (like) covers the rows that are the same statements on both sides, not the idiom rows\n"
    if (shown == 0) printf "\n  no kernels matched filter \"%s\"\n", filter
    if (missing != "") printf "\n  WARNING: registered on one side only:%s\n", missing
    if (badbasis != "") printf "\n  WARNING: basis unknown or different on the two sides:%s\n", badbasis
    if (bad > 0) printf "\n  WARNING: %d kernel(s) disagree beyond tolerance -- results are not comparable\n", bad
    if (noisy > 1.25)
        printf "\n  NOTE: round-to-round spread up to %.2fx (%s) -- machine was busy;\n        ratios survive interleaving but re-run idle for trustworthy absolutes\n", noisy, noisy_k
    print ""
    if (check && (bad > 0 || lone > 0)) exit 1
}' </dev/null

if [ "$WANT_ASM" -eq 1 ]; then
    MACH_ASM=$(CDPATH= cd -- "$(dirname -- "$MACH_BIN")/../asm/mach-bench/bench" && pwd)
    echo "  assembly:"
    echo "    C     $OUT/c/kernels-<variant>.s"
    echo "    mach  $MACH_ASM/kernels.masc"
    echo ""
fi
