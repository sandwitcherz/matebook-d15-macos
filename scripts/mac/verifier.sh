#!/bin/bash
# Etat de la machine apres installation. N'affiche ni numero de serie ni adresse.
echo "macOS $(sw_vers -productVersion) ($(sw_vers -buildVersion))"
K=$(kextstat 2>/dev/null)
v() { if echo "$K" | grep -q "$2"; then echo "  charge   $1"; else echo "  ABSENT   $1"; fi; }
echo "Pilotes :"; v "Affichage (NootedRed)" NootedRed; v "Son (SimpleHDA)" SimpleHDA; v "Wi-Fi (AirPort-RTW)" AirPortRTW; v "Bluetooth, facultatif" RealtekBluetoothFirmware
v "Webcam (WebcamD15)" WebcamD15; v "Batterie" SMCBatteryManager; v "Pave tactile" VoodooI2CHID
echo "Wi-Fi :"; ioreg -rc AirPortRTW -l | grep -q DriverBuild && echo "  la carte est prise en main" || echo "  le pilote n'a pas demarre"
networksetup -listallhardwareports | grep -A1 "Port: Wi-Fi" | tail -1 | sed 's/^/  /'
echo "Bluetooth :"; system_profiler SPBluetoothDataType 2>/dev/null | grep -m1 State | sed 's/^ */  /'
echo "Entreprise :"; profiles status -type enrollment 2>/dev/null | sed 's/^/  /'
echo "Plantages recents :"; ls -t /Library/Logs/DiagnosticReports 2>/dev/null | grep -E "panic|gpuRestart|WindowServer" | head -5 | sed 's/^/  /'
