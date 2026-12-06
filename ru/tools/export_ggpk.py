"""Выгружает официальные русские тексты из клиента Path of Exile в Lua-данные перевода.

Результат:
  src/Russian/Data/StatDescriptions.lua - английские шаблоны описаний статов и их
      русские варианты (с условиями выбора формы по значению);
  src/Russian/Data/Names.lua            - словарь "английская строка -> русская"
      из локализованных игровых таблиц (скиллы, предметы, пассивки, строки клиента).

Нужен bun_extract_file.exe в src/Export/ggpk (см. src/Export/ggpk/README.md).
Запуск: python ru/tools/export_ggpk.py [путь к клиенту PoE]
"""

import re
import struct
import subprocess
import sys
from collections import Counter, defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GGPK_DIR = ROOT / "src" / "Export" / "ggpk"
SPEC = ROOT / "src" / "Export" / "spec.lua"
OUT_DIR = ROOT / "src" / "Russian" / "Data"
DEFAULT_CLIENT = r"D:\SteamLibrary\steamapps\common\Path of Exile"

# ---------------------------------------------------------------- извлечение файлов


def bun(*args, stdin=None):
	return subprocess.run([str(GGPK_DIR / "bun_extract_file.exe"), *args], cwd=GGPK_DIR,
		input=stdin, capture_output=True, text=True, check=True).stdout


def extract(client):
	files = bun("list-files", client).splitlines()
	ruTables = sorted({Path(f).stem for f in files if re.fullmatch(r"data/russian/[a-z0-9_]+\.datc64", f)})
	statFiles = [f for f in files if re.fullmatch(r"metadata/statdescriptions/[a-z0-9_]+\.(?:csd|txt)", f)
		and Path(f).stem != "skillpopup_stat_filters"]
	if not any(Path(f).stem == "stat_descriptions" for f in statFiles):
		raise ValueError("В клиенте не найден основной файл описаний свойств")
	wanted = statFiles.copy()
	wanted += [f"data/{t}.datc64" for t in ruTables] + [f"data/russian/{t}.datc64" for t in ruTables]
	print(f"Извлечение {len(wanted)} файлов...")
	bun("extract-files", client, ".", stdin="\n".join(wanted))
	return ruTables, [Path(f).name for f in statFiles]

# ---------------------------------------------------------------- dat64


TYPE_SIZE = {"Bool": 1, "Int": 4, "UInt": 4, "UInt16": 2, "Float": 4, "Enum": 4,
	"Interval": 8, "String": 8, "ShortKey": 8, "Key": 16}


def parse_spec():
	"""spec.lua -> {таблица: [(имя, тип, список)]}."""
	spec, cur, col = {}, None, None
	for line in SPEC.read_text(encoding="utf-8").splitlines():
		m = re.match(r"^\t(\w+)=\{", line)
		if m:
			cur = spec.setdefault(m.group(1), [])
			continue
		if cur is None:
			continue
		if re.match(r"^\t\t\[\d+\]=\{", line):
			col = {}
			cur.append(col)
		elif m := re.match(r'^\t\t\t(\w+)=(?:"(.*)"|(\w+)),?$', line):
			col[m.group(1)] = m.group(2) if m.group(2) is not None else m.group(3)
	return {t: [(c.get("name", ""), c["type"], c.get("list") == "true") for c in cols] for t, cols in spec.items()}


INT_FORMAT = {"Bool": "<B", "Int": "<i", "UInt": "<I", "UInt16": "<H", "Enum": "<i"}


