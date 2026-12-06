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
local origTranslate = russian.Translate
local skip = os.getenv("POB_RU_FIXSKIP") or ""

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
		local ok, a, b = pcall(fn, ...)
		if ok then return a, b end
		logError(where, a)
		return fallback(...)
	end
end

-- ============================================================ 1. шаблонные строки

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

-- Правила для целой строки (без цветовых кодов в начале): { шаблон, функция(захваты) -> перевод | nil, late }
-- late: применять только если обычный перевод ничего не изменил
local rules = {
	{ "^Active Skill #(%d+):$", function(n) return "Активное умение #" .. n .. ":" end },
	{ "^Active Skill #(%d+)'s Main Minion Skill:$", function(n) return "Основное умение приспешника активного умения #" .. n .. ":" end },
	{ "^Implicit #(%d+):$", function(n) return "Свойство #" .. n .. ":" end },
	{ "^Node (%d+):$", function(n) return "Узел " .. n .. ":" end },
	{ "^(.-) %- Tier: (%d+)$", function(mod, tier) return name(mod) .. " - уровень " .. tier end },
	{ "^(.-) %((Prefix)%)$", function(mod) return name(mod) .. " (префикс)" end },
	{ "^(.-) %((Suffix)%)$", function(mod) return name(mod) .. " (суффикс)" end },
	{ "^Level (%d+) (.+)$", function(lvl, class) return "Уровень " .. lvl .. " " .. name(class) end },
	{ "^(%d+) %(Tier (%d+)%): (.+)$", function(lvl, tier, pct) return lvl .. " (тир " .. tier .. "): " .. pct end },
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
	local orig = origTranslate(line)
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
	local cached = cache[text]
	if cached then
		return cached
	end
	local result
	local ok = false
	local lines = { }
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
	cache[text] = result
	cacheSize = cacheSize + 1
	return result
end

russian.Translate = guard("Translate", translateFixed, origTranslate)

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

-- Строковый поиск PoB (string.matchOrPattern) работает по английскому тексту. Если в запросе есть
-- кириллица, ищем в переводе текста (названия, моды, подписи), а английский запрос работает как раньше.
local matchOrPattern = string.matchOrPattern
if matchOrPattern and not skip:find("search") then
	function string.matchOrPattern(haystack, pattern)
		if s_find(pattern, "[\208\209]") then
			local ok, res = pcall(matchOrPattern, lowerCyr(russian.Translate(haystack)), lowerCyr(pattern))
			return ok and res
		end
		return matchOrPattern(haystack, pattern)
	end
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
local okHelpers, helpers = false, nil
if not skip:find("search") then okHelpers, helpers = pcall(require, "Modules.BuildListHelpers") end
if okHelpers and helpers and helpers.FilterList and not skip:find("search") then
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

local atlasHeights = { 10, 12, 14, 16, 18, 20, 22, 24, 26, 28, 32, 36, 40, 48, 56, 64 }
-- Крупнейший размер атласа, при котором текст влезает в maxWidth (минимум 12, если не влезает - 10)
local function fitHeight(height, font, text, maxWidth)
	local fit = atlasHeights[1]
	for i = #atlasHeights, 1, -1 do
		local h = atlasHeights[i]
		if h <= height then
			fit = h
			if drawWidth(h, font, text) <= maxWidth then
				break
			end
		end
	end
	return fit
end
russian.FitHeight = fitHeight

-- Границы открытого всплывающего окна: подпись не должна выходить за его левый край
local popupPad = 8
function russian.PopupBounds()
	local pop = main.popups and main.popups[1]
	if pop and pop.GetPos then
		local x, y = pop:GetPos()
		local w, h = pop:GetSize()
		return x, y, x + w, y + h
	end
end

if not skip:find("font") then
DrawString = guard("DrawString", function(left, top, align, height, font, text)
	font = chooseFont(height, font, text)
	return prevDrawString(left, top, align, height, font, text)
end, prevDrawString)

DrawStringWidth = guard("DrawStringWidth", function(height, font, text)
	font = chooseFont(height, font, text)
	return prevDrawStringWidth(height, font, text)
end, prevDrawStringWidth)
drawWidth = DrawStringWidth
end

-- Подписи (LabelControl) выровнены по правому краю поля, и русский текст уходит за левый край окна
if not skip:find("label") then
LoadModule("Classes/LabelControl")
	local labelClass = common.classes.LabelControl
	local labelDraw = labelClass.Draw
	labelClass.Draw = guard("LabelControl.Draw", function(self)
		local px, _, _, _ = russian.PopupBounds()
		if px then
			local x, y = self:GetPos()
			local w = self:GetSize()
			local label = self:GetProperty("label")
			local height = self:GetProperty("height")
			-- Только подписи внутри окна
			if x < px + popupPad and x + w > px and type(label) == "string" then
				local avail = x + w - (px + popupPad)
				local shown = russian.Translate(label)
				if avail > 20 and drawWidth(height, "VAR", shown) > avail then
					local fit = fitHeight(height, "VAR", shown, avail)
					prevDrawString(x + w, y + math.floor((height - fit) / 2), "RIGHT_X", fit, "VAR", label)
					return
				end
			end
		end
		return labelDraw(self)
	end, labelDraw)
end

-- Выпадающие списки: выбранное значение шире поля ужимаем шрифтом (список в раскрытом виде сам подгоняет ширину)
if not skip:find("dd") then
LoadModule("Classes/DropDownControl")
	local ddClass = common.classes.DropDownControl
	local ddDraw = ddClass.Draw
	function ddClass:Draw(...)
		if self.dropped then
			return ddDraw(self, ...)
		end
		local w, h = self:GetSize()
		local prev = russian.fitWidth
		russian.fitWidth = w - h - 6
		local ok, err = pcall(ddDraw, self, ...)
		russian.fitWidth = prev
		if not ok then error(err, 0) end
	end
end

return russian
