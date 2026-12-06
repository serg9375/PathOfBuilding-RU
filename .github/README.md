# Path of Building RU

Неофициальный русский форк [Path of Building Community](https://github.com/PathOfBuildingCommunity/PathOfBuilding) — офлайн-планировщика билдов для Path of Exile (PoE 1). Не связан с разработчиками Path of Building и с Grinding Gear Games.

[![Последний релиз](https://img.shields.io/github/v/release/serg9375/PathOfBuilding-RU?label=%D1%80%D0%B5%D0%BB%D0%B8%D0%B7)](https://github.com/serg9375/PathOfBuilding-RU/releases/latest)

## Возможности

* Всё, что умеет Path of Building Community: расчёты урона и защиты, дерево пассивных умений, предметы, камни, импорт билдов, торговый поиск. Расчётный код оригинальный, перевод подставляется только при выводе текста.
* Русский интерфейс; названия предметов, камней, умений и тексты модов взяты из русского клиента Path of Exile.
* Импорт предметов из русского клиента игры (копирование предмета через Ctrl+C).
* Кириллица в шрифтах программы.
* Версия следует за релизами оригинала: в основе сейчас Path of Building Community 2.69.1.

## Скачать

Страница релизов: [Releases](https://github.com/serg9375/PathOfBuilding-RU/releases/latest).

* [Установщик (PathOfBuilding-RU-Setup.exe)](https://github.com/serg9375/PathOfBuilding-RU/releases/latest/download/PathOfBuilding-RU-Setup.exe) — установка в профиль пользователя, права администратора не нужны.
* [Портативная версия (PathOfBuilding-RU-Portable.zip)](https://github.com/serg9375/PathOfBuilding-RU/releases/latest/download/PathOfBuilding-RU-Portable.zip) — распакуйте в любую папку и запустите `Path of Building.exe`.

Файлы не подписаны цифровой подписью, поэтому Windows SmartScreen может показать предупреждение: «Подробнее» → «Выполнить в любом случае». Скачивайте их только отсюда.

Русская версия ставится в отдельную папку и не мешает английской: обе могут стоять на одном компьютере. Билды и настройки лежат в `Документы\Path of Building`, общей с английской версией.

Установленная программа сама проверяет обновления **в этом репозитории** (не в оригинальном) и ставит их, когда выходит новый релиз.

## Изменения

Список изменений каждой версии — на странице [Releases](https://github.com/serg9375/PathOfBuilding-RU/releases). Изменения самого Path of Building Community — в [его списке релизов](https://github.com/PathOfBuildingCommunity/PathOfBuilding/releases).

## Как устроено

Тонкий слой поверх оригинала, чтобы форк легко сливался с новыми версиями Path of Building Community:

* `src/Russian/` — слой перевода: перехватывает вывод текста и подставляет русские строки; `src/Russian/Data/` генерируется из русского клиента PoE и не правится руками;
* `src/Launch.lua` — единственная правка файлов оригинала: одна строка подключает `Russian/Init`;
* `runtime/SimpleGraphic.dll` и `runtime/SimpleGraphic/Fonts/` — движок с поддержкой кириллицы и растровые шрифты;
* `ru/` — инструменты: выгрузка текстов из клиента, сборка словаря, слияние с оригиналом (`ru/sync.ps1`), выпуск релиза (`ru/release.ps1`).

Разработка идёт в ветке `ru`, установленные копии обновляются из ветки `release`, которая обновляется только при выходе релиза. Запуск из исходников: `Запустить PoB.cmd` (режим разработчика, без автообновления).

## Ошибки и предложения

Ошибки перевода и сбои русской сборки присылайте в [Issues](https://github.com/serg9375/PathOfBuilding-RU/issues). Если ошибка воспроизводится и в английской версии, пишите в [Issues оригинала](https://github.com/PathOfBuildingCommunity/PathOfBuilding/issues).

## Благодарности и лицензии

* [Path of Building Community](https://github.com/PathOfBuildingCommunity/PathOfBuilding) — MIT, © David Gowor и участники. Форк распространяется на тех же условиях.
* [panchishen/PathOfBuilding-RU](https://github.com/panchishen/PathOfBuilding-RU) и [panchishen/PathOfBuilding-SimpleGraphic-RU](https://github.com/panchishen/PathOfBuilding-SimpleGraphic-RU) (MIT) — исходная идея и база слоя перевода и правки движка, доработаны здесь; идея установщика взята оттуда же.
* [PathOfBuilding-SimpleGraphic](https://github.com/PathOfBuildingCommunity/PathOfBuilding-SimpleGraphic) — MIT.
* [zao/ooz](https://github.com/zao/ooz) — выгрузка данных из клиента игры (в репозиторий не входит).
* Игровые данные и тексты © Grinding Gear Games.

## Лицензия

[MIT](../LICENSE.md). Шрифты кириллицы растеризованы из PT Serif (SIL OFL, `ru/fonts/PT_Serif-OFL.txt`), Liberation Sans и DejaVu Sans Mono.

Оригинальный README — [README.md](../README.md).
