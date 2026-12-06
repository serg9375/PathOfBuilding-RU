"""Пересобирает Names/StatDescriptions из уже извлечённых файлов src/Export/ggpk (без обращения к клиенту)."""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
import export_ggpk as e

def main():
	ruTables = sorted(p.stem for p in (e.GGPK_DIR / "data" / "russian").glob("*.datc64"))
	statFiles = [p.name for p in (e.GGPK_DIR / "metadata" / "statdescriptions").glob("*") if p.suffix in (".csd", ".txt") and p.stem != "skillpopup_stat_filters"]
	descs = e.parse_stat_files(statFiles)
	print("stat templates", e.write_stat_descriptions(descs), e.write_stat_reverse(descs))
	names, reverse = e.build_names(ruTables, e.parse_spec())
	e.write_names(names, reverse)
	print("names", len(names))
	e.write_context(e.build_context(e.parse_spec()))

main()
