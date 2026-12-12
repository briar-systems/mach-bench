// regex_match: Kernighan and Pike's matcher (c . ^ $ *), ten patterns over
// 4000 lines, counting the lines each pattern matches
package work

const rxLines = 4000

var rxText []string

var rxPatterns = []string{"the", "^qu", "ing$", "re.*st", "a.*e.*o", "x.*z", "ma*n", "^st.*er$", "o.o", "q.i"}

var rxSyllables = []string{
	"the", "qu", "ing", "a", "e", "an", "re", "st", "o", "ma",
	"n", "is", "x", "z", "er", "in", "on", "i", "mo", "aan",
}

func regexMatchInit() {
	s := uint64(0x5245474558)
	rxText = make([]string, rxLines)
	for l := range rxLines {
		var line []byte
		words := 4 + int(next(&s)%9)
		for w := range words {
			if w > 0 {
				line = append(line, ' ')
			}
			syllables := 1 + int(next(&s)%3)
			for range syllables {
				line = append(line, rxSyllables[next(&s)%uint64(len(rxSyllables))]...)
			}
		}
		rxText[l] = string(line)
	}
}

func matchStar(c byte, re, text string) bool {
	for {
		if matchHere(re, text) {
			return true
		}
		if len(text) == 0 || (text[0] != c && c != '.') {
			return false
		}
		text = text[1:]
	}
}

func matchHere(re, text string) bool {
	if len(re) == 0 {
		return true
	}
	if len(re) > 1 && re[1] == '*' {
		return matchStar(re[0], re[2:], text)
	}
	if re[0] == '$' && len(re) == 1 {
		return len(text) == 0
	}
	if len(text) > 0 && (re[0] == '.' || re[0] == text[0]) {
		return matchHere(re[1:], text[1:])
	}
	return false
}

func match(re, text string) bool {
	if len(re) > 0 && re[0] == '^' {
		return matchHere(re[1:], text)
	}
	for {
		if matchHere(re, text) {
			return true
		}
		if len(text) == 0 {
			return false
		}
		text = text[1:]
	}
}

func RegexMatch() float64 {
	var total int64
	for p, re := range rxPatterns {
		var count int64
		for _, line := range rxText {
			if match(re, line) {
				count++
			}
		}
		total += count * int64(p+1)
	}
	return float64(total)
}
