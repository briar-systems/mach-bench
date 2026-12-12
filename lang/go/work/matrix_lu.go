// matrix_lu: 96x96 f64 matrices. a product of two inputs made symmetric and
// diagonally dominant, factored by LU with partial pivoting, and solved
// against a right-hand side. every matrix is allocated for the call
package work

import "math"

const luN = 96

var (
	luA   [luN * luN]float64
	luB   [luN * luN]float64
	luRHS [luN]float64
)

func matrixLUInit() {
	s := uint64(0x4C554D4154)
	for i := range luN * luN {
		luA[i] = float64(next(&s)%2001)/1000.0 - 1.0
		luB[i] = float64(next(&s)%2001)/1000.0 - 1.0
	}
	for i := range luN {
		luRHS[i] = float64(next(&s)%1001) / 100.0
	}
}

func MatrixLU() float64 {
	n := luN
	m := make([]float64, n*n)
	s := make([]float64, n*n)
	x := make([]float64, n)
	perm := make([]int, n)

	for i := range n {
		for k := range n {
			aik := luA[i*n+k]
			for j := range n {
				m[i*n+j] += aik * luB[k*n+j]
			}
		}
	}
	for i := range n {
		for j := range n {
			s[i*n+j] = m[i*n+j] + m[j*n+i]
		}
		s[i*n+i] += 4.0 * float64(n)
	}

	for i := range perm {
		perm[i] = i
	}
	for k := range n {
		p := k
		big := math.Abs(s[k*n+k])
		for i := k + 1; i < n; i++ {
			if v := math.Abs(s[i*n+k]); v > big {
				big = v
				p = i
			}
		}
		if p != k {
			for j := range n {
				s[k*n+j], s[p*n+j] = s[p*n+j], s[k*n+j]
			}
			perm[k], perm[p] = perm[p], perm[k]
		}
		for i := k + 1; i < n; i++ {
			f := s[i*n+k] / s[k*n+k]
			s[i*n+k] = f
			for j := k + 1; j < n; j++ {
				s[i*n+j] -= f * s[k*n+j]
			}
		}
	}

	for i := range n {
		v := luRHS[perm[i]]
		for j := range i {
			v -= s[i*n+j] * x[j]
		}
		x[i] = v
	}
	for i := n - 1; i >= 0; i-- {
		v := x[i]
		for j := i + 1; j < n; j++ {
			v -= s[i*n+j] * x[j]
		}
		x[i] = v / s[i*n+i]
	}

	sum := 0.0
	for i := range n {
		sum += x[i] * float64(i+1)
	}
	return sum
}