def read_dat(path, cols, ints=()):
	"""Возвращает {имя столбца: [значения]} для строковых столбцов (в т.ч. списков строк)
	и числовых столбцов с именами из ints."""
	raw = path.read_bytes()
	rows = struct.unpack_from("<I", raw)[0]
	dataOff = raw.find(b"\xBB" * 8, 4)
	if rows == 0 or dataOff < 0:
		return None
	rowSize = (dataOff - 4) // rows
	specSize = sum(16 if lst else TYPE_SIZE[t] for _, t, lst in cols)
	if specSize > rowSize:
		return None

	def string_at(off):
		# UTF-16LE с терминатором из четырёх нулевых байт
		start = end = dataOff + off
		while end < len(raw) and raw[end:end + 4] != b"\0\0\0\0":
			end += 2
		return raw[start:end].decode("utf-16-le", errors="replace")

	out = {}
	offset = 0
	for idx, (name, t, lst) in enumerate(cols):
		size = 16 if lst else TYPE_SIZE[t]
		if t == "String":
			key = name or f"#{idx + 1}"
			vals = []
			for r in range(rows):
				base = 4 + r * rowSize + offset
				if lst:
					count, off = struct.unpack_from("<QQ", raw, base)
					vals.append(tuple(string_at(struct.unpack_from("<Q", raw, dataOff + off + i * 8)[0]) for i in range(count)) if count < 1000 else ())
				else:
					vals.append(string_at(struct.unpack_from("<Q", raw, base)[0]))
			out[key] = vals
		elif name in ints and not lst and t in INT_FORMAT:
			out[name] = [struct.unpack_from(INT_FORMAT[t], raw, 4 + r * rowSize + offset)[0] for r in range(rows)]
		offset += size
	return out


# При расхождении перевода одной английской строки побеждает таблица с меньшим номером.
# Слова-аффиксы (words) согласуются по роду и для общих терминов не годятся.
TABLE_PRIORITY = {"characters": -1, "baseitemtypes": -0.5, "clientstrings": 0, "activeskills": 1, "passiveskills": 2,
	"stats": 3, "mods": 8, "words": 9}


# Wordlist 6 в таблице words - названия уникальных предметов; выше achievementitems/buffdefinitions,
# но ниже умений и баз предметов (у них те же слова бывают названиями камней)
UNIQUE_NAME_PRIORITY = 3


def split_paragraph(en, ru):
	"""Многострочный английский текст -> пары (строка, русская строка). Если строк по-русски
	столько же, берутся как есть, иначе русский текст режется по словам пропорционально длине
	английских строк."""
	enLines = en.split("\n")
	if len(enLines) < 2 or "{" in ru:
		return []
	ruLines = ru.split("\n")
	if len(ruLines) != len(enLines):
		words = " ".join(ruLines).split()
		total = sum(len(l) for l in enLines)
		ruLines, pos = [], 0
		for k, line in enumerate(enLines):
			if k == len(enLines) - 1:
				ruLines.append(" ".join(words[pos:]))
				break
			target = round(len(" ".join(words)) * len(line) / total)
			end = pos
			while end < len(words) - (len(enLines) - k - 1) and len(" ".join(words[pos:end + 1])) < target:
				end += 1
			end = max(end, pos + 1)
			ruLines.append(" ".join(words[pos:end]))
			pos = end
	# Короткие строки в общий словарь не берём, кроме последней строки абзаца ("I am not.")
	last = len(enLines) - 1
	return [(e.strip(), r.strip()) for k, (e, r) in enumerate(zip(enLines, ruLines))
		if r.strip() and ((len(e.strip()) >= 12 and " " in e.strip()) or (k == last and len(e.strip()) >= 5) or (len(e.strip()) >= 5 and e.strip().endswith(chr(34))))]


