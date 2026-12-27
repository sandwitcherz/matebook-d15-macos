#!/bin/bash
# Associe Moonlight (PC) a Sunshine (Mac) sans passer par Safari.
S="${SUN:-/Applications/Sunshine.app/Contents/MacOS/Sunshine}"; U=https://localhost:47990/api/pin
stop() { echo; echo "=== ARRET : $1 ==="; exit 1; }
[ "$(id -u)" = 0 ] && stop "a lancer sans sudo"
echo "1) Choisissez un NOUVEAU mot de passe pour Sunshine (rien ne s'affiche, c'est normal)."
while :; do
    read -r -s -p "   Mot de passe : " P; echo
    read -r -s -p "   Encore une fois : " Q; echo
    [ -n "$P" ] && [ "$P" = "$Q" ] && break
    echo "   Vide ou different, on recommence."
done
echo "   Redemarrage de Sunshine (20 secondes environ)..."
killall Sunshine 2>/dev/null
for i in $(seq 1 20); do pgrep -x Sunshine >/dev/null || break; sleep 1; done
"$S" --creds sunshine "$P" >/dev/null 2>&1 || stop "mot de passe non enregistre"
open -a Sunshine
E1=${P//\\/\\\\}; E1=${E1//\"/\\\"}
appel() { printf 'user = "sunshine:%s"\n' "$E1" | curl -s -k -K - "$@"; }
for i in $(seq 1 30); do C=$(appel -m 3 -o /dev/null -w '%{http_code}' $U); [ "$C" = 200 ] && break; sleep 1; done
[ "$C" = 200 ] || stop "Sunshine ne repond pas (code $C)"
echo; echo "2) Sur le PC : fermez puis rouvrez Moonlight, et cliquez UNE fois sur le Mac."
echo "   J'attends la demande du PC..."
for i in $(seq 1 180); do
    ID=$(appel -m 3 $U | grep -o -E '"id" *: *"[0-9a-fA-F]{32}"' | grep -o -E '[0-9a-fA-F]{32}' | tail -1)
    [ -n "$ID" ] && break; sleep 1
done
[ -n "$ID" ] || stop "aucune demande recue du PC"
A=$(appel -m 3 $U | grep -o -E '"address" *: *"[^"]*"' | tail -1 | cut -d'"' -f4)
echo "   Demande recue de $A."; echo
while :; do read -r -p "3) Tapez ici les 4 chiffres affiches sur le PC : " N; [[ "$N" =~ ^[0-9]{4}$ ]] && break; echo "   Il faut 4 chiffres."; done
R=$(appel -m 60 -H 'Content-Type: application/json' -d "{\"pairing_id\":\"$ID\",\"pin\":\"$N\",\"name\":\"Windows\"}" $U)
if echo "$R" | grep -q -E '"status" *: *true'; then echo; echo "=== REUSSI : sur le PC, cliquez sur Desktop ==="
else stop "code refuse, relancez cette commande"; fi
