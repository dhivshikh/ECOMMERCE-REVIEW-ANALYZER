@echo off
:: ─────────────────────────────────────────────────────────────
::  start_app.cmd  –  Launch backend and frontend for local dev
::  Run from the project root: .\start_app.cmd
:: ─────────────────────────────────────────────────────────────
setlocal

set PROJECT_DIR=%~dp0
cd /d "%PROJECT_DIR%"

echo [START] Project root: %PROJECT_DIR%

:: ── Check that Rscript is available ──────────────────────────
where Rscript >nul 2>&1
if errorlevel 1 (
    echo [ERROR] Rscript not found in PATH. Install R from https://cran.r-project.org/
    pause
    exit /b 1
)

:: ── Check that Node is available ─────────────────────────────
where node >nul 2>&1
if errorlevel 1 (
    echo [ERROR] Node.js not found in PATH. Install from https://nodejs.org/
    pause
    exit /b 1
)

:: ── Ensure required folders exist ────────────────────────────
if not exist "dataset" mkdir dataset
if not exist "data"    mkdir data
if not exist "logs"    mkdir logs

:: ── Ensure frontend .env exists ──────────────────────────────
if not exist "frontend\.env" (
    echo [START] Creating frontend\.env from .env.example...
    copy ".env.example" "frontend\.env" >nul
)

:: ── Start R backend in a new window ──────────────────────────
echo [START] Launching R backend on port 8000...
start "R Backend" cmd /k "cd /d "%PROJECT_DIR%" && Rscript run_api.R"

:: Wait a few seconds so the API can start before the frontend polls it
timeout /t 5 /nobreak >nul

:: ── Start Vite frontend in a new window ──────────────────────
echo [START] Launching Vite frontend on port 5173...
start "Vite Frontend" cmd /k "cd /d "%PROJECT_DIR%frontend" && npm run dev"

echo.
echo [START] Both services started in separate windows.
echo         Backend:  http://localhost:8000
echo         Frontend: http://localhost:5173
echo         Health:   http://localhost:8000/health
echo.
pause
