#!/bin/bash
# Тесты ByteBound Refactor (Git Bash). Всё запускается в строгом режиме: предупреждения GDScript — ошибки.
#   tests/run.sh compile             строгая проверка всех скриптов проекта
#   tests/run.sh conveyor arm        выбранные наборы (имя файла без .gd, «_test» можно не писать)
#   tests/run.sh headless            все наборы без окна, параллельно
#   tests/run.sh window              наборы с мышью, в окне, по одному (двигают настоящий курсор)
#   tests/run.sh all                 compile + headless + window (режимы и наборы можно смешивать)
#   tests/run.sh window_shots        снимки окна машины в tests/logs/shots/ (в окне, мышь не двигает)
# Логи — tests/logs/<набор>.txt. Код выхода 0 — всё прошло
GODOT="${GODOT:-D:/Godot/Godot_v4.8-stable_win64_console.exe}"
TESTS="$(cd "$(dirname "$0")" && (pwd -W 2>/dev/null || pwd))"
PROJ="$(dirname "$TESTS")"
LOGS="$TESTS/logs"
HEADLESS="title_screen_test title_flow_test controls_test conveyor_test belt_loop_test underground_test arm_test warehouse_test forestry_test planet_test playtest network_test link_test beacon_test storage_flicker_test grid_test upgrades_test steam_test network_core_test gen_test first_line_test production_test deposits_test hit_test build_menu_test recipe_book_test workbench_test station_window_test network_io_test top_bar_test tutorial_test quest_hud_test questbook_test quest_load_test progression_test"
HEADLESS="$HEADLESS inventory_test statistics_test transfer_test hotbar_test tooltip_test"
WINDOW="input_test options_test disk_test settings_start_test"
# Снимки для проверки глазами: идут в окне, но не входят в window и all
SHOTS="window_shots"

if [ -e "$PROJ/override.cfg" ]; then
	echo "В проекте уже есть override.cfg — не трогаю его, тесты не запущены"
	exit 2
fi
mkdir -p "$LOGS"
cp "$TESTS/strict.cfg" "$PROJ/override.cfg"
trap 'rm -f "$PROJ/override.cfg"' EXIT
failed=0

# Имя набора: conveyor -> conveyor_test, playtest -> playtest
suite_file() {
	if [ -f "$TESTS/$1.gd" ]; then echo "$1"; elif [ -f "$TESTS/${1}_test.gd" ]; then echo "${1}_test"; fi
}

is_window() {
	case " $WINDOW $SHOTS " in *" $1 "*) return 0 ;; esac
	return 1
}

run_one() {
	local name="$1" flag="$2"
	(cd "$PROJ" && timeout 600 "$GODOT" $flag -s "$TESTS/$name.gd" > "$LOGS/$name.txt" 2>&1)
	echo $? > "$LOGS/$name.code"
}

# Снимки экрана без окна дают «save_png on a null value» — это не ошибка теста
report() {
	local name="$1" code errors
	code="$(cat "$LOGS/$name.code")"
	errors="$(grep 'SCRIPT ERROR' "$LOGS/$name.txt" | grep -vc 'save_png')"
	if [ "$code" = "0" ] && [ "$errors" = "0" ]; then
		echo "  ok    $name"
	else
		echo "  FAIL  $name (код $code, ошибок скрипта $errors) — $LOGS/$name.txt"
		grep -E '^\s+FAIL |SCRIPT ERROR|Parse Error' "$LOGS/$name.txt" | grep -v save_png | head -5 | sed 's/^/        /'
		failed=1
	fi
}

compile() {
	echo "== compile"
	(cd "$PROJ" && "$GODOT" --headless -s "$TESTS/compile_all.gd" > "$LOGS/compile.txt" 2>&1)
	if grep -qE 'PROBLEM|SCRIPT ERROR|Parse Error' "$LOGS/compile.txt"; then
		echo "  FAIL  compile — $LOGS/compile.txt"
		grep -E 'PROBLEM|SCRIPT ERROR|Parse Error' -A1 "$LOGS/compile.txt" | head -10 | sed 's/^/        /'
		failed=1
	else
		echo "  ok    $(grep 'checked' "$LOGS/compile.txt")"
	fi
}

run_headless() {
	echo "== без окна: $*"
	for name in "$@"; do run_one "$name" --headless & done
	wait
	for name in "$@"; do report "$name"; done
}

run_window() {
	echo "== в окне: $*"
	for name in "$@"; do
		run_one "$name" ""
		report "$name"
	done
}

[ $# -eq 0 ] && { sed -n '2,8p' "$0"; exit 0; }
quiet=""; loud=""
for arg in "$@"; do
	case "$arg" in
		compile) compile ;;
		headless) quiet="$quiet $HEADLESS" ;;
		window) loud="$loud $WINDOW" ;;
		all) compile; quiet="$quiet $HEADLESS"; loud="$loud $WINDOW" ;;
		*)
			name="$(suite_file "$arg")"
			if [ -z "$name" ]; then echo "Нет набора $arg"; failed=1
			elif is_window "$name"; then loud="$loud $name"
			else quiet="$quiet $name"; fi
			;;
	esac
done
[ -n "$quiet" ] && run_headless $quiet
[ -n "$loud" ] && run_window $loud
exit $failed
