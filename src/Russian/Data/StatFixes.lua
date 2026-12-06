-- Исправления перевода строк со статами. Собрано ru/tools/build_ui.py из ru/stat_fixes.tsv
local t = {}
t["#% chance to Trigger Level # Summon Raging Spirit on Kill"]="#% шанс вызвать срабатывание Призыва неистового духа # уровня при убийстве"
t["Base Maximum Rage is #, and inherently grants #% More Attack Damage per # Rage"]="Базовый максимум свирепости равен #, и она по умолчанию даёт #% больше урона атаками за каждую единицу свирепости"
t["If you have a guaranteed source of Sap,"]="Если у вас есть гарантированный источник ошеломления,"
t["If you have a guaranteed source of Shock,"]="Если у вас есть гарантированный источник шока,"
t["Trigger Level # Summon Taunting Contraption when you use a Flask"]="Вызывает срабатывание Призыва провоцирующего устройства # уровня, когда вы используете флакон"
t["When Hit, gain a random Movement Speed modifier from #% reduced to #% increased, until Hit again"]="При получении удара дарует случайное изменение скорости передвижения от #% меньше до #% больше, вплоть до получения следующего удара"
t["You lose # Rage every second if you have not been Hit or gained Rage in the last # seconds."]="Вы теряете # свирепости каждую секунду, если по вам не попадали и вы не получали свирепость за последние # секунд."
t["the strongest one will apply instead unless this option would apply a stronger Sap."]="применяется сильнейший из них, если только эта опция не наложит более сильное ошеломление."
t["the strongest one will apply instead unless this option would apply a stronger Shock."]="применяется сильнейший из них, если только эта опция не наложит более сильный шок."
return t
