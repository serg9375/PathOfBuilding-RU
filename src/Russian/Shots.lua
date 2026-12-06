-- Path of Building: русская локализация
--
-- Module: Russian Shots
-- Dev-only: скриптовые скриншоты экранов без реального ввода. Включается переменной окружения
-- POB_RU_SHOTS=<каталог для PNG>; в обычном запуске модуль не загружается.
-- Необязательно: POB_RU_BUILD=<имя .xml из каталога сборок>.
-- Запуск: ru\tools\shots.ps1 <каталог>
local russian, main = ...
local outDir = os.getenv("POB_RU_SHOTS")

-- Dev-only: POB_RU_AUDIT=<audit.lua> запускает расширенный сценарий обхода экранов вместо стандартного
if os.getenv("POB_RU_AUDIT") then
	assert(loadfile(os.getenv("POB_RU_AUDIT")))(russian, main)
	return
end

-- Курсор подменяется, клавиатура/мышь пользователя не читаются
local fakeX, fakeY = -100, -100
function GetCursorPos() return fakeX, fakeY end
function IsKeyDown() return false end

local function log(...)
	local msg = string.format(...)
	ConPrintf("Shots: " .. msg)
	local f = io.open(outDir .. "/shots.log", "a")
	if f then
		f:write(msg, "\n")
		f:close()
	end
end

local steps = { }

local co
local function wait(frames)
	for _ = 1, frames do coroutine.yield() end
end

local function waitMs(ms)
	local t = GetTime() + ms
	while GetTime() < t do coroutine.yield() end
end

local lastShot = 0
local function shot(label)
	wait(8)
	-- Имя файла движка - секунды, поэтому снимки разносим во времени
	while GetTime() - lastShot < 1200 do coroutine.yield() end
	local t = os.time()
	ConExecute("screenshot png")
	lastShot = GetTime()
	wait(5)
	for _, dt in ipairs({ 0, 1, -1, 2 }) do
		local name = os.date("%m%d%y_%H%M%S", t + dt)
		local src = GetRuntimePath() .. "/SimpleGraphic/Screenshots/" .. name .. ".png"
		local f = io.open(src, "rb")
		if f then
			local data = f:read("*a")
			f:close()
			local out = io.open(outDir .. "/" .. label .. ".png", "wb")
			if out then
				out:write(data)
				out:close()
			end
			os.remove(src)
			log("%s", label)
			return
		end
	end
	log("не найден файл снимка для %s", label)
end

local function hover(x, y, frames)
	fakeX, fakeY = x, y
	wait(frames or 6)
end

local function centre(control)
	local x, y = control:GetPos()
	local w, h = control:GetSize()
	return x + w / 2, y + h / 2
end