def build_names(ruTables, spec):
	"""Возвращает (английский -> русский, русский -> английский)."""
	pairs = defaultdict(lambda: defaultdict(Counter))
	reverse = defaultdict(lambda: defaultdict(Counter))
	for table in ruTables:
		cols = spec.get(table)
		if not cols:
			continue
		en = read_dat(GGPK_DIR / "data" / f"{table}.datc64", cols, ("Wordlist",))
		ru = read_dat(GGPK_DIR / "data" / "russian" / f"{table}.datc64", cols)
		if not en or not ru:
			continue
		wordlists = en.pop("Wordlist", None)
		for col, enVals in en.items():
			if col.lower() in ("id", "hash") or col.endswith("Id"):
				continue
			for row, (e, r) in enumerate(zip(enVals, ru[col])):
				prio = TABLE_PRIORITY.get(table, 5)
				if table == "words" and wordlists and wordlists[row] == 6:
					prio = UNIQUE_NAME_PRIORITY
				for ev, rv in (zip(e, r) if isinstance(e, tuple) else [(e, r)]):
					if "<if:" in rv and table != "mods":
						# Прилагательные для имён редких предметов, согласуемые по роду
						continue
					ev, rv = clean_markup(ev).strip(), clean_markup(rv).strip()
					if ev and rv and ev != rv and re.search("[А-Яа-яЁё]", rv) and "Metadata/" not in ev:
						pairs[ev][prio][rv] += 1
						reverse[rv][prio][ev] += 1
						# PoB выводит многострочные тексты (цитаты, описания) построчно
						for enLine, ruLine in split_paragraph(ev, rv):
							pairs[enLine][7][ruLine] += 1
	pick = lambda byPrio: byPrio[min(byPrio)].most_common(1)[0][0]
	return {e: pick(p) for e, p in pairs.items()}, {r: pick(p) for r, p in reverse.items()}

# ---------------------------------------------------------------- описания статов


def escape_ggg(text):
	"""Как escapeGGGString в Modules/Common.lua: снимает разметку ссылок GGG."""
	text = re.sub(r"<[^>]+>\{([^}]+)\}", r"\1", text)
	text = re.sub(r"\[([^|\]]+)\]", r"\1", text)
	return re.sub(r"\[[^|\]]+\|([^|\]]+)\]", r"\1", text)


def clean_markup(text):
	"""Снимает разметку GGG и оставляет первый вариант из согласования по роду/числу
	("<if:MS>{Отравляющий}<elif:FS>{Отравляющая}..." -> "Отравляющий")."""
	text = re.sub(r"<if:\w+>\{([^{}]*)\}(?:<elif:\w+>\{[^{}]*\})*(?:<else>\{[^{}]*\})?", r"\1", text)
	return escape_ggg(text)


LINE_RE = re.compile(r'^\s*([\d\-#| !]+?)\s*([A-Za-z_]\w*)?\s*"(.*)"\s*(.*)$')


def parse_limit(tok):
	if tok == "1|99#":  # Опечатка в описаниях свойств PoE 3.30
		tok = "1|99"
	if tok == "#":
		return ["#", "#"]
	if re.fullmatch(r"-?\d+", tok):
		return [int(tok), int(tok)]
	if m := re.fullmatch(r"!(-?\d+)", tok):
		return ["!", int(m.group(1))]
	a, b = tok.split("|")
	return [int(a) if a != "#" else "#", int(b) if b != "#" else "#"]


