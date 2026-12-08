-- Path of Building: русская локализация
--
-- Module: Russian UIFixes
-- Исправления интерфейса поверх апстримных классов (без правки апстримных файлов):
--   1. шаблонные строки, собираемые в Lua ("Active Skill #1:", "Remove %s", "Level 78 Witch");
--   2. поиск по русскому тексту (древо, база предметов, конфигурация, список билдов);
--   3. подгонка ширины подписей/полей под русский текст;
--   4. обычный шрифт вместо капители для кириллицы в подсказках предметов.
-- Подключается в конце Russian/Init.lua.
local russian, main = ...

local s_find = string.find
local s_gsub = string.gsub
local s_format = string.format
local t_insert = table.insert
local t_concat = table.concat

local names = LoadModule("Russian/Data/Names")
local baseTranslate = russian.Translate
-- Результат зависит от контекста (предыдущая строка стата, выбранный аффикс): такие строки не кешируем
local ctxUsed = false
local function origTranslate(text)
	local res = baseTranslate(text)
	if russian.statContextUsed then ctxUsed = true end
	return res
end

-- Ошибки правок интерфейса пишем в Errors.log один раз и возвращаемся к исходной функции
local logged = { }
local function logError(where, err)
	if logged[where] then return end
	logged[where] = true
	local log = io.open("Russian/Errors.log", "a")
	if log then
		log:write(os.date("%Y-%m-%d %H:%M:%S "), "UIFixes ", where, ": ", tostring(err), "\n")
		log:close()
	end
end
local function guard(where, fn, fallback)
	return function(...)
		local ok, a = pcall(fn, ...)
		-- Все обёрнутые функции возвращают одно значение или ничего
		if ok then return a end
		logError(where, a)
		return fallback(...)
	end
end

-- ============================================================ 1. шаблонные строки

-- ============================================================ 1a. ё, бесконечность

-- Клиентские тексты пишут "е" на месте "ё" ("размещенных", "пораженного"): правим слова, где ё бывает только так
local yoPairs = {
	{ "пораженн", "поражённ" },
	{ "Пораженн", "Поражённ" },
	{ "ПОРАЖЕНН", "ПОРАЖЁНН" },
	{ "размещенн", "размещённ" },
	{ "Размещенн", "Размещённ" },
	{ "РАЗМЕЩЕНН", "РАЗМЕЩЁНН" },
	{ "отраженн", "отражённ" },
	{ "Отраженн", "Отражённ" },
	{ "ОТРАЖЕНН", "ОТРАЖЁНН" },
	{ "освященн", "освящённ" },
	{ "Освященн", "Освящённ" },
	{ "ОСВЯЩЕНН", "ОСВЯЩЁНН" },
	{ "зараженн", "заражённ" },
	{ "Зараженн", "Заражённ" },
	{ "ЗАРАЖЕНН", "ЗАРАЖЁНН" },
	{ "примененн", "применённ" },
	{ "Примененн", "Применённ" },
	{ "ПРИМЕНЕНН", "ПРИМЕНЁНН" },
	{ "подожженн", "подожжённ" },
	{ "Подожженн", "Подожжённ" },
	{ "ПОДОЖЖЕНН", "ПОДОЖЖЁНН" },
	{ "предотвращенн", "предотвращённ" },
	{ "Предотвращенн", "Предотвращённ" },
	{ "ПРЕДОТВРАЩЕНН", "ПРЕДОТВРАЩЁНН" },
	{ "завершенн", "завершённ" },
	{ "Завершенн", "Завершённ" },
	{ "ЗАВЕРШЕНН", "ЗАВЕРШЁНН" },
	{ "замерзш", "замёрзш" },
	{ "Замерзш", "Замёрзш" },
	{ "ЗАМЕРЗШ", "ЗАМЁРЗШ" },
}
local function yoFix(text)
	if not s_find(text, "[\208\209]") then return text end
	for _, pr in ipairs(yoPairs) do
		if s_find(text, pr[1], 1, true) then
			text = s_gsub(text, pr[1], pr[2])
		end
	end
	return text
end
-- Знака бесконечности в шрифтах PoB нет (выводится "[U+221E]"), "inf" из форматирования чисел - не по-русски
local function infFix(text)
	if not (s_find(text, "\226\136\158", 1, true) or s_find(text, "inf", 1, true)) then return text end
	text = s_gsub(text, "\226\136\158", "беск.")
	text = s_gsub(text, "%f[%a]inf%%", "беск.")
	text = s_gsub(text, "([%+%-])inf%f[%A]", "%1беск.")
	-- "+беск. Эфф. пул" -> "+беск. эфф. пул": слово после значения пишется со строчной
	text = s_gsub(text, "(беск%. )\208([\144-\175])", function(pre, c)
		local b = c:byte()
		if b < 160 then return pre .. "\208" .. string.char(b + 32) end
		return pre .. "\209" .. string.char(b - 32)
	end)
	return text
end
local finishCache, finishSize = { }, 0
local function finishText(text)
	if type(text) ~= "string" then return text end
	local done = finishCache[text]
	if done then return done end
	done = infFix(yoFix(text))
	if finishSize > 50000 then finishCache, finishSize = { }, 0 end
	finishCache[text] = done
	finishSize = finishSize + 1
	return done
end

local function tr(text)
	return origTranslate(text)
end

local function hasCyr(s)
	return s_find(s, "[\208\209]") ~= nil
end

-- Название слота/умения/предмета: известный перевод или как есть
local function name(text)
	local ru = tr(text)
	return ru
end

local colorNames = {
	red = "красным", blue = "синим", green = "зелёным", yellow = "жёлтым", purple = "фиолетовым",
	orange = "оранжевым", white = "белым", cyan = "голубым", pink = "розовым",
}

local breakdownTags = {
	["base"] = "база", ["increased/reduced"] = "увеличение/уменьшение", ["minimum"] = "минимум", ["maximum"] = "максимум",
	["total incoming damage"] = "весь входящий урон", ["level from global modifiers"] = "уровень от глобальных модификаторов",
	["physical damage reduction"] = "снижение физического урона", ["base from Life"] = "база от здоровья",
	["of damage taken from an Average hit"] = "от урона, получаемого от среднего удара",
	["can be changed in the Configuration tab"] = "можно изменить на вкладке «Конфигурация»",
	["Pinnacle"] = "верховный босс", ["Uber"] = "убер-босс", ["Standard"] = "обычный босс", ["Guardian"] = "хранитель",
}


-- Слоты и подписи групп камней в сравнении билдов: "Frenzy, Blood Rage (Weapon 1)"
local slotSet = { }
for _, slot in ipairs({ "Weapon 1", "Weapon 2", "Weapon 1 Swap", "Weapon 2 Swap", "Helmet", "Body Armour", "Gloves", "Boots",
	"Amulet", "Ring 1", "Ring 2", "Ring 3", "Belt", "Flask 1", "Flask 2", "Flask 3", "Flask 4", "Flask 5", "Graft 1", "Graft 2" }) do
	slotSet[slot] = true
end
local function lowerWord(s) return russian.LowerCyr and russian.LowerCyr(s) or s end
-- Список через ", ": переводим каждый элемент, если хоть один известен
local tagWords = { Buff = "бафф" }
local function translateList(text, sep, pat)
	local out, changed = { }, false
	for part in (text .. sep):gmatch(pat) do
		local r = tagWords[part] or name(part)
		if r ~= part then changed = true end
		t_insert(out, r)
	end
	if changed then return t_concat(out, sep) end
