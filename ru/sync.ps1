# Синхронизация русского форка с апстримом Path of Building Community.
#
# 1. Берёт последний релиз апстрима (ветка master) и вливает его в текущую ветку ru.
#    Если апстрим тронул движок или шрифты (runtime/SimpleGraphic*), или слияние
#    конфликтует - ничего не вливает и сообщает, что делать руками.
# 2. Если обновился клиент игры (или есть -Force), заново выгружает русские тексты
#    (ru/tools/export_ggpk.py) и пересобирает словарь интерфейса (ru/tools/build_ui.py).
# 3. Печатает, сколько строк интерфейса осталось без перевода (ru/ui_todo.txt).
# 4. Коммитит изменения и пушит в origin/ru (если не указан -NoPush).
#
# Код выхода: 0 - всё в порядке (в т.ч. "нового нет"), 2 - нужна ручная работа
# (движок/шрифты/конфликт), 1 - ошибка.
#
# Путь к клиенту: ru/local.json {"client": "..."} или стандартный путь Steam на этом ПК.
# Запуск: powershell -File ru\sync.ps1 [-Force] [-NoPush]
param(
	[switch]$Force,
	[switch]$NoPush
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root
$env:PYTHONIOENCODING = 'utf-8'

function Step($text) { Write-Host "`n== $text" -ForegroundColor Cyan }
function Invoke-Git { & git @args; if ($LASTEXITCODE -ne 0) { throw "git $($args -join ' ') завершился с кодом $LASTEXITCODE" } }

$upstream = 'https://github.com/PathOfBuildingCommunity/PathOfBuilding.git'
$client = 'C:\SteamLibrary\steamapps\common\Path of Exile'
$configPath = Join-Path $PSScriptRoot 'local.json'
if (Test-Path $configPath) {
	$config = Get-Content $configPath -Raw -Encoding UTF8 | ConvertFrom-Json
	if ($config.client) { $client = $config.client }
}

# ---------------------------------------------------------------- апстрим

Step 'Апстрим'
if (git status --porcelain --untracked-files=no) {
	Write-Host 'В рабочей копии есть незакоммиченные изменения. Закоммитьте или уберите их.' -ForegroundColor Red
	exit 1
}
if (-not (git remote | Where-Object { $_ -eq 'upstream' })) { Invoke-Git remote add upstream $upstream }
Invoke-Git fetch --no-tags upstream master

$merged = $false
& git merge-base --is-ancestor upstream/master HEAD
if ($LASTEXITCODE -eq 0) {
	Write-Host 'Апстрим без новостей.'
} else {
	$base = git merge-base HEAD upstream/master
	$engine = @(git diff --name-only $base upstream/master -- runtime/SimpleGraphic.dll runtime/SimpleGraphic/Fonts)
	if ($engine.Count -gt 0) {
		Write-Host 'Апстрим изменил движок или шрифты, автослияние остановлено:' -ForegroundColor Yellow
		$engine | Select-Object -First 20 | ForEach-Object { Write-Host "  $_" }
		Write-Host 'Нужно пересобрать SimpleGraphic с правкой кириллицы и перегенерировать шрифты (ru/tools/gen_fonts.py).'
		exit 2
	}
	$short = git rev-parse --short upstream/master
	& git merge --no-edit -m "Слияние upstream/master $short" upstream/master
	if ($LASTEXITCODE -ne 0) {
		# Шаблоны обращений у форка свои: при конфликте оставляем нашу версию (удалённые остаются удалёнными)
		foreach ($f in @(git diff --name-only --diff-filter=U -- .github/ISSUE_TEMPLATE)) {
			if (git ls-tree HEAD -- $f) { & git checkout --ours -- $f; & git add -- $f } else { & git rm -q --cached -- $f; Remove-Item $f -ErrorAction SilentlyContinue }
		}
		if (-not (git diff --name-only --diff-filter=U)) { & git commit --no-edit | Out-Null; $global:LASTEXITCODE = 0 }
	}
	if ($LASTEXITCODE -ne 0) {
		$conflicts = git diff --name-only --diff-filter=U
		& git merge --abort
		Write-Host 'Конфликт при слиянии, слияние отменено. Файлы:' -ForegroundColor Yellow
		$conflicts | Select-Object -First 20 | ForEach-Object { Write-Host "  $_" }
		exit 2
	}
	$merged = $true
	Write-Host "Влит upstream/master $short."
}

# ---------------------------------------------------------------- клиент игры

Step 'Клиент игры'
$index = Join-Path $client 'Bundles2\_.index.bin'
if (-not (Test-Path $index)) { $index = Join-Path $client 'Content.ggpk' }
if (-not (Test-Path $index)) {
	Write-Host "Клиент не найден: $client. Укажите путь в ru\local.json: {`"client`": `"...`"}" -ForegroundColor Red
	exit 1
}
$info = Get-Item $index
$signature = "$($info.Length)-$($info.LastWriteTimeUtc.Ticks)"
$statePath = Join-Path $PSScriptRoot '.client_state'
$previous = if (Test-Path $statePath) { (Get-Content $statePath -Raw).Trim() } else { '' }

