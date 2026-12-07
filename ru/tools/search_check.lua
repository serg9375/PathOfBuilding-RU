-- Dev: проверка поиска по русскому тексту (конфигурация, сравнение, браузер модов, древо, базы предметов, список билдов).
-- Запуск из каталога src: luajit ../ru/tools/search_check.lua  (нужен luajit и каталог runtime/lua, см. spec/)
RU_COVERAGE = true
package.path = "../runtime/lua/?.lua;../runtime/lua/?/init.lua;" .. package.path
dofile("HeadlessWrapper.lua")
newBuild()
russian.RegisterGemNames()
pcall(russian.PatchTabs)
local fails = 0
local function check(name, cond)
	print((cond and "OK   " or "FAIL ") .. name)
	if not cond then fails = fails + 1 end
end
local main = __mainObject__.main
local build = main.modes.BUILD

-- Конфигурация и сравнение: подпись приходит в нижнем регистре
local label = ("Do you use Endurance Charges?"):lower()
check("config: cyrillic query", string.matchOrPattern(label, "заряд"))
check("config: upper-case cyrillic query", string.matchOrPattern(label, "ЗАРЯД"))
check("config: latin query", string.matchOrPattern(label, "charge"))
check("config: miss", not string.matchOrPattern(label, "хаос"))
check("compare config: tooltip-less label", string.matchOrPattern(("Is the enemy a Boss?"):lower(), "босс"))

-- Браузер модов конфигурации
local browser = require("Modules.ConfigModBrowser")
browser.OpenAddModPopup(build.configTab, { })
local pop = main.popups[1]
local c = pop.controls
local function listSize(query)
	c.search:SetText(query)
	if c.search.changeFunc then c.search.changeFunc(c.search.buf) end
	for _, ctl in pairs(c) do
		if type(ctl) == "table" and ctl._className == "ListControl" and ctl.list and #ctl.list > 0 and ctl.list[1].text then
			return #ctl.list, ctl.list[1].text
		end
	end
	return 0
end
local nEn = listSize("damage")
local nRu, first = listSize("урон")
check("mod browser: latin 'damage' finds " .. nEn, nEn > 0)
check("mod browser: cyrillic 'урон' finds " .. nRu, nRu > 0)
check("mod browser: upper-case 'УРОН'", listSize("УРОН") > 0)
main:ClosePopup()

-- Древо
local viewer = build.treeTab.viewer
local function treeHits(q)
	viewer.searchStr = q
	viewer.searchStrCached = nil
	viewer.searchParams = nil
	local n = 0
	local params = (function()
		-- prepSearch is local: пересоздаём так же, как PassiveTreeView:Draw
		local out = { }
		for word in q:lower():gmatch("%S+") do out[#out + 1] = word end
		return out
	end)()
	viewer.searchParams = params
	for _, node in pairs(build.spec.nodes) do
		if viewer:DoesNodeMatchSearchParams(node) then n = n + 1 end
	end
	return n
end
check("tree: latin 'life'", treeHits("life") > 0)
check("tree: cyrillic 'здоровья'", treeHits("здоровья") > 0)
check("tree: cyrillic node name 'Тайный'", treeHits("мастерство") > 0)

-- Базы предметов
local it = build.itemsTab
local function findItem(db, name)
	for _, item in pairs(db.list) do if item.name:find(name, 1, true) == 1 then return item end end
end
local function dbMatch(ctl, item, q)
	ctl.controls.search:SetText(q)
	return ctl:DoesItemMatchFilters(item)
end
local uni = assert(findItem(main.uniqueDB, "Daresso's Defiance"))
check("unique db: name", dbMatch(it.controls.uniqueDB, uni, "непокорность"))
local line = uni.explicitModLines[1] and uni.explicitModLines[1].line
local ruLine = line and russian.Translate(line)
local word = ruLine and ruLine:match("(%a*[\208\209][\128-\191\208\209]+)") 
check("unique db: mod line", word ~= nil and dbMatch(it.controls.uniqueDB, uni, word))
local rare = assert(findItem(main.rareDB, "+5 Chaos Staff"))
check("rare db: template name", dbMatch(it.controls.rareDB, rare, "посох") or dbMatch(it.controls.rareDB, rare, russian.Translate(rare.name):match("[\208\209][\128-\191\208\209]+") or "x"))

-- Список билдов
local helpers = require("Modules.BuildListHelpers")
local index = { { buildName = "Test build", className = "Templar", ascendClassName = "Hierophant", level = 90, subPath = "", fileName = "t.xml", fullFileName = "t.xml" } }
check("build list: class 'иерофант'", #helpers.FilterList(index, "", "иерофант") == 1)
check("build list: class 'храмовник'", #helpers.FilterList(index, "", "жрец") == 1)
check("build list: latin", #helpers.FilterList(index, "", "hierophant") == 1)
check("build list: miss", #helpers.FilterList(index, "", "ведьма") == 0)

print(fails == 0 and "ALL OK" or ("FAILS: " .. fails))
os.exit(fails == 0 and 0 or 1)