end
local function ruLabel(text)
	local slot = text:match("^.- %(([%a%d ]+)%)$")
	if slot and slotSet[slot] then
		return ruLabel(text:sub(1, #text - #slot - 3)) .. " (" .. name(slot) .. ")"
	end
	return translateList(text, ", ", "(.-), ") or name(text)
end
-- Примечания разбивки расчётов: "+1 per 15 Dex", "50% per Power Charge"
local perVar = {
	["Power Charge"] = "заряд энергии", ["Frenzy Charge"] = "заряд ярости", ["Endurance Charge"] = "заряд выносливости",
	["Totems Summoned"] = "призванный тотем", ["Siphoning Charge"] = "заряд поглощения",
}
local perStat = {
	Str = "силы", Dex = "ловкости", Int = "интеллекта", Strength = "силы", Dexterity = "ловкости", Intelligence = "интеллекта",
	Life = "здоровья", Mana = "маны", ["Energy Shield"] = "энергетического щита", Armour = "брони", Evasion = "уклонения",
	["Maximum Life"] = "максимума здоровья", ["Maximum Mana"] = "максимума маны",
}
local function perPhrase(div, var)
	local gen = perStat[var]
	if gen then
		if div == "1" then return "за 1 ед. " .. gen end
		return "за каждые " .. div .. " ед. " .. gen
	end
	local ph = perVar[var]
	if not ph then
		local r = name(var)
		if r == var then return nil end
		ph = lowerWord(r)
	end
	if div == "1" or div == nil then return "за " .. (div and "каждый " or "") .. ph end
	return "за каждые " .. div .. " " .. ph
end
local function pointsWord(n)
	n = tonumber(n) or 0
	local m10, m100 = n % 10, n % 100
	if m10 == 1 and m100 ~= 11 then return "очко" end
	if m10 >= 2 and m10 <= 4 and (m100 < 12 or m100 > 14) then return "очка" end
	return "очков"
end
local function damageTypeWord(t)
	local r = name(t)
	return r ~= t and lowerWord(r) or nil
end

-- Подписи характеристик боковой панели: строки разницы в подсказках ("+60 Dexterity (+3.0%)") начинаются со знака
local statLabelSet
local function statLabels()
	if statLabelSet then return statLabelSet end
	local b = main.modes and main.modes.BUILD
	if not b then return { } end
	statLabelSet = { }
	for _, list in ipairs({ b.displayStats or { }, b.minionDisplayStats or { } }) do
		for _, st in ipairs(list) do
			if type(st) == "table" and type(st.label) == "string" then statLabelSet[st.label] = true end
		end
	end
	return statLabelSet
end
local function diffLine(n, unit, rest)
	local best
	for label in pairs(statLabels()) do
		if rest:sub(1, #label) == label and (#rest == #label or rest:sub(#label + 1, #label + 1) == " ")
			and (not best or #label > #best) then
			best = label
		end
	end
	if not best then return end
	local tail = rest:sub(#best + 1)
	-- Только строки разницы: после подписи ничего или "(+3.0%)"; иначе это обычный мод ("+1 Armour per 2 Strength")
	if tail ~= "" and not tail:match("^%s*%(") then return end
	local ruTail = tail
	local body = tail:match("^%s*(.-)$")
	if body ~= "" then ruTail = " " .. origTranslate(body) end
	local label = name(best)
	-- Единица измерения (с, м) после числа и перед названием читается как "0.02 с время": название идёт вперёд
	if unit == "s" or unit == "m" then
		return label .. ": " .. n .. (unit == "s" and " с" or " м") .. ruTail
	end
	-- Подпись идёт после числа, а не в начале строки: первая буква строчная (аббревиатуры вроде "DPS ..." не трогаем)
	local first = label:match("^(\208[\144-\175])")
	if first and not label:match("^\208[\144-\175]\208[\144-\175]") then
		label = lowerWord(first) .. label:sub(3)
	end
	return n .. " " .. label .. ruTail
end

local function attributeDiff(n, label, tail)
	if tail ~= "" and not tail:match("^%s*%^") then return nil end
	local body = tail:match("^%s*(.-)$")
	return n .. " " .. label .. (body ~= "" and (" " .. origTranslate(body)) or "")
end

-- Названия тегов свойств предметов (Tags.dat клиента; теги без названия в клиенте - по словарю терминов)
local modTagNames = {
	ailment = "Состояние", armour = "Броня", attack = "Атака", attribute = "Характеристика", aura = "Аура",
	caster = "Чародейский", chaos = "Хаос", cold = "Холод", critical = "Критический", curse = "Проклятие",
	damage = "Урон", defences = "Защита", drop = "Выпадение", elemental = "Стихийный", energy_shield = "Энергетический щит",
	evasion = "Уклонение", fire = "Огонь", gem = "Камень", life = "Здоровье", lightning = "Молния", mana = "Мана",
	minion = "Приспешник", physical = "Физический", resistance = "Сопротивление", speed = "Скорость", vaal = "Ваал",
	bleed = "Кровотечение", block = "Блок", body_armour = "Нательный доспех", caster_damage = "Чародейский урон",
	chaos_damage = "Урон хаосом", elemental_damage = "Стихийный урон", physical_damage = "Физический урон",
	flat_life_regen = "Регенерация здоровья", life_flask = "Флакон здоровья", mana_flask = "Флакон маны", flask = "Флакон",
	endurance_charge = "Заряд выносливости", frenzy_charge = "Заряд ярости", power_charge = "Заряд энергии",
	poison = "Отравление", shield = "Щит", skill = "Умение", support = "Поддержка", support_gem = "Камень поддержки",
	resource = "Ресурс", dot_multi = "Множитель урона со временем",
}

-- Ресурсы в родительном падеже для предупреждений "You do not have enough X to use"
local poolGenitive = {
	Life = "здоровья", Mana = "маны", Rage = "свирепости", ["Energy Shield"] = "энергетического щита",
	["Energy Shield and Mana"] = "энергетического щита и маны",
}
-- Правила для целой строки (без цветовых кодов в начале): { шаблон, функция(захваты) -> перевод | nil, late }
-- late: применять только если обычный перевод ничего не изменил
local rules = {
	-- Подсказка выбора аффикса: число уровней и теги (в клиенте теги берутся из Tags.dat)
	{ "^(%d+) Tiers$", function(n) return "Уровней: " .. n end },
	{ "^Tags: (.+)$", function(list)
		local out = { }
		for tag in (list .. ", "):gmatch("(.-), ") do
			t_insert(out, modTagNames[tag] or tag)
		end
		return "Теги: " .. t_concat(out, ", ")
	end },
	{ "^Active Skill #(%d+):$", function(n) return "Активное умение #" .. n .. ":" end },
	{ "^Active Skill #(%d+)'s Main Minion Skill:$", function(n) return "Основное умение приспешника активного умения #" .. n .. ":" end },
	{ "^Implicit #(%d+):$", function(n) return "Свойство #" .. n .. ":" end },
	{ "^Node (%d+):$", function(n) return "Узел " .. n .. ":" end },
	{ "^(.-) %- Tier: (%d+)$", function(mod, tier) return name(mod) .. " - уровень " .. tier end },
	{ "^(.-)%s*(%^%d)%(Prefix%)$", function(mod, col) return name(mod) .. " " .. col .. "(префикс)" end },
	{ "^(.-)%s*(%^%d)%(Suffix%)$", function(mod, col) return name(mod) .. " " .. col .. "(суффикс)" end },
	{ "^(.-) %((Prefix)%)$", function(mod) return name(mod) .. " (префикс)" end },
	{ "^(.-) %((Suffix)%)$", function(mod) return name(mod) .. " (суффикс)" end },
	-- Строки, которые апстрим склеивает на лету: целиком в словарях их нет
	{ "^Toggling this option will give you:$", function() return "Включение этой опции даст вам:" end },
	{ "^Selecting this option will give you:$", function() return "Выбор этой опции даст вам:" end },
	{ "^Sorting (%d+%%?)$", function(n) return "Сортировка " .. n end },
	{ "^Building Power Report%.%.%. %((%d+)%%%)$", function(n) return "Построение отчёта о силе... (" .. n .. "%)" end },
	{ "^(.-)%s*%^9%(Current%)$", function(title) return russian.Translate(title) .. "  ^9(текущий)" end },
	{ "^(.-)%s+%(Unsupported%)$", function(gem) return name(gem) .. " (не поддерживается)" end },
	{ "^(.-)%s+%(Disabled%)$", function(gem) return name(gem) .. " (отключён)" end },
	{ "^(.-)%s+%(Superseded%)$", function(gem) return name(gem) .. " (заменён)" end },
	{ "^(.-)%s+%(Cannot apply to any of the active skills%)$", function(gem) return name(gem) .. " (не действует ни на одно активное умение)" end },
	{ "^Socket #(%d+)$", function(n) return "Гнездо #" .. n end },
	{ "^Make sure (.+) is running then restart (.+) and try again%.$", function(provider, app)
		return "Убедитесь, что " .. name(provider) .. " запущен, затем перезапустите " .. app .. " и повторите попытку." end },
	{ "^User settings path cannot be loaded: (.*)$", function(msg) return "Не удаётся загрузить путь к настройкам пользователя: " .. msg end },
	{ "^Current Path: (.*)$", function(path) return "Текущий путь: " .. path end },
	-- Разбивка в окне расчётов (CalcBreakdown*): фрагменты склеиваются из чисел и английских слов
	{ "^([%+%-]?[%d%.,]+) base$", function(n) return n .. " к базе" end },
	{ "^([%d%.,]+)%% increased$", function(n) return n .. "% увеличение" end },
	{ "^([%d%.,]+)%% reduced$", function(n) return n .. "% уменьшение" end },
	{ "^([%d%.,]+)%% more$", function(n) return n .. "% больше" end },
	{ "^([%d%.,]+)%% less$", function(n) return n .. "% меньше" end },
	{ "^(.-) per Level$", function(head) if head:find("%a") then return nil end return head .. " за уровень" end },
	{ "^(.-)%s*%^8%((.-)%)$", function(head, tag)
		local t = breakdownTags[tag]
		if not t then return nil end
		return (head == "" and "" or (head:find("%a") and name(head) or head) .. " ") .. "^8(" .. t .. ")"
	end },
	{ "^(.-)%^8maximum survivable enemy damage$", function(head) return head .. "^8максимальный урон врага, который можно пережить" end },
	{ "^(%s*[%d,]+ )(%^x%x%x%x%x%x%x)(.-)%s*%^7%(([%d,]+) remaining%)$", function(n, col, nm, rem)
		return n .. col .. name(nm) .. " ^7(осталось " .. rem .. ")" end },
	{ "^([%d,%.]+)m$", function(n) return n .. " м" end },
	{ "^([%d,%.]+)/s$", function(n) return n .. "/с" end },
	{ "^Level (%d+) (.+)$", function(lvl, class) return "Уровень " .. lvl .. " " .. name(class) end },
	{ "^(%d+) %(Tier (%d+)%): (.+)$", function(lvl, tier, pct) return lvl .. " (тир " .. tier .. "): " .. pct end },
	-- Предупреждения билда (Build.lua): нехватка ресурса, лишние камни в слоте, лимит самоцветов
	{ "^You do not have enough (.+) to use: (.+)$", function(pool, list)
		local gen = poolGenitive[pool]
		if not gen then return nil end
		return "Вам не хватает " .. gen .. " для использования: " .. (translateList(list, ", ", "(.-), ") or list)
	end },
	{ "^You do not have enough Unreserved (%a+)%% to use: (.+)$", function(pool, list)
		local gen = ({ life = "свободного здоровья", Mana = "свободной маны" })[pool]
		if not gen then return nil end
		return "Вам не хватает " .. gen .. ", %, для использования: " .. (translateList(list, ", ", "(.-), ") or list)
	end },
	{ "^You do not meet the (%a+) requirement of (.+)$", function(attr, src)
		local ru = ({ Strength = "силе", Dexterity = "ловкости", Intelligence = "интеллекту", Omniscience = "всезнанию" })[attr]
		if not ru then return nil end
		return "Вы не соответствуете требованию по " .. ru .. ": " .. name(src)
	end },
	{ "^You have too many gems in your (.+) slot$", function(slot) return "У вас слишком много камней в слоте «" .. name(slot) .. "»" end },
	{ "^You are exceeding jewel limit with the jewel (.+)$", function(j) return "Вы превышаете лимит самоцветов с самоцветом " .. name(j) end },
	{ "^Experience multiplier:$", function() return "Множитель опыта:" end },
	{ "^Anoint (.+)$", function(node) return "Помазать: " .. name(node) end, true },
	{ "^Remove (.+)$", function(node) return "Убрать: " .. name(node) end, true },
	{ "^Convert to Version (.+)$", function(v) return "Преобразовать в версию " .. v end },
	{ "^Convert all to Version (.+)$", function(v) return "Преобразовать все в версию " .. v end },
	{ "^Convert will replace all trees that are not Version (.+)%.$", function(v) return "«Преобразовать» заменит все деревья, версия которых не " .. v .. "." end },
	{ "^The tree has been converted to (.+)%.$", function(v) return "Древо преобразовано в версию " .. v .. "." end },
	{ "^Are you sure you want to delete '(.*)'%?$", function(n) return "Вы уверены, что хотите удалить «" .. n .. "»?" end },
	{ "^Are you sure you want to delete '(.*)' from the shared item set list%?$", function(n) return "Вы уверены, что хотите удалить «" .. n .. "» из общего списка наборов предметов?" end },
	{ "^Changing class to (.+) will reset your passive tree%.$", function(c) return "Смена класса на «" .. name(c) .. "» сбросит ваше древо пассивных умений." end },
	{ "^This can be avoided by connecting one of the (.+) starting nodes to your tree%.$", function(c) return "Этого можно избежать, соединив с древом одну из стартовых точек класса «" .. name(c) .. "»." end },
	{ "^(.+) is currently equipped in (.+)%.$", function(item, rest)
		local tree = rest:match("^passive tree '(.*)'$")
		if tree then
			return name(item) .. " сейчас вставлен в древо «" .. tree .. "»."
		end
		local where, set = rest:match("^(.-) in set '(.*)'$")
		where = where or rest
		local place = where == "an Abyssal Socket" and "гнездо бездны" or ("слот «" .. name(where) .. "»")
		return name(item) .. " сейчас " .. (where == "an Abyssal Socket" and "вставлен в " or "надет в ") .. place
			.. (set and (" в наборе «" .. set .. "»") or "") .. "."
	end },
	{ "^Couldn't (%a+) '(.*)' to '(.*)': (.*)$", function(verb, a, b, msg)
		local v = ({ rename = "переименовать", move = "переместить", copy = "скопировать" })[verb]
		return v and ("Не удалось " .. v .. " «" .. a .. "» в «" .. b .. "»: " .. msg) end },
	{ "^Couldn't (%a+) '(.*)'$", function(verb, a)
		local v = ({ delete = "удалить", create = "создать", open = "открыть" })[verb]
		return v and ("Не удалось " .. v .. " «" .. a .. "»") end },
	{ "^Couldn't (%a+) '(.*)': (.*)$", function(verb, a, msg)
		local v = ({ delete = "удалить", create = "создать", open = "открыть" })[verb]
		return v and ("Не удалось " .. v .. " «" .. a .. "»: " .. msg) end },
	{ "^Couldn't copy build: (.*)$", function(msg) return "Не удалось скопировать билд: " .. msg end },
	{ "^Current %((%d+) variants%)$", function(n) return "Текущий (вариантов: " .. n .. ")" end },
	{ "^Variant: (.+) %((%d+) variants%)$", function(v, n) return "Вариант: " .. name(v) .. " (вариантов: " .. n .. ")" end },
	{ "^Offensive power shows as (%a+), defensive power as (%a+)%.$", function(a, b)
		return "Наступательная сила показана " .. (colorNames[a] or a) .. " цветом, оборонительная - " .. (colorNames[b] or b) .. "." end },
	{ "^(%d[%d,%.]*) over ([%d%.]+)s$", function(n, t) return n .. " за " .. t .. " с" end },
	{ "^([%d,%.]+) to ([%d,%.]+)$", function(a, b) return a .. " - " .. b end },
	{ "^([%d,%.]+)s$", function(n) return n .. " с" end },
	{ "^Hold Shift to display a tooltip for the granted skills%.$", function() return "Удерживайте Shift, чтобы показать подсказки даруемых умений." end },
	{ "^Press Ctrl%+D in the items tab to (%a+) the display of stat differences%.$", function(v)
		return "Нажмите Ctrl+D на вкладке предметов, чтобы " .. (v == "enable" and "включить" or "отключить") .. " отображение разницы характеристик." end },
	-- Подписи сравнения билдов, слоты и списки названий
	{ "^(.-) %(([%a%d ]+)%)$", function(head, slot)
		if slotSet[slot] then return ruLabel(head .. " (" .. slot .. ")") end
	end },
	{ "^%- ([^%^]+)(.*)$", function(gem, tail)
		local r = name(gem)
		if r ~= gem then return "- " .. r .. tail end
	end, true },
	{ "^(.-)%s+%((%d+) diff%)$", function(sec, n)
		local r = name(sec)
		if r ~= sec then return r .. "  (откл.: " .. n .. ")" end
	end },
	{ "^(.-)%s*%(([%a ]+), (%d+) points%)(.*)$", function(title, class, n, tail)
		return title .. (title == "" and "" or " ") .. "(" .. name(class) .. ", " .. n .. " " .. pointsWord(n) .. ")" .. name(tail)
	end },
	{ "^\"(.-)\" not supported%.%s+Select a specific stat from the dropdown%.$", function()
		return "Нужен конкретный параметр"
	end },
	{ "^Expected format is 0x000000%. The default value is (0x%x+)%.?$", function(v)
		return "Формат: 0x000000. Значение по умолчанию: " .. v .. "."
	end },
	-- Разбивка расчётов: примечания к строкам и таблицам
	{ "^([%+%-]?[%d%.]+%%?) per ([^,]+)(.*)$", function(n, rest, tail)
		local div, var = rest:match("^(%d+) (.+)$")
		local ph = perPhrase(div, var or rest)
		if not ph then return end
		local t = tail ~= "" and translateList(tail:sub(3), ", ", "(.-), ") or nil
		return n .. " " .. ph .. (t and (", " .. t) or tail)
	end },
	-- Строка разницы по атрибуту ("+30 Dexterity ^8[+2 per point]"): знак и форма как у модов "+10 к силе"
	{ "^([%+%-]%d+) Strength(.*)$", function(n, tail) return attributeDiff(n, "к силе", tail) end },
	{ "^([%+%-]%d+) Dexterity(.*)$", function(n, tail) return attributeDiff(n, "к ловкости", tail) end },
	{ "^([%+%-]%d+) Intelligence(.*)$", function(n, tail) return attributeDiff(n, "к интеллекту", tail) end },
	{ "^([%+%-][%d,%.]+%%?)([sm]?) (.+)$", diffLine },
	{ "^([%+%-][%d%.,]+)s( %(.*)$", function(n, tail) return n .. " с" .. tail end },
	{ "^([%+%-][%d%.,]+)m( %(.*)$", function(n, tail) return n .. " м" .. tail end },
	{ "^(%d+)%% as (%a+)$", function(n, t)
		local w = damageTypeWord(t)
		if w then return n .. "% как " .. w end
	end },
	{ "^Base (%a+) Damage Taken: (.+)$", function(t, v)
		local w = damageTypeWord(t)
		if w then return "Базовый получаемый урон (" .. w .. "): " .. v end
	end },
	{ "^%(the above table shows that when the enemy has X ailment threshold, you %^8(%a+) for Y%)$", function(ail)
		local r = name(ail:sub(1, 1):upper() .. ail:sub(2))
		return "(таблица выше показывает: при пороге состояний врага X вы накладываете «" .. lowerWord(r) .. "» на Y)"
	end },
	-- Название уникального предмета, обрезанное апстримом по ширине ("Daresso's Defiance, Full Dragonscale..."):
	-- переводим название и базу, результат режем до прежнего числа символов
	{ "^([^,89]+), ([^89]-)%.%.%.$", function(tpl, frag)
		local ruTpl = russian.TranslateTitle and russian.TranslateTitle(tpl) or tpl
		if ruTpl == tpl or not hasCyr(ruTpl) then return end
		local ruBase = frag
		local bases = data and data.itemBases
		if bases and #frag >= 3 then
			local found
			for baseName in pairs(bases) do
				if baseName:sub(1, #frag) == frag then
					if found then found = false break end
					found = baseName
				end
			end
			if found then ruBase = name(found) end
		end
		local full = ruTpl .. ", " .. ruBase
		local limit = #tpl + 2 + #frag
		local count, cut = 0, #full
		for pos = 1, #full do
			local b = full:byte(pos)
			if b < 0x80 or b >= 0xC0 then
				count = count + 1
				if count > limit then cut = pos - 1 break end
			end
		end
		if cut < #full then return (full:sub(1, cut):gsub("[%s,]+$", "")) .. "..." end
		return full .. "..."
	end },
	-- Название шаблона редкого предмета, база уже по-русски: "+5 Chaos Staff, Гальванический посох"
	{ "^([^,\208\209]+), (.-[\208\209].*)$", function(tpl, base)
		local r = name(tpl)
		if r ~= tpl then return r .. ", " .. base end
	end },
	-- Несколько свойств в одной строке через " / " (окно мастерства)
	{ "^(.- / .+)$", function(text)
		return translateList(text, " / ", "(.-) / ")
	end, true },
	-- Генератор торговых запросов: "1.00 :  Full DPS", "0      :  Effective Hit Pool" (вес и имя стата)
	{ "^(%d[%d%.]*%s*:%s+)(%a.+)$", function(prefix, label)
		local r = tr(label)
		if r ~= label and hasCyr(r) then return prefix .. r end
	end },
	-- Подсказка списка статов: "Full DPS: 1.00"
	{ "^(%a[%a%s]-): (%d+%.%d%d)$", function(label, num)
		local r = tr(label)
		if r ~= label and hasCyr(r) then return r .. ": " .. num end
	end },
	{ "^Source: Drops from (.+)$", function(who) return "Источник: выпадает с " .. name(who) end },
}

-- Цветовые коды в начале строки и пробелы по краям
local function splitLine(line)
	local pre = ""
	while true do
		local code = line:match("^%^x%x%x%x%x%x%x") or line:match("^%^%d")
		if not code then break end
		pre = pre .. code
		line = line:sub(#code + 1)
	end
	local lead, body, trail = line:match("^(%s*)(.-)(%s*)$")
	return pre .. lead, body, trail
end

local function applyRules(line)
	local pre, body, trail = splitLine(line)
	if body == "" then return nil end
	for _, rule in ipairs(rules) do
		if not rule[3] then
			local r = { body:match(rule[1]) }
			if r[1] then
				local res = rule[2](unpack(r))
				if res then return pre .. res .. trail end
			end
		end
	end
	local savedPrev = russian.GetPrevStat and russian.GetPrevStat()
	local orig = origTranslate(line)
	-- Строка с вариантами по предыдущей строке не кешируется: итоговый вызов пересчитает её с верным контекстом
	if russian.statContextUsed and russian.SetPrevStat then russian.SetPrevStat(savedPrev) end
	if orig ~= line then return nil end
	for _, rule in ipairs(rules) do
		if rule[3] then
			local r = { body:match(rule[1]) }
			if r[1] then
				local res = rule[2](unpack(r))
				if res then return pre .. res .. trail end
			end
		end
	end
end

local cache, cacheSize = { }, 0
local function translateFixed(text)
	if type(text) ~= "string" or text == "" then
		return text
	end
	-- Заголовок предмета переводится в своём режиме: общий кеш им не пользуется и не пополняется
	if russian.titleMode then
		return origTranslate(text)
	end
	local cached = cache[text]
	if cached then
		return cached
	end
	ctxUsed = false
	local result
	local ok = false
	local lines = { }
	-- Шаблоны с "#" вместо числа ("+# to maximum Life"): подставляем число, переводим как обычный мод, возвращаем "#"
	if text:find("#", 1, true) and text:find("%a") and not text:find("#%d") then
		local n = 0
		local marked = s_gsub(text, "#", function() n = n + 1 return tostring(987650000 + n) end)
		local res = origTranslate(marked)
		if res ~= marked and hasCyr(res) then
			result = s_gsub(res, "9876500%d%d", "#")
			if not ctxUsed then
				cache[text] = result
				cacheSize = cacheSize + 1
			end
			return result
		end
	end
	for line in (text .. "\n"):gmatch("([^\n]*)\n") do
		t_insert(lines, line)
	end
	for i, line in ipairs(lines) do
		local res = applyRules(line)
		if res then
			ok = true
			lines[i] = res
		end
	end
	if ok then
		local out = { }
		local src = { }
		for line in (text .. "\n"):gmatch("([^\n]*)\n") do t_insert(src, line) end
		for i, line in ipairs(lines) do
			if line == src[i] then line = origTranslate(line) end
			t_insert(out, line)
		end
		result = t_concat(out, "\n")
	else
		result = origTranslate(text)
	end
	if cacheSize > 50000 then
		cache, cacheSize = { }, 0
	end
	if not ctxUsed then
		cache[text] = result
		cacheSize = cacheSize + 1
	end
	russian.statContextUsed = ctxUsed
	return result
end

russian.Translate = guard("Translate", function(text) return finishText(translateFixed(text)) end, origTranslate)

-- ============================================================ 2. поиск по русскому тексту

local function lowerCyr(s)
	return (s_gsub(s_gsub(s, "\208([\144-\175])", function(b)
		local c = b:byte()
		if c <= 0x9F then
			return "\208" .. string.char(c + 32)
		end
		return "\209" .. string.char(c - 32)
	end), "\208\129", "\209\145"))
end
russian.LowerCyr = lowerCyr
-- В поиске "ё" и "е" равны: запрос "размещенных" находит "размещённых"
local function foldYo(s) return (s_gsub(s, "\209\145", "\208\181")) end

-- Строковый поиск PoB (string.matchOrPattern) работает по английскому тексту. Если в запросе есть
-- кириллица, ищем в переводе текста (названия, моды, подписи), а английский запрос работает как раньше.
-- Подписи конфигурации приходят уже в нижнем регистре, а словарь интерфейса чувствителен к регистру:
-- для них подбираем исходный ключ по нижнему регистру.
local lowerKeys, lowerBases
local function stripCodes(text)
	return (s_gsub(s_gsub(text, "%^x%x%x%x%x%x%x", ""), "%^%d", ""))
end
local function buildLowerMaps()
	lowerKeys, lowerBases = { }, { }
	local ok, ui = pcall(LoadModule, "Russian/Data/UI")
	if ok and type(ui) == "table" then
		for key in pairs(ui) do
			local l = stripCodes(key):lower()
			if not lowerKeys[l] then lowerKeys[l] = key end
		end
	end
	for key in pairs(data and data.itemBases or { }) do
		lowerBases[key:lower()] = key
	end
end
-- Перевод строки, уже приведённой к нижнему регистру: ищем исходный регистр по словарю интерфейса
-- и по базовым типам предметов ("Шаблон, База" переводим по частям)
local function translateLowered(text)
	local ru = russian.Translate(text)
	if hasCyr(ru) then return ru end
	if not lowerKeys then buildLowerMaps() end
	local key = lowerKeys[text] or lowerBases[text]
	if key then return russian.Translate(key) end
	if s_find(text, ", ", 1, true) then
		local parts, any = { }, false
		for part in (text .. ", "):gmatch("(.-), ") do
			local pr = russian.Translate(part)
			if not hasCyr(pr) then
				local k = lowerKeys[part] or lowerBases[part]
				if k then pr = russian.Translate(k) end
			end
			any = any or hasCyr(pr)
			t_insert(parts, pr)
		end
		if any then return t_concat(parts, ", ") end
	end
	return ru
end
local function searchText(haystack)
	return stripCodes(translateLowered(haystack))
end
local matchOrPattern = string.matchOrPattern
if matchOrPattern then
	function string.matchOrPattern(haystack, pattern)
		if s_find(pattern, "[\208\209]") then
			local ok, res = pcall(matchOrPattern, foldYo(lowerCyr(searchText(haystack))), foldYo(lowerCyr(pattern)))
			return ok and res
		end
		return matchOrPattern(haystack, pattern)
	end
end

-- Браузер модов конфигурации ищет собственной функцией (не matchOrPattern): подменяем две строки
-- в его тексте при загрузке, чтобы кириллический запрос сравнивался с переводом мода
function russian.SearchHay(text, query)
	if s_find(query, "[\208\209]") then return foldYo(lowerCyr(stripCodes(russian.Translate(text)))) end
	return text:lower()
end
function russian.LowerQuery(text)
	if s_find(text, "[\208\209]") then return foldYo(lowerCyr(text)) end
	return text:lower()
end
package.preload["Modules.ConfigModBrowser"] = function(...)
	local path = package.searchpath("Modules.ConfigModBrowser", package.path) or "Modules/ConfigModBrowser.lua"
	local f = assert(io.open(path, "rb"))
	local src = f:read("*a")
	f:close()
	local n1, n2
	src, n1 = s_gsub(src, "local modLower = modText:lower%(%)", "local modLower = russian.SearchHay(modText, searchStr)")
	src, n2 = s_gsub(src, "controls%.search%.buf:lower%(%)", "russian.LowerQuery(controls.search.buf)")
	if n1 ~= 1 or n2 ~= 1 then logError("ConfigModBrowser", "исходник изменился: " .. n1 .. "/" .. n2) end
	return assert(loadstring(src, "@" .. path))(...)
end

-- Список билдов: русские названия классов и умений в запросе заменяем английскими
local classRuToEn
local function buildClassMap()
	classRuToEn = { }
	for _, tree in pairs(main.tree or { }) do
		for _, class in ipairs(tree.classes or { }) do
			local ru = names[class.name]
			if ru then classRuToEn[lowerCyr(ru)] = class.name:lower() end
			for _, asc in ipairs(class.classes or { }) do
				local ruAsc = names[asc.name]
				if ruAsc then classRuToEn[lowerCyr(ruAsc)] = asc.name:lower() end
			end
		end
	end
end
local okHelpers, helpers = pcall(require, "Modules.BuildListHelpers")
if okHelpers and helpers and helpers.FilterList then
	local filterList = helpers.FilterList
	function helpers.FilterList(index, subPath, filterText)
		if filterText and s_find(filterText, "[\208\209]") then
			if not classRuToEn then buildClassMap() end
			filterText = s_gsub(filterText, "%S+", function(term)
				local key, value = term:match("^(%a+:)(.*)$")
				local lowered = lowerCyr(value or term)
				local en = classRuToEn[lowered]
				if en then return (key or "") .. en end
			end)
		end
		return filterList(index, subPath, filterText)
	end
end

-- ============================================================ 3. шрифты и ширины

-- Кириллица в шрифте FONTIN SC выводится сплошными заглавными: для обычных строк подсказок
-- (мелкий кегль) берём обычный Fontin, капитель оставляем у заголовков предметов.
local plainFont = { ["FONTIN SC"] = "FONTIN", ["FONTIN SC ITALIC"] = "FONTIN ITALIC" }
local function chooseFont(height, font, text)
	local plain = plainFont[font]
	if plain and height <= 18 and type(text) == "string" then
		local shown = russian.suspend == 0 and russian.Translate(text) or text
		if hasCyr(shown) then
			return plain
		end
	end
	return font
end

local prevDrawString = DrawString
local prevDrawStringWidth = DrawStringWidth
local drawWidth = prevDrawStringWidth

-- Ширина многострочного текста - по самой длинной строке
local function textWidth(height, font, text)
	local w = 0
	for line in (text .. "\n"):gmatch("([^\n]*)\n") do
		w = math.max(w, drawWidth(height, font, line))
	end
	return w
end

local atlasHeights = { 10, 12, 14, 16, 18, 20, 22, 24, 26, 28, 32, 36, 40, 48, 56, 64 }
-- Крупнейший размер атласа не больше height, при котором текст влезает в maxWidth (минимум 10)
local function fitHeight(height, font, text, maxWidth)
	local fit = atlasHeights[1]
	for i = #atlasHeights, 1, -1 do
		local h = atlasHeights[i]
		if h <= height then
			fit = h
			if textWidth(h, font, text) <= maxWidth then
				break
			end
		end
	end
	return fit
end
russian.FitHeight = fitHeight

-- Состояние рисования: внутри SetViewport координаты относительные, подсказки рисуются на подслое > 0
local inViewport, subLayer = false, 0
local prevSetViewport = SetViewport
SetViewport = function(...)
	inViewport = select("#", ...) > 0
	return prevSetViewport(...)
end
local prevSetDrawLayer = SetDrawLayer
SetDrawLayer = function(...)
	local layer, sub = ...
	if sub then subLayer = sub elseif layer then subLayer = 0 end
	return prevSetDrawLayer(...)
end

-- Границы, внутри которых должен уместиться текст текущего элемента (выставляются обёртками Draw):
-- left - левая граница для подписей по правому краю (RIGHT_X), right - правая для подписей слева (LEFT)
local bounds

DrawString = guard("DrawString", function(left, top, align, height, font, text)
	font = chooseFont(height, font, text)
	if bounds and not inViewport and subLayer == 0 and type(text) == "string" then
		local avail
		if align == "RIGHT_X" and bounds.left then
			avail = left - bounds.left
		elseif (align == "LEFT" or align == nil) and bounds.right then
			avail = bounds.right - left
		end
		if avail and avail > 24 then
			local shown = russian.suspend == 0 and russian.Translate(text) or text
			if prevDrawStringWidth(height, font, shown) > avail then
				local fit = fitHeight(height, font, shown, avail)
				top = top + math.floor((height - fit) / 2)
				height = fit
				-- Dev-only: сообщаем о тексте, который не влез даже мелким шрифтом
				if russian.onOverflow and prevDrawStringWidth(height, font, shown) > avail then
					russian.onOverflow(shown, avail, height)
				end
			end
		end
	end

	return prevDrawString(left, top, align, height, font, text)
end, prevDrawString)

DrawStringWidth = guard("DrawStringWidth", function(height, font, text)
	font = chooseFont(height, font, text)
	return prevDrawStringWidth(height, font, text)
end, prevDrawStringWidth)
drawWidth = DrawStringWidth

-- Выполняет draw(self, ...) с заданными границами текста
local function withBounds(class, method, getBounds)
	local orig = class[method]
	class[method] = function(self, ...)
		local ok, b = pcall(getBounds, self)
		local prev = bounds
		bounds = ok and b or nil
		local res = { pcall(orig, self, ...) }
		bounds = prev
		if not res[1] then error(res[2], 0) end
		return unpack(res, 2)
	end
end

local sectionPad = 6
-- Секция (SectionControl), в которой лежит элемент конфигурации (сам элемент или его подпись)
local function sectionOf(ctl)
	local a = ctl.anchor and ctl.anchor.other
	if type(a) ~= "table" then return end
	if a._className == "SectionControl" then return a end
	local aa = a.anchor and a.anchor.other
	if type(aa) == "table" and aa._className == "SectionControl" then return aa end
end

-- Границы открытого всплывающего окна
function russian.PopupBounds()
	local pop = main.popups and main.popups[1]
	if pop and pop.GetPos then
		local x, y = pop:GetPos()
		local w, h = pop:GetSize()
		return x, y, x + w, y + h
	end
end

-- Границы подписи во всплывающем окне: рамка окна, а в одном ряду с подписью - ближайшие элементы
-- слева (правая граница) и справа (левая граница), иначе подпись налезает на соседей
local function popupRowBounds(ctl, x, y, w, pl, pr)
	local L, R = pl + 10, pr - 10
	local pop = main.popups and main.popups[1]
	local _, h = ctl:GetSize()
	h = h or 16
	if not (pop and pop.controls) then return L, R end
	for _, c in pairs(pop.controls) do
		if type(c) == "table" and c ~= ctl and c.GetPos and c.GetSize and c.IsShown and c:IsShown() then
			local okP, cx, cy = pcall(c.GetPos, c)
			local okS, cw, ch = pcall(c.GetSize, c)
			if okP and okS and type(cx) == "number" and type(cw) == "number" and type(ch) == "number" and cw > 0
				and cy < y + h and cy + ch > y + 2 then
				local right = cx + cw
				if right <= x + w / 2 + 1 then
					if right + 4 > L then L = right + 4 end
				elseif cx >= x + w - 1 then
					if cx - 4 < R then R = cx - 4 end
				end
			end
		end
	end
	return L, R
end

local function containerBounds(ctl, x, y, w)
	local sec = sectionOf(ctl)
	if sec then
		local sx = sec:GetPos()
		local sw = sec:GetSize()
		return sx + sectionPad, sx + sw - sectionPad, true
	end
	local pl, pt, pr, pb = russian.PopupBounds()
	if pl and x + w > pl and x < pr and y >= pt and y < pb then
		local L, R = popupRowBounds(ctl, x, y, w, pl, pr)
		return L, R, false
	end
end

-- Подписи (LabelControl): выровнены по краю поля, русский текст выходит за границы окна/секции
LoadModule("Classes/LabelControl")
do
	local labelClass = common.classes.LabelControl
	local labelDraw = labelClass.Draw
	labelClass.Draw = guard("LabelControl.Draw", function(self)
		-- Ширина по умолчанию считается по английскому тексту: соседние поля наезжают на русскую подпись
		if not self.ruWidth and type(self.width) == "function" then
			self.ruWidth = true
			self.width = function()
				local l = self:GetProperty("label")
				if type(l) == "string" then l = russian.Translate(l) end
				return DrawStringWidth(self:GetProperty("height"), "VAR", l)
			end
		end
		local label = self:GetProperty("label")
		if type(label) ~= "string" or label == "" then
			return labelDraw(self)
		end
		local x, y = self:GetPos()
		local w = self:GetSize()
		local height = self:GetProperty("height")
		local shown = russian.Translate(label)
		local point = self.anchor.point or "TOP"
		local mode = point:find("RIGHT") and "R" or (point:find("LEFT") and "L" or "C")
		local maxW, inSection
		if self.ruMaxWidth then
			-- Явное ограничение ширины подписи (задаётся в PatchTabs)
			mode = "L"
			maxW = type(self.ruMaxWidth) == "function" and self.ruMaxWidth() or self.ruMaxWidth
			w = textWidth(height, "VAR", shown)
		else
			local L, R
			L, R, inSection = containerBounds(self, x, y, w)
			if not L then
				return labelDraw(self)
			end
			local xc = x + w / 2
			if mode == "R" then
				maxW = x + w - L
			elseif mode == "L" then
				maxW = R - x
			else
				maxW = 2 * math.min(xc - L, R - xc)
			end
		end
		if w <= maxW or maxW < 40 then
			return labelDraw(self)
		end
		local fit = fitHeight(height, "VAR", shown, maxW)
		local ax, align = x, "LEFT"
		if mode == "R" then ax, align = x + w, "RIGHT_X" elseif mode == "C" then ax, align = x + w / 2, "CENTER_X" end
		if fit >= 12 or inSection or self.ruMaxWidth then
			prevDrawString(ax, y + math.floor((height - fit) / 2), align, fit, "VAR", label)
		else
			-- Не влезает даже мелким шрифтом: переносим по словам
			local lines = main:WrapString(shown, height, maxW)
			for i, line in ipairs(lines) do
				prevDrawString(ax, y + (i - 1) * height, align, height, "VAR", line)
			end
		end
	end, labelDraw)
end

-- Подписи флажков рисует сам CheckBoxControl (RIGHT_X слева от флажка)
LoadModule("Classes/CheckBoxControl")
withBounds(common.classes.CheckBoxControl, "Draw", function(self)
	local x, y = self:GetPos()
	local L = containerBounds(self, x - 5, y, 0)
	if L then return { left = L } end
end)

-- Разделы вкладки «Расчёты»: подписи строк (RIGHT_X от x+132) и заголовок с итогом (LEFT)
LoadModule("Classes/CalcSectionControl")
withBounds(common.classes.CalcSectionControl, "Draw", function(self)
	local x = self:GetPos()
	return { left = x + 4, right = x + self.width - 22 }
end)

-- Выпадающие списки: выбранное значение шире поля ужимаем шрифтом, раскрытый список расширяем
-- по самой длинной переведённой строке (апстрим делает это не везде и не шире 300 пикселей)
LoadModule("Classes/DropDownControl")
do
	local ddClass = common.classes.DropDownControl
	local ddDraw = ddClass.Draw
	function ddClass:Draw(...)
		if self.dropped then
			if not self.ruOpened and self.list then
				self.ruOpened = true
				local wasEnabled, wasMax = self.enableDroppedWidth, self.maxDroppedWidth
				self.maxDroppedWidth = math.max(wasMax or 0, main.screenW or 1280)
				local ok = pcall(self.CheckDroppedWidth, self, true)
				self.enableDroppedWidth, self.maxDroppedWidth = wasEnabled, wasMax
				if ok then
					local x = self:GetPos()
					local screenW = main.screenW or 1280
					if x + self.droppedWidth > screenW - 4 then
						self.droppedWidth = math.max(self.width, screenW - 4 - x)
						self.controls.scrollBar.x = self.droppedWidth - self.width - 1
					end
				end
			end
			return ddDraw(self, ...)
		end
		self.ruOpened = nil
		local w, h = self:GetSize()
		local prev = russian.fitWidth
		russian.fitWidth = w - h - 6
		local ok, err = pcall(ddDraw, self, ...)
		russian.fitWidth = prev
		if not ok then error(err, 0) end
	end
end

-- Строки списков: переводим до обрезки по ширине, иначе апстрим режет английский текст и дописывает
-- "...", и перевести такую строку уже нельзя
LoadModule("Classes/ListControl")
do
	local listClass = common.classes.ListControl
	local listDraw = listClass.Draw
	function listClass:Draw(...)
		local getRow = self.GetRowValue
		local rawRow = rawget(self, "GetRowValue")
		self.GetRowValue = function(ctl, ...)
			local text = getRow(ctl, ...)
			if type(text) == "string" then return russian.Translate(text) end
			return text
		end
		local ok, err = pcall(listDraw, self, ...)
		self.GetRowValue = rawRow
		if not ok then error(err, 0) end
	end
end

-- Окно библиотеки иллюзий: заголовок рамки статов монстра центрируется по ширине подписи,
-- русский текст шире английского и сдвигает рамку влево, к кнопке "Добавить"
LoadModule("Classes/PopupDialog")
do
	local popClass = common.classes.PopupDialog
	local popDraw = popClass.Draw
	function popClass:Draw(...)
		local label = self.controls and self.controls.minionNameLabel
		if label and not label.ruFixed and self.title == "Spectre Library" then
			label.ruFixed = true
			russian.suspend = russian.suspend + 1
			local ok, w = pcall(DrawStringWidth, 18, "VAR", "Minion Stats")
			russian.suspend = russian.suspend - 1
			if ok then label.width = w end
			-- Рамка вплотную к кнопке "Добавить" (подпись кнопки шире английской): сдвигаем вправо, в запас справа
			if type(label.x) == "number" then label.x = label.x + 14 end
		end
		return popDraw(self, ...)
	end
end

-- Подсказки рисуются поверх подписей: фон делаем непрозрачным
LoadModule("Classes/Tooltip")
do
	local ttClass = common.classes.Tooltip
	local ttDraw = ttClass.Draw
	function ttClass:Draw(...)
		local prev = SetDrawColor
		SetDrawColor = function(r, g, b, a)
			if a == 0.85 then a = 1 end
			return prev(r, g, b, a)
		end
		local ok, err = pcall(ttDraw, self, ...)
		SetDrawColor = prev
		if not ok then error(err, 0) end
	end
end

-- Подсказка рисуется изнутри Draw кнопки или списка: ограничение ширины подписи (ужатие шрифта кнопки)
-- на неё не распространяется. Init.PatchAffixTooltips перезагружает класс Tooltip в первом кадре,
-- поэтому обёртку ставим на актуальный класс после него.
do
	local patchAffix = russian.PatchAffixTooltips
	local function patchFit()
		local ttClass = common.classes.Tooltip
		if ttClass and not rawget(ttClass, "ruFitReset") then
			ttClass.ruFitReset = true
			local draw = ttClass.Draw
			ttClass.Draw = function(self, ...)
				local prevFit, prevBounds = russian.fitWidth, bounds
				russian.fitWidth, bounds = nil, nil
				local res = { pcall(draw, self, ...) }
				russian.fitWidth, bounds = prevFit, prevBounds
				if not res[1] then error(res[2], 0) end
				return unpack(res, 2)
			end
		end
	end
	russian.PatchAffixTooltips = function(...)
		local res = { pcall(patchAffix, ...) }
		patchFit()
		if not res[1] then error(res[2], 0) end
		return unpack(res, 2)
	end
end

-- Поле уровня персонажа: подпись "Уровень" не помещается рядом с числом
do
	local editClass = common.classes.EditControl
	local editDraw = editClass.Draw
	local shortPrompts = { Level = "Ур." }
	function editClass:Draw(...)
		local short = shortPrompts[self.prompt]
		if short and self.width and self.width <= 140 then
			local prompt = self.prompt
			self.prompt = short
			local ok, err = pcall(editDraw, self, ...)
			self.prompt = prompt
			if not ok then error(err, 0) end
			return
		end
		return editDraw(self, ...)
	end
end


-- ============================================================ 4. правки отдельных вкладок

-- Свойства экземпляров правятся сразу после создания вкладки: оборачиваем конструкторы классов.
-- Классы тянут данные игры, поэтому подключаем их к первому кадру (как PatchGemSelect в Init.lua).
local function afterCtor(className, fix)
	LoadModule("Classes/" .. className)
	local class = common.classes[className]
	local ctor = class and rawget(class, className)
	if not ctor then return end
	rawset(class, className, function(self, ...)
		local ret = ctor(self, ...)
		local ok, err = pcall(fix, self)
		if not ok then logError(className .. " ctor", err) end
		return ret
	end)
end

-- Подписи аффиксов карты в конфигурации: апстрим склеивает слова двух колонок через пробелы
local function upperFirstCyr(str)
	local b1, b2 = str:byte(1, 2)
	if b1 == 208 and b2 and b2 >= 176 and b2 <= 191 then return "\208" .. string.char(b2 - 32) .. str:sub(3) end
	if b1 == 209 and b2 and b2 >= 128 and b2 <= 143 then return "\208" .. string.char(b2 + 32) .. str:sub(3) end
	return str
end

-- Поле выпадающего списка по ширине самой длинной переведённой подписи (не шире maxW)
local function growDropDown(dd, maxW)
	if type(dd) ~= "table" or type(dd.width) ~= "number" or not dd.list then return end
	local need = 0
	for _, e in ipairs(dd.list) do
		local label = type(e) == "table" and e.label or e
		if type(label) == "string" then
			need = math.max(need, DrawStringWidth(16, "VAR", label))
		end
	end
	need = need + (dd.height or 18) + 14
	if need > dd.width then dd.width = math.min(need, maxW) end
end

-- Список камней: длинное русское название не должно доходить до маркера "+" справа
function russian.PatchGemDraw(gemClass)
	local gemDraw = gemClass.Draw
	function gemClass:Draw(...)
		if not self.dropped then return gemDraw(self, ...) end
		local w, h = self:GetSize()
		local sb = self.controls and self.controls.scrollBar
		local limit = w - 4 - h / 2 - ((sb and sb.enabled) and 18 or 0) - 10
		local prev = DrawString
		DrawString = function(left, top, align, height, font, text)
			if align == "LEFT" and left == 0 and font == "VAR" and type(text) == "string" and height == h - 4 then
				local shown = russian.suspend == 0 and russian.Translate(text) or text
				if textWidth(height, font, shown) > limit then
					local fit = fitHeight(height, font, shown, limit)
					top = top + math.floor((height - fit) / 2)
					height = fit
				end
			end
			return prev(left, top, align, height, font, text)
		end
		local ok, err = pcall(gemDraw, self, ...)
		DrawString = prev
		if not ok then error(err, 0) end
	end
end

function russian.PatchTabs()
	do
		local mm = data and data.mapMods
		for _, kind in ipairs({ "Prefix", "Suffix" }) do
			for _, e in ipairs(mm and mm[kind] or { }) do
				local ru = e.val ~= "NONE" and names[e.val]
				if ru then e.label = upperFirstCyr(ru) end
			end
		end
	end
	-- Вкладка импорта: подписи флажков длиннее английских, сдвигаем флажки вправо по цепочке
	afterCtor("ImportTab", function(self)
		local c = self.controls
		local offsets = {
			charImportTreeClearJewels = 135, siteCharImportTreeClearJewels = 135,
			charImportItemsClearSkills = 115, siteCharImportItemsClearSkills = 115,
			charImportItemsClearItems = 270, siteCharImportItemsClearItems = 270,
			charImportItemsIgnoreWeaponSwap = 440, siteCharImportItemsIgnoreWeaponSwap = 440,
		}
		for key, x in pairs(offsets) do
			if c[key] then c[key].x = x end
		end
	end)
	-- Вкладка группы: русские подписи шире английских, раздвигаем ряд управления
	afterCtor("PartyTab", function(self)
		local c = self.controls
		if c.appendNotReplace then c.appendNotReplace.x = 175 end
		if c.removeEffects then c.removeEffects.width = 210 end
		if c.ShowAdvanceTools then c.ShowAdvanceTools.x = 300 end
		if c.editAurasLabel then c.editAurasLabel.x = -250 end
		-- Примечание не должно заходить под правую колонку: ужимаем шрифт
		if c.notesDesc then
			c.notesDesc.ruMaxWidth = function() return self.width / 2 - 40 end
		end
	end)
	-- Конфигурация: списки с длинными русскими подписями ("Хранитель/верховный босс")
	afterCtor("ConfigTab", function(self)
		-- Заголовок подсказки аффикса карты: название в словаре строчное ("коагуляции"), в списке оно с большой буквы
		for var, c in pairs(self.varControls or { }) do
			if type(var) == "string" and var:match("^Map[PS]") and type(c.tooltipFunc) == "function" and not c.ruTitleFix then
				local orig = c.tooltipFunc
				c.ruTitleFix = true
				c.tooltipFunc = function(tooltip, mode, index, value, ...)
					local ret = orig(tooltip, mode, index, value, ...)
					local first = tooltip and tooltip.lines and tooltip.lines[1]
					if first and type(first.text) == "string" and type(value) == "table" and type(value.val) == "string" then
						local ru = name(value.val)
						if hasCyr(ru) and first.text == "^7" .. value.val then
							first.text = "^7" .. upperFirstCyr(ru)
						end
					end
					return ret
				end
			end
		end
		for _, c in pairs(self.varControls or { }) do
			if c._className == "DropDownControl" then
				-- Раздел конфигурации шириной 360: поле не должно выходить за рамку (длинная подпись ужимается шрифтом)
				local room = type(c.x) == "number" and (352 - c.x) or 260
				growDropDown(c, math.max(c.width or 0, math.min(room, 260)))
			end
		end
	end)
	-- Поле имени билда: апстрим рисует рамку с отступом 91 под английскую метку "Current build:",
	-- а метка и имя - одной строкой. Русская метка другой ширины, и имя съезжает с рамки:
	-- рисуем метку и имя раздельно, рамку отступаем по реальной ширине метки.
	do
		local build = main.modes and main.modes.BUILD
		local origInit = build and rawget(build, "Init")
		if origInit then
			build.Init = function(self, ...)
				local ret = origInit(self, ...)
				local ctl = self.controls and self.controls.buildName
				local origWidth = ctl and rawget(ctl, "width")
				if ctl and type(origWidth) == "function" then
					local function labelOff()
						return math.ceil(DrawStringWidth(16, "VAR", "Current build:")) + 6
					end
					ctl.width = function(c)
						local w = origWidth(c)
						local off = labelOff()
						-- Лимит апстрима считан под отступ 98: если метка шире, укорачиваем имя
						local extra = off + 8 - 98
						if extra > 0 and self.strWidth then
							self.strWidth = math.max(0, self.strWidth - extra)
							self.strLimited = true
						end
						return (self.strWidth or 0) + off + 8
					end
					local origDraw = ctl.Draw
					-- miscTooltip - локальная переменная Build.lua: достаём её из замыкания исходной Draw
					local miscTooltip
					for i = 1, 60 do
						local n, v = debug.getupvalue(origDraw, i)
						if not n then break end
						if n == "miscTooltip" then miscTooltip = v break end
					end
					ctl.Draw = function(c)
						local x, y = c:GetPos()
						local sw = self.strWidth or 0
						local off = labelOff()
						SetDrawColor(0.5, 0.5, 0.5)
						DrawImage(nil, x + off, y, sw + 8, 20)
						SetDrawColor(0, 0, 0)
						DrawImage(nil, x + off + 1, y + 1, sw + 6, 18)
						SetDrawColor(1, 1, 1)
						DrawString(x, y + 2, "LEFT", 16, "VAR", "Current build:")
						SetViewport(x + off + 4, y + 2, sw, 16)
						DrawString(0, 0, "LEFT", 16, "VAR", self.buildName)
						SetViewport()
						-- Подсказка апстрима: рисуем её оригинальной функцией без повторной отрисовки рамки
						if miscTooltip and c:IsMouseInBounds() then
							local w, h = c:GetSize()
							SetDrawLayer(nil, 10)
							miscTooltip:Clear()
							if self.dbFileSubPath and self.dbFileSubPath ~= "" then
								miscTooltip:AddLine(16, self.dbFileSubPath .. self.buildName)
							elseif self.strLimited then
								miscTooltip:AddLine(16, self.buildName)
							end
							miscTooltip:Draw(x, y, w, h, main.viewPort)
							SetDrawLayer(nil, 0)
						end
					end
				end
				return ret
			end
		end
	end
	-- Вкладка сравнения: кнопки подвкладок и импорта шире английских ("Общая информация")
	afterCtor("CompareTab", function(self)
		local c = self.controls
		for _, key in ipairs({ "subTabSummary", "subTabTree", "subTabSkills", "subTabItems", "subTabCalcs", "subTabConfig", "importBtn", "reimportBtn", "copySpecBtn", "copySpecUseBtn" }) do
			local b = c[key]
			if b and type(b.width) == "number" and b.label then
				local need = DrawStringWidth(16, "VAR", tr(b.label)) + 24
				if need > b.width then b.width = need end
			end
		end
	end)
	-- Списки сортировки баз предметов и самоцветов: одинаковая форма "Сортировка: ..." у всех строк
	-- (в списке иллюзий те же английские строки переводятся короче: "По здоровью")
	for _, className in ipairs({ "ItemDBControl", "NotableDBControl" }) do
		LoadModule("Classes/" .. className)
		local cls = common.classes[className]
		local orig = cls and rawget(cls, "BuildSortOrder")
		if orig then
			cls.BuildSortOrder = function(self, ...)
				local ret = orig(self, ...)
				for _, e in ipairs(self.sortDropList or { }) do
					local rest = type(e.label) == "string" and e.label:match("^Sort by (.+)$")
					if rest then
						local full = name("Sort by " .. rest)
						e.label = full:find("^Сортировка: ") and full or ("Сортировка: " .. name(rest))
					end
				end
				return ret
			end
		end
	end
	-- Выпадающий список татуировок: названия с описанием длиннее стандартных 300 пикселей
	do
		LoadModule("Classes/TreeTab")
		local tt = common.classes.TreeTab
		local orig = tt and rawget(tt, "ModifyNodePopup")
		if orig then
			tt.ModifyNodePopup = function(self, ...)
				local ret = orig(self, ...)
				local pop = main.popups[1]
				local dd = pop and pop.controls and pop.controls.modSelect
				if dd then dd.maxDroppedWidth = 1200 dd.width = 410 dd:CheckDroppedWidth(true) end
				local c = pop and pop.controls
				if c and c.reset and c.save and c.close and c.reset.width == 80 then
					c.reset.width = 112
					c.save.x, c.close.x = -108, 108
					if c.totalTattoos then c.totalTattoos.width = 210 end
				end
				return ret
			end
		end
	end
	-- Вкладка умений: подсказка под списком групп не должна заходить под таблицу камней
	afterCtor("SkillsTab", function(self)
		local tip, list = self.controls.groupTip, self.controls.groupList
		if tip and list then
			tip.ruMaxWidth = function() return list:GetSize() + 10 end
		end
	end)
end

-- Справка: колонка описаний начинается на 135, русские названия клавиш ("PgUp/PgDn/колесо мыши") шире
do
	local about = main.OpenAboutPopup
	if about then
		main.OpenAboutPopup = function(self, ...)
			-- Вторая колонка сдвинута на 50 пикселей: строки справки переносим уже
			local wrap = main.WrapString
			main.WrapString = function(s, str, height, width)
				if width == 620 then width = 530 elseif width == 675 then width = 635 end
				return wrap(s, str, height, width)
			end
			local okAbout, ret = pcall(about, self, ...)
			main.WrapString = wrap
			if not okAbout then error(ret, 0) end
			local pop = self.popups and self.popups[1]
			local list = pop and pop.controls and pop.controls.changelog
			if list and list.columns and list.columns[2] and list.columns[2].x == 135 then
				list.columns[2].x = 185
			end
			return ret
		end
	end
end

-- Окно создания предмета: подписи ("Редкость:", "Базовое:") шире 50 пикселей и вылезают за левый край
do
	local open = main.OpenPopup
	if open then
		-- Подписи слева от полей (правый край на labelX) и сами поля (левый край на ctlX) сдвигаем вправо:
		-- русские подписи ("Свойство #1:", "Модификатор:") шире 75-95 пикселей и ужимаются шрифтом
		local function shiftFields(controls, dx, labelX, ctlX)
			for _, c in pairs(controls) do
				if type(c) == "table" and type(c.x) == "number" and type(c.anchor) == "table" then
					if c._className == "LabelControl" and c.anchor.point == "TOPRIGHT" and c.x == labelX then
						c.x = c.x + dx
					elseif c.anchor.point == "TOPLEFT" and c.x == ctlX and type(c.width) == "number" then
						c.x = c.x + dx
						c.width = c.width - dx
					end
				end
			end
		end
		main.OpenPopup = function(self, width, height, title, controls, ...)
			-- Заголовок окна считается по его тексту: "тату" вместо "татуировок" не нужно, кнопка остаётся короткой
			local shownTitle = title == "Reset Tree/Tattoos" and "Reset Tree / Tattoos" or title
			local ret = open(self, width, height, shownTitle, controls, ...)
			local pop = self.popups and self.popups[1]
			if title == "Corrupt Item" and controls then
				shiftFields(controls, 20, 75, 80)
				if controls.save and controls.close then
					controls.save.width = 110
					controls.save.x = -60
				end
			elseif (title == "Add Modifier to Item" or title == "Add Crucible Modifier to Item") and controls then
				shiftFields(controls, 20, 95, 100)
			elseif title == "Enchant Item" and controls then
				if controls.allSkills and controls.allSkills.x == 350 then controls.allSkills.x = 395 end
				if controls.save then
					controls.save.width = 110
					controls.save.x = -100
				end
			end
			if title == "Craft Item" and controls then
				-- Подписи не задают цвет сами и берут цвет предыдущего поля (цвет редкости): рисуем их белыми
				for _, c in pairs(controls) do
					if type(c) == "table" and c._className == "LabelControl" and not c.ruWhite then
						local draw = c.Draw
						c.ruWhite = true
						c.Draw = function(ctl, ...) SetDrawColor(1, 1, 1) return draw(ctl, ...) end
					end
				end
			end
			if title == "Reset Tree/Tattoos" and controls and controls.removeTattoo and controls.reset and controls.cancel and pop then
				-- Русские подписи кнопок и предупреждения длиннее английских
				local popW = width + 190
				controls.removeTattoo.width = 200
				controls.reset.width, controls.cancel.width = 150, 150
				controls.reset.x, controls.cancel.x = -(100 + 8 + 75), 100 + 8 + 75
				pop.width = popW
				pop.x = function() return math.floor((main.screenW - popW) / 2) end
			end
			if title == "Craft Item" and controls and controls.rarityLabel and controls.rarityLabel.x == 50 and pop then
				local grow = 30
				for _, name in ipairs({ "rarityLabel", "typeLabel", "baseLabel" }) do controls[name].x = controls[name].x + grow end
				controls.type.x = controls.type.x + grow
				controls.base.x = controls.base.x + grow
				controls.rarity.x = controls.rarity.x + grow / 2
				controls.title.x = controls.title.x + grow / 2
				pop.width = width + grow
				pop.x = function() return math.floor((main.screenW - (width + grow)) / 2) end
			end
			if controls and controls.sortLabel and controls.sort and controls.sortLabel.x == 350 and pop and controls.sortLabel.ruShifted == nil then
				local grow = 60
				controls.sortLabel.ruShifted = true
				for key, c in pairs(controls) do
					if type(c) == "table" and type(c.x) == "number" and type(c.width) == "number" and c ~= controls.sort
						and c.x + c.width == width - 10 then
						c.width = c.width + grow
					end
				end
				controls.sortLabel.x = controls.sortLabel.x + grow
				controls.sort.x = controls.sort.x + grow
				pop.width = width + grow
				pop.x = function() return math.floor((main.screenW - (width + grow)) / 2) end
			end
			return ret
		end
	end
end

-- Настройки: списки масштаба и темы силы узлов с длинными русскими подписями
do
	local options = main.OpenOptionsPopup
	if options then
		main.OpenOptionsPopup = function(self, ...)
			local ret = options(self, ...)
			local pop = self.popups and self.popups[1]
			local c = pop and pop.controls
			if c then
				for _, key in ipairs({ "dpiScaleOverride", "nodePowerTheme", "proxyType", "connectionProtocol" }) do
					if c[key] then growDropDown(c[key], 260) end
				end
			end
			return ret
		end
	end
end

-- Окно смены пути настроек: пять строк текста (80 пикселей) заходят на поле ввода, которое стоит на 60
do
	local pathPopup = main.OpenPathPopup
	if pathPopup then
		main.OpenPathPopup = function(self, ...)
			local ret = pathPopup(self, ...)
			local pop = self.popups and self.popups[1]
			local c = pop and pop.controls
			if c and c.userPath and c.userPath.y == 60 then
				c.userPath.y = 88
				pop.height = 178
				pop.y = function() return math.floor((main.screenH - 178) / 2) end
			end
			return ret
		end
	end
end

-- ============================================================ 5. справка и список изменений

-- Справка (help.txt) показывается по-русски: подменяем файл при чтении
do
	local ioOpen, ioLines = io.open, io.lines
	local function ruHelp(name)
		if type(name) == "string" and name:match("help%.txt$") and not name:find("help_ru", 1, true) then
			local f = ioOpen("Russian/help_ru.txt", "r")
			if f then
				f:close()
				return "Russian/help_ru.txt"
			end
		end
		return name
	end
	io.open = function(name, ...) return ioOpen(ruHelp(name), ...) end
	io.lines = function(name, ...) return ioLines(ruHelp(name), ...) end
end

-- Правки вкладок подключаем к первому кадру: к этому моменту загружены данные игры
do
	local launchFrame = launch.OnFrame
	local patched = false
	function launch:OnFrame(...)
		if not patched then
			patched = true
			local ok, err = pcall(russian.PatchTabs)
			if not ok then logError("PatchTabs", err) end
		end
		return launchFrame(self, ...)
	end
end

-- Dev-only: POB_RU_OFF=1 отключает перевод (проверка, воспроизводится ли проблема и в английской версии)
if os.getenv("POB_RU_OFF") then
	russian.Translate = function(text) return text end
end

return russian
