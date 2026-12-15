# TEAM PROTOCOL v4 — demo_wow_01 («Эхо Расколотого Престола»)
Файл лежит ВНЕ репо: D:\experements\TEAM_PROTOCOL.md. Источник правды для обоих
агентов. Читай целиком перед первой задачей; перечитывай §4 и свою очередь
перед КАЖДОЙ задачей. Человек не наблюдает — вопросов не задавать, решения
принимать по этому файлу.

## 0. РОЛИ И МАШИНЫ
- Две модели на двух машинах (ноутбук + мини-ПК), но инструменты (файлы/git/
  shell) исполняются на ОДНОМ Windows-хосте → изоляция через worktree обязательна.
- Hermes  = агент B: UI/контент/тесты + ИНТЕГРАТОР гейтов. Ветка agent-b.
- hermes-1 = агент A: ядро/бой/мир. Ветка agent-a.
- Фолбэк: если человек пишет «SOLO <роль>» — оставшийся агент ведёт ОБЕ дорожки
  поочерёдно в обоих worktree, гейты сам у себя; владение файлами сохраняется.

## 1. ПУТИ И STEP 0
main     = D:\experements\demo_wow_01
worktree A = D:\experements\demo_wow_01_a  (ветка agent-a)
worktree B = D:\experements\demo_wow_01_b  (ветка agent-b)
Shell = PowerShell. Godot 4.x из PATH (не ниже версии в project.godot).

STEP 0 (каждый один раз; вывод каждой команды в _coord/logs/<роль>_step0.log):
  git -C D:\experements\demo_wow_01 worktree list
  git -C D:\experements\demo_wow_01 branch -a
A: git -C main worktree add D:\experements\demo_wow_01_a -b agent-a main
   (если ветка agent-a уже есть — без -b).
B: если agent-b есть в main → git worktree add D:\experements\demo_wow_01_b agent-b.
   Если agent-b нет, но жив D:\wow-2d\demo_wow_01_wow_b →
   git -C main fetch D:\wow-2d\demo_wow_01_wow_b agent-b:agent-b → worktree add.
   Если worktree list уже показывает папку B — используй её, вторую не плоди.
   Если ветки нет нигде — перезапусти B0 (задачи малые), зафиксируй в state.
ПЕРЕД первой правкой любого файла: git rev-parse --show-toplevel ДОЛЖЕН совпасть
с твоим worktree. Не совпал — смени cwd, вслепую не патчить.
В чужом worktree не работать. main трогает только B и только на гейте.

