class_name Names
## Every region has a name, the same for everyone.

const A := ["Ael", "Bram", "Cor", "Dun", "Eld", "Fen", "Gal", "Hal", "Isk", "Kar", "Lor", "Mor", "Nim", "Oth", "Pel", "Rav", "Syl", "Tor", "Ul", "Vey", "Wyr", "Yar"]
const B := ["a", "en", "i", "or", "u", "eth", "il", "an"]
const C := ["dale", "fell", "mere", "wood", "reach", "moor", "crest", "vale", "hollow", "watch", "field", "barrow", "spire", "haven"]

static func region(w: WorldGen, r: Vector2i) -> String:
	if r == Vector2i.ZERO:
		return "Dawnrest"
	var h := w.hash2(r.x, r.y, 991)
	var mid: String = B[(h >> 8) % B.size()] if (h >> 40) & 1 else ""
	return A[h % A.size()] + mid + C[(h >> 20) % C.size()]
