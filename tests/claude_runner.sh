#!/bin/bash
# Запускатор тестов для Claude, когда у него нет своего Godot (облачная сессия): ждёт tests/run_request.txt,
# запускает tests/run.sh с наборами из этого файла и пишет итог в tests/logs/runner.txt и runner.code.
# Запуск — двойной щелчок по tests/claude_runner.bat (он находит Git Bash и консольный Godot в D:/Godot).
# Окно не закрывать; закрыл — запускатор остановился
cd "$(dirname "$0")/.."
REQ=tests/run_request.txt
mkdir -p tests/logs
echo "Godot: $GODOT"
echo "Waiting for $REQ (close this window to stop)"
while true; do
	if [ -f "$REQ" ]; then
		# Только имена наборов и режимов: буквы, цифры, подчёркивание, пробелы
		args="$(tr -cd 'a-z0-9_ \n' < "$REQ" | tr '\n' ' ')"
		rm -f "$REQ" tests/logs/runner.code
		echo "[$(date +%H:%M:%S)] run.sh $args"
		bash tests/run.sh $args > tests/logs/runner.txt 2>&1
		echo $? > tests/logs/runner.code
		echo "[$(date +%H:%M:%S)] done, code $(cat tests/logs/runner.code)"
	fi
	sleep 2
done
