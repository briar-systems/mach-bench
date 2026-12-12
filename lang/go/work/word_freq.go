// word_freq: 60000 words split, lowercased and counted in a map, then sorted
// by count and word, and the top of the list read
package work

import (
	"slices"
	"strings"
)

const (
	wfVocab   = 4096
	wfWords   = 60000
	wfTop     = 64
	wfMaxWord = 32
)

var wfText []byte

func wordFreqInit() {
	s := uint64(0x574F524446)
	vocab := make([][]byte, wfVocab)
	for v := range vocab {
		l := 2 + int(next(&s)%8)
		for range l {
			vocab[v] = append(vocab[v], byte('a'+next(&s)%26))
		}
	}
	wfText = wfText[:0]
	for range wfWords {
		r := next(&s)
		idx := ((r & 4095) * ((r >> 20) & 4095)) >> 12
		cp := next(&s) % 8
		punct := next(&s) % 12
		sep := next(&s) % 10
		for k, c := range vocab[idx] {
			if k == 0 && cp == 0 {
				c = c - 'a' + 'A'
			}
			wfText = append(wfText, c)
		}
		if punct == 0 {
			wfText = append(wfText, ',')
		}
		if punct == 1 {
			wfText = append(wfText, '.')
		}
		if sep == 0 {
			wfText = append(wfText, '\n')
		} else {
			wfText = append(wfText, ' ')
		}
	}
}

func isLetter(c byte) bool { return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') }

type wordCount struct {
	word  string
	count int64
}

func WordFreq() float64 {
	counts := make(map[string]int64)
	var word [wfMaxWord]byte
	i := 0
	for i < len(wfText) {
		for i < len(wfText) && !isLetter(wfText[i]) {
			i++
		}
		n := 0
		for i < len(wfText) && isLetter(wfText[i]) {
			c := wfText[i]
			i++
			if c <= 'Z' {
				c = c - 'A' + 'a'
			}
			if n+1 < wfMaxWord {
				word[n] = c
				n++
			}
		}
		if n == 0 {
			break
		}
		// the map lookup with a converted key does not allocate; only a new word is copied
		counts[string(word[:n])]++
	}

	list := make([]wordCount, 0, len(counts))
	for w, c := range counts {
		list = append(list, wordCount{w, c})
	}
	slices.SortFunc(list, func(x, y wordCount) int {
		if x.count != y.count {
			if x.count > y.count {
				return -1
			}
			return 1
		}
		return strings.Compare(x.word, y.word)
	})

	total := int64(len(list))
	h := fnvBasis
	for k := 0; k < wfTop && k < len(list); k++ {
		total += list[k].count * int64(k+1)
		h = fnv1a(h, []byte(list[k].word))
	}
	return float64(total + int64(h%1000003))
}