def parse_stat_files(statFiles):
	"""Список описаний: {stats, en: [строки], ru: [строки]}; строка = (лимиты, текст)."""
	descs = []
	seen = set()

	def parse(name):
		if name in seen:
			return
		seen.add(name)
		text = (GGPK_DIR / "metadata" / "statdescriptions" / name).read_bytes().decode("utf-16-le").lstrip("\ufeff")
		cur, lang = None, None
		for line in text.splitlines():
			if m := re.match(r'^include "Metadata/StatDescriptions/(.+)"', line, re.I):
				parse(m.group(1).lower())
				continue
			s = line.strip()
			if s.startswith("no_description") or not s:
				continue
			if s == "description" or s.startswith("description ") or s == "handed_description":
				cur, lang = {"stats": None, "en": [], "ru": []}, "en"
				descs.append(cur)
				continue
			if cur is None:
				continue
			if cur["stats"] is None:
				if m := re.match(r"^\d+\s+(.+)$", s):
					cur["stats"] = m.group(1).split()
				continue
			if m := re.match(r'^lang "(.+)"', s):
				lang = "ru" if m.group(1) == "Russian" else None
				continue
			if lang is None or "table_only" in s:
				continue
			if m := LINE_RE.match(s):
				limits = [parse_limit(t) for t in m.group(1).split()]
				# Перенос строки в файлах клиента записан как два символа "\" и "n"
				text = escape_ggg(m.group(3)).replace("\\n", "\n")
				# Опечатки клиента в русских описаниях: "\" или "\m" вместо "\n" перед новой фразой
				text = re.sub(r"\\m?(?=[А-ЯЁ])", "\n", text)
				# Опечатки клиента: слитные слова и "в течении" вместо "в течение" перед числом
				text = text.replace("Ударыусиленными предметами", "Удары усиленными умениями")
				text = re.sub(r"в течении (?=\{|\d)", "в течение ", text)
				cur[lang].append((limits, text, m.group(4)))

	for name in sorted(statFiles):
		parse(name)
	# Опечатка клиента: в русском тексте правого кольца написано "в левом слоте"
	for d in descs:
		if d["en"] and all(e[1].startswith("Right ring slot") for e in d["en"]):
			d["ru"] = [(l, t.replace("Кольцо в левом слоте", "Кольцо в правом слоте"), f) for l, t, f in d["ru"]]
	return [d for d in descs if d["stats"] and d["en"] and d["ru"]]


PLACEHOLDER_RE = re.compile(r"\{(\d*)(?::([^}]*))?\}")
NUMBER_RE = re.compile(r"[+\-]?\d+(?:\.\d+)?")


def normalize_template(text):
	"""Шаблон -> (ключ, слоты): слот = индекс стата или строка с литеральным числом шаблона."""
	slots, out, pos, auto = [], [], 0, 0
	for m in re.finditer(r"\{(\d*)(?::([^}]*))?\}|[+\-]?\d+(?:\.\d+)?", text):
		out.append(text[pos:m.start()])
		if m.group(0).startswith("{"):
			if m.group(1):
				slots.append(int(m.group(1)))
			else:
				slots.append(auto)
				auto += 1
		else:
			slots.append(m.group(0).lstrip("+-"))
		out.append("#")
		pos = m.end()
	out.append(text[pos:])
	key = re.sub(r"[+\-]#", "#", "".join(out))
	return key, slots


def plus_flags(text):
	"""Для каждого слота шаблона: показывается ли значение в английском тексте со знаком "+"
	("{0:+d}" или "+{0}" / литерал "+15"). Нужно, чтобы выбрать между "{0}% шанс" и "+{0}% шанс"."""
	flags = []
	for m in re.finditer(r"\{(\d*)(?::([^}]*))?\}|[+\-]?\d+(?:\.\d+)?", text):
		if m.group(0).startswith("{"):
			flags.append("1" if m.group(2) == "+d" or text[max(0, m.start() - 1):m.start()] == "+" else "0")
		else:
			flags.append("1" if m.group(0).startswith("+") else "0")
	return "".join(flags)


def lua_str(s):
	return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n").replace("\r", "") + '"'


def lua_limits(limits):
	return "{" + ",".join("{" + ",".join(lua_str(v) if isinstance(v, str) else str(v) for v in l) + "}" for l in limits) + "}"


