// json_parse: a JSON document of about 256 KB parsed into a tree of values,
// walked for a summary, and dropped. strings are unescaped into their own
// allocations, arrays and objects grow by append. hand-written, since
// encoding/json's generic decode loses the document order the summary hashes
package work

import (
	"errors"
	"strconv"
	"unicode/utf8"
)

const jsonFill = 256 * 1024

var jsonText []byte

func putString(b []byte, s *uint64) []byte {
	const hex = "0123456789abcdef"
	putHex := func(b []byte, v uint64) []byte {
		for i := 3; i >= 0; i-- {
			b = append(b, hex[(v>>(4*i))&15])
		}
		return b
	}
	b = append(b, '"')
	l := 3 + int(next(s)%14)
	for range l {
		r := next(s) % 48
		switch {
		case r < 26:
			b = append(b, byte('a'+r))
		case r < 32:
			b = append(b, ' ')
		case r == 32:
			b = append(b, `\"`...)
		case r == 33:
			b = append(b, `\\`...)
		case r == 34:
			b = append(b, `\n`...)
		case r == 35:
			b = append(b, `\t`...)
		case r == 36:
			b = append(b, `\u`...)
			b = putHex(b, 0xC0+next(s)%64)
		case r == 37:
			b = append(b, `\u`...)
			b = putHex(b, 0x2000+next(s)%4096)
		default:
			b = append(b, byte('A'+(r-38)))
		}
	}
	return append(b, '"')
}

func jsonParseInit() {
	s := uint64(0x4A534F4E5041)
	b := make([]byte, 0, 300*1024)
	b = append(b, "[\n"...)
	for id := int64(0); len(b) < jsonFill; id++ {
		if id > 0 {
			b = append(b, ",\n"...)
		}
		b = append(b, `  {"id": `...)
		b = strconv.AppendInt(b, id, 10)
		b = append(b, `, "name": `...)
		b = putString(b, &s)
		b = append(b, `, "active": `...)
		if next(&s)&1 != 0 {
			b = append(b, "true"...)
		} else {
			b = append(b, "false"...)
		}
		b = append(b, `, "score": `...)
		b = strconv.AppendInt(b, int64(next(&s)%1000001)-500000, 10)
		b = append(b, `, "tags": [`...)
		tags := int(next(&s) % 5)
		for i := range tags {
			if i > 0 {
				b = append(b, ", "...)
			}
			b = putString(b, &s)
		}
		b = append(b, `], "pos": {"x": `...)
		b = strconv.AppendInt(b, int64(next(&s)%2001)-1000, 10)
		b = append(b, `, "y": `...)
		b = strconv.AppendInt(b, int64(next(&s)%2001)-1000, 10)
		b = append(b, `, "z": `...)
		b = strconv.AppendInt(b, int64(next(&s)%2001)-1000, 10)
		b = append(b, `}, "parent": `...)
		if next(&s)%3 == 0 {
			b = append(b, "null"...)
		} else {
			b = strconv.AppendInt(b, int64(next(&s)%uint64(id+1)), 10)
		}
		b = append(b, `, "history": [`...)
		history := int(next(&s) % 9)
		for i := range history {
			if i > 0 {
				b = append(b, ',')
			}
			b = strconv.AppendInt(b, int64(next(&s)%100000), 10)
		}
		b = append(b, "]}"...)
	}
	jsonText = append(b, "\n]\n"...)
}

type jkind uint8

const (
	jNull jkind = iota
	jBool
	jNumber
	jString
	jArray
	jObject
)

type jvalue struct {
	kind    jkind
	boolean bool
	number  int64
	str     []byte
	items   []jvalue
	members []jmember
}

type jmember struct {
	key   []byte
	value jvalue
}

var errSyntax = errors.New("json: syntax error")

type parser struct {
	text []byte
	p    int
}

func (ps *parser) skipWS() {
	for ps.p < len(ps.text) {
		switch ps.text[ps.p] {
		case ' ', '\n', '\r', '\t':
			ps.p++
		default:
			return
		}
	}
}

func hexDigit(c byte) int {
	switch {
	case c >= '0' && c <= '9':
		return int(c - '0')
	case c >= 'a' && c <= 'f':
		return int(c-'a') + 10
	case c >= 'A' && c <= 'F':
		return int(c-'A') + 10
	}
	return -1
}

// a string's escapes never decode longer than they are written, so the raw
// span bounds the allocation
func (ps *parser) parseString() ([]byte, error) {
	ps.p++
	start := ps.p
	for ps.p < len(ps.text) && ps.text[ps.p] != '"' {
		if ps.text[ps.p] == '\\' {
			ps.p++
		}
		ps.p++
	}
	if ps.p >= len(ps.text) {
		return nil, errSyntax
	}
	raw := ps.text[start:ps.p]
	buf := make([]byte, 0, len(raw))
	for q := 0; q < len(raw); q++ {
		c := raw[q]
		if c != '\\' {
			buf = append(buf, c)
			continue
		}
		q++
		switch raw[q] {
		case '"':
			buf = append(buf, '"')
		case '\\':
			buf = append(buf, '\\')
		case '/':
			buf = append(buf, '/')
		case 'b':
			buf = append(buf, '\b')
		case 'f':
			buf = append(buf, '\f')
		case 'n':
			buf = append(buf, '\n')
		case 'r':
			buf = append(buf, '\r')
		case 't':
			buf = append(buf, '\t')
		case 'u':
			if len(raw)-q < 5 {
				return nil, errSyntax
			}
			var cp rune
			for k := 1; k <= 4; k++ {
				d := hexDigit(raw[q+k])
				if d < 0 {
					return nil, errSyntax
				}
				cp = cp*16 + rune(d)
			}
			q += 4
			buf = utf8.AppendRune(buf, cp)
		default:
			return nil, errSyntax
		}
	}
	ps.p++
	return buf, nil
}

