#!/bin/bash
# Copie l'EFI de la cle vers le disque interne, pour demarrer sans la cle.
# Usage : bash installer-efi.sh [dossier EFI]     (par defaut /Volumes/OPENCORE/EFI)
SRC="${1:-/Volumes/OPENCORE/EFI}"
if [ "$(id -u)" != 0 ]; then exec sudo bash "$0" "$SRC"; fi
stop() { echo "=== ARRET : $1 ==="; [ -n "$MONTE" ] && diskutil unmount "$E" >/dev/null; exit 1; }
[ -f "$SRC/OC/config.plist" ] && [ -f "$SRC/OC/OpenCore.efi" ] && [ -f "$SRC/BOOT/BOOTx64.efi" ] || stop "EFI introuvable dans $SRC"
# Disque physique qui porte le macOS en cours d'utilisation
P=$(diskutil info / | awk -F: '/APFS Physical Store/ {gsub(/ /,"",$2); print $2; exit}')
D=${P%s[0-9]*}; E="${D}s1"
[ -n "$P" ] || stop "disque de macOS introuvable"
diskutil info "$E" | grep -q "Partition Type: *EFI" || stop "$E n'est pas une partition EFI"
diskutil info "$E" | grep -q "Device Location: *Internal" || stop "$E n'est pas sur le disque interne"
echo "L'EFI va etre installe sur $E, le disque interne de ce macOS."
read -r -p "Tapez OUI pour continuer : " R; [ "$R" = OUI ] || stop "annule"
diskutil unmount "$E" >/dev/null 2>&1
M=/Volumes/EFI; [ -e "$M" ] && stop "un volume EFI est deja monte, ejectez-le"
diskutil mount "$E" >/dev/null || stop "montage impossible"; MONTE=1
[ "$(df -k "$M" | awk 'NR==2 {print $4}')" -gt "$(du -sk "$SRC" | awk '{print $1 + 5000}')" ] || stop "pas assez de place"
export COPYFILE_DISABLE=1; N="$M/EFI-nouveau"
rm -rf "$N"; mkdir -p "$N" "$M/EFI"
cp -RX "$SRC/OC" "$N/OC" && cp -RX "$SRC/BOOT" "$N/BOOT" || { rm -rf "$N"; stop "copie impossible, rien n'a change"; }
for d in OC BOOT; do diff -rq "$SRC/$d" "$N/$d" >/dev/null || { rm -rf "$N"; stop "copie abimee, rien n'a change"; }; done
# Un seul exemplaire de l'ancienne version est garde. Les autres dossiers (Microsoft...) ne sont pas touches.
for d in OC BOOT; do
    rm -rf "$M/EFI/$d-avant"; [ -d "$M/EFI/$d" ] && mv "$M/EFI/$d" "$M/EFI/$d-avant"
    mv "$N/$d" "$M/EFI/$d" || { [ -d "$M/EFI/$d-avant" ] && mv "$M/EFI/$d-avant" "$M/EFI/$d"; stop "echec, version precedente remise pour $d"; }
done
rmdir "$N"; sync; diskutil unmount "$E" >/dev/null
echo "=== REUSSI : eteignez, retirez la cle et redemarrez ==="
