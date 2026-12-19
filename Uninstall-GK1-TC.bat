@echo off
chcp 65001 >nul
title GK1 繁體中文化補丁一鍵還原工具 (by Fullmetal451)
echo.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0installer\Uninstall-Gk1Patch.ps1"
echo.
pause
