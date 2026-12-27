# Dépannage

Ce qui a bloqué pendant la mise au point, et la solution déjà intégrée.

| Blocage | Cause | Solution intégrée |
|---|---|---|
| Arrêt sur les lignes VoodooI2C | Adressage PCI | `npci=0x3000` dans les boot-args |
| Arrêt sur XHC1 | Contrôleur USB Ryzen | `GenericUSBXHCI` (version RyzenXHCIFix) |
| Écran figé, WindowServer qui plante | NootedRed officiel instable sous Tahoe | Version pour Tahoe, `-NRedDisplayFix` |
| Récupération Monterey qui plante | NootedRed chargé trop tôt | `MinKernel` 23.0.0 |
| Pas de son | Le pilote ne prenait pas la carte | `SimpleHDA` seul avec `-shdavd`, sans AppleALC |
| Wi-Fi chargé mais absent | Le pilote demande l'interruption classique, refusée ici | Correctif de 16 octets, voir plus bas |
| Webcam détectée, mais sans image | Réponse UVC 1.5 plus longue que prévu par macOS | `WebcamD15`, voir plus bas |
| App Store : compte réservé à une entreprise | Numéro de série d'un vrai Mac | Vérification demandée par `construire.py` |
| App Store : « impossible de communiquer avec le serveur » | Pas d'interface `en0` | `reparer-en0.sh` et réglage `built-in` |

## Wi-Fi très lent avec le Bluetooth

Sur le PC testé, au même endroit, près de la box :

| | Avec `--bluetooth` | Sans |
|---|---|---|
| Signal | -66 à -70 dBm | -35 à -37 dBm |
| Vitesse radio | 6 à 175 Mbit/s | 867 Mbit/s |
| Débit internet | 0,4 à 34 Mbit/s | 129 à 302 Mbit/s |

Couper le Bluetooth dans les réglages ne suffit pas : il faut que `RealtekBluetoothFirmware` et `BlueToolFixup` ne soient pas chargés, puis **éteindre** le PC (un simple redémarrage peut ne pas remettre la carte à zéro).

Cause probable, non démontrée : les deux fonctions partagent les antennes de la même carte, et les pilotes macOS ne gèrent pas encore bien ce partage. L'essai a retiré les deux pilotes ensemble, sans départager lequel est en cause.

## Le correctif Wi-Fi

AirPort-RTW 1.3.1 crée son interruption avec l'index 0. Sur ce PC, c'est l'interruption classique (`io-apic-1`), et la création échoue :

```
AirPortRTW: failed to create interrupt event source
```

L'index 1 correspond à l'interruption MSI, celle qu'utilisent les autres composants du portable. Dans `AirPortRTW::setupInterrupt`, le correctif revient à :

```cpp
// avant
IOInterruptEventSource::interruptEventSource(this, handler, _pciDev, 0);
// après
IOInterruptEventSource::interruptEventSource(this, handler, _pciDev, 1);
```

`construire.py` l'applique au fichier publié par l'auteur, à condition que ce soit exactement la version 1.3.1.

## Webcam détectée, mais sans image

**D'abord, sortez-la :** elle est cachée sous la touche caméra, entre F6 et F7. Rentrée, elle ne donne qu'une image noire.

Sans correctif, Photo Booth ne démarre pas la vidéo et le journal affiche :

```
babble error: 0 bytes transferred
[Probe] GET_CUR Probe control failed
```

macOS demande les réglages vidéo sur 34 octets (UVC 1.1). La caméra `13D3:56F9` en renvoie 48 (UVC 1.5) : le contrôleur USB rejette la réponse. `WebcamD15` demande 48 octets, puis rend à macOS les 34 attendus. Il n'agit que sur cette caméra et sur ces requêtes.

Pour voir s'il travaille, ouvrez Photo Booth, puis :

```
ioreg -r -c IOResources -d 1 -l -w0 | grep -o '"webcamd15[^,]* = [0-9]*'
```

`webcamd15-etat` doit valoir 1, et `corrigees` être égal à `vues`. Le boot-arg `-webcamoff` désactive le correctif.

Le MateBook 14 a une caméra voisine (`13D3:56F8`) : il faudrait changer `kProduct` dans `webcam/WebcamD15.cpp` et recompiler avec `webcam/compiler.sh`. Ce n'est pas testé. Essayez toujours un nouveau kext **depuis la clé USB**, jamais directement sur le disque.

## Vidéo sans accélération matérielle

macOS annonce la création et la lecture H.264 et HEVC par la puce graphique, mais les deux sont refusées quand on les exige (VideoToolbox, macOS 26.7.5) :

| Essai en 1080p | Résultat |
|---|---|
| Création H.264 ou HEVC par la puce | Refusée, code -12903 |
| Lecture H.264 par la puce | Refusée, code -12913 |
| Création H.264 par le processeur | 44 à 53 images/s |
| Création HEVC par le processeur | Très lente, arrêtée après 9 s |

La lecture HEVC par la puce n'a pas été testée. L'affichage, lui, est bien accéléré. En pratique : restez en 1080p si le PC ventile, et exportez en H.264 plutôt qu'en HEVC.

## Le Mac ne démarre plus

1. Démarrez sur la clé (**F12**) et choisissez votre disque dans le menu OpenCore.
2. Si macOS s'ouvre, relancez `bash scripts/mac/installer-efi.sh` pour remettre l'EFI de la clé.
3. Sinon, photographiez les dernières lignes affichées. Sans l'option `--logo`, elles indiquent où ça bloque.

L'entrée **Reset NVRAM** du menu OpenCore (touche Espace) aide parfois après un changement de configuration.

## Recopier l'écran sur un PC

[Sunshine](https://github.com/LizardByte/Sunshine) sur le Mac et [Moonlight](https://moonlight-stream.org) sur le PC fonctionnent, en Ethernet de préférence. La puce graphique ne compresse pas la vidéo : mettez ceci dans `~/.config/sunshine/sunshine.conf`, puis relancez Sunshine.

```
encoder = software
sw_preset = ultrafast
sw_tune = zerolatency
min_threads = 4
```

Si Safari redemande le mot de passe en boucle, `bash scripts/mac/associer-moonlight.sh` fait l'association dans le Terminal.
