@echo off
rem Test runner for Claude: waits for tests\run_request.txt and runs tests/run.sh with the suites listed in it.
rem Start with a double click and keep the window open. Close the window to stop it.
cd /d "%~dp0.."
set "BASH_EXE="
if exist "%ProgramFiles%\Git\bin\bash.exe" set "BASH_EXE=%ProgramFiles%\Git\bin\bash.exe"
if not defined BASH_EXE if exist "%LOCALAPPDATA%\Programs\Git\bin\bash.exe" set "BASH_EXE=%LOCALAPPDATA%\Programs\Git\bin\bash.exe"
if not defined BASH_EXE (
	echo Git Bash not found. Install Git for Windows or tell Claude where bash.exe is.
	pause
	exit /b 1
)
set "GODOT="
for %%f in ("D:\Godot\Godot*console*.exe") do set "GODOT=%%~f"
if not defined GODOT (
	echo Console Godot not found in D:\Godot
	pause
	exit /b 1
)
set "GODOT=%GODOT:\=/%"
echo Godot: %GODOT%
"%BASH_EXE%" tests/claude_runner.sh
pause