def split_lines(ruText, enParts, partSets):
	"""Делит русский вариант на столько же строк, сколько в английском: PoB выводит строки
	многострочного мода отдельно. Если число строк разное, а в английском их две, русская
	строка режется по пробелу так, чтобы {n} каждой половины были в её английской строке.
	Если резать нельзя (в русском числа стоят в другой строке, чем в английском), вся фраза идёт
	в ту английскую строку, где есть все её {n}, а остальные строки остаются пустыми."""
	phs = lambda t: {int(m) for m in re.findall(r"\{(\d+)(?::[^}]*)?\}", t)}
	n = len(enParts)
	if ruText.count("\n") == n - 1:
		pieces = ruText.split("\n")
		if all(phs(piece) <= partSets[k] for k, piece in enumerate(pieces)):
			return pieces
	elif "\n" not in ruText and n == 2 and len(enParts[1].split()) >= 3 \
			and not re.search(r"\{(?::[^}]*)?\}", ruText):  # безымянные {} - нумерацию не знаем
		target = len(enParts[0]) / (len(enParts[0]) + len(enParts[1]))
		best = None
		for m in re.finditer(" ", ruText):
			a, b = ruText[:m.start()], ruText[m.end():]
			if phs(a) <= partSets[0] and phs(b) <= partSets[1]:
				score = abs(len(a) / len(ruText) - target)
				if best is None or score < best[0]:
					best = (score, [a, b])
		if best:
			return best[1]
	need = phs(ruText)
	holder = next((k for k, have in enumerate(partSets) if need <= have), 0)
	return [ruText if k == holder else "" for k in range(n)]


def write_stat_descriptions(descs):
	entries = {}
	for d in descs:
		for i, (limits, en, _) in enumerate(d["en"]):
			key, slots = normalize_template(en)
			if "#" not in key and not key.strip():
				continue
			ru = tuple((tuple(map(tuple, l)), t) for l, t, _ in d["ru"])
			entries.setdefault(key, {})[(i, len(d["en"]), tuple(map(tuple, limits)), ru, "")] = (slots, plus_flags(en))
			# PoB выводит многострочный мод построчно: если у русских вариантов столько же
			# строк, сколько у английского, сопоставляем строки по порядку
			enParts = en.split("\n")
			if len(enParts) > 1:
				partSets = [set(x for x in normalize_template(part)[1] if isinstance(x, int)) for part in enParts]
				pieces = [split_lines(t, enParts, partSets) for _, t in ru]
				for j, part in enumerate(enParts):
					partKey, partSlots = normalize_template(part.strip())
					if partKey.strip() and all(p[j] is not None for p in pieces):
						ruPart = tuple((l, p[j]) for (l, _), p in zip(ru, pieces))
						# Одна и та же английская строка бывает второй половиной разных описаний: запоминаем
						# ключ предыдущей строки, по нему при выводе выбирается нужный русский вариант
						prev = normalize_template(enParts[j - 1].strip())[0] if j > 0 else ""
						entries.setdefault(partKey, {})[(i, len(d["en"]), tuple(map(tuple, limits)), ruPart, prev)] = (partSlots, plus_flags(part.strip()))
	items = []
	for key in sorted(entries):
		variants = []
		for (i, nEn, limits, ru, prev), (slots, plus) in entries[key].items():
			ruLines = ",".join("{l=" + lua_limits(l) + ",t=" + lua_str(t) + "}" for l, t in ru)
			slotStr = ",".join(lua_str(s) if isinstance(s, str) else str(s) for s in slots)
			plusStr = (f',p="{plus}"' if "1" in plus else "") + (f",pv={lua_str(re.sub(r'[+\-]#', '#', prev))}" if prev else "")
			variants.append(f"{{i={i + 1},n={nEn},l={lua_limits(limits)},s={{{slotStr}}}{plusStr},r={{{ruLines}}}}}")
		items.append((key, "{" + ",".join(variants) + "}"))
	write_lua_map(OUT_DIR / "StatDescriptions.lua", items)
	return len(entries)


def limit_range(limit):
	"""Лимит -> (мин, макс) с бесконечностями; "!" трактуется как весь диапазон."""
	if limit[0] == "!":
		return float("-inf"), float("inf")
	lo = float("-inf") if limit[0] == "#" else limit[0]
	hi = float("inf") if limit[1] == "#" else limit[1]
	return lo, hi


def covers(outer, inner):
	"""Каждый диапазон outer содержит соответствующий диапазон inner."""
	if len(outer) != len(inner):
		return False
	for o, i in zip(outer, inner):
		(olo, ohi), (ilo, ihi) = limit_range(o), limit_range(i)
		if not (olo <= ilo and ihi <= ohi):
			return False
	return True


