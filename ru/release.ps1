# Выпуск русской сборки: собирает установщик и портативный архив, готовит ветку release для автообновления.
#
#   powershell -File ru\release.ps1 -Version 2.69.1-ru.2 -Notes 'Исправлен перевод X','Добавлено Y'
#   powershell -File ru\release.ps1 -Version 2.69.1-ru.2 -Publish    # то же + пуш, тег и релиз на GitHub
#
# Что делает:
#  1. Дописывает запись о версии в ru/changelog_ru.txt и коммитит её в текущую ветку (ru).
#  2. Распаковывает коммит в рабочую папку, подставляет в changelog.txt русские записи, пересобирает
#     manifest.xml (update_manifest.py) и меняет ссылки на serg9375/PathOfBuilding-RU, ветка {branch}.
#  3. Создаёт коммит в ветке release (родители: текущий коммит ru и прошлый release). Установленные
#     копии берут manifest.xml и файлы только из этой ветки, поэтому обновление приходит
#     только после релиза, а не при каждом пуше в ru. Ветка ru при этом не меняется.
#  4. Собирает пакет в раскладке установленной программы (как у апстрима: runtime и src в одной папке),
#     из него - PathOfBuilding-RU-Setup.exe (NSIS) и PathOfBuilding-RU-Portable.zip.
#  5. С -Publish: пушит ru и release, ставит тег v<версия>, создаёт релиз и загружает оба файла.
#
# Версия обновляется по хэшам файлов (UpdateCheck.lua версии не сравнивает), номер нужен для показа
# и окна "что нового": запись VERSION[<версия>] в changelog.txt.
# Нужны: git, gh, python 3.10+, NSIS (-Nsis; по умолчанию ..\tools\nsis-3.10\makensis.exe).
param(
	[Parameter(Mandatory)][string]$Version,
	[string[]]$Notes = @(),
	[switch]$Publish,
	[switch]$SkipBuild,   # не пересобирать exe и zip (для -Publish после проверки)
	[string]$OutDir,
	[string]$Nsis
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root
$env:PYTHONIOENCODING = 'utf-8'
$work = Split-Path -Parent $root
if (-not $OutDir) { $OutDir = Join-Path $work 'release-out' }
if (-not $Nsis) { $Nsis = Join-Path $work 'tools\nsis-3.10\makensis.exe' }

$repo = 'serg9375/PathOfBuilding-RU'
$branch = 'release'
$tag = "v$Version"
$trailer = 'Co-authored-by: OpenBot <335604065+openbotgit[bot]@users.noreply.github.com>'
$utf8 = New-Object System.Text.UTF8Encoding($false)

function Step($text) { Write-Host "`n== $text" -ForegroundColor Cyan }
function Invoke-Git { $ErrorActionPreference = 'Continue'; & git @args 2>&1 | ForEach-Object { "$_" } | Write-Host; if ($LASTEXITCODE -ne 0) { throw "git $($args -join ' ') завершился с кодом $LASTEXITCODE" } }
function Read-Text($path) { [IO.File]::ReadAllText($path, $utf8) }
function Write-Text($path, $text) { [IO.File]::WriteAllText($path, $text, $utf8) }

if ($Version -notmatch '^\d+\.\d+\.\d+-ru\.\d+$') { throw "Версия должна быть вида 2.69.1-ru.1, получено: $Version" }
if (git status --porcelain --untracked-files=no) { throw 'В рабочей копии есть незакоммиченные изменения.' }
if ((git rev-parse --abbrev-ref HEAD) -ne 'ru') { throw 'Выпуск делается из ветки ru.' }

# ---------------------------------------------------------------- 1. записи о версии

Step 'Записи о версии'
$ruLog = Join-Path $PSScriptRoot 'changelog_ru.txt'
$entries = if (Test-Path $ruLog) { Read-Text $ruLog } else { '' }
if ($entries -notmatch [regex]::Escape("VERSION[$Version]")) {
	if ($Notes.Count -eq 0) { throw "Для новой версии нужен -Notes 'пункт 1','пункт 2'" }
	$entry = "VERSION[$Version][$(Get-Date -Format 'yyyy/MM/dd')]`r`n`r`n--- Русская версия ---`r`n" +
		(($Notes | ForEach-Object { "* $_" }) -join "`r`n") + "`r`n`r`n"
	Write-Text $ruLog ($entry + $entries)
	$msgFile = Join-Path ([IO.Path]::GetTempPath()) "msg-$([guid]::NewGuid().ToString('N')).txt"
	Write-Text $msgFile "Версия $Version`n`n$trailer`n"
	Invoke-Git add -- ru/changelog_ru.txt
	Invoke-Git commit -q -F $msgFile
	Remove-Item $msgFile
} else {
	Write-Host "Запись $Version уже есть."
}
# заметки берём из файла, чтобы повторный запуск (-Publish) не требовал -Notes
$entries = Read-Text $ruLog
$block = [regex]::Match($entries, "(?s)VERSION\[$([regex]::Escape($Version))\]\[[^\]]*\]\r?\n\r?\n--- Русская версия ---\r?\n(.*?)\r?\n\r?\n(?=VERSION\[|\z)").Groups[1].Value
$noteLines = @($block -split "\r?\n" | Where-Object { $_ })
$ruCommit = (git rev-parse HEAD).Trim()

# ---------------------------------------------------------------- 2. манифест для форка

Step 'Манифест'
$stage = Join-Path $OutDir 'stage'
if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
$src = Join-Path $stage 'repo'
New-Item -ItemType Directory $src -Force | Out-Null
$tar = Join-Path $stage 'repo.tar'
Invoke-Git archive --format=tar -o $tar HEAD
& "$env:SystemRoot\System32\tar.exe" -xf $tar -C $src
if ($LASTEXITCODE -ne 0) { throw 'tar -x завершился с ошибкой' }
Remove-Item $tar

$upstreamVer = ([xml](Read-Text (Join-Path $src 'manifest.xml'))).PoBVersion.Version.number
$upstreamLog = Read-Text (Join-Path $src 'changelog.txt')
Write-Text (Join-Path $src 'changelog.txt') ($entries + $upstreamLog)

Push-Location $src
try {
	& python update_manifest.py --set-version $Version --in-place
	if ($LASTEXITCODE -ne 0) { throw 'update_manifest.py завершился с ошибкой' }
} finally { Pop-Location }
$manifestPath = Join-Path $src 'manifest.xml'
$manifest = Read-Text $manifestPath
$from = 'https://raw.githubusercontent.com/PathOfBuildingCommunity/PathOfBuilding/{branch}/'
$to = "https://raw.githubusercontent.com/$repo/{branch}/"
if (-not $manifest.Contains($from)) { throw 'В манифесте не найден базовый адрес апстрима' }
$manifest = $manifest.Replace($from, $to)
if ($manifest -match 'PathOfBuildingCommunity') { throw 'В манифесте остались ссылки на апстрим' }
Write-Text $manifestPath $manifest

# ---------------------------------------------------------------- 3. коммит в ветку release

Step "Ветка $branch"
$parents = @($ruCommit)
$prev = $null
foreach ($ref in "refs/heads/$branch", "refs/remotes/origin/$branch") {
	& git rev-parse --verify -q $ref | Out-Null
	if ($LASTEXITCODE -eq 0) { $prev = (git rev-parse $ref).Trim(); break }
}
if ($prev) { $parents += $prev }
$index = Join-Path $stage 'index'
$env:GIT_INDEX_FILE = $index
try {
	Invoke-Git read-tree $ruCommit
	foreach ($f in 'manifest.xml', 'changelog.txt') {
		$blob = (git hash-object -w --path=$f (Join-Path $src $f)).Trim()
		Invoke-Git update-index --cacheinfo "100644,$blob,$f"
	}
	$tree = (git write-tree).Trim()
} finally { Remove-Item Env:GIT_INDEX_FILE }
$releaseCommit = $prev
if (-not $prev -or (git rev-parse "$prev^{tree}").Trim() -ne $tree) {
	$msgFile = Join-Path $stage 'msg.txt'
	Write-Text $msgFile "Релиз $Version`n`nМанифест и список изменений для автообновления установленных копий.`n`n$trailer`n"
	$args2 = @('commit-tree', $tree, '-F', $msgFile)
	foreach ($p in $parents) { $args2 += @('-p', $p) }
	$releaseCommit = (& git @args2).Trim()
	if ($LASTEXITCODE -ne 0) { throw 'git commit-tree завершился с ошибкой' }
	Invoke-Git update-ref "refs/heads/$branch" $releaseCommit
	Write-Host "Создан коммит $($releaseCommit.Substring(0, 8)) в $branch."
} else {
	Write-Host "Ветка $branch уже указывает на нужное дерево."
}

# ---------------------------------------------------------------- 4. пакет, установщик, архив

$setup = Join-Path $OutDir 'PathOfBuilding-RU-Setup.exe'
$portable = Join-Path $OutDir 'PathOfBuilding-RU-Portable.zip'
if (-not $SkipBuild) {
	Step 'Пакет'
	$pkg = Join-Path $stage 'pkg'
	New-Item -ItemType Directory $pkg | Out-Null
	# runtime целиком (включая Update.exe и msvcr100.dll, которых нет в манифесте), как в установленной программе
	& robocopy (Join-Path $src 'runtime') $pkg /E /NFL /NDL /NJH /NJS /NP | Out-Null
	if ($LASTEXITCODE -ge 8) { throw 'robocopy runtime завершился с ошибкой' }
	Get-ChildItem $pkg -Recurse -File | Where-Object { $_.Name -like '*{space}*' } |
		ForEach-Object { Rename-Item $_.FullName ($_.Name.Replace('{space}', ' ')) }
	$files = ([xml]$manifest).PoBVersion.File | Where-Object { $_.part -ne 'runtime' }
	foreach ($f in $files) {
		$from = if ($f.part -eq 'default') { Join-Path $src $f.name } else { Join-Path $src "src\$($f.name)" }
		$to = Join-Path $pkg $f.name.Replace('{space}', ' ')
		New-Item -ItemType Directory (Split-Path $to) -Force | Out-Null
		Copy-Item -LiteralPath $from $to
	}
	# Манифест установленной копии: то же, плюс платформа и ветка (без них Launch.lua считает запуск режимом разработки)
	$installed = $manifest.Replace("<Version number=`"$Version`" />", "<Version number=`"$Version`" platform=`"win32`" branch=`"$branch`" />")
	if ($installed -eq $manifest) { throw 'Не удалось добавить platform/branch в манифест' }
	Write-Text (Join-Path $pkg 'manifest.xml') $installed

	Step 'Портативный архив'
	if (Test-Path $portable) { Remove-Item $portable }
	$names = Get-ChildItem $pkg -Force | ForEach-Object Name
	& "$env:SystemRoot\System32\tar.exe" -a -cf $portable -C $pkg @names
	if ($LASTEXITCODE -ne 0) { throw 'tar -c завершился с ошибкой' }

	Step 'Установщик'
	if (-not (Test-Path $Nsis)) { throw "makensis не найден: $Nsis (распакуйте portable NSIS и укажите -Nsis)" }
	if (Test-Path $setup) { Remove-Item $setup }
	& $Nsis /V2 "-DVERSION=$Version" "-DSRCDIR=$pkg" "-DOUTFILE=$setup" (Join-Path $PSScriptRoot 'installer\PathOfBuilding-RU.nsi')
	if ($LASTEXITCODE -ne 0) { throw 'makensis завершился с ошибкой' }
	Remove-Item $stage -Recurse -Force
	Get-Item $setup, $portable | ForEach-Object { Write-Host ("{0}  {1:N1} MiB" -f $_.FullName, ($_.Length / 1MB)) }
} else {
	Remove-Item $stage -Recurse -Force
}

# ---------------------------------------------------------------- 5. публикация

if (-not $Publish) {
	Write-Host "`nСобрано. Проверьте, затем: powershell -File ru\release.ps1 -Version $Version -Publish -SkipBuild" -ForegroundColor Green
	return
}
foreach ($f in $setup, $portable) { if (-not (Test-Path $f)) { throw "Нет файла $f (соберите без -SkipBuild)" } }

Step 'Публикация'
Invoke-Git push origin ru
Invoke-Git push origin "refs/heads/${branch}:refs/heads/$branch"
& git rev-parse --verify -q "refs/tags/$tag" | Out-Null
if ($LASTEXITCODE -ne 0) { Invoke-Git tag $tag $releaseCommit }
Invoke-Git push origin $tag

$prevTag = (git tag --list 'v*-ru.*' --sort=-v:refname | Where-Object { $_ -ne $tag } | Select-Object -First 1)
$base = if ($prevTag) { $prevTag } else { (git merge-base ru upstream/master).Trim().Substring(0, 8) }
$body = @"
## Что нового

$(($noteLines) -join "`n")

Основано на Path of Building Community $upstreamVer.

## Установка и обновление

* Скачайте ``PathOfBuilding-RU-Setup.exe`` и запустите: установка в профиль пользователя, права администратора не нужны, английская версия не затрагивается. Windows SmartScreen может предупредить о неизвестном издателе - файл не подписан.
* Или распакуйте ``PathOfBuilding-RU-Portable.zip`` в любую папку и запустите ``Path of Building.exe``.
* Установленная программа сама проверяет обновления в этом репозитории и ставит новые релизы.

**Полный список изменений**: https://github.com/$repo/compare/$base...$tag
"@
$bodyFile = Join-Path $OutDir 'release-notes.md'
Write-Text $bodyFile $body
& gh release create $tag $setup $portable --repo $repo --title "Release $Version" --notes-file $bodyFile --latest --verify-tag
if ($LASTEXITCODE -ne 0) { throw 'gh release create завершился с ошибкой' }
Step "Готово: https://github.com/$repo/releases/tag/$tag"
