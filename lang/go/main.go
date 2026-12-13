// the go harness: runs every kernel and writes one line per kernel in the
// result protocol of doc/languages.md
package main

import (
	"bufio"
	"os"
	"runtime"
	"strconv"

	"bench/codegen"
	"bench/work"
)

const defaultReps = 7

type kernel struct {
	name  string
	fn    func() float64
	iters int
	tol   float64
	group string
	tier  string
}

// keeps the compiler from discarding kernel results it can prove unused
var sink float64

var kernels = []kernel{
	{"f32_saxpy", codegen.F32Saxpy, 100, 0, "array loops", "codegen"},
	{"f64_dot", codegen.F64Dot, 100, 0, "array loops", "codegen"},
	{"i32_madd", codegen.I32Madd, 100, 0, "array loops", "codegen"},
	{"u8_count", codegen.U8Count, 50, 0, "array loops", "codegen"},
	{"u64_fnv1a", codegen.U64Fnv1a, 10, 0, "array loops", "codegen"},
	{"i32_filter_sum", codegen.I32FilterSum, 100, 0, "array loops", "codegen"},
	{"i64_prefix_sum", codegen.I64PrefixSum, 100, 0, "array loops", "codegen"},
	{"f32_matmul", codegen.F32Matmul, 10, 1e-4, "array loops", "codegen"},
	{"f32_stencil", codegen.F32Stencil, 100, 0, "array loops", "codegen"},
	{"u8_to_f32", codegen.U8ToF32, 100, 0, "array loops", "codegen"},
	{"u8_sum", codegen.U8Sum, 50, 0, "array loops", "codegen"},
	{"bulk_copy", codegen.BulkCopy, 100, 0, "array loops", "codegen"},
	{"copy_short", codegen.CopyShort, 50, 0, "array loops", "codegen"},
	{"limb_add", codegen.LimbAdd, 100, 0, "array loops", "codegen"},
	{"hash_mix", codegen.HashMix, 50, 0, "array loops", "codegen"},

	{"call_indirect", codegen.CallIndirect, 50, 0, "general codegen", "codegen"},
	{"sort_blocks", codegen.SortBlocks, 20, 0, "general codegen", "codegen"},
	{"str_search", codegen.StrSearch, 20, 0, "general codegen", "codegen"},
	{"binsearch", codegen.Binsearch, 20, 0, "general codegen", "codegen"},
	{"call_direct", codegen.CallDirect, 50, 0, "general codegen", "codegen"},
	{"rec_return", codegen.RecReturn, 5, 0, "general codegen", "codegen"},
	{"rec_update", codegen.RecUpdate, 100, 0, "general codegen", "codegen"},
	{"op_dispatch", codegen.OpDispatch, 10, 0, "general codegen", "codegen"},
	{"parse_ints", codegen.ParseInts, 10, 0, "general codegen", "codegen"},
	{"tree_sum", codegen.TreeSum, 20, 0, "general codegen", "codegen"},

	{"json_parse", work.JSONParse, 2, 0, "text", "workload"},
	{"regex_match", work.RegexMatch, 1, 0, "text", "workload"},
	{"word_freq", work.WordFreq, 1, 0, "text", "workload"},
	{"text_format", work.TextFormat, 1, 0, "text", "workload"},
	{"lz_compress", work.LZCompress, 2, 0, "text", "workload"},
	{"hash_map", work.HashMap, 1, 0, "systems", "workload"},
	{"sort_records", work.SortRecords, 1, 0, "systems", "workload"},
	{"binary_trees", work.BinaryTrees, 1, 0, "systems", "workload"},
	{"binary_trees_stack", work.BinaryTreesStack, 1, 0, "systems", "workload"},
	{"bytecode_vm", work.BytecodeVM, 1, 0, "systems", "workload"},
	{"nbody", work.NBody, 2, 1e-9, "numeric", "workload"},
	{"ray_trace", work.RayTrace, 2, 1e-9, "numeric", "workload"},
	{"matrix_lu", work.MatrixLU, 10, 1e-9, "numeric", "workload"},
}

func timeKernel(fn func() float64, iters int) (int64, float64) {
	acc := 0.0
	last := 0.0
	t0 := nowNS()
	for i := 0; i < iters; i++ {
		last = fn()
		acc += last
	}
	elapsed := nowNS() - t0
	sink = acc
	return elapsed, last
}

func main() {
	reps := defaultReps
	if len(os.Args) > 1 {
		if n, err := strconv.Atoi(os.Args[1]); err == nil && n >= 1 {
			reps = n
		}
	}

	codegen.Init()
	work.Init()

	out := bufio.NewWriter(os.Stdout)
	defer out.Flush()
	for _, k := range kernels {
		// one untimed warmup pass to fault in pages and settle the caches
		_, checksum := timeKernel(k.fn, k.iters)
		var best int64
		for r := 0; r < reps; r++ {
			// settle the collector so one rep does not pay for another's garbage
			runtime.GC()
			ns, sum := timeKernel(k.fn, k.iters)
			checksum = sum
			if r == 0 || ns < best {
				best = ns
			}
		}
		line := k.name + "\t" + strconv.FormatInt(best, 10) + "\t" + strconv.Itoa(k.iters) + "\t" +
			strconv.FormatFloat(checksum, 'g', -1, 64) + "\t" + strconv.FormatFloat(k.tol, 'g', -1, 64) + "\t" +
			k.group + "\t" + k.tier + "\n"
		out.WriteString(line)
	}
}