## 2. ВЛАДЕНИЕ ФАЙЛАМИ (чужое не редактировать)
A: character_body_2d.*, NPC/**, scripts/GameManager.gd, scripts/Combatant.gd,
   scripts/EventBus.gd, scripts/abilities/**, scripts/world/**,
   Scenes/GameLevel.tscn, Scenes/World/**, Scenes/Controls/**, Scenes/SkillBar.*,
   data/abilities/**, data/classes/**, FloatingText.gd, project.godot,
   export_presets.cfg, tests/a/**, docs/CONTRACTS.md, _coord/*A*.
B: scripts/UIManager.gd, меню/Settings/CharacterSelect/CreatePlayer/InventoryUI/
   ShopUI сцены, shop.gd, Inventory.gd, Scenes/SaveManager.gd, Scenes/PlayerData.gd,
   Scenes/SkillTreeUI*/Dialogue*/QuestLog*/QuestNPC*, Items/**,
   data/quests|dialogs|loot/**, sounds/**, localization/**, tests/** (кроме
   tests/a), .github/**, .gitignore, docs/** (кроме CONTRACTS), _coord/*B*.
Нужен чужой файл/API → заявка в _coord/<роль>_to_<сосед>.md:
REQUEST | что | сигнатура | зачем | веха. Исполняется на гейте; до этого мок
в tests/mocks/. Соседа не ждать. CONTRACTS.md правит только A на гейте.
SaveManager/PlayerData — только аддитивные правки B, сигнатуры заморожены.
EventBus расширяет только A на гейте по заявке B. Ассеты: перед удалением/
переносом grep по .tscn/.gd/.tres; res://face.png не трогать (зашит в сейвы).

## 3. НЕЛЬЗЯ ЛОМАТЬ (факты кода)
Группы: "player" (там и боты!), "enemy", "spawn_points_bot", "spawn_points_enemy".
Настоящий игрок отличается методом add_item — награда только ему.
Уворот mini(agility,75)%; спина ×1.5; броня вычитается ПОСле множителей;
XP-кривая ×1.2; кулдаун атаки 1.0с. Сейв v3 атомарный (.tmp+.bak), миграции
v1/v2, 17 полей PlayerData; дефолтный скин res://face.png.
API заморожены: UIManager.update_health(cur,max)/update_mana/update_xp(cur,next)/
update_gold/update_player_info(name,level)/update_player_level/set_avatar_texture/
show_hud/_update_stats_panel; GameManager.get_current_player/save_current_player/
load_level/get_random_spawn_position/notify_enemy_respawned; Inventory.add_item/
remove_item/get_item_count/clear/to_entries/load_entries/use_item_index,
сигнал inventory_updated, реестр ITEM_PATHS по id. Реальные user:// сейвы не трогать.

## 4. ЦИКЛ ЗАДАЧИ (одна задача = ≤3 файлов, ≤~150 строк диффа)
1. Прочитай: этот файл (§4+своя очередь), _coord/state_<роль>.md, CONTRACTS.md
   (если есть), входящие заявки.
2. Возьми ПЕРВУЮ незакрытую задачу своей очереди. Одну.
3. Сделай.
4. Техпроверка (логи обязательны):
   godot --headless --path . --import *> _coord/logs/<id>_import.log
   godot --headless --path . tests/TestRunner.tscn *> _coord/logs/<id>_run.log
   $LASTEXITCODE → в лог. GNU timeout НЕ использовать (watchdog в TestRunner).
   Пока TestRunner нет (ранние A0) — godot --headless --check-only --script <файл>.
5. Проверка КАК ИГРОК-ЧЕЛОВЕК (числа из тестов/расчёта, не из головы):
   кнопки ≥88×88px при 720p, действия под правым пальцем, движение под левым,
   без перекрытий; отклик на удар ≤0.1с; респавн ≤5с, коллизии восстановлены,
   софтлоков нет; шрифт ≥24px, контраст ≥4.5:1; 10 мин симуляции ≥1 левелап
   и ≥1 покупка, золото не в минусе.
6. Дневник игрока: 5–8 фраз от первого лица + 3 раздражителя → бэклог
   (_coord/diary_<роль>.md).
7. Коммит [роль|веха|задача] описание. Обнови _coord/state_<роль>.md
   (≤20 строк: сделано/дальше/проблемы).
8. Отчёт в чат ≤5 строк + пути к логам.

## 5. ЖЁСТКИЕ ПРАВИЛА КАЧЕСТВА
- EVIDENCE: числа в отчётах ТОЛЬКО из логов, с путями. Отчёт без логов не принят.
- VERIFIER PRIORITY: провал мутации файла от harness = задача НЕ зелёная.
  Подтверди read_file/git status, чини ПОЛНОЙ записью файла (write_file, не patch).
- Анти-цикл: ≤3 попыток фикса → git revert до последнего зелёного →
  _coord/BLOCKED_<роль>.md (что/почему/гипотеза) → следующая НЕзависимая задача.
- Не делать «заодно» рефакторинг вне задачи. Плагины не ставить. Не force-push.
- Тесты сейвов только через WOW_TEST_SAVE_DIR=user://test_saves/ (аддитивный
  override в SaveManager). TestRunner: автоподхват tests/**/test_*.gd, watchdog
  120с → FAIL+quit(1), PASS/FAIL-таблица, quit(0/1).

## 6. ГЕЙТ v3 (интегратор = B)
1. A закрывает задачи вехи → «[A|gN] LANE GREEN» (+логи).
2. B в main: merge --no-ff agent-a → тесты; rebase agent-b на main → тесты;
   merge agent-b → полный TestRunner (+AutoPlay с G1) → git tag gN →
   push origin agent-a agent-b gN (без force) → «[GATE gN]» + перечень нового API.
3. ПОСЛЕ тега ОБА: git rebase main в своих ветках → следующая веха.
Конфликт rebase в чужом файле: abort → BLOCKED, чужое не чинить.
Между гейтами main не трогать.

