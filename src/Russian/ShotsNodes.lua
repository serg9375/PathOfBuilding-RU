-- Path of Building: русская локализация
--
-- Module: Russian ShotsText
-- Dev-only: рисует подсказки с переведёнными данными игры для скриншотов (POB_RU_TEXTSHOTS=1).
local russian, main, build, shot, wait, log = ...

local overlay
local launchFrame = launch.OnFrame
function launch:OnFrame(...)
	local ret = launchFrame(self, ...)
	if overlay then
		local w, h = GetScreenSize()
		overlay:Draw(40, 40, 0, 0, { x = 0, y = 0, width = w, height = h })
	end
	return ret
end

local function show(label, fill)
	local tooltip = new("Tooltip"):Tooltip()
	local ok, err = pcall(fill, tooltip)
	if not ok then
		log("ошибка %s: %s", label, tostring(err))
		return
	end
	overlay = tooltip
	wait(10)
	shot(label)
	overlay = nil
end

local function itemTooltip(raw)
	return function(tooltip)
		local item = new("Item"):Item(raw)
		build.itemsTab:AddItemTooltip(tooltip, item)
	end
end

local function nodeTooltip(id)
	return function(tooltip)
		build.treeTab.viewer:AddNodeTooltip(tooltip, build.spec.nodes[id], build)
	end
end

local function lines(list)
	return function(tooltip)
		for _, line in ipairs(list) do
			tooltip:AddLine(16, line)
		end
	end
end

for _, id in ipairs({ 57279, 13374, 42264, 51108, 17818, 51421, 57280, 19401 }) do
	show("n" .. id, nodeTooltip(id))
end
-- Мастерство с эффектами: все варианты
for _, id in ipairs({ 12169, 18750, 15697 }) do
	if build.spec.nodes[id] then show("m" .. id, nodeTooltip(id)) end
end
