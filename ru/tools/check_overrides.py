"""Проверка: каждый ключ ru/ui_overrides*.tsv и ui_extra*.tsv разрешается в Data/UI.lua в своё значение."""
import subprocess, sys, pathlib
sys.path.insert(0, str(pathlib.Path(__file__).parent))
from build_ui import read_tsv, ROOT
lua = ROOT / "ru" / "tools" / "_chk.lua"
bad = tot = 0
ui = {}
src = (ROOT / "src/Russian/Data/UI.lua").read_text(encoding="utf-8")
import re
tmp = ROOT / "ru" / "tools" / "_chk.lua"
tmp.write_text('local t=dofile("src/Russian/Data/UI.lua")\nlocal n,b=0,0\nfor line in io.lines(arg[1]) do local e,r=line:match("^(.-)\t(.*)$") if e and r and e~=r and e~="" and r~="" and not line:find("\t",#e+2,true) then n=n+1 if t[e]~=r then b=b+1 print("MISMATCH",e,t[e]) end end end print("checked",n,"bad",b)\n', encoding="utf-8")
for p in sorted((ROOT/"ru").glob("ui_overrides*.tsv")) + sorted((ROOT/"ru").glob("ui_extra*.tsv")):
    r = subprocess.run([str(ROOT.parent/"tools/lj/bin/luajit.exe"), str(tmp), str(p)], cwd=ROOT, capture_output=True, text=True, encoding="utf-8")
    print(p.name, r.stdout.strip().splitlines()[-1] if r.stdout.strip() else r.stderr[:200])
    for l in r.stdout.splitlines()[:-1]: print("  ", l[:150])
tmp.unlink()