local function try(fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok then
		log("ошибка: %s", tostring(err))
	end
end

local function findBuild()
	local want = os.getenv("POB_RU_BUILD")
	local dir = main.buildPath
	local handle = NewFileSearch(dir .. "*.xml")
	local first
	while handle do
		local name = handle:GetFileName()
		first = first or name
		if want and name == want then
			return dir .. name, (name:gsub("%.xml$", ""))
		end
		if not handle:NextFile() then
			break
		end
	end
	if first then
		return dir .. first, (first:gsub("%.xml$", ""))
	end
end

local function script()
	local n = 0
	while not (main.mode and not main.newMode) do
		n = n + 1
		if n % 120 == 1 then
			log("ожидание: mode=%s newMode=%s treeTab=%s", tostring(main.mode), tostring(main.newMode), tostring(main.modes.BUILD.treeTab))
		end
		coroutine.yield()
	end
	wait(30)
	local path, name = findBuild()
	local f = io.open(outDir .. "/shots.log", "w") if f then f:close() end
	log("каталог сборок: %s", tostring(main.buildPath))
	if not path then
		path, name = nil, "Unnamed build"
	end
	do
		main:SetMode("BUILD", path or false, name)
		wait(5)
		while not (main.mode == "BUILD" and not main.newMode) do coroutine.yield() end
		wait(60)
		log("сборка: %s", path)
	end
	local build = main.modes.BUILD
	log("кнопка обновления: %s | %s | %s", russian.Translate("Checking..."), russian.Translate("Downloading 3/10"), russian.Translate("Totem Purity of Elements"))
	-- POB_RU_TEXTSHOTS=1: только подсказки с переводами данных (узлы, предметы, аффиксы), см. ShotsText.lua
	if os.getenv("POB_RU_TEXTSHOTS") then
		local chunk, err = loadfile(GetScriptPath() .. "/Russian/" .. (os.getenv("POB_RU_TEXTSHOTS") == "nodes" and "ShotsNodes" or "ShotsText") .. ".lua")
		if chunk then try(chunk, russian, main, build, shot, wait, log) else log("ошибка: %s", tostring(err)) end
		Exit()
		return
	end
	-- POB_RU_UPDATE_BTN=1: вид как у установленной программы (без плашки режима разработчика, кнопка обновления в состоянии проверки)
	if os.getenv("POB_RU_UPDATE_BTN") then
		launch.devMode = false
		ToastNotification:Clear(true)
		launch.updateCheckRunning = true
		launch.updateProgress = "Checking..."
	end

	-- Режим замера: POB_RU_MEASURE=<файл со строками>, ширины (шрифт VAR, высота 16) пишутся в <файл>.out
	local measure = os.getenv("POB_RU_MEASURE")
	if measure then
		local inp, out = io.open(measure, "r"), io.open(measure .. ".out", "w")
		russian.suspend = russian.suspend + 1
		for line in inp:lines() do
			line = line:gsub("\r$", "")
			out:write(line, "\t", DrawStringWidth(16, "VAR", line), "\n")
		end
		russian.suspend = russian.suspend - 1
		out:close() inp:close()
		Exit()
		return
	end

	-- Запоминаем область дерева, чтобы навести курсор на узлы
	local viewer = build.treeTab.viewer
	local treeView
	local viewerDraw = viewer.Draw
	function viewer:Draw(b, viewPort, ...)
		treeView = viewPort
		return viewerDraw(self, b, viewPort, ...)
	end

	local function view(mode, label)
		fakeX, fakeY = -100, -100
		build.viewMode = mode
		wait(20)
		shot(label)
	end

	local function treeNode(kind, label)
		build.viewMode = "TREE"
		wait(10)
		if not treeView then return end
		local tree = build.spec.tree
		local scale = math.min(treeView.width, treeView.height) / tree.size * viewer.zoom
		local ox = viewer.zoomX + treeView.x + treeView.width / 2
		local oy = viewer.zoomY + treeView.y + treeView.height / 2
		local best, bestD
		for _, node in pairs(build.spec.nodes) do
			if node.type == kind and node.rsq and node.group and not node.isProxy and not node.group.isProxy and node.dn then
				local sx, sy = node.x * scale + ox, node.y * scale + oy
				if sx > treeView.x + 100 and sx < treeView.x + treeView.width - 400 and sy > treeView.y + 200 and sy < treeView.y + treeView.height - 400 then
					local d = (sx - ox) ^ 2 + (sy - oy) ^ 2
					if not bestD or d < bestD then
						best, bestD = { sx, sy }, d
					end
				end
			end
		end
		if best then
			hover(best[1], best[2], 8)
			shot(label)
			fakeX, fakeY = -100, -100
		else
			log("нет узла %s", kind)
		end
	end

	view("TREE", "01-tree")
	try(treeNode, "Notable", "02-tree-notable")
	try(treeNode, "Keystone", "03-tree-keystone")
	try(treeNode, "Mastery", "04-tree-mastery")

	view("SKILLS", "05-skills")
	try(function()
		hover(centre(build.skillsTab.gemSlots[1].nameSpec))
		shot("06-skills-gem")
		fakeX, fakeY = -100, -100
	end)

	try(function()
		local spec = build.skillsTab.gemSlots[#build.skillsTab.gemSlots].nameSpec
		spec:SetText("взрыв", true)
		wait(6)
		shot("06b-skills-search")
		spec.dropped = false
		spec:SetText("")
	end)

	view("ITEMS", "07-items")
	try(function()
		local list = build.itemsTab.controls.itemList
		local x, y = list:GetPos()
		hover(x + 40, y + 10, 10)
		shot("08-items-tooltip")
		fakeX, fakeY = -100, -100
	end)
	try(function()
		for _, slot in ipairs(build.itemsTab.orderedSlots) do
			if slot.selItemId and slot.selItemId ~= 0 and slot:IsShown() then
				local x, y = slot:GetPos()
				local _, h = slot:GetSize()
				slot.dropped = true
				hover(x + 60, y + h + 10, 10)
				shot("08b-items-dropdown")
				slot.dropped = false
				break
			end
		end
		fakeX, fakeY = -100, -100
	end)

	view("CALCS", "09-calcs")
	view("CONFIG", "10-config")
	view("NOTES", "11-notes")
	view("IMPORT", "12-import")

	build.viewMode = "TREE"
	wait(10)
	try(function()
		local drop = build.controls.classDrop
		drop.dropped = true
		wait(6)
		shot("13-dropdown")
		drop.dropped = false
	end)
	try(function()
		main:OpenOptionsPopup()
		wait(10)
		shot("14-options")
		main:ClosePopup()
	end)
	try(function()
		main:OpenAboutPopup()
		wait(10)
		shot("15-about")
		main:ClosePopup()
	end)
	main:SetMode("LIST")
	wait(20)
	shot("16-buildlist")

	-- Отчёты: ужатые подписи кнопок и подписи вкладки "Расчёты"
	try(function()
		local out = io.open(outDir .. "/fit.tsv", "w")
		for text, r in pairs(russian.fitReport or { }) do
			out:write(string.format("%s\t%d->%d\tширина %d из %d\n", (text:gsub("\n", " ")), r[1], r[2], r[4], r[3]))
		end
		out:close()
		out = io.open(outDir .. "/calcs.tsv", "w")
		local seen = { }
		for _, section in ipairs(build.calcsTab.sectionList) do
			for _, subSec in ipairs(section.subSection) do
				for _, rowData in ipairs(subSec.data) do
					local label = rowData.label
					if label and not seen[label] then
						seen[label] = true
						russian.suspend = russian.suspend + 1
						local wEn = DrawStringWidth(16, "VAR", label .. "^7:")
						russian.suspend = russian.suspend - 1
						local ru = russian.Translate(label)
						local wRu = DrawStringWidth(16, "VAR", ru .. ":")
						out:write(string.format("%s\t%s\t%d\t%d\t%.2f\n", label, ru, wEn, wRu, wRu / math.max(wEn, 1)))
					end
				end
			end
		end
		out:close()
		out = io.open(outDir .. "/calcs_hdr.tsv", "w")
		for _, section in ipairs(build.calcsTab.sectionList) do
			for i, subSec in ipairs(section.subSection) do
				local ru = russian.Translate(subSec.label)
				local w = DrawStringWidth(16, "VAR BOLD", ru .. ":")
				local extra = 0
				if subSec.data.extra then extra = 120 end
				out:write(string.format("%s\t%s\t%d\t%d\t%d\n", subSec.label, ru, w, section.width, i))
			end
		end
		out:close()
	end)
	log("готово")
	Exit()
end

local launchFrame = launch.OnFrame
function launch:OnFrame(...)
	if not co then
		co = coroutine.create(script)
	end
	if coroutine.status(co) ~= "dead" then
		local ok, err = coroutine.resume(co)
		if not ok then
			log("сбой сценария: %s", tostring(err))
			Exit()
		end
	end
	return launchFrame(self, ...)
end
