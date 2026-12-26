class_name MultiplayerPrank
extends RefCounted
## Нормализация ников (RU/EN/mixed/leetspeak) и проверка списка для мультиплеерного сюрприза.

const TARGET_SUBSTRINGS: Array[String] = [
	"etoki",
	"itoki",
	"dora",
	"pomidor",
	"dasha",
	"dashk",
	"dashul",
	"dashenk",
	"daria",
	"darya",
	"shapoval",
]

const CYR_UPPER_TO_LOWER: Dictionary = {
	"А": "а", "Б": "б", "В": "в", "Г": "г", "Д": "д", "Е": "е", "Ё": "е",
	"Ж": "ж", "З": "з", "И": "и", "Й": "й", "К": "к", "Л": "л", "М": "м",
	"Н": "н", "О": "о", "П": "п", "Р": "р", "С": "с", "Т": "т", "У": "у",
	"Ф": "ф", "Х": "х", "Ц": "ц", "Ч": "ч", "Ш": "ш", "Щ": "щ", "Ъ": "",
	"Ы": "ы", "Ь": "", "Э": "э", "Ю": "ю", "Я": "я", "ё": "е", "ъ": "", "ь": "",
}

const CYR_TO_PHONETIC: Dictionary = {
	"а": "a", "б": "b", "в": "v", "г": "g", "д": "d", "е": "e", "ж": "zh",
	"з": "z", "и": "i", "й": "i", "к": "k", "л": "l", "м": "m", "н": "n",
	"о": "o", "п": "p", "р": "r", "с": "s", "т": "t", "у": "u", "ф": "f",
	"х": "h", "ц": "ts", "ч": "ch", "ш": "sh", "щ": "sh", "ы": "y", "э": "e",
	"ю": "yu", "я": "ya",
}

const LAT_TO_CYR_HOMOGLYPH: Dictionary = {
	"a": "а", "b": "в", "c": "с", "e": "е", "h": "н", "k": "к",
	"m": "м", "o": "о", "p": "р", "t": "т", "x": "х", "y": "у",
}

const CYR_TO_LAT_HOMOGLYPH: Dictionary = {
	"а": "a", "в": "b", "с": "c", "е": "e", "н": "h", "к": "k",
	"м": "m", "о": "o", "р": "p", "т": "t", "х": "x", "у": "y",
	"і": "i", "ї": "i", "є": "e",
}

const LEET_MAP: Dictionary = {
	"0": "o", "1": "i", "3": "e", "4": "a", "6": "g", "7": "t",
}


static func _lower_ru_en(raw: String) -> String:
	var s := raw.to_lower()
	var out := ""
	for i: int in range(s.length()):
		var ch := s[i]
		if CYR_UPPER_TO_LOWER.has(ch):
			out += str(CYR_UPPER_TO_LOWER[ch])
		else:
			out += ch
	return out


static func _is_ascii_alnum(ch: String) -> bool:
	var c := ch.unicode_at(0)
	return (c >= 97 and c <= 122) or (c >= 48 and c <= 57)


static func _collapse_and_strip(raw: String) -> String:
	var out := ""
	for i: int in range(raw.length()):
		var ch := raw[i]
		if _is_ascii_alnum(ch):
			out += ch
	return out


static func _apply_leet(raw: String) -> String:
	var out := ""
	for i: int in range(raw.length()):
		var ch := raw[i]
		if LEET_MAP.has(ch):
			out += str(LEET_MAP[ch])
		else:
			out += ch
	return out


static func normalize_views(raw_name: String) -> Array[String]:
	var low := _lower_ru_en(raw_name.strip_edges())
	var phonetic := ""
	var cyr_homo := ""
	var vis_lat := ""

	for i: int in range(low.length()):
		var ch := low[i]
		if ch == " " or ch == "_" or ch == "-" or ch == "." or ch == "!" or ch == "?" or ch == "@":
			continue
		var mapped_leet := str(LEET_MAP.get(ch, ch))

		# View 1: прямая фонетическая транслитерация кириллицы в латиницу
		if CYR_TO_PHONETIC.has(ch):
			phonetic += str(CYR_TO_PHONETIC[ch])
		else:
			phonetic += mapped_leet

		# View 2: латинские двойники -> кириллица -> фонетика
		var as_cyr := str(LAT_TO_CYR_HOMOGLYPH.get(ch, ch))
		if CYR_TO_PHONETIC.has(as_cyr):
			cyr_homo += str(CYR_TO_PHONETIC[as_cyr])
		else:
			cyr_homo += mapped_leet

		# View 3: кириллические двойники -> латиница
		if CYR_TO_LAT_HOMOGLYPH.has(ch):
			vis_lat += str(CYR_TO_LAT_HOMOGLYPH[ch])
		elif CYR_TO_PHONETIC.has(ch):
			vis_lat += str(CYR_TO_PHONETIC[ch])
		else:
			vis_lat += mapped_leet

	var v1 := _collapse_and_strip(_apply_leet(phonetic))
	var v2 := _collapse_and_strip(_apply_leet(cyr_homo))
	var v3 := _collapse_and_strip(_apply_leet(vis_lat))

	var views: Array[String] = []
	for v: String in [v1, v2, v3]:
		if v != "" and not views.has(v):
			views.append(v)
	return views


static func normalize_simple_key(raw_name: String) -> String:
	var views := normalize_views(raw_name)
	return views[0] if not views.is_empty() else ""


static func is_target_name(raw_name: String, extra_nicks: Array = []) -> bool:
	var views := normalize_views(raw_name)
	if views.is_empty():
		return false

	for v: String in views:
		for sub: String in TARGET_SUBSTRINGS:
			if v.contains(sub):
				return true

	for extra_v: Variant in extra_nicks:
		var extra_s := str(extra_v).strip_edges()
		if extra_s == "":
			continue
		var extra_views := normalize_views(extra_s)
		for v: String in views:
			for ev: String in extra_views:
				if v == ev or (ev.length() >= 3 and v.contains(ev)):
					return true
	return false
