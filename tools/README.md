# Инструменты

Запуск из корня проекта: `"D:/Godot/Godot_v4.8-dev6_win64_console.exe" --headless -s tools/<скрипт>.gd`, переменные окружения — перед командой. Папка скрыта от редактора (`.gdignore`).

| Скрипт | Что делает |
|---|---|
| `benches.gd` | Строит тестовые стенды в сохранении игрока: склад, энергия, производство, ленты, сеть, пар. `SAVE_PATH` — копия сохранения, на которой строить; `SHOTS_DIR` — снимки стендов. Перед записью в настоящее сохранение — резервная копия (`savegame_before_*.sav`). Раздел «Производство» ещё по старым правилам лент (см. CLAUDE.md). |
| `benches_check.gd` | Проверяет копию сохранения со стендами: что загружается, сети онлайн, ящики не пустые. |
| `shot_example.gd` | Шаблон снимка области мира в окне (`SHOTS_DIR`): построить, навести курсор, вырезать область. Запускать без `--headless`. |
| `zoomcrop.gd` | Вырезать и увеличить кусок картинки: `SRC`, `DST`, `RECT=x,y,w,h`. |
| `tf_build_atlas.gd` | Собирает атлас объектов мира `World/Tiles/Art/TF_Objects.png` из картинок пака. |
| `tf_build_tilesets.gd` | Собирает `World/Tiles/terrain.tres` и `objects.tres`. |
| `tf_test_map.gd` + `rebuild_world_tscn.js` | Тестовая карта: скрипт пишет слои в `OUT_FILE` (обычно `tools/test_map_layers.txt`), node-скрипт вставляет их в `World/world.tscn`. |
| `tf_icons.gd` | Иконки 32×32 машин пака: вся машина, уменьшенная до 32. |
| `aseprite_dump.gd` | Читает .aseprite из `Tiny Factory/Source` и сохраняет листы кадров в `SHOTS_DIR/tf`. Aseprite не нужен. |
| `arm_orig.gd` | Кадры руки из исходника пака → `Entities/Buildings/RobotArm/Robot Arm.png` и `Robot Arm Base.png`. |

Скрипты, которые пишут в проект (`tf_*`, `arm_orig`), перезаписывают готовые файлы. Не запускай их без нужды, пока открыт редактор.
