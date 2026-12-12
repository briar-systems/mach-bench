// the workload tier: ordinary go programs over the standard library, each
// with an init that builds its input from its own seed, see doc/kernels.md
package work

const fnvBasis uint64 = 0xCBF29CE484222325

// fnv1a folds bytes into h, the hash each workload folds its output into
func fnv1a(h uint64, data []byte) uint64 {
	for _, b := range data {
		h = (h ^ uint64(b)) * 0x100000001B3
	}
	return h
}

// xorshift64*, the generator every language shares
func next(state *uint64) uint64 {
	x := *state
	x ^= x >> 12
	x ^= x << 25
	x ^= x >> 27
	*state = x
	return x * 0x2545F4914F6CDD1D
}

// Init builds every workload's input
func Init() {
	jsonParseInit()
	regexMatchInit()
	wordFreqInit()
	textFormatInit()
	lzCompressInit()
	hashMapInit()
	sortRecordsInit()
	bytecodeVMInit()
	matrixLUInit()
}
