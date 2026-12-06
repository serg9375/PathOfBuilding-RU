-- Path of Building: русская локализация
--
-- Module: Russian Init
-- Переводит текст на этапе вывода: перехватывает DrawString/DrawStringWidth и перенос
-- строк, а расчётный код PoB продолжает работать с английскими строками.
--
-- Источники перевода, по порядку:
--   Data/UI.lua               - строки интерфейса PoB (машинный перевод, правится вручную);
--   Data/Names.lua            - официальные названия из клиента игры;
--   Data/StatDescriptions.lua - официальные описания статов (тексты модов) из клиента.
-- Не найденные строки копятся в Missing.txt, чтобы их можно было допереводить.
--
local main = ...

-- Тесты (HeadlessWrapper.lua) сравнивают английские тексты подсказок, а перевод подставляется
-- уже при переносе строк, поэтому в headless-режиме слой перевода не подключаем.
if _G.__callbackTable__ and not _G.RU_COVERAGE then
	return { }
end

-- Установленная сборка обновляется только из ветки release форка. Переключатель бета-версии в
-- настройках пишет в manifest.xml ветку beta/master апстрима, которой в форке нет, поэтому всегда
-- возвращаем release.
local setManifestBranch = main.SetManifestBranch
if setManifestBranch then
	function main:SetManifestBranch()
		setManifestBranch(self, "release")
	end
end


local pairs = pairs
local ipairs = ipairs
local tonumber = tonumber
local t_insert = table.insert
local t_concat = table.concat
local s_find = string.find
local s_sub = string.sub
local s_gsub = string.gsub

local russian = { }
_G.russian = russian

local function loadData(name)
	local ok, data = pcall(LoadModule, "Russian/Data/" .. name)
	if ok and type(data) == "table" then
		return data
	end
	ConPrintf("Russian: не удалось загрузить %s: %s", name, tostring(data))
	local log = io.open("Russian/Errors.log", "a")
	if log then
		log:write(os.date("%Y-%m-%d %H:%M:%S "), name, ": ", tostring(data), "\n")
		log:close()
	end
	return { }
end

local uiStrings = loadData("UI")
local names = loadData("Names")
local statDescriptions = loadData("StatDescriptions")
-- Контекстные названия: у узлов древа, аффиксов и тегов камней свой перевод одного английского слова
local context = loadData("Context")
context.node, context.nodeByName, context.gem, context.affix, context.tag = context.node or { }, context.nodeByName or { }, context.gem or { }, context.affix or { }, context.tag or { }

-- ============================================================ описания статов

-- Заменяет числа и диапазоны вида "(10-20)" на "#" и возвращает ключ шаблона и список чисел
local function normalizeNumbers(text)
	local tokens = { }
	local out = { }
	local pos = 1
	local len = #text
	while pos <= len do
		local s, e = s_find(text, "[%+%-]?%(%-?%d+%.?%d*%-%-?%d+%.?%d*%)", pos)
		local sTo, eTo = s_find(text, "[%+%-]?%(%-?%d+%.?%d*%s+to%s+%-?%d+%.?%d*%)", pos)
		if sTo and (not s or sTo < s) then
			s, e = sTo, eTo
		end
		local s2, e2 = s_find(text, "[%+%-]?%d+", pos)
		if s2 and (not s or s2 < s) then
			s, e = s2, e2
			-- Дробная часть, но не точка в конце предложения
			local frac = text:match("^%.%d+", e + 1)
			if frac then
				e = e + #frac
			end
		end
		if not s then
			break
		end
		t_insert(out, s_sub(text, pos, s - 1))
		t_insert(out, "#")
		t_insert(tokens, (s_gsub(s_sub(text, s, e), "%s+to%s+", "-")))
		pos = e + 1
	end
	t_insert(out, s_sub(text, pos))
	return t_concat(out), tokens
end

local function tokenValue(token)
	local num = token:match("^[%+%-]?%(?(%-?%d+%.?%d*)")
	num = tonumber(num) or 0
	if token:match("^%-") then
		num = -num
	end
	return num
end

local function limitsMatch(limits, values)
	for index, limit in ipairs(limits) do
		local value = values[index - 1]
		if value then
			if limit[1] == "!" then
				if value == limit[2] then
					return false
				end
			else
				if limit[1] ~= "#" and value < limit[1] then
					return false
				end
				if limit[2] ~= "#" and value > limit[2] then
					return false
				end
			end
		end
	end
	return true
end

local function negateValues(values)
	local out = { }
	for k, v in pairs(values) do
		out[k] = -v
	end
	return out
end

local function formatTemplate(template, shown)
	local auto = 0
	return (s_gsub(template, "{(%d*):?([^}]*)}", function(index, fmt)
		local statIndex = tonumber(index)
		if not statIndex then
			statIndex = auto
			auto = auto + 1
		end
		local token = shown[statIndex]
		if not token then
			return "{" .. index .. "}"
		end
		token = token:gsub("^%+", "")
		if fmt == "+d" and not token:match("^%-") then
			token = "+" .. token
		end
		return token
	end))
end

-- Названия без учёта регистра и диакритики ("Bound by Destiny"/"Bound By Destiny", "Mjolner"/"Mjölner")
local foldMap = {
	["\195\182"] = "o", ["\195\188"] = "u", ["\195\169"] = "e", ["\195\161"] = "a", ["\195\173"] = "i",
	["\195\179"] = "o", ["\195\186"] = "u", ["\195\162"] = "a", ["\195\180"] = "o", ["\195\164"] = "a",
}
local function foldKey(text)
	return (s_gsub(text:lower(), "\195[\128-\191]", foldMap))
end
local namesFold = { }
for key, value in pairs(names) do
	local folded = foldKey(key)
	if namesFold[folded] == nil or key == folded then
		namesFold[folded] = value
	end
end

-- Регистр в строках PoB местами отличается от клиентского ("radius"/"Radius")
local statKeysLower = { }
for key in pairs(statDescriptions) do
	statKeysLower[key:lower()] = key
end

-- Литеральное число в английском шаблоне клиента (в s записано строкой) должно совпасть с числом
-- в строке PoB: у "Every 10 seconds"/"Every 14 seconds" разные русские варианты
local function literalsMatch(variant, tokens)
	for slot, statIndex in ipairs(variant.s) do
		if type(statIndex) == "string" and tokenValue(tokens[slot]) ~= tonumber(statIndex) then
			return false
		end
	end
	return true
end