def write_stat_reverse(descs):
	"""Русский шаблон мода -> английский: для импорта предметов из русского клиента."""
	entries = {}

	def add(ruText, enText):
		key, slots = normalize_template(ruText)
		if key.strip():
			entries.setdefault(re.sub(r"[+\-]#", "#", key), {})[enText] = slots

	for d in descs:
		en, ru = d["en"], d["ru"]
		for k, (rl, rt, _) in enumerate(ru):
			match = next((e for e in en if e[0] == rl), None)
			if match is None and len(en) == len(ru):
				match = en[k]
			if match is None:
				match = next((e for e in en if covers(e[0], rl)), None)
			if match is None:
				continue
			et = match[1]
			add(rt, et)
			# Многострочные моды предмет в буфере обмена тоже несёт построчно
			enParts, ruParts = et.split("\n"), rt.split("\n")
			if len(enParts) > 1 and len(enParts) == len(ruParts):
				for ep, rp in zip(enParts, ruParts):
					add(rp, ep)
	items = []
	for key in sorted(entries):
		variants = ",".join("{e=" + lua_str(e) + ",s={" + ",".join("false" if not isinstance(s, int) else str(s) for s in slots) + "}}"
			for e, slots in entries[key].items())
		items.append((key, "{" + variants + "}"))
	write_lua_map(OUT_DIR / "StatReverse.lua", items)
	return len(entries)


def write_names(names, reverse):
	write_lua_map(OUT_DIR / "Names.lua", [(e, lua_str(names[e])) for e in sorted(names)])
	write_lua_map(OUT_DIR / "NamesReverse.lua", [(r, lua_str(reverse[r])) for r in sorted(reverse)])


def build_context(spec):
	"""Контекстные названия, которые нельзя положить в общий словарь Names: у одного английского слова
	разный русский перевод у узла древа, приставки/суффикса аффикса и тега камня.
	Возвращает {"node": {id узла: название}, "affix": {en: ru}, "tag": {en: ru}}."""
	def table(name, ints=()):
		cols = spec[name]
		en = read_dat(GGPK_DIR / "data" / f"{name}.datc64", cols, ints)
		ru = read_dat(GGPK_DIR / "data" / "russian" / f"{name}.datc64", cols)
		return en, ru

	node, byName, byKey = {}, defaultdict(Counter), {}
	en, ru = table("passiveskills", ("PassiveSkillNodeId",))
	for key, nid, e, r in zip(en["Id"], en["PassiveSkillNodeId"], en["Name"], ru["Name"]):
		e, r = clean_markup(e).strip(), clean_markup(r).strip()
		if nid and e and r and e != r and re.search("[А-Яа-яЁё]", r):
			node[nid] = (e, r)
			byName[e][r] += 1
		if key and e and r and re.search("[А-Яа-яЁё]", r):
			byKey[key] = (e, r)
	# Узлы без id в таблице (малые узлы кластерных самоцветов, Легион): самое частое русское название
	en, ru = table("alternatepassiveskills")
	for key, e, r in zip(en["Id"], en["Name"], ru["Name"]):
		e, r = clean_markup(e).strip(), clean_markup(r).strip()
		if e and r and e != r and re.search("[А-Яа-яЁё]", r):
			byName[e][r] += 1
		if key and e and r and re.search("[А-Яа-яЁё]", r):
			byKey[key] = (e, r)
	affix = defaultdict(Counter)
	en, ru = table("mods", ("GenerationType",))
	modRows = []
	for mid, gen, e, r in zip(en["Id"], en["GenerationType"], en["Name"], ru["Name"]):
		e, r = clean_markup(e).strip(), clean_markup(r).strip()
		if e and r and e != r and re.search("[А-Яа-яЁё]", r):
			modRows.append((mid, e, r))
			if gen in (1, 2):
				affix[e][r] += 1
	# Названия камней по id: в PoB название часто совпадает с другим термином ("Berserk", "Blight")
	gem = {}
	en, ru = table("baseitemtypes")
	for gid, r in zip(en["Id"], ru["Name"]):
		r = clean_markup(r).strip()
		if gid.startswith("Metadata/Items/Gems/") and r and re.search("[А-Яа-яЁё]", r):
			gem[gid] = r
	tag = {}
	en, ru = table("gemtags")
	for e, r in zip(en["Name"], ru["Name"]):
		e, r = clean_markup(e).strip(), clean_markup(r).strip()
		if e and r and e != r and re.search("[А-Яа-яЁё]", r):
			tag[e] = r
	# Приставки/суффиксы с названием, отличным от самого частого русского ("of Haste" у разных свойств)
	affixById = {mid: r for mid, e, r in modRows if e not in affix or r != affix[e].most_common(1)[0][0]}
	return {"affixById": affixById, "node": node, "nodeByName": {e: c.most_common(1)[0][0] for e, c in byName.items()}, "nodeByKey": byKey, "gem": gem, "affix": {e: c.most_common(1)[0][0] for e, c in affix.items()}, "tag": tag}


