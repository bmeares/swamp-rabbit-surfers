extends RefCounted
## When each letter of a spoken sentence appears. People breathe at a comma and at the end of a sentence.
const A_SECOND := 46.0
const LONGEST := 3.4         # s: a long briefing goes faster

static func times(words: String) -> PackedFloat32Array:
	var due := PackedFloat32Array()
	due.resize(words.length())
	var step := minf(1.0 / A_SECOND, LONGEST / maxf(1.0, words.length()))
	var at := 0.05
	for i in words.length():
		due[i] = at
		at += step
		if i + 1 < words.length() and words[i + 1] == " ": at += step * {".": 8.0, "!": 8.0, "?": 8.0, ",": 3.0}.get(words[i], 0.0)
	return due
