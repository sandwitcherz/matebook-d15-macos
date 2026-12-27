# macOS Tahoe 26 sur Huawei MateBook D15 (Boh-WAQ9R)

Tout ce qu'il faut pour refaire l'installation de macOS 26 sur ce portable AMD, sans rechercher chaque réglage.

`construire.py` télécharge chaque composant chez son auteur, vérifie son empreinte, puis fabrique un EFI avec une identité propre à **votre** machine. Seul le correctif de la webcam est fourni compilé, avec [son code source](webcam/).

> **À lire avant.** La licence de macOS ne l'autorise que sur les ordinateurs Apple. Certaines protections de macOS sont réduites pour que l'affichage et le Wi-Fi fonctionnent (voir [Sécurité](#sécurité)). N'y mettez pas de données sensibles sans sauvegarde.

## Matériel testé

| Élément | Modèle | État |
|---|---|---|
| Processeur | AMD Ryzen 5 3500U | OK |
| Affichage | Radeon Vega 8, 1920 x 1080 | OK, accéléré (pilote non officiel) |
| Son | Realtek ALC256 | OK, haut-parleurs à choisir une fois |
| Wi-Fi | Realtek RTL8822CE | OK, avec le correctif de ce dépôt : 130 à 300 Mbit/s mesurés près de la box |
| Bluetooth | Realtek (USB 1358:C123) | **Désactivé par défaut** : il s'allume, mais effondre le Wi-Fi ([détails](docs/depannage.md#wi-fi-très-lent-avec-le-bluetooth)) |
| Webcam | ov9734 (USB 13D3:56F9) | OK, avec le correctif de ce dépôt ([détails](docs/depannage.md#webcam-détectée-mais-sans-image)). Elle est **sous la touche caméra**, entre F6 et F7 |
| Batterie | | Reconnue |
| App Store | | OK |
| Vidéo par la puce graphique (création et lecture) | | Non : le processeur s'en charge ([détails](docs/depannage.md#vidéo-sans-accélération-matérielle)) |
| iMessage | | Non fonctionnel lors des essais (refus d'Apple, code 6009) |
| Mise en veille | | OK |
| Lecteur d'empreintes | Goodix | Non, aucun pilote connu |

> **État du dépôt : première version.** L'EFI produit est identique à celui qui tourne sur le PC testé. En revanche, le créateur de clé Windows et `installer-efi.sh` n'ont été essayés qu'en simulation, et personne n'a encore refait l'installation complète avec ce dépôt. Sauvegardez tout avant.

Un seul exemplaire a été testé, avec macOS **26.7.5**. Pour un autre PC, lisez d'abord [docs/autres-pc.md](docs/autres-pc.md).

## Ce qu'il faut

- Un PC Windows avec 25 Go libres et [Python 3.8 ou plus](https://www.python.org/downloads/)
- Une clé USB de **32 Go** ou plus, qui sera **entièrement effacée**
- Un adaptateur **Ethernet USB**, en secours si le Wi-Fi ne démarre pas
- Une sauvegarde du disque du portable : il sera effacé aussi

## Installation

### 1. Construire l'EFI (sous Windows)

```
py construire.py --mac 4C:EB:BD:00:00:00
```

Remplacez l'adresse par celle de **votre** carte Wi-Fi (`ipconfig /all` sous Windows, ligne « Adresse physique »).

Le script propose un numéro de série. **Vérifiez-le vraiment** sur [checkcoverage.apple.com](https://checkcoverage.apple.com) : un numéro tiré au hasard peut appartenir à quelqu'un. C'est arrivé pendant la mise au point : le Mac se croyait la propriété d'une entreprise, et l'App Store refusait le compte.

### 2. Préparer la clé

Double-cliquez sur `scripts\windows\creer-cle.cmd`. Il télécharge macOS chez Apple (environ 18 Go), vous fait choisir la clé, et n'efface qu'après avoir tapé `EFFACER`.

### 3. Régler le BIOS

Appuyez sur **F2** au démarrage et désactivez **Secure Boot**.

### 4. Installer macOS

1. Branchez la clé, démarrez avec **F12** et choisissez la clé USB.
2. Dans le menu OpenCore, appuyez sur **Espace** pour afficher l'entrée de récupération (nommée « OPENCORE »).
3. Dans **Utilitaire de disque**, menu **Présentation > Afficher tous les appareils**, effacez le disque interne en **APFS**, **Table de partition GUID**.
4. Fermez-le, ouvrez **Utilitaires > Terminal** et lancez :
   ```
   bash /Volumes/UnPlugged/UnPlugged.command
   ```
5. Suivez les questions. Le PC redémarre plusieurs fois : reprenez chaque fois **sur la clé**, puis choisissez l'entrée **macOS Installer**, et enfin votre disque.

Le premier démarrage est long. Attendez 10 minutes avant de conclure à un blocage.

### 5. Démarrer sans la clé

Une fois sur le bureau, copiez le dossier `scripts` sur le Mac, puis :

```
bash scripts/mac/installer-efi.sh
```

L'ancien EFI du disque est gardé à côté. Gardez la clé : c'est votre secours.

### 6. Finir les réglages

- **Son :** Réglages > Son > Sortie > **Realtek ALC256: Speaker (Analog)**.
- **Clavier :** Réglages > Clavier > Méthodes de saisie > ajoutez **Français – PC**.
- **App Store :** si la connexion échoue, lancez `bash scripts/mac/reparer-en0.sh`, adaptateur Ethernet débranché, puis redémarrez.
- **Mises à jour :** coupez l'installation automatique de macOS. Une mise à jour peut casser l'affichage ou le Wi-Fi.
- **Webcam :** appuyez sur la touche caméra du clavier pour la faire sortir, puis essayez Photo Booth.
- **Contrôle :** `bash scripts/mac/verifier.sh`

Quand tout marche, vous pouvez refaire l'EFI avec `--logo` pour voir la pomme au lieu du texte (testé sur ce PC). Reprenez **les mêmes** `--serie` et `--mlb`, notés dans `EFI/OC/config.plist`, et renommez d'abord l'ancien dossier (`EFI-ancien`, par exemple).

## Options de construire.py

| Option | Effet |
|---|---|
| `--mac` | Adresse MAC de la carte Wi-Fi |
| `--logo` | Pomme au démarrage, sans texte |
| `--sans-wifi` | Sans le Wi-Fi Realtek ni les composants qui baissent la sécurité pour lui |
| `--bluetooth` | Ajoute le Bluetooth Realtek. À réserver à un usage en Ethernet : le Wi-Fi interne devient très lent |
| `--sans-webcam` | Sans le correctif de la webcam |
| `--coeurs N` | Nombre de cœurs physiques |
| `--carte-usb` | `UTBMap.kext` fait sur votre PC |
| `--serie` et `--mlb` | Reprendre une identité déjà vérifiée |

## Sécurité

- **SIP est partiellement désactivé** et SecureBootModel est sur `Disabled`.
- **Le Wi-Fi** a besoin d'AMFIPass et d'anciens composants réseau d'Apple, qui ne reçoivent plus de correctifs. `--sans-wifi` les évite.
- **L'affichage** repose sur une version non officielle de NootedRed, faite pour Tahoe.
- **La webcam** passe par une petite extension noyau faite pour ce dépôt, testée sur un seul PC. `--sans-webcam` l'évite.
- **FileVault** n'a pas été testé : laissez-le désactivé.
- **Ne publiez jamais votre dossier `EFI`** : il contient votre numéro de série. Il est déjà exclu par `.gitignore`.

## En cas de problème

Voir [docs/depannage.md](docs/depannage.md).

## Crédits et licences

Les scripts sont sous licence MIT, le correctif webcam sous BSD 3-Clause. Les composants téléchargés gardent la leur : voir [CREDITS.md](CREDITS.md).