-- p: строка из 0/1 по слотам - показывает ли английский шаблон значение со знаком "+"
local function plusMatches(variant, tokens)
	local flags = variant.p or ""
	for slot, token in ipairs(tokens) do
		local expected = flags:sub(slot, slot) == "1"
		if expected ~= (s_sub(token, 1, 1) == "+") and s_sub(token, 1, 1) ~= "-" then
			return false
		end
	end
	return true
end

-- Ключ предыдущей переведённой строки стата: вторая строка многострочного мода ("a Unique Enemy is in
-- your Presence") в клиенте бывает продолжением разных первых строк. Результат для таких строк не кешируем
local prevStatKey
russian.statContextUsed = false

local function translateStat(text)
	local key, tokens = normalizeNumbers(text)
	key = s_gsub(key, "[%+%-]#", "#")
	local variants = statDescriptions[key] or statDescriptions[statKeysLower[key:lower()] or ""]
	local prevKey = prevStatKey
	prevStatKey = key
	if not variants then
		return nil
	end
	-- Вариант выбираем по числу значений, литеральным числам, предыдущей строке и знаку "+"
	local variant, bestScore = nil, -1
	for _, candidate in ipairs(variants) do
		if candidate.pv then
			russian.statContextUsed = true
		end
		if #candidate.s == #tokens then
			local score = (literalsMatch(candidate, tokens) and 100 or 0)
				+ (candidate.pv == nil and 10 or (candidate.pv == prevKey and 20 or 0))
				+ (plusMatches(candidate, tokens) and 1 or 0)
				- (candidate.r[1] and candidate.r[1].t == "" and 50 or 0)
			if score > bestScore then
				variant, bestScore = candidate, score
			end
		end
	end
	if variant then
		-- Значения статов в том виде, как они показаны в английской строке
		local shown, values = { }, { }
		for slot, statIndex in ipairs(variant.s) do
			if type(statIndex) == "number" then
				shown[statIndex] = tokens[slot]
				values[statIndex] = tokenValue(tokens[slot])
			end
		end
		-- Числа нет в английском тексте ("an additional copy"), но значение задано пределом варианта
		for index, limit in ipairs(variant.l) do
			if values[index - 1] == nil and type(limit[1]) == "number" and limit[1] == limit[2] then
				values[index - 1] = limit[1]
				shown[index - 1] = tostring(limit[1])
			end
		end
		-- Строки "reduced"/"less" показывают модуль отрицательного значения
		if not limitsMatch(variant.l, values) and limitsMatch(variant.l, negateValues(values)) then
			values = negateValues(values)
		end
		local line
		if #variant.r == variant.n then
			line = variant.r[variant.i]
		else
			for _, ruLine in ipairs(variant.r) do
				if limitsMatch(ruLine.l, values) then
					line = ruLine
					break
				end
			end
		end
		line = line or variant.r[1]
		-- В английском шаблоне число записано литералом ("Trigger Level 15 ..."), а русский текст
		-- ставит на его место {n}: подставляем число из строки PoB
		local literals = { }
		for slot, statIndex in ipairs(variant.s) do
			if type(statIndex) == "string" then
				t_insert(literals, tokens[slot])
			end
		end
		if #literals > 0 then
			local missing, seen = { }, { }
			for index in line.t:gmatch("{(%d+)[:}]") do
				index = tonumber(index)
				if not shown[index] and not seen[index] then
					seen[index] = true
					t_insert(missing, index)
				end
			end
			table.sort(missing)
			for order, index in ipairs(missing) do
				shown[index] = literals[order]
			end
		end
		return formatTemplate(line.t, shown)
	end
end

-- ============================================================ числительные

-- Формы существительных после чисел: {много, мало (2-4), одно}. Клиентские шаблоны содержат число
-- литералом ("1 секунд"), если английский текст PoB берёт другое число, чем шаблон
local pluralNouns = { }
for _, forms in ipairs({
	{ "врагов", "врага", "врага" }, { "целей", "цели", "цель" }, { "снарядов", "снаряда", "снаряд" },
	{ "зарядов", "заряда", "заряд" }, { "ударов", "удара", "удар" }, { "приспешников", "приспешника", "приспешника" },
	{ "тотемов", "тотема", "тотем" }, { "ловушек", "ловушки", "ловушку" },
}) do
	for _, form in ipairs(forms) do
		pluralNouns[form] = forms
	end
end
-- После этих слов "секунд" - родительный падеж ("в течение 2 секунд", "через 1 секунды")
local secondsGenitive = {
	["течение"] = true, ["течении"] = true, ["после"] = true, ["более"] = true, ["менее"] = true, ["дольше"] = true,
	["меньше"] = true, ["свыше"] = true, ["до"] = true, ["от"] = true, ["без"] = true, ["около"] = true,
}
local secondsAccusative = { ["на"] = true, ["за"] = true, ["каждую"] = true, ["в"] = true, ["через"] = true, ["спустя"] = true }

local function pluralIndex(n)
	local mod100, mod10 = n % 100, n % 10
	if mod100 >= 11 and mod100 <= 14 then
		return 1
	elseif mod10 == 1 then
		return 3
	elseif mod10 >= 2 and mod10 <= 4 then
		return 2
	end
	return 1
end

local function fixPlurals(text)
	if not s_find(text, "%d [\208\209]") then
		return text
	end
	return (s_gsub(text, "()(%d+) ([\208\209][\128-\191\208\209]*)", function(pos, digits, word)
		local before = pos > 1 and s_sub(text, pos - 1, pos - 1) or ""
		if before:match("[%d%.,%-%(+/]") or #digits > 6 then
			return nil
		end
		local prevWord = s_sub(text, 1, pos - 2):match("([\208\209][\128-\191\208\209]*)%s*$")
		local n = tonumber(digits)
		local index = pluralIndex(n)
		if prevWord == "из" then
			return nil
		end
		if word:match("^секунд") then
			-- Правим только заведомые ошибки: "1 секунд", "2 секунда", "5 секунды" (падеж по контексту)
			if index == 3 and word == "секунд" then
				return digits .. " " .. (secondsGenitive[prevWord] and "секунды" or (secondsAccusative[prevWord] and "секунду" or "секунда"))
			elseif index == 2 and (word == "секунда" or word == "секунду" or (word == "секунд" and not secondsGenitive[prevWord])) then
				return digits .. " секунды"
			elseif index == 1 and (word == "секунда" or word == "секунду" or word == "секунды") then
				return digits .. " секунд"
			end
			return nil
		end
		local forms = pluralNouns[word]
		-- "1 цели"/"1 врага" допустимы (родительный и винительный падеж): правим только явные ошибки.
		-- Слово с "(-ов)" после него - клиентская запись обеих форм, её не трогаем
		if forms and forms[index] ~= word and not (index == 3 and word == forms[2])
			and s_sub(text, pos + #digits + 1 + #word, pos + #digits + 1 + #word) ~= "(" then
			return digits .. " " .. forms[index]
		end
	end))
end

-- ============================================================ общий перевод строк

local missing = { }
local missingDirty = false

local function noteMissing(text)
	if not missing[text] and #text > 1 and text:match("%a%a") then
		missing[text] = true
		missingDirty = true
	end
end

local lookup

-- Строки интерфейса с числами: в словаре записаны с "#" или "{0}" на месте чисел ("Downloading #/#")
local function templateLookup(body)
	local key, tokens = normalizeNumbers(body)
	if #tokens == 0 then
		return nil
	end
	local template = uiStrings[key] or names[key]
	if template then
		local index = 0
		return (s_gsub(template, "#", function()
			index = index + 1
			return tokens[index] or "#"
		end))
	end
	local index = -1
	local braced = s_gsub(key, "#", function()
		index = index + 1
		return "{" .. index .. "}"
	end)
	template = uiStrings[braced] or names[braced]
	if template then
		return (s_gsub(template, "{(%d+)}", function(i)
			return tokens[tonumber(i) + 1] or "{" .. i .. "}"
		end))
	end
end


-- Многие моды в клиенте содержат название умения/пассивки/предмета параметром ("Allocates {0} if..."),
-- в словаре статов такая строка записана с "#" на месте названия. Подменяем известное название
-- (подпоследовательность слов, которая есть в Names) числовой меткой и переводим как обычный стат.
local NAME_MARK = "987654321"
local function translateStatNamed(body)
	local words = { }
	for word in body:gmatch("%S+") do
		t_insert(words, word)
	end
	for len = math.min(7, #words), 1, -1 do
		for first = 1, #words - len + 1 do
			if words[first]:match("^[%u]") then
				local span = t_concat(words, " ", first, first + len - 1)
				local trimmed = span:gsub("[,%.]$", "")
				local ru = names[trimmed]
				-- В клиентских шаблонах уже есть слова "камнем поддержки": приставка названия не нужна
				ru = ru and (s_gsub(s_gsub(ru, "^Поддержка:%s*", ""), "^(Пробуждённый %- )Поддержка:%s*", "%1"))
				if ru and #trimmed >= 4 then
					local rest = { }
					for i = 1, first - 1 do t_insert(rest, words[i]) end
					t_insert(rest, NAME_MARK .. (span:match("[,%.]$") or ""))
					for i = first + len, #words do t_insert(rest, words[i]) end
					local joined = t_concat(rest, " ")
					local result = translateStat(joined) or templateLookup(joined)
					if result then
						return (s_gsub(result, NAME_MARK, function() return ru end))
					end
				end
			end
		end
	end
end

-- Первая буква русской строки в нижний регистр (для вставки после "Пока ..., ")
local function lowerFirst(s)
	local b1, b2 = s:byte(1, 2)
	if b1 == 0xD0 and b2 and b2 >= 0x90 and b2 <= 0x9F then
		return "\208" .. string.char(b2 + 32) .. s_sub(s, 3)
	elseif b1 == 0xD0 and b2 and b2 >= 0xA0 and b2 <= 0xAF then
		return "\209" .. string.char(b2 - 32) .. s_sub(s, 3)
	end
	return s
end

-- Верхний регистр кириллицы (UTF-8): а-п = D0 B0-BF, р-я = D1 80-8F, ё = D1 91
local function upperCyr(s)
	return (s_gsub(s, "([\208\209])([\128-\191])", function(a, b)
		local c1, c2 = a:byte(), b:byte()
		if c1 == 0xD0 and c2 >= 0xB0 then
			return "\208" .. string.char(c2 - 32)
		elseif c1 == 0xD1 and c2 <= 0x8F then
			return "\208" .. string.char(c2 + 32)
		elseif c1 == 0xD1 and c2 == 0x91 then
			return "\208\129"
		end
	end))
end

-- Название умения/камня; у камней поддержки в строках модов нет слова "Support" в клиентском тексте
local function skillName(name)
	local base = name:match("^(.-) Support$")
	local ru = (base and names[base]) or names[name]
	if not ru then
		-- В клиенте у поддержек название вида "Поддержка: Усилитель": слово "Поддержка" не нужно
		local support = names[name .. " Support"]
		ru = support and support:gsub("^[^:]+:%s*", "")
	end
	return ru
end

-- Тексты данных PoB, которых нет в клиенте: источники предметов, варианты уникальных предметов
local sourceConnectors = { { " or ", " или " }, { " and ", " и " }, { " in ", " в " }, { " during ", " во время " } }
local sourceParens = { ["Uber"] = "Убер", ["Uber Uber"] = "Убер-убер" }

local leagueNames = {
	["Talisman Standard"] = "Талисман (Standard)", ["Talisman Hardcore"] = "Талисман (Hardcore)", ["Nemesis"] = "Немезида",
	["Domination"] = "Господство", ["Covens"] = "Ковены", ["Warbands"] = "Военные отряды", ["Tempest"] = "Буря",
	["Ancestor"] = "Предки", ["Bloodlines"] = "Родословные", ["Mercenaries of Trarthus"] = "Наёмники Трартуса",
}

local translateSourceText
translateSourceText = function(text)
	local ru = lookup(text)
	if ru then
		return ru
	end
	local base, paren = text:match("^(.-)%s*(%b())$")
	if base and base ~= "" then
		local inner = paren:sub(2, -2)
		local ruInner = sourceParens[inner] or lookup(inner) or inner:gsub("^Level ", "Уровень ")
		return translateSourceText(base) .. " (" .. ruInner .. ")"
	end
	for _, connector in ipairs(sourceConnectors) do
		local from, to = s_find(text, connector[1], 1, true)
		if from then
			return translateSourceText(s_sub(text, 1, from - 1)) .. connector[2] .. translateSourceText(s_sub(text, to + 1))
		end
	end
	return text
end

local function sourceRule(pattern, label)
	return { pattern, function(rest)
		return label .. translateSourceText(rest)
	end }
end

-- Названия вариантов предметов ("Pre 3.25.0", "Boots / Hallow", "(Witch) Heart of Destruction", "X (Low Level)")
local function translateVariantPart(text)
	return lookup(text) or skillName(text) or text
end

-- Строки модов, собираемые из шаблона и названия умения (в клиенте название подставляется
-- отдельным параметром, поэтому в словаре статов такие строки не находятся по тексту)
local compositeRules = {
	{ "^Socketed Gems are Supported by [Ll]evel (%S+) (.+)$", function(lvl, gem)
		local ru = skillName(gem)
		return ru and ("Размещённые камни усилены камнем " .. ru .. " " .. lvl .. " уровня")
	end },
	{ "^Skills Socketed in your (.-) are Supported by [Ll]evel (%S+) (.+)$", function(slot, lvl, gem)
		local ru, ruSlot = skillName(gem), names[slot]
		return ru and ruSlot and ("Умения в слоте «" .. ruSlot .. "» усилены камнем " .. ru .. " " .. lvl .. " уровня")
	end },
	{ "^Skills granted by your Passive Tree are Supported by [Ll]evel (%S+) (.+)$", function(lvl, gem)
		local ru = skillName(gem)
		return ru and ("Умения от древа пассивных умений усилены камнем " .. ru .. " " .. lvl .. " уровня")
	end },
	{ "^([%+%-]?%S+) to Level of all (.+) Gems$", function(num, gem)
		local ru = names[gem]
		return ru and (num .. " к уровню всех камней умения " .. ru)
	end },
	-- Описания флаконов, которые PoB собирает сам
	{ "^Recovers (%d+) (Life) instantly$", function(amount)
		return "Восстанавливает " .. amount .. " здоровья мгновенно"
	end },
	{ "^Recovers (%d+) (Mana) instantly$", function(amount)
		return "Восстанавливает " .. amount .. " маны мгновенно"
	end },
	{ "^Recovers (%d+) Life and (%d+) Mana over (%S+) Seconds$", function(life, mana, seconds)
		return "Восстанавливает " .. life .. " здоровья и " .. mana .. " маны за " .. seconds .. " сек."
	end },
	{ "^Upgrades to (.-) using (.+)$", function(item, how)
		return "Улучшается до «" .. translateSourceText(item) .. "» с помощью «" .. translateSourceText(how) .. "»"
	end },
	{ "^Upgrades to (.-) via (.+)$", function(item, how)
		return "Улучшается до «" .. translateSourceText(item) .. "» с помощью «" .. translateSourceText(how) .. "»"
	end },
	sourceRule("^Drops from (.+)$", "Выпадает с — "),
	sourceRule("^Drop from (.+)$", "Выпадает с — "),
	sourceRule("^Drops in (.+)$", "Выпадает в — "),
	sourceRule("^Opening (.+)$", "Открытие — "),
	sourceRule("^Reward from (.+)$", "Награда — "),
	sourceRule("^Obtained from (.+)$", "Получение — "),
	sourceRule("^Purchase from (.+)$", "Покупка — "),
	sourceRule("^Created from (.+)$", "Создаётся из — "),
	sourceRule("^Steal from (.+)$", "Кража — "),
	{ "^Upgraded from (.-) using (.+)$", function(item, how)
		return "Улучшение из «" .. translateSourceText(item) .. "» с помощью «" .. translateSourceText(how) .. "»"
	end },
	{ "^Upgraded from (.-) via (.+)$", function(item, how)
		return "Улучшение из «" .. translateSourceText(item) .. "» с помощью «" .. translateSourceText(how) .. "»"
	end },
	{ "^Use Vaal Orb on (.+)$", function(item)
		return "Использовать «" .. (lookup("Vaal Orb") or "Vaal Orb") .. "» на " .. translateSourceText(item)
	end },
	{ "^Pre ([%d%.]+)$", function(version)
		return "До " .. version
	end },
	{ "^Pre ([%d%.]+) %((.+)%)$", function(version, rest)
		return "До " .. version .. " (" .. translateVariantPart(rest) .. ")"
	end },
	{ "^(.-) %(Pre ([%d%.]+)%)$", function(rest, version)
		return translateVariantPart(rest) .. " (до " .. version .. ")"
	end },
	{ "^Current$", function()
		return "Текущая"
	end },
	{ "^Current %- (.+)$", function(rest)
		return "Текущая - " .. translateVariantPart(rest)
	end },
	{ "^(.-) %(Low Level%)$", function(rest)
		return translateVariantPart(rest) .. " (низкий уровень)"
	end },
	{ "^(.-) %(High Level%)$", function(rest)
		return translateVariantPart(rest) .. " (высокий уровень)"
	end },
	{ "^%((%a+)%) (.+)$", function(class, rest)
		local ruClass = lookup(class)
		return ruClass and ("(" .. ruClass .. ") " .. translateVariantPart(rest))
	end },
	{ "^([%a ]+) / (.+)$", function(slot, rest)
		local ruSlot = lookup(slot)
		return ruSlot and (ruSlot .. " / " .. translateVariantPart(rest))
	end },
	-- Клиентский шаблон "Grants Level {1} {0}" = "Дарует {0} {1} уровня"
	{ "^Grants Level (%S+) (.+)$", function(lvl, gem)
		local ru = names[gem]
		return ru and ("Дарует " .. ru .. " " .. lvl .. " уровня")
	end },
	-- Ограничения татуировок/рунограмм и зачарования кластерных самоцветов: шаблон клиента + перевод остатка
	{ "^Limited to (.+)$", function(rest)
		local ru = lookup(rest)
		return ru and ("Максимум " .. ru)
	end },
	{ "^Added Small Passive Skills grant: (.+)$", function(rest)
		local ru = lookup(rest)
		return ru and ("Добавленные малые пассивные умения даруют: " .. ru)
	end },
	-- Подсказки сравнения предметов: слот подставляется в шаблон
	{ "^Equipping this item in (.+) will give you:$", function(slot)
		return "Если надеть этот предмет в слот «" .. (lookup(slot) or slot) .. "», вы получите:"
	end },
	{ "^Removing this item from (.+) will give you:$", function(slot)
		return "Если снять этот предмет из слота «" .. (lookup(slot) or slot) .. "», вы получите:"
	end },
	-- "[+7 (+0.0%) per point]" в подсказках узлов древа
	{ "^%[(.-) per point%]$", function(inner)
		return "[" .. inner .. " за единицу]"
	end },
	{ "^%(replacing (.+)%)$", function(name)
		return "(заменяет " .. (lookup(name) or name) .. ")"
	end },
	-- Баффы от тотемов в списках "Ауры и баффы": "Totem Grace" (PoB дописывает "Totem " к названию)
	{ "^Totem (.+)$", function(name)
		local ru = skillName(name)
		return ru and (ru .. " (тотем)")
	end },
	{ "^Grants Summon (.+)$", function(gem)
		local ru = names["Summon " .. gem] or names[gem]
		return ru and ("Дарует умение " .. ru)
	end },
}

-- Условия-приставки вида "While a Unique Enemy is in your Presence, {0}": ключи словаря с "{0}" в конце
local prefixRules = { }
for _, dict in ipairs({ uiStrings, names }) do
	for key, value in pairs(dict) do
		local prefix = key:match("^([^{}]+, )%{0%}$")
		local ruPrefix = prefix and value:match("^(.-)%{0%}$")
		if ruPrefix then
			t_insert(prefixRules, { prefix, ruPrefix })
		end
	end
end

-- Составные строки; возвращает перевод или nil
local function translateComposite(body)
	for _, rule in ipairs(compositeRules) do
		local r = { body:match(rule[1]) }
		if r[1] then
			local res = rule[2](unpack(r))
			if res then
				return res
			end
		end
	end
	for _, rule in ipairs(prefixRules) do
		if s_sub(body, 1, #rule[1]) == rule[1] then
			local rest = lookup(s_sub(body, #rule[1] + 1))
			if rest then
				return rule[2] .. lowerFirst(rest)
			end
		end
	end
	-- "Подпись (+1.2%)": изменение характеристик в подсказках дерева и предметов
	local withoutParen, paren = body:match("^(.-) (%([%+%-]?[%w%.,]+%%%))$")
	if withoutParen then
		local ru = lookup(withoutParen)
		if ru then
			return ru .. " " .. paren
		end
	end
	-- "+1,234.5 Подпись", "+inf Подпись"
	local num, label = body:match("^([%+%-]?[%d,]*%.?%d+%%?) (%a.-)$")
	if not num then
		num, label = body:match("^([%+%-]?inf) (%a.-)$")
		num = num and num:gsub("inf", "\226\136\158")
	end
	if num then
		local ru = lookup(label)
		if ru then
			return num .. " " .. ru
		end
	end
	-- "Maxarius (Transcendence)": части в скобках переводятся отдельно
	local outer, inner = body:match("^([^%(]-)%s+%(([^%)]+)%)$")
	if outer and not s_find(inner, "%d") then
		local ruOuter, ruInner = lookup(outer), lookup(inner)
		if ruOuter and ruInner then
			return ruOuter .. " (" .. ruInner .. ")"
		end
	end
	-- Названия свойств-зачарований: "Enchantment A and B"
	local enchantBody = body:match("^Enchantment (.+)$")
	if enchantBody then
		local out = { }
		for part in (enchantBody .. " and "):gmatch("(.-) and ") do
			local ru = lookup(part)
			if not ru then
				out = nil
				break
			end
			t_insert(out, ru)
		end
		if out then
			return "Зачарование: " .. t_concat(out, " и ")
		end
	end
	-- "Строка 1/Строка 2": строки мода-зачарования, склеенные PoB в одну
	if s_find(body, "/", 1, true) and not s_find(body, "%s/%s") then
		local out = { }
		for part in (body .. "/"):gmatch("(.-)/") do
			local ru = lookup(part)
			if not ru then
				out = nil
				break
			end
			t_insert(out, ru)
		end
		if out then
			return t_concat(out, "/")
		end
	end
	-- Вариант камня ваал "Vaal Blade Flurry of Incision": в клиенте нет, стиль клиента - название
	-- обычного варианта и слово "ваал" в конце
	local vaalName = body:match("^Vaal (.+)$")
	if vaalName and names[vaalName] then
		return names[vaalName] .. " ваал"
	end
	-- "Summon Chaos Golem of the Maelstrom": база и суффикс "of ..." переводятся отдельно
	local prefixPart, suffixPart = body:match("^(.-) (of .+)$")
	if prefixPart and names[prefixPart] and names[suffixPart] then
		return names[prefixPart] .. " " .. names[suffixPart]
	end
	-- Название камня без слова "Support"/вариант "Vaal X of Y"
	local supportName = names[body .. " Support"]
	if supportName then
		return supportName
	end
	-- Подписи из Data/ModMap.lua: "Короткая подпись<много пробелов>описание обрезки<Название>"
	local first, rest = body:match("^(.-)%s%s%s%s%s%s%s%s+(.*)$")
	if first then
		local ruFirst = lookup(first)
		if ruFirst then
			for i = 1, #rest do
				local prev, cur = rest:sub(i - 1, i - 1), rest:sub(i, i)
				if i == 1 or (prev:match("%l") and (cur:match("%u") or rest:sub(i, i + 2) == "of ")) then
					local ruName = lookup(rest:sub(i))
					if ruName then
						return ruFirst .. " (" .. ruName .. ")"
					end
				end
			end
			return ruFirst
		end
	end
	-- ВЕРХНИЙ РЕГИСТР ("RARE", "COLD"): переводим как обычное слово и поднимаем регистр
	if #body >= 3 and body == body:upper() and body:match("^%u[%u%s]+$") then
		local ru = uiStrings[body:sub(1, 1) .. body:sub(2):lower()] or names[body:sub(1, 1) .. body:sub(2):lower()]
		if ru then
			return upperCyr(ru)
		end
	end
	-- Название предмета: "Имя, База" (имя редкого предмета - текст игры, переводим базу)
	-- и магический "Приставка База суффикс"
	local itemName, itemBase = body:match("^(.-), ([^,]+)$")
	if itemBase and data and data.itemBases and data.itemBases[itemBase] and names[itemBase] then
		return (uiStrings[itemName] or names[itemName] or namesFold[foldKey(itemName)] or itemName) .. ", " .. names[itemBase]
	end
	if data and data.itemBases and not s_find(body, "[%d%(%)%%:]") then
		local words = { }
		for word in body:gmatch("%S+") do
			t_insert(words, word)
		end
		for len = math.min(5, #words), 2, -1 do
			for first = 1, #words - len + 1 do
				local base = t_concat(words, " ", first, first + len - 1)
				if data.itemBases[base] and names[base] then
					local before = t_concat(words, " ", 1, first - 1)
					local after = t_concat(words, " ", first + len)
					local ruBefore = before == "" and "" or ((context.affix[before] or names[before]) and ((context.affix[before] or names[before]) .. " "))
					local ruAfter = after == "" and "" or ((context.affix[after] or names[after]) and (" " .. (context.affix[after] or names[after])))
					if ruBefore and ruAfter then
						return ruBefore .. names[base] .. ruAfter
					end
				end
			end
		end
	end
	-- "Огонь, Холод": перечисления названий и тегов
	if s_find(body, ", ", 1, true) then
		local out = { }
		for part in (body .. ", "):gmatch("(.-), ") do
			-- Теги камней ("Spell, Duration") переводятся по таблице тегов, а не общим словарём
			local ru = context.tag[part] or lookup(part)
			if not ru then
				return nil
			end
			t_insert(out, ru)
		end
		return t_concat(out, ", ")
	end
end

-- Перевод фрагмента без пробелов по краям и без цветовых кодов; nil, если не нашли
local baseLookup
baseLookup = function(body)
	if body == "" or not body:match("%a") then
		return nil
	end
	local result = uiStrings[body]
	if not result then
		-- Описания статов клиента точнее общего словаря: в Names те же английские фразы бывают взяты
		-- из других таблиц с иной формулировкой ("Chance to Block Spell Damage is doubled")
		local stat = translateStat(body)
		-- Пустой результат - строка, чей перевод целиком стоит в соседней строке многострочного мода
		if stat == "" or (stat and s_find(stat, "[\208\209]")) then
			result = stat
		end
		result = result or names[body] or namesFold[foldKey(body)]
	end
	if not result then
		-- Название камня поддержки в PoB без слова "Support" ("Greater Chain"): иначе подстановка
		-- названия внутри шаблона "Greater {0}" даст "Крупная часть тела: Цепь"
		local support = names[body .. " Support"]
		result = support and (s_gsub(support, "^Поддержка:%s*", ""))
	end
	result = result or translateStatNamed(body)
	local average, minimum = body:match("^Flask uptime: (%S+) average, (%S+) minimum$")
	if average then
		result = "Время действия флакона: " .. average .. " в среднем, " .. minimum .. " минимум"
	end
	if not result then
		-- "Exclusive to: Domination, Nemesis" - прошлые лиги из данных PoB
		local leagues = body:match("^Exclusive to: (.+)$")
		if leagues then
			local out = { }
			for league in (leagues .. ", "):gmatch("(.-), ") do
				t_insert(out, leagueNames[league] or lookup(league) or league)
			end
			result = (uiStrings["Exclusive to"] or "Exclusive to") .. ": " .. t_concat(out, ", ")
		end
	end
	result = result or templateLookup(body)
	if not result then
		-- "Подпись: значение"
		local label, sep, value = body:match("^(.-)(:%s*)(.*)$")
		if label and label ~= "" and not s_find(value, "%s%s%s%s%s%s%s%s") then
			local trLabel = lookup(label)
			if trLabel then
				local trValue = value
				if value ~= "" then
					trValue = lookup(value)
					if not trValue and s_find(value, "\n", 1, true) then
						-- Список строк после подписи ("Usage Tips:\n- ...\n- ...")
						local out = { }
						for line in (value .. "\n"):gmatch("([^\n]*)\n") do
							local lead, rest = line:match("^(%s*)(.-)%s*$")
							out[#out + 1] = lead .. (lookup(rest) or rest)
						end
						trValue = t_concat(out, "\n")
					end
				end
				result = trLabel .. sep .. (trValue or value)
			end
		end
	end
	return result or translateComposite(body)
end

-- Подсказки выбора аффикса ("Affix: Tier 2 (Chilled)"): название приставки/суффикса берём из Mods клиента
lookup = function(body)
	local result = baseLookup(body)
	if result and s_sub(body, 1, 7) == "Affix: " then
		local name = body:match("^Affix: Tier %d+ %((.+)%)$") or body:match("^Affix: (.+)$")
		local ruAffix = name and context.affix[name]
		local old = ruAffix and baseLookup(name)
		if old and old ~= ruAffix then
			local from, to = s_find(result, old, 1, true)
			if from then
				result = s_sub(result, 1, from - 1) .. ruAffix .. s_sub(result, to + 1)
			end
		end
	end
	return result
end

-- Перевод фрагмента без цветовых кодов; quiet - не записывать промахи в Missing.txt
local translateSegment
translateSegment = function(text, quiet)
	local lead, body, trail = text:match("^(%s*)(.-)(%s*)$")
	if body == "" or not body:match("%a") then
		return text, true
	end
	local result = lookup(body)
	if not result and s_find(body, "\n", 1, true) then
		-- Многострочный текст (подсказки, сообщения): каждая строка отдельно
		local lines, allOk = { }, true
		for line in (body .. "\n"):gmatch("([^\n]*)\n") do
			local ru, ok = translateSegment(line, quiet)
			t_insert(lines, ru)
			allOk = allOk and ok
		end
		return lead .. t_concat(lines, "\n") .. trail, allOk
	end
	if not result then
		if not quiet then
			noteMissing(body)
		end
		return text, false
	end
	return lead .. result .. trail, true
end

local cache = { }
local cacheSize = 0

-- Переводит строку целиком, сохраняя цветовые коды ^7 и ^xRRGGBB
local translate
function russian.Translate(text)
	if type(text) ~= "string" or text == "" then
		return text
	end
	local cached = cache[text]
	if cached then
		return cached
	end
	russian.statContextUsed = false
	local result
	local head, tail = text:match("^(.-)(%s*%([^()]*[\208\209][^()]*%))$")
	if head and head ~= "" and not s_find(head, "[\208\209]") then
		-- Английская фраза с русской припиской в скобках
		result = translate(head) .. s_gsub(tail, "%(replacing ", "(заменяет ")
	elseif s_find(text, "[\208\209]") and s_find(text, "(replacing ", 1, true) then
		result = (s_gsub(text, "%(replacing ", "(заменяет "))
	elseif s_find(text, "[\208\209]") or not s_find(text, "%a") then
		-- Уже по-русски или без слов
		result = text
	else
		local parts = { }
		local segments = { }
		local allOk = true
		local pos = 1
		while true do
			local s, e = s_find(text, "%^x%x%x%x%x%x%x", pos)
			local s2, e2 = s_find(text, "%^%d", pos)
			if s2 and (not s or s2 < s) then
				s, e = s2, e2
			end
			if not s then
				break
			end
			local seg, ok = translateSegment(s_sub(text, pos, s - 1), true)
			t_insert(segments, s_sub(text, pos, s - 1))
			t_insert(parts, seg)
			allOk = allOk and ok
			t_insert(parts, s_sub(text, s, e))
			pos = e + 1
		end
		local seg, ok = translateSegment(s_sub(text, pos), true)
		t_insert(segments, s_sub(text, pos))
		t_insert(parts, seg)
		allOk = allOk and ok
		result = t_concat(parts)
		local lettered = 0
		for _, segment in ipairs(segments) do
			if s_find(segment, "%a%a%a") then
				lettered = lettered + 1
			end
		end
		if lettered >= 2 then
			-- "Herald of Ash's base ^xB97123Burning ^7damage": по сегментам получится мешанина
			local plain = s_gsub(s_gsub(text, "%^x%x%x%x%x%x%x", ""), "%^%d", "")
			local wholeResult, wholeOk = translateSegment(plain, true)
			if wholeOk then
				result = (text:match("^(%^x%x%x%x%x%x%x)") or text:match("^(%^%d)") or "") .. wholeResult
				allOk = true
			end
		end
		if not allOk then
			-- Цветовой код может разрезать фразу ("^x7070FFМана ^7spent Recently"): переводим
			-- строку без кодов и оставляем только код в начале
			local plain = s_gsub(s_gsub(text, "%^x%x%x%x%x%x%x", ""), "%^%d", "")
			local wholeResult, wholeOk = translateSegment(plain, true)
			if wholeOk and wholeResult ~= plain then
				result = (text:match("^(%^x%x%x%x%x%x%x)") or text:match("^(%^%d)") or "") .. wholeResult
			else
				for _, segment in ipairs(segments) do
					translateSegment(segment, false)
				end
			end
		end
	end
	if cacheSize > 50000 then
		cache = { }
		cacheSize = 0
	end
	result = fixPlurals(result)
	if not russian.statContextUsed then
		cache[text] = result
		cacheSize = cacheSize + 1
	end
	return result
end

translate = russian.Translate
russian.NormalizeNumbers = normalizeNumbers
russian.FormatTemplate = formatTemplate

-- ============================================================ перехват вывода

-- Пока > 0, текст выводится как есть (например, содержимое полей ввода)
russian.suspend = 0

local drawString = DrawString
local drawStringWidth = DrawStringWidth
local drawStringCursorIndex = DrawStringCursorIndex

-- Если задано, текст шире этой ширины выводится меньшим шрифтом (подписи кнопок)
russian.fitWidth = nil
-- Dev-only: отчёт о кнопках с ужатым текстом (заполняется при POB_RU_SHOTS)
russian.fitReport = os.getenv("POB_RU_SHOTS") and { } or nil

-- Размеры, для которых в SimpleGraphic/Fonts есть атласы: любой другой размер движок масштабирует
-- (мыло и рваные интервалы между буквами), поэтому уменьшаем только до этих значений
local atlasHeights = { 10, 12, 14, 16, 18, 20, 22, 24, 26, 28, 32, 36, 40, 48, 56, 64 }

-- Самый крупный размер атласа не больше height, при котором текст влезает в maxWidth (минимум 10)
local function fitHeight(height, font, text, maxWidth)
	local fit = math.min(atlasHeights[1], height)
	for i = #atlasHeights, 1, -1 do
		local h = atlasHeights[i]
		if h <= height then
			fit = h
			if drawStringWidth(h, font, text) <= maxWidth then
				break
			end
		end
	end
	return fit
end

function DrawString(left, top, align, height, font, text)
	if russian.suspend == 0 then
		text = translate(text)
	end
	local fitWidth = russian.fitWidth
	if fitWidth and type(text) == "string" and drawStringWidth(height, font, text) > fitWidth then
		local fit = fitHeight(height, font, text, fitWidth)
		if russian.fitReport then
			russian.fitReport[text] = { height, fit, fitWidth, drawStringWidth(height, font, text) }
		end
		top = top + math.floor((height - fit) / 2)
		height = fit
	elseif align == "RIGHT_X" and type(text) == "string" then
		-- Подпись, выровненная по правому краю, не должна уходить за левый край экрана
		local width = drawStringWidth(height, font, text)
		if left - width < 0 then
			local fit = fitHeight(height, font, text, left)
			top = top + math.floor((height - fit) / 2)
			height = fit
		end
	end
	return drawString(left, top, align, height, font, text)
end

function DrawStringWidth(height, font, text)
	if russian.suspend == 0 then
		text = translate(text)
	end
	return drawStringWidth(height, font, text)
end

function DrawStringCursorIndex(height, font, text, cursorX, cursorY)
	if russian.suspend == 0 then
		text = translate(text)
	end
	return drawStringCursorIndex(height, font, text, cursorX, cursorY)
end

-- Переносим строки уже переведёнными, иначе разбиение по английскому тексту рвёт фразы
local wrapString = main.WrapString
function main:WrapString(str, height, width)
	return wrapString(self, translate(str), height, width)
end

-- Нижний регистр кириллицы (UTF-8)
local function lowerCyr(s)
	return (s_gsub(s_gsub(s, "\208([\144-\175])", function(b)
		local c = b:byte()
		if c <= 0x9F then
			return "\208" .. string.char(c + 32)
		end
		return "\209" .. string.char(c - 32)
	end), "\208\129", "\209\145"))
end

-- Поля ввода: подпись переводим, содержимое - нет. Исключение: названия камней и метка группы
-- показываются по-русски, пока поле не редактируется (внутри PoB значение остаётся английским)
LoadModule("Classes/EditControl")
local editClass = common.classes.EditControl
local editDraw = editClass.Draw
function editClass:Draw(...)
	local prompt, placeholder, buf = self.prompt, self.placeholder, self.buf
	self.prompt = prompt and translate(prompt)
	self.placeholder = placeholder and translate(placeholder)
	if buf and buf ~= "" and not self.hasFocus and (self.gems or prompt == "Label") then
		self.buf = translate(buf)
	end
	russian.suspend = russian.suspend + 1
	local ok, err = pcall(editDraw, self, ...)
	russian.suspend = russian.suspend - 1
	self.prompt, self.placeholder, self.buf = prompt, placeholder, buf
	if not ok then
		error(err, 0)
	end
end

-- Поиск камня по русскому названию: на время построения списка подставляем русские названия
-- Класс GemSelectControl тянет данные игры, поэтому подключаем его к первому кадру
function russian.PatchGemSelect()
	LoadModule("Classes/GemSelectControl")
	local gemSelectClass = common.classes.GemSelectControl
	local gemCtor = gemSelectClass.GemSelectControl
	rawset(gemSelectClass, "GemSelectControl", function(self, ...)
		local ret = gemCtor(self, ...)
		-- В поиске разрешаем кириллицу
		self.filter = "^ %a':\128-\255-"
		self.filterPattern = "[" .. self.filter .. "]"
		return ret
	end)
	local gemBuildList = gemSelectClass.BuildList
	function gemSelectClass:BuildList(buf)
		if not buf or not s_find(buf, "[\208\209]") then
			return gemBuildList(self, buf)
		end
		local saved = { }
		for _, gemData in pairs(self.gems) do
			if saved[gemData] == nil then
				saved[gemData] = gemData.name
				gemData.name = lowerCyr(translate(gemData.name))
			end
		end
		local ok, err = pcall(gemBuildList, self, lowerCyr(buf))
		for gemData, name in pairs(saved) do
			gemData.name = name
		end
		if not ok then
			error(err, 0)
		end
	end
end

-- Названия камней из PoB (data.gems) сверяем с клиентскими по id: общий словарь по тексту путает
-- "Berserk"/"Blight"/"Annihilation" с другими терминами. У камней поддержки в PoB нет слова "Support",
-- поэтому и приставку "Поддержка: " опускаем (в строках модов клиент тоже пишет "камнем поддержки X")
function russian.RegisterGemNames()
	if not (data and data.gems) then
		return
	end
	for id, gem in pairs(data.gems) do
		local ru = context.gem[id]
		if ru and gem.name then
			ru = s_gsub(ru, "^Поддержка:%s*", "")
			names[gem.name] = ru
			namesFold[foldKey(gem.name)] = ru
		end
	end
	cache = { }
	cacheSize = 0
end

-- Название узла древа по его id: в клиенте у разных узлов с одним английским названием бывают разные
-- русские ("Accuracy" - "Точность"/"Меткость"), поэтому общий словарь по тексту не подходит
function russian.NodeName(id, node)
	if node and (node.type == "ClassStart" or node.type == "AscendClassStart") then
		return nil
	end
	local byId = context.node[id]
	-- Легион и кластерные самоцветы подменяют данные узла: id совпадает, название другое
	if byId and (not node or byId[1] == node.dn) then
		return byId[2]
	end
	return node and context.nodeByName[node.dn]
end

-- Узлы кластерных самоцветов и Легиона не имеют id клиента: ищем по английскому названию
function russian.NodeNameByEnglish(name)
	return context.nodeByName[name]
end

-- На время вывода названия узла подставляем в node.dn русское название: остальной код PoB ищет узлы
-- по английскому dn, поэтому возвращаем его сразу после вызова
function russian.PatchTreeNames()
	LoadModule("Classes/PassiveTreeView")
	local viewClass = common.classes.PassiveTreeView
	for _, method in ipairs({ "AddNodeName", "AddCompareNodeName" }) do
		local original = viewClass[method]
		if original then
			viewClass[method] = function(self, tooltip, node, ...)
				local ru = node and node.dn and russian.NodeName(node.skill or node.id, node)
				if not ru then
					return original(self, tooltip, node, ...)
				end
				local dn = node.dn
				node.dn = ru
				local ok, err = pcall(original, self, tooltip, node, ...)
				node.dn = dn
				if not ok then
					error(err, 0)
				end
			end
		end
	end
end

-- Кнопки имеют фиксированную ширину: длинную русскую подпись ужимаем по ширине
LoadModule("Classes/ButtonControl")
local buttonClass = common.classes.ButtonControl
local buttonDraw = buttonClass.Draw
function buttonClass:Draw(...)
	local width = self:GetSize()
	local prevFit = russian.fitWidth
	russian.fitWidth = width - 4
	local ok, err = pcall(buttonDraw, self, ...)
	russian.fitWidth = prevFit
	if not ok then
		error(err, 0)
	end
end

-- ============================================================ непереведённые строки

function russian.SaveMissing()
	if not missingDirty then
		return
	end
	local list = { }
	for text in pairs(missing) do
		t_insert(list, text)
	end
	table.sort(list)
	local out = io.open("Russian/Missing.txt", "w")
	if out then
		out:write(t_concat(list, "\n"), "\n")
		out:close()
		missingDirty = false
	end
end

local launchExit = launch.OnExit
function launch:OnExit(...)
	russian.SaveMissing()
	return launchExit(self, ...)
end

local launchFrame = launch.OnFrame
local nextSave = 0
local firstFrame = true
function launch:OnFrame(...)
	if firstFrame then
		-- К первому кадру main:Init уже загрузил данные игры
		firstFrame = false
		local ok, err = pcall(russian.PatchGemSelect)
		if not ok then
			ConPrintf("Russian: поиск камней: %s", tostring(err))
		end
		local ok, err = pcall(russian.RegisterGemNames)
		if not ok then
			ConPrintf("Russian: названия камней: %s", tostring(err))
		end
		ok, err = pcall(russian.PatchTreeNames)
		if not ok then
			ConPrintf("Russian: названия узлов: %s", tostring(err))
		end
		if russian.SelfTestItems then
			local ok, err = pcall(russian.SelfTestItems)
			if not ok then
				ConPrintf("Russian: самопроверка предметов: %s", tostring(err))
			end
		end
	end
	if GetTime() >= nextSave then
		nextSave = GetTime() + 5000
		russian.SaveMissing()
	end
	return launchFrame(self, ...)
end

-- Самопроверка: если есть SelfTest/input.txt, переводим каждую строку и пишем пары в output.tsv
local selfTestInput = io.open("Russian/SelfTest/input.txt", "r")
if selfTestInput then
	local out = io.open("Russian/SelfTest/output.tsv", "w")
	for line in selfTestInput:lines() do
		out:write(line, "\t", translate(line), "\n")
	end
	out:close()
	selfTestInput:close()
end

-- Импорт предметов, скопированных в русском клиенте
LoadModule("Russian/ItemImport", russian)

local function count(t)
	local n = 0
	for _ in pairs(t) do
		n = n + 1
	end
	return n
end
ConPrintf("Russian: интерфейс %d, названий %d, шаблонов статов %d", count(uiStrings), count(names), count(statDescriptions))

-- Dev-only: скриптовые скриншоты (POB_RU_SHOTS=<каталог>), см. Russian/Shots.lua
if os.getenv("POB_RU_SHOTS") then
	LoadModule("Russian/Shots", russian, main)
end

return russian
