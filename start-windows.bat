@echo off
cd /d "%~dp0"
if exist arcade.exe (arcade.exe) else (cargo run --release)
pause
