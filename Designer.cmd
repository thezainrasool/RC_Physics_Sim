@echo off
setlocal
cd /d "%~dp0"
if not exist .venv\Scripts\python.exe (
    py -3.12 -m venv .venv
    if errorlevel 1 goto failed
)
.venv\Scripts\python.exe -c "import jsbsim,numpy,yaml,pygame,aerosandbox,neuralfoil,trimesh,mapbox_earcut" 2>nul
if errorlevel 1 (
    .venv\Scripts\python.exe -m pip install -r requirements-runtime.txt ./builder
    if errorlevel 1 goto failed
)
.venv\Scripts\python.exe designer.py %*
if errorlevel 1 goto failed
exit /b 0
:failed
echo Check the error above and the setup instructions in README.md.
pause
exit /b 1
