// lz_compress: LZ77 in the style of LZ4's fast mode over 256 KB of text, then
// the matching decompressor, the round trip checked byte for byte
package work

import "bytes"

const (
	lzLen      = 256 * 1024
	lzHashBits = 14
	lzMinMatch = 4
	lzMaxMatch = lzMinMatch + 127
	lzMaxRun   = 128
	lzWindow   = 65535
)

var lzInput []byte

func lzCompressInit() {
	s := uint64(0x4C5A3737)
	var vocab [512][]byte
	for v := range vocab {
		l := 1 + int(next(&s)%9)
		for range l {
			vocab[v] = append(vocab[v], byte('a'+next(&s)%26))
		}
	}
	lzInput = make([]byte, 0, lzLen)
	for len(lzInput) < lzLen {
		r := next(&s)
		v := ((r & 511) * ((r >> 16) & 511)) >> 9
		for _, c := range vocab[v] {
			if len(lzInput) == lzLen {
				break
			}
			lzInput = append(lzInput, c)
		}
		if len(lzInput) < lzLen {
			if (r>>40)%16 == 0 {
				lzInput = append(lzInput, '\n')
			} else {
				lzInput = append(lzInput, ' ')
			}
		}
	}
}

// literal runs are a token of length - 1 below 0x80 and the bytes; a match is
// 0x80 | (length - 4) and a little-endian 16-bit distance back
func emitLiterals(in []byte, from, to int, out []byte) []byte {
	for from < to {
		run := min(to-from, lzMaxRun)
		out = append(out, byte(run-1))
		out = append(out, in[from:from+run]...)
		from += run
	}
	return out
}

func compress(in []byte, out []byte) []byte {
	var head [1 << lzHashBits]uint32
	n := len(in)
	ip, lit := 0, 0
	for ip+lzMinMatch <= n {
		seq := uint32(in[ip]) | uint32(in[ip+1])<<8 | uint32(in[ip+2])<<16 | uint32(in[ip+3])<<24
		h := (seq * 2654435761) >> (32 - lzHashBits)
		cand := int(head[h])
		head[h] = uint32(ip) + 1
		if cand != 0 {
			c := cand - 1
			if ip-c <= lzWindow && bytes.Equal(in[c:c+lzMinMatch], in[ip:ip+lzMinMatch]) {
				l := lzMinMatch
				for ip+l < n && l < lzMaxMatch && in[c+l] == in[ip+l] {
					l++
				}
				out = emitLiterals(in, lit, ip, out)
				dist := ip - c
				out = append(out, byte(0x80|(l-lzMinMatch)), byte(dist&0xFF), byte(dist>>8))
				ip += l
				lit = ip
				continue
			}
		}
		ip++
	}
	return emitLiterals(in, lit, n, out)
}

func decompress(in []byte, out []byte) []byte {
	ip := 0
	for ip < len(in) {
		t := in[ip]
		ip++
		if t < 0x80 {
			run := int(t) + 1
			out = append(out, in[ip:ip+run]...)
			ip += run
		} else {
			l := int(t&0x7F) + lzMinMatch
			dist := int(in[ip]) | int(in[ip+1])<<8
			ip += 2
			for range l {
				out = append(out, out[len(out)-dist])
			}
		}
	}
	return out
}

func LZCompress() float64 {
	packed := compress(lzInput, make([]byte, 0, lzLen+lzLen/lzMaxRun+16))
	unpacked := decompress(packed, make([]byte, 0, lzLen))
	if !bytes.Equal(unpacked, lzInput) {
		return -2
	}
	h := fnv1a(fnvBasis, packed)
	return float64(len(packed)) + float64(h%1000003)
}
