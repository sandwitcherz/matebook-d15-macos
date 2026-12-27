@echo off
set "S=%~dp0creer-cle.ps1"
powershell -NoProfile -Command "$q=[char]34; Start-Process powershell -Verb RunAs -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -File ' + $q + $env:S + $q)"
