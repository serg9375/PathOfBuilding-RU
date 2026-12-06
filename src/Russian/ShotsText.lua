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

show("t1-node-name", nodeTooltip(37575))
show("t2-node-notable", nodeTooltip(33287))
show("t3-tattoo", function(tooltip)
	local node = build.spec.tree.tattoo.nodes["Ngamahu6"] or select(2, next(build.spec.tree.tattoo.nodes))
	local copy = copyTable(node, true)
	copy.type = copy.type or "Notable"
	copy.id = copy.id or 99999
	build.treeTab.viewer:AddNodeTooltip(tooltip, copy, build)
end)
show("t4-cluster", itemTooltip([[Rarity: RARE
Test Jewel
Large Cluster Jewel
Item Level: 84
Implicits: 3
{crafted}Adds 8 Passive Skills (enchant)
{crafted}2 Added Passive Skills are Jewel Sockets (enchant)
{crafted}Added Small Passive Skills grant: 12% increased Physical Damage (enchant)]]))
show("t5-unique-flavour", itemTooltip([[Rarity: UNIQUE
Stone of Lazhwar
Lapis Amulet]]))
show("t6-supported-by", itemTooltip([[Rarity: UNIQUE
Night's Hold
Black Maw Talisman]]))
show("t7-misc", lines({
	"^7Affix: Tier 2 (Frigid)",
	"^7Chilled Rusted Sword",
	"^7Spell, Duration",
	"^7You cannot be Shocked for 1 second after being Shocked",
	"^7Projectiles Split towards 3 targets",
	"^7Drops Shocked Ground while moving, lasting 2 seconds",
	"^7Base secondary duration is 1 seconds",
	"^7Pre 3.25.0",
	"^7Source: Drops from The Eater of Worlds (Uber)",
	"^7Berserk / Vulnerability / Bone Armour / Limbsplit / Divinarius",
	"^7Limited to 1 Runegraft of the River",
	"^7Grants Level 20 Barkskin",
}))
show("t8-supported", itemTooltip([[Rarity: RARE
Test Staff
Maraketh Bow
Item Level: 84
Implicits: 0
Socketed Gems are Supported by Level 20 Inspiration
Socketed Gems are Supported by Level 20 Awakened Added Fire Damage
Projectiles Pierce 2 additional Targets
Gain 1 Endurance Charge every second if you've been Hit Recently]]))
