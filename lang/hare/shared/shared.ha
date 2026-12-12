// what the codegen kernels and the workloads share: the generator every
// language implements, and the hash the workloads fold their output into

// xorshift64*, the shared generator
export fn rand(state: *u64) u64 = {
	let x = *state;
	x ^= x >> 12;
	x ^= x << 25;
	x ^= x >> 27;
	*state = x;
	return x * 0x2545F4914F6CDD1D;
};

// the 64-bit FNV-1a offset basis
export def FNV_BASIS: u64 = 0xCBF29CE484222325;

// FNV-1a over bytes
export fn fnv1a(h: u64, data: []u8) u64 = {
	for (let b .. data) {
		h = (h ^ b) * 0x100000001B3;
	};
	return h;
};
