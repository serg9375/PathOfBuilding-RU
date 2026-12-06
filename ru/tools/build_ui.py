"""Собирает словарь интерфейса src/Russian/Data/UI.lua из TSV-файлов перевода.

Источники (более поздний перекрывает более ранний):
  ru/ui_tr/*.tsv       - машинный перевод строк интерфейса;
  ru/ui_extra*.tsv     - ручной перевод строк, найденных проверкой покрытия (ru/tools/coverage.lua);
  ru/ui_overrides.tsv  - ручные правки (в т.ч. укороченные подписи для тесных мест).
Формат строки: "английский<TAB>русский". Строки без перевода (ru == en) пропускаются.

Запуск: python ru/tools/build_ui.py
"""

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).parent))
from export_ggpk import lua_str  # noqa: E402

OUT = ROOT / "src" / "Russian" / "Data" / "UI.lua"


def read_tsv(path):
	pairs = {}
	for n, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
		line = line.rstrip("\r")
		# Комментарии - строки без табуляции; ключи могут начинаться с "#" ("# of Nearby Allies:")
		if not line or ("\t" not in line and line.startswith("#")):
			continue
		if line.count("\t") != 1:
			print(f"{path.name}:{n}: пропущена строка без одной табуляции", file=sys.stderr)
			continue
		en, ru = line.split("\t")
		if en and ru and en != ru:
			pairs[en] = ru
	return pairs


def stat_keys():
	"""Ключи шаблонов StatDescriptions.lua (английские строки статов клиента)."""
	path = OUT.with_name("StatDescriptions.lua")
	if not path.exists():
		return set()
	keys = set()
	for m in re.finditer(r'^t\["((?:[^"\\]|\\.)*)"\]=', path.read_text(encoding="utf-8"), re.M):
		keys.add(re.sub(r"\\(.)", lambda e: "\n" if e.group(1) == "n" else e.group(1), m.group(1)))
	return keys


def gem_names():
	"""Английские названия камней из src/Data/Gems.lua: их переводит клиентская таблица, а не строки интерфейса."""
	path = ROOT / "src" / "Data" / "Gems.lua"
	if not path.exists():
		return set()
	return set(re.findall(r'^		(?:name|baseTypeName) = "([^"]+)"', path.read_text(encoding="utf-8"), re.M))


def main():
	pairs = {}
	# Машинный перевод не должен перекрывать официальный текст клиента для строк, которые есть в
	# описаниях статов (иначе "Cannot be Stunned" получает вольный перевод вместо клиентского)
	official = stat_keys() | gem_names()
	for path in sorted((ROOT / "ru" / "ui_tr").glob("*.tsv")):
		pairs.update({en: ru for en, ru in read_tsv(path).items() if en not in official})
	for extra in sorted((ROOT / "ru").glob("ui_extra*.tsv")) + [ROOT / "ru" / "ui_overrides.tsv"] + sorted((ROOT / "ru").glob("ui_overrides_*.tsv")):
		if extra.exists():
			pairs.update(read_tsv(extra))
	out = ["-- Строки интерфейса PoB. Собрано ru/tools/build_ui.py из ru/ui_tr/*.tsv и ru/ui_overrides.tsv",
		"local t = {}"]
	for en in sorted(pairs):
		out.append(f"t[{lua_str(en)}]={lua_str(pairs[en])}")
	out.append("return t")
	OUT.write_text("\n".join(out) + "\n", encoding="utf-8")
	print(f"Строк интерфейса: {len(pairs)}")


if __name__ == "__main__":
	main()
