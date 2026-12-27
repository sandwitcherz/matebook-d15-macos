# Adapter à un autre PC

**Rien d'autre que le Boh-WAQ9R n'a été testé.** Ces modèles sont proches, mais un même nom commercial cache souvent des composants différents.

| PC | Ce qui devrait servir de base |
|---|---|
| MateBook D15 et D14 AMD de 2020 (Ryzen 5 3500U) | Presque tout, à vérifier point par point |
| Honor MagicBook 14 et 15 (Ryzen 5 3500U) | Processeur et affichage ; USB, pavé tactile et son à revoir |
| Autres portables Ryzen 2000 à 5000 avec Radeon Vega | La méthode, pas les fichiers de `base/` |
| Ryzen avec Radeon RDNA (680M, 780M...) ou modèles Intel | **Ne convient pas** |

## À vérifier avant de commencer

1. **Cœurs physiques :** `--coeurs 4` pour le 3500U, `6` pour un 4500U ou 5500U, `8` pour un 4700U ou 5700U.
2. **Carte Wi-Fi :** dans le Gestionnaire de périphériques, l'identifiant doit être `PCI\VEN_10EC&DEV_C822`. Sinon, utilisez `--sans-wifi`.
3. **Ports USB :** `base/UTBMap.kext` ne vaut que pour le Boh-WAQ9R. Faites la vôtre sous Windows avec [USBToolBox](https://github.com/USBToolBox/tool), puis `--carte-usb chemin\UTBMap.kext`.
4. **Fichiers ACPI :** ceux de `base/ACPI` ont été générés pour ce PC par [OpCore Simplify](https://github.com/lzhoang2801/OpCore-Simplify). Refaites-les avec lui sur le vôtre.
5. **Position de la carte Wi-Fi :** le réglage `built-in` vise `PciRoot(0x1)/Pci(0x1,0x7)/Pci(0x0,0x0)`. Sous Windows, comparez avec « Chemins d'emplacement » dans les détails de la carte. Attention : macOS peut numéroter la racine `0x1` là où Windows affiche `PCIROOT(0)`.

6. **Webcam :** le correctif ne vaut que pour `USB\VID_13D3&PID_56F9`. Avec une autre caméra, il ne fait rien : utilisez `--sans-webcam`.

## Le plus sûr

Lancez OpCore Simplify sur le nouveau PC, puis comparez sa configuration à `base/config.modele.plist` et reprenez les points expliqués dans [depannage.md](depannage.md).

Si vous réussissez sur un autre modèle, notez la référence exacte, la version de macOS et ce qui marche ou non.
