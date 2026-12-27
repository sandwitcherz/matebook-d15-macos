#!/bin/bash
# A lancer si l'App Store ne se connecte pas et que le Wi-Fi n'est pas "en0"
# (cela arrive quand macOS a ete installe avec un adaptateur Ethernet USB).
# Debranchez l'adaptateur avant. macOS recree la liste des interfaces au demarrage suivant.
if [ "$(id -u)" != 0 ]; then exec sudo bash "$0" "$@"; fi
P=/Library/Preferences/SystemConfiguration; V="$P/avant-en0"
F="NetworkInterfaces.plist preferences.plist"
if [ "$1" = annuler ]; then
    for f in $F; do [ -f "$V/$f" ] || { echo "=== ARRET : pas de sauvegarde ==="; exit 1; }; done
    for f in $F; do cp -p "$V/$f" "$P/$f"; done
else
    if ifconfig en0 >/dev/null 2>&1 && networksetup -listallhardwareports | grep -A1 "Port: Wi-Fi" | grep -q "Device: en0"; then echo "=== Rien a faire : le Wi-Fi est deja en0 ==="; exit 0; fi
    mkdir -p "$V"
    for f in $F; do [ -f "$P/$f" ] && { cp -p "$P/$f" "$V/$f" || { echo "=== ARRET : sauvegarde impossible ==="; exit 1; }; }; done
    for f in $F; do rm -f "$P/$f"; done
fi
sync; echo "=== REUSSI : redemarrez. Le mot de passe du Wi-Fi sera peut-etre redemande ==="
