// the codegen kernels, each the same statements as lang/c/kernels.c. this
// package builds with -gcflags=-B, so its index expressions carry no bounds
// checks
package codegen

func F32Saxpy() float64 {
	const alpha float32 = 1.0009765625
	for i := 0; i < nSmall; i++ {
		f32Out[i] = alpha*f32A[i] + f32B[i]
	}
	return float64(f32Out[0]) + float64(f32Out[nSmall/2]) + float64(f32Out[nSmall-1])
}

func F64Dot() float64 {
	acc := 0.0
	for i := 0; i < nSmall; i++ {
		acc += f64A[i] * f64B[i]
	}
	return acc
}

func I32Madd() float64 {
	var acc int64
	for i := 0; i < nSmall; i++ {
		acc += int64(i32A[i]) * int64(i32B[i])
	}
	return float64(acc)
}

func U8Count() float64 {
	var n int64
	for i := 0; i < nBytes; i++ {
		if u8A[i] > 127 {
			n++
		}
	}
	return float64(n)
}

func U64Fnv1a() float64 {
	h := uint64(0xCBF29CE484222325)
	for i := 0; i < nBytes; i++ {
		h ^= uint64(u8A[i])
		h *= 0x100000001B3
	}
	return float64(h % 1000000007)
}

func I32FilterSum() float64 {
	var acc int64
	for i := 0; i < nSmall; i++ {
		if i32A[i] > i32B[i] {
			acc += int64(i32A[i])
		}
	}
	return float64(acc)
}

func I64PrefixSum() float64 {
	var run int64
	for i := 0; i < nSmall; i++ {
		run += int64(i32A[i])
		i64Out[i] = run
	}
	return float64(i64Out[nSmall-1])
}

func F32Matmul() float64 {
	for i := 0; i < matN*matN; i++ {
		matOut[i] = 0
	}
	for i := 0; i < matN; i++ {
		for k := 0; k < matN; k++ {
			aik := matA[i*matN+k]
			for j := 0; j < matN; j++ {
				matOut[i*matN+j] += aik * matB[k*matN+j]
			}
		}
	}
	return float64(matOut[0]) + float64(matOut[matN*matN-1])
}

func F32Stencil() float64 {
	for i := 1; i < nSmall-1; i++ {
		f32Out[i] = (f32A[i-1] + f32A[i]) + f32A[i+1]
	}
	return float64(f32Out[1]) + float64(f32Out[nSmall/2]) + float64(f32Out[nSmall-2])
}

func U8ToF32() float64 {
	for i := 0; i < nSmall; i++ {
		f32Out[i] = float32(u8A[i]) * (1.0 / 256.0)
	}
	return float64(f32Out[0]) + float64(f32Out[nSmall/2]) + float64(f32Out[nSmall-1])
}

func U8Sum() float64 {
	var acc int64
	for i := 0; i < nBytes; i++ {
		acc += int64(u8A[i])
	}
	return float64(acc)
}

func BulkCopy() float64 {
	for i := 0; i < nBytes; i++ {
		u8Out[i] = u8A[i]
	}
	return float64(u8Out[0]) + float64(u8Out[nBytes/2]) + float64(u8Out[nBytes-1])
}

func CopyShort() float64 {
	var total int64
	for r := 0; r < nBytes/64; r++ {
		n := 8 + int(u8A[r]&31)
		src := u8A[r*64:]
		dst := u8Out[r*64:]
		for j := 0; j < n; j++ {
			dst[j] = src[j]
		}
		total += int64(n)
	}
	return float64(total) + float64(u8Out[nBytes-64])
}

func b2u(b bool) uint64 {
	if b {
		return 1
	}
	return 0
}

func LimbAdd() float64 {
	var carry, fold uint64
	for i := 0; i < nLimb; i++ {
		s := limbA[i] + limbB[i]
		c1 := b2u(s < limbA[i])
		t := s + carry
		c2 := b2u(t < s)
		limbOut[i] = t
		fold ^= t
		carry = c1 | c2
	}
	return float64(fold%1000000007) + float64(carry)
}

func HashMix() float64 {
	h := uint64(0x9E3779B97F4A7C15)
	for i := 0; i < nLimb; i++ {
		k := limbA[i] * 0x87C37B91114253D5
		k = (k << 31) | (k >> 33)
		k = k * 0x4CF5AD432745937F
		h = h ^ k
		h = (h << 27) | (h >> 37)
		h = h*5 + 0x52DCE729
	}
	return float64(h % 1000000007)
}

func stepAdd(v int32) int32 { return v + 1 }
func stepMul(v int32) int32 { return v * 2 }

// a package-level slice the compiler cannot prove constant, so the call stays indirect
var steps = []func(int32) int32{stepAdd, stepMul}

func CallIndirect() float64 {
	var acc int64
	for i := 0; i < nSmall; i++ {
		acc += int64(steps[i32A[i]&1](i32A[i] & 0xFF))
	}
	return float64(acc)
}