func (ps *parser) parseNumber() (int64, error) {
	neg := false
	if ps.text[ps.p] == '-' {
		neg = true
		ps.p++
	}
	if ps.p >= len(ps.text) || ps.text[ps.p] < '0' || ps.text[ps.p] > '9' {
		return 0, errSyntax
	}
	var v int64
	for ps.p < len(ps.text) && ps.text[ps.p] >= '0' && ps.text[ps.p] <= '9' {
		v = v*10 + int64(ps.text[ps.p]-'0')
		ps.p++
	}
	if neg {
		v = -v
	}
	return v, nil
}

func (ps *parser) literal(word string) error {
	if len(ps.text)-ps.p < len(word) || string(ps.text[ps.p:ps.p+len(word)]) != word {
		return errSyntax
	}
	ps.p += len(word)
	return nil
}

func (ps *parser) parseArray() (jvalue, error) {
	ps.p++
	out := jvalue{kind: jArray}
	ps.skipWS()
	if ps.p < len(ps.text) && ps.text[ps.p] == ']' {
		ps.p++
		return out, nil
	}
	for {
		v, err := ps.parseValue()
		if err != nil {
			return jvalue{}, err
		}
		out.items = append(out.items, v)
		ps.skipWS()
		if ps.p < len(ps.text) && ps.text[ps.p] == ',' {
			ps.p++
			continue
		}
		if ps.p < len(ps.text) && ps.text[ps.p] == ']' {
			ps.p++
			return out, nil
		}
		return jvalue{}, errSyntax
	}
}

func (ps *parser) parseObject() (jvalue, error) {
	ps.p++
	out := jvalue{kind: jObject}
	ps.skipWS()
	if ps.p < len(ps.text) && ps.text[ps.p] == '}' {
		ps.p++
		return out, nil
	}
	for {
		if ps.p >= len(ps.text) || ps.text[ps.p] != '"' {
			return jvalue{}, errSyntax
		}
		key, err := ps.parseString()
		if err != nil {
			return jvalue{}, err
		}
		ps.skipWS()
		if ps.p >= len(ps.text) || ps.text[ps.p] != ':' {
			return jvalue{}, errSyntax
		}
		ps.p++
		v, err := ps.parseValue()
		if err != nil {
			return jvalue{}, err
		}
		out.members = append(out.members, jmember{key, v})
		ps.skipWS()
		if ps.p < len(ps.text) && ps.text[ps.p] == ',' {
			ps.p++
			ps.skipWS()
			continue
		}
		if ps.p < len(ps.text) && ps.text[ps.p] == '}' {
			ps.p++
			return out, nil
		}
		return jvalue{}, errSyntax
	}
}

func (ps *parser) parseValue() (jvalue, error) {
	ps.skipWS()
	if ps.p >= len(ps.text) {
		return jvalue{}, errSyntax
	}
	switch c := ps.text[ps.p]; {
	case c == '{':
		return ps.parseObject()
	case c == '[':
		return ps.parseArray()
	case c == '"':
		s, err := ps.parseString()
		return jvalue{kind: jString, str: s}, err
	case c == 't':
		return jvalue{kind: jBool, boolean: true}, ps.literal("true")
	case c == 'f':
		return jvalue{kind: jBool}, ps.literal("false")
	case c == 'n':
		return jvalue{}, ps.literal("null")
	case c == '-' || (c >= '0' && c <= '9'):
		n, err := ps.parseNumber()
		return jvalue{kind: jNumber, number: n}, err
	}
	return jvalue{}, errSyntax
}

type summary struct {
	nodes, numbers, strings, strBytes, keyBytes, trues, depth int64
	hash                                                      uint64
}

func (st *summary) walk(v *jvalue, depth int64) {
	st.nodes++
	st.depth = max(st.depth, depth)
	switch v.kind {
	case jBool:
		if v.boolean {
			st.trues++
		}
	case jNumber:
		st.numbers += v.number
	case jString:
		st.strings++
		st.strBytes += int64(len(v.str))
		st.hash = fnv1a(st.hash, v.str)
	case jArray:
		for i := range v.items {
			st.walk(&v.items[i], depth+1)
		}
	case jObject:
		for i := range v.members {
			m := &v.members[i]
			st.keyBytes += int64(len(m.key))
			st.hash = fnv1a(st.hash, m.key)
			st.walk(&m.value, depth+1)
		}
	}
}

func JSONParse() float64 {
	ps := parser{text: jsonText}
	root, err := ps.parseValue()
	if err != nil {
		return -1
	}
	st := summary{hash: fnvBasis}
	st.walk(&root, 0)
	total := st.nodes + st.strings*3 + st.strBytes*5 + st.keyBytes*7 + st.trues*11 + st.depth*13 +
		st.numbers + int64(st.hash%1000003)
	return float64(total)
}
