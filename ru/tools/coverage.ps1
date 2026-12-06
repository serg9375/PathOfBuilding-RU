# Запуск headless-проверки покрытия перевода (см. coverage.lua).
# Нужен luajit: переменная POB_LUAJIT или путь по умолчанию из рабочего окружения.
param([string]$Build = "-")
$root = Resolve-Path "$PSScriptRoot\..\.."
$lj = if ($env:POB_LUAJIT) { $env:POB_LUAJIT } else { "C:\Users\User\OpenBot\Agents\agent-ce23d547-6cc5-4c82-b019-08c2eea2f5ef\work\tools\lj\bin" }
$env:PATH = "$lj;$env:PATH"
$env:LUA_PATH = "$lj\..\..\rocks\share\lua\5.1\?.lua;$lj\..\..\rocks\share\lua\5.1\?\init.lua;;"
$env:LUA_CPATH = "$lj\..\..\rocks\lib\lua\5.1\?.dll;;"
Set-Location "$root\src"
if ($Build -ne "-") { $Build = Resolve-Path $Build }
luajit "..\ru\tools\coverage.lua" $Build
