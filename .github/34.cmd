@echo off
cd /d "%~dp0"
title Aidorix Assistance - fichier pour Google Play
echo 1. La page GitHub s'ouvre et telecharge le fichier (connectez-vous si demande).
echo 2. Le fichier est signe sur ce PC. La cle reste ici.
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\google-play.ps1 > resultat-google-play.txt
type resultat-google-play.txt
echo.
echo Ecrivez a Claude : c est fait
pause