if ($Force -or $merged -or $signature -ne $previous) {
	$ggpk = Join-Path $root 'src\Export\ggpk'
	if (-not (Test-Path (Join-Path $ggpk 'bun_extract_file.exe'))) {
		Write-Host 'Скачиваю bun_extract_file.exe (github.com/zao/ooz)...'
		$tmp = Join-Path ([IO.Path]::GetTempPath()) "ooz-$([guid]::NewGuid().ToString('N'))"
		New-Item -ItemType Directory $tmp | Out-Null
		& gh release download -R zao/ooz -p 'bun-*-x64-Release.zip' -D $tmp
		if ($LASTEXITCODE -ne 0) { throw 'Не удалось скачать ooz' }
		Expand-Archive (Get-ChildItem $tmp -Filter *.zip | Select-Object -First 1).FullName $tmp -Force
		Copy-Item (Join-Path $tmp 'bun_extract_file.exe'), (Join-Path $tmp 'libbun.dll'), (Join-Path $tmp 'libooz.dll') $ggpk
		Remove-Item $tmp -Recurse -Force
	}
	Write-Host 'Выгружаю русские тексты из клиента...'
	python ru\tools\export_ggpk.py $client
	if ($LASTEXITCODE -ne 0) { throw 'Выгрузка данных из клиента завершилась с ошибкой' }
	python ru\tools\build_ui.py
	if ($LASTEXITCODE -ne 0) { throw 'Сборка словаря интерфейса завершилась с ошибкой' }
	Set-Content -Path $statePath -Value $signature -Encoding ASCII
} else {
	Write-Host 'Клиент не менялся с прошлой выгрузки.'
}

# ---------------------------------------------------------------- итоги

Step 'Строки интерфейса без перевода'
$todo = @(python ru\tools\extract_ui_strings.py | Where-Object { $_ })
Write-Host "Без перевода: $($todo.Count)"
if ($todo.Count -gt 0) {
	$todo | Set-Content -Path (Join-Path $PSScriptRoot 'ui_todo.txt') -Encoding UTF8
	Write-Host 'Список: ru\ui_todo.txt'
}

Step 'Коммит'
$changes = git status --porcelain -- src/Russian ru
if ($changes) {
	Invoke-Git add -- src/Russian/Data ru/ui_tr ru/ui_overrides.tsv
	if (git diff --cached --name-only) {
		Invoke-Git commit -m "Русские данные из клиента игры, $(Get-Date -Format 'yyyy-MM-dd')"
	}
}
if ($NoPush) {
	Write-Host 'Пуш пропущен (-NoPush).'
} else {
	Invoke-Git push origin HEAD:ru
}

Step 'Готово'