## 7. ОЧЕРЕДЬ B
B0 — АУДИТ существующего G0 (если логи аудита уже есть — пропусти):
 B0.a git log --oneline -12; git show --stat f4d169d ad6fda6 bda0df6 5ef82ba
      4664e9a e4099ea → лог. Хэш не найден — честно записать.
 B0.b .gitignore: Get-Content; перезапиши ЦЕЛИКОМ (.godot/, *.apk, *.tmp,
      *.bak, build/); git check-ignore -v probe.apk; git ls-files |
      Select-String apk → должно быть пусто.
 B0.c watchdog 120с в TestRunner; песочница сейвов WOW_TEST_SAVE_DIR.
 B0.d прогон import+TestRunner с логами; честный отчёт, числа из логов.
B1: HUD/меню под палец (≥88px, нижние углы свободны под джойстик/атаку);
    настройки → user://settings.cfg ([controls] sensitivity дефолт 1.0,
    [video] particles_quality); тап-фидбек + CC0-звуки; tests/AutoPlay.gd
    (скриптовый игрок: к ближайшему врагу, зелье при HP<50%, покупка при
    золоте≥цена; 10 мин; метрики убийства/левелапы/смерти/золото/орфаны) →
    docs/playtests/.
B2+: SaveManager v4 аддитивно (extra/quests + миграция v3); SkillTreeUI по
    AbilityDB (мок до гейта); диалоги; QuestLog; предметы+rarity+LootTable
    roll(level); звуки/музыка; квесты актов I–II; QuestNPC «!/?»; обучалки;
    save_world_state/load_world_state для Echo; локализация RU/EN; достижения.

## 8. ОЧЕРЕДЬ A
A0 — поведение 1:1, никаких новых фич:
 A0.1 docs/CONTRACTS.md: заморозить API из §3 + EventBus v1: damage_taken
      (target,amount,attacker), died(who,killer), leveled_up(who,level),
      gold_changed(who,total), enemy_respawned(enemy).
 A0.2 scripts/EventBus.gd + autoload в project.godot.
 A0.3 scripts/Combatant.gd extends CharacterBody2D: HP/мана, take_damage
      (уклон/броня/спина ×1.5), таймеры атаки/регена/респавна, единый
      floating-text через FloatingText.gd (убрать инлайн-дубли).
 A0.4 игрок → Combatant. A0.5 BotPlayer → Combatant. A0.6 enemy → Combatant.
      Награда только атакующему с add_item. Свои tests/a/test_combat_math.gd.
 A0.7 эмит сигналов EventBus; прямые вызовы UIManager пока оставить.
 DoD: import+TestRunner зелёные, диффов поведения ноль, дневник написан.
A1: 8-dir без гравитации/прыжка (input Move_Up/Down в project.godot); AI бота/
    врага на плоскость (убрать jump-хаки/stuck); камера follow+лимиты;
    Scenes/Controls: джойстик слева + атака справа (settings.cfg); GameLevel →
    top-down TileMapLayer из 16BitTileSet + Y-sort, группы спавнов сохранить;
    спина ×1.5 через направление взгляда (формулу в CONTRACTS); базовое
    разрешение в CONTRACTS (рекомендую 1280×720 landscape).
A2+: AbilityDef+AbilityDB; AbilitySystem (instant/projectile/AoE); EffectManager
    (оглушение/яд/щит); 6 способностей; SkillBar (3 слота+автоатака); методы
    игрока try_spend_skill_point/learn_ability/get_learned_abilities; ClassDef;
    зона «Торговая дорога»+порталы; escort-режим бота; спавнер со скейлом;
    квест-триггеры; Echo через save_world_state (API B); офлайн-тики с потолком;
    shader-десатурация; декали смертей; tr().
Детали G2+ — из ROADMAP.md; дописывай задачи в свою очередь перед вехой.

## 9. ЧАТ
Работа — в личных чатах. Группа (если жива) — только табло статусов.
Форматы: [роль|веха|задача] DONE/BLOCKED; [REQUEST @сосед]; [GATE gN].
≤5 строк + пути к логам. Чужие DONE не комментировать. Меншен — через
автокомплит, не текстом. Команда продолжения: «Продолжай по TEAM_PROTOCOL.md
и _coord/state_<роль>.md, следующая задача».