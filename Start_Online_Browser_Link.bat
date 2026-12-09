@echo off
title Robo Racers F1 - Online Browser Link Launcher
cd /d "%~dp0"
echo ===============================================================
echo   ROBO RACERS - FUTURE DRIVE (ZERO-DOWNLOAD ONLINE EDITION)
echo ===============================================================
echo.
echo [1/2] Starting local game relay server on http://127.0.0.1:8080 ...
start "RoboRacers Web Server" powershell -NoExit -ExecutionPolicy Bypass -File "%~dp0web_play\server.ps1" -Port 8080
timeout /t 2 /nobreak >nul
echo.
echo [2/2] Starting Cloudflare Quick Tunnel (copy the https://*.trycloudflare.com link below) ...
echo Keep BOTH windows open while you and your friends are playing!
echo.
"%~dp0web_play\cloudflared.exe" tunnel --protocol http2 --edge-ip-version 4 --url http://127.0.0.1:8080
pause
