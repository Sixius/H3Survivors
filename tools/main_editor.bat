@echo off
rem Double-click to open every editor's tab (tools\main_editor.py) in the browser.
rem Close this window to stop the editors.
title H3 Survivors main editor
cd /d "%~dp0.."
where python >nul 2>nul
if errorlevel 1 (
    echo Python was not found on PATH. Install Python 3 or add it to PATH.
    pause
    exit /b 1
)
python tools\main_editor.py %*
if errorlevel 1 pause
