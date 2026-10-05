# Тесты

Каждый набор — отдельный `SceneTree`-скрипт: запускает `main.tscn` на тестовой карте, строит постройки обычным кодом игры и печатает `OK` / `FAIL`. Код выхода — число провалов. Папка скрыта от редактора (`.gdignore`).

```bash
bash tests/run.sh compile           # строгая проверка всех скриптов
bash tests/run.sh conveyor arm      # выбранные наборы
bash tests/run.sh all               # всё (около 5 минут)
```

`run.sh` на время прогона кладёт `strict.cfg` в корень проекта как `override.cfg` и потом убирает его. Логи пишутся в `tests/logs/`.

## Что запускать
- **Обычно**: `compile`, новый тест фичи и наборы, которые трогают изменённые файлы, плюс `playtest` как дымовой тест.
- **Всё (`all`)**: после правок общего ядра (`World/buildings.gd`, `machine.gd`, `building.gd`, `database.gd`, `save_manager`, `game_manager`), перед большим этапом или по просьбе.
- **`gen_test`** — только если менялись генератор карты или земля.

| Набор | Что проверяет |
|---|---|
| playtest | основной путь игрока |
| conveyor, belt_loop | ленты, жёлоб бура, кольца, сохранение |
| arm | руки, Keep amount, загрузка машин |
| upgrades | улучшения машин, руки у печи и дробилки, жёлоб важнее сети |
| network, wireless, network_name, storage_flicker | сеть данных, беспроводной доступ, имя сети, склад |
| autocraft, craftable | автокрафт, крафт с докрафтом, навигация |
| disk | диски и верстак |
| cable | кабели под постройками |
| steam | насос, котёл, турбина |
| beacon | карта и маяки |
| gen | генератор острова |
| deposits | залежи: бур только на залежь без глыб, руда конечна, плитки, сохранение, старые миры, генератор |
| hit | добыча ударами |
| input, transfer, options, settings_start | настоящие клики, перенос мышью, настройки (в окне) |

Наборы `craftable`, `hit`, `input`, `transfer`, `options`, `disk`, `settings_start` двигают настоящий курсор. `run.sh` запускает их в окне по одному — в это время не трогай мышь. Остальные идут без окна, параллельно.

## Как писать новый набор
Возьми соседний набор за образец, например `conveyor_test.gd`. Обязательно:
- `gm.save_manager.save_path = "user://test_<имя>.sav"` и `is_autosave_enabled = false`. **Настоящее сохранение игрока не трогать**;
- `gm.settings.settings_path = "user://test_settings.cfg"` и `apply_on_start = false` — иначе окно уйдёт в полный экран и затрёт настройки игрока;
- `main.get_node("Game/World").use_generated_map = false` — тестовая карта;
- не ссылаться на `class_name` из игры — работать через `root.get_node("GameManager")` и т. п.;
- машине в сети данных нужен Data Cable под каждой клеткой;
- экранные координаты мыши: `root.get_final_transform() * (root.get_canvas_transform() * world_pos)`;
- ждать игровое время — `Engine.time_scale = 4` и `create_timer` (см. `wait_game`).

Снимки экрана: `playtest`, `autocraft` и `beacon` снимают всегда. Без окна снимок пустой — ошибку «save_png on a null value» `run.sh` не считает. `steam` и `craftable` снимают, только если задана переменная `SHOTS_DIR`. Для своих снимков есть шаблон `tools/shot_example.gd`.
