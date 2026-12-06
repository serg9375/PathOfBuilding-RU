# Path of Building RU

Неофициальный форк [Path of Building Community](https://github.com/PathOfBuildingCommunity/PathOfBuilding) (Path of Exile 1) с русским интерфейсом. Не связан с разработчиками PoB и Grinding Gear Games.

> Расчётный код — оригинальный: перевод подставляется только при выводе текста. Используйте на свой страх и риск: в сборке изменённый движок `SimpleGraphic.dll` и частично машинный перевод интерфейса.

## Запуск

Нужен Windows. Склонируйте репозиторий и запустите `Запустить PoB.cmd` — программа стартует из исходников (режим разработчика, обновления из игры отключены; предупреждение можно закрыть кнопкой «Отпустить»). Билды берутся из `Документы\Path of Building\Builds` (через junction `src\Builds`), настройки лежат в `src\Settings.xml`.

## Что внутри

| Где | Что |
|---|---|
| `src/Launch.lua` | единственная правка апстрим-файла: одна строка подключает `Russian/Init` |
| `src/Russian/` | слой перевода: перехват вывода текста, импорт предметов из русского клиента |
| `src/Russian/Data/` | **генерируется**, руками не править: названия и описания модов из русского клиента PoE (`Names`, `StatDescriptions`, обратные словари) и словарь интерфейса `UI.lua` |
| `ru/ui_tr/*.tsv`, `ru/ui_overrides.tsv` | перевод строк интерфейса PoB (источник для `UI.lua`); `ui_overrides.tsv` — ручные правки, перекрывают остальное |
| `ru/tools/` | выгрузка текстов из клиента (`export_ggpk.py`), сборка словаря (`build_ui.py`), список непереведённых строк (`extract_ui_strings.py`), шрифты (`gen_fonts.py`), самопроверка (`make_selftest.py`) |
| `runtime/SimpleGraphic.dll`, `runtime/SimpleGraphic/Fonts/` | движок с поддержкой глифов за пределами ASCII и растровые шрифты с кириллицей |

Перевод ищется по порядку: `UI.lua` (интерфейс) → `Names.lua` (названия из клиента) → `StatDescriptions.lua` (тексты модов). Что не нашлось, копится в `src/Russian/Missing.txt`.

## Как обновляться

```powershell
powershell -File ru\sync.ps1            # влить новый релиз апстрима, обновить данные из клиента, запушить
powershell -File ru\sync.ps1 -NoPush    # то же без пуша
powershell -File ru\sync.ps1 -Force     # принудительно перевыгрузить тексты из клиента
```

Скрипт берёт ветку `master` апстрима (только выпущенные версии) и вливает её в `ru`. Если апстрим изменил движок или шрифты, либо слияние конфликтует, скрипт ничего не вливает и говорит, что делать вручную (код выхода 2). Если обновился клиент PoE, он заново выгружает русские тексты (нужен `python` и клиент игры; путь по умолчанию `C:\SteamLibrary\steamapps\common\Path of Exile`, меняется в `ru/local.json`: `{"client": "..."}`), потом пишет, сколько строк интерфейса осталось без перевода (`ru/ui_todo.txt`). Тесты апстрима (`busted --lua=luajit`, см. [CONTRIBUTING.md](../CONTRIBUTING.md)) запускаются вручную после слияния; в headless-режиме слой перевода отключён (`src/Russian/Init.lua`), чтобы тесты видели английские тексты.

## Атрибуция и лицензии

- Path of Building Community — [MIT](../LICENSE.md), © David Gowor и участники. Этот форк распространяется на тех же условиях.
- Слой перевода (`src/Russian/`, `ru/tools/`, `ru/ui_tr/`, шрифты кириллицы) и правка движка взяты из [panchishen/PathOfBuilding-RU](https://github.com/panchishen/PathOfBuilding-RU) и [panchishen/PathOfBuilding-SimpleGraphic-RU](https://github.com/panchishen/PathOfBuilding-SimpleGraphic-RU) (MIT, автор panchishen) и доработаны здесь.
- Движок — [PathOfBuilding-SimpleGraphic](https://github.com/PathOfBuildingCommunity/PathOfBuilding-SimpleGraphic) (MIT). Бинарник `runtime/SimpleGraphic.dll` — сборка panchishen из ветки `ru`; её исходная правка — один файл `engine/render/r_font.cpp`.
- Выгрузка из клиента игры использует [zao/ooz](https://github.com/zao/ooz) (`bun_extract_file`, скачивается скриптом, в репозиторий не входит).
- Игровые данные и тексты © Grinding Gear Games.
- Кириллица шрифтов растеризована из [PT Serif](https://www.paratype.com/public) (SIL OFL, `ru/fonts/PT_Serif-OFL.txt`), Liberation Sans и DejaVu Sans Mono.

Оригинальный README — [README.md](../README.md).
