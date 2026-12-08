-- Dev: подписи статов сортировки торгового генератора ("1.00 :  Full DPS") переводятся целиком.
-- Запуск из каталога src: luajit ../ru/tools/sortstat_check.lua
RU_COVERAGE = true
package.path = "../runtime/lua/?.lua;../runtime/lua/?/init.lua;" .. package.path
dofile("HeadlessWrapper.lua")
newBuild()
russian.RegisterGemNames()
pcall(russian.PatchTabs)
local fails = 0
local function check(src, want)
	local got = russian.Translate(src)
	local ok = got == want
	print((ok and "OK   " or "FAIL ") .. src .. " -> " .. got)
	if not ok then fails = fails + 1 end
end
check("1.00: Full DPS", "1.00: Полный DPS")
check("Full DPS: 1.00", "Полный DPS: 1.00")
check("1.00 :  Full DPS", "1.00 :  Полный DPS")
check("0.50 :  Effective Hit Pool", "0.50 :  Эфф. пул ударов")
check("0      :  Effective Hit Pool", "0      :  Эфф. пул ударов")
for _, stat in ipairs(data.powerStatList) do
	if not stat.ignoreForItems and stat.label ~= "Name" then
		local plain = russian.Translate(stat.label)
		local got = russian.Translate("0      :  " .. stat.label)
		local want = "0      :  " .. plain
		local ok = got == want
		if not ok then print("FAIL " .. stat.label .. " -> " .. got) fails = fails + 1
		elseif plain == stat.label then print("NOTE untranslated: " .. stat.label) end
	end
end
print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
