@echo off
setlocal
cd /d "%~dp0"
py -3 --version >nul 2>&1
if errorlevel 1 goto try_python
py -3 scripts\run_demo.py --lan
goto finished
:try_python
python --version >nul 2>&1
if errorlevel 1 goto missing
python scripts\run_demo.py --lan
goto finished
:missing
echo Python 3 is required for phone access. Install it from python.org,
echo or open web\Smartify-Demo.html on this computer.
:finished
pause