func SortBlocks() float64 {
	for i := 0; i < nSort; i++ {
		sortbuf[i] = i32A[i]
	}
	for b := 0; b < nSort; b += sortBlock {
		for i := b + 1; i < b+sortBlock; i++ {
			v := sortbuf[i]
			j := i - 1
			for j >= b && sortbuf[j] > v {
				sortbuf[j+1] = sortbuf[j]
				j--
			}
			sortbuf[j+1] = v
		}
	}
	var acc int64
	for i := 0; i < nSort; i++ {
		acc += int64(i+1) * int64(sortbuf[i])
	}
	return float64(acc)
}

func StrSearch() float64 {
	found := int64(-1)
	for i := 0; i+needleLen <= nBytes; i++ {
		k := 0
		for k < needleLen && u8A[i+k] == needle[k] {
			k++
		}
		if k == needleLen {
			found = int64(i)
			break
		}
	}
	return float64(found)
}

func Binsearch() float64 {
	var acc int64
	for q := 0; q < nQuery; q++ {
		key := (i32A[q]*17 + int32(q)*3) % (2 * nSmall)
		lo, hi, res := 0, nSmall-1, -1
		for lo <= hi {
			mid := (lo + hi) / 2
			if sortedA[mid] == key {
				res = mid
				break
			}
			if sortedA[mid] < key {
				lo = mid + 1
			} else {
				hi = mid - 1
			}
		}
		acc += int64(res)
	}
	return float64(acc)
}

//go:noinline
func stepScale(v, k int32) int32 {
	return v*k + 1
}

func CallDirect() float64 {
	var acc int64
	for i := 0; i < nSmall; i++ {
		acc += int64(stepScale(i32A[i], i32B[i]))
	}
	return float64(acc)
}

type box struct {
	a, b, c, d, e int64
}

//go:noinline
func boxMake(v int32) box {
	return box{int64(v), int64(v) * 2, int64(v + 3), int64(v ^ 5), 1}
}

//go:noinline
func boxStep(x box) box {
	y := x
	y.a = x.a + x.e
	y.e = x.e + x.b
	return y
}

func RecReturn() float64 {
	var acc int64
	for i := 0; i < nSmall; i++ {
		b0 := boxMake(i32A[i])
		b1 := boxStep(b0)
		b2 := boxStep(b1)
		acc += b2.a + b2.e
	}
	return float64(acc)
}

func RecUpdate() float64 {
	const dt float32 = 0.00390625
	for i := 0; i < nPart; i++ {
		bodies[i].nx = bodies[i].x + bodies[i].vx*dt
		bodies[i].ny = bodies[i].y + bodies[i].vy*dt
		bodies[i].nz = bodies[i].z + bodies[i].vz*dt
	}
	return float64(bodies[0].nx) + float64(bodies[nPart/2].ny) + float64(bodies[nPart-1].nz)
}

// an if/else chain as on the other sides, not a switch
func OpDispatch() float64 {
	var acc int64
	reg := int64(1)
	for i := 0; i < nBytes; i++ {
		op := u8A[i] & 15
		if op == 0 {
			reg = (reg + 3) & 0xFFFFF
		} else if op == 1 {
			reg = reg ^ 0x5A
		} else if op == 2 {
			reg = (reg >> 1) + 1
		} else if op == 3 {
			acc = acc + (reg & 0xFF)
		} else if op == 4 {
			reg = (reg * 3) & 0xFFFFF
		} else if op == 5 {
			reg = reg | 0x11
		} else if op == 6 {
			reg = reg & 0xFFF
		} else if op == 7 {
			acc = acc + (reg >> 12)
		} else if op == 8 {
			reg = (reg + acc) & 0xFFFFF
		} else if op == 9 {
			acc = acc + 1
		} else if op == 10 {
			reg = (reg << 2) & 0xFFFFF
		} else if op == 11 {
			acc = acc + (reg & 0x0F)
		} else if op == 12 {
			reg = reg ^ (reg >> 3)
		} else if op == 13 {
			reg = (reg + 0x1234) & 0xFFFFF
		} else if op == 14 {
			acc = acc + ((reg >> 4) & 0x3F)
		} else {
			reg = (reg*5 + 1) & 0xFFFFF
		}
	}
	return float64(acc)
}

func ParseInts() float64 {
	var sum, count int64
	i := 0
	for i < nText {
		for i < nText && text[i] == 32 {
			i++
		}
		if i >= nText {
			break
		}
		var v int64
		for i < nText && text[i] >= 48 && text[i] <= 57 {
			v = v*10 + int64(text[i]-48)
			i++
		}
		sum += v
		count++
	}
	return float64(sum + count)
}

func treeWalk(n int32) int64 {
	if n < 0 {
		return 0
	}
	return int64(nodes[n].val) + treeWalk(nodes[n].left) + treeWalk(nodes[n].right)
}

func TreeSum() float64 {
	return float64(treeWalk(treeRoot))
}