def write_context(ctx):
	out = ["-- Сгенерировано ru/tools/export_ggpk.py из файлов клиента, не редактировать вручную",
		"-- node: id узла древа -> {английское, русское название}; gem: id камня -> название; affix: приставка/суффикс предмета; tag: тег камня",
		"local t = { node = {}, nodeByName = {}, nodeByKey = {}, affixById = {}, gem = {}, affix = {}, tag = {} }"]
	for nid in sorted(ctx["node"]):
		out.append(f"t.node[{nid}]={{{lua_str(ctx['node'][nid][0])},{lua_str(ctx['node'][nid][1])}}}")
	for e in sorted(ctx["nodeByKey"]):
		out.append(f"t.nodeByKey[{lua_str(e)}]={{{lua_str(ctx['nodeByKey'][e][0])},{lua_str(ctx['nodeByKey'][e][1])}}}")
	for mid in sorted(ctx["affixById"]):
		out.append(f"t.affixById[{lua_str(mid)}]={lua_str(ctx['affixById'][mid])}")
	for kind in ("nodeByName", "gem", "affix", "tag"):
		for e in sorted(ctx[kind]):
			out.append(f"t.{kind}[{lua_str(e)}]={lua_str(ctx[kind][e])}")
	out.append("return t")
	(OUT_DIR / "Context.lua").write_text("\n".join(out) + "\n", encoding="utf-8")


def write_lua_map(path, items):
	"""Пишет пары (ключ, Lua-значение) как PoB пишет Data/ModCache.lua: присваивания
	пачками по 1000 в отдельных функциях, иначе LuaJIT упирается в лимит констант."""
	out = ["-- Сгенерировано ru/tools/export_ggpk.py из файлов клиента, не редактировать вручную",
		"local t = {}", "(function()"]
	for n, (key, value) in enumerate(items, 1):
		out.append(f"t[{lua_str(key)}]={value}")
		if n % 1000 == 0:
			out.append("end)();(function()")
	out += ["end)()", "return t"]
	path.write_text("\n".join(out) + "\n", encoding="utf-8")


def main():
	client = sys.argv[1] if len(sys.argv) > 1 else DEFAULT_CLIENT
	OUT_DIR.mkdir(parents=True, exist_ok=True)
	ruTables, statFiles = extract(client)
	descs = parse_stat_files(statFiles)
	if not descs:
		raise ValueError("Нет русских описаний свойств")
	print(f"Описаний статов с русским текстом: {len(descs)}, шаблонов: {write_stat_descriptions(descs)}")
	print(f"Обратных шаблонов статов: {write_stat_reverse(descs)}")
	names, reverse = build_names(ruTables, parse_spec())
	write_names(names, reverse)
	print(f"Названий: {len(names)}, обратных: {len(reverse)}")
	write_context(build_context(parse_spec()))


if __name__ == "__main__":
	main()
