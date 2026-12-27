#!/usr/bin/env python3
"""Construit le dossier EFI (OpenCore) du Huawei MateBook D15 Boh-WAQ9R pour macOS Tahoe 26.

Ce script telecharge chaque composant chez son auteur, verifie son empreinte, puis fabrique une identite de Mac propre a votre machine.
Python 3.8 ou plus recent suffit, sans rien installer. Fonctionne sous Windows, Linux et macOS.
"""
import argparse, hashlib, json, os, platform, plistlib, re, secrets, shutil, stat, subprocess, sys, time, urllib.request, uuid, zipfile
from pathlib import Path, PurePosixPath

ICI = Path(__file__).resolve().parent
CACHE = ICI / "telechargements"
GUID = "7C436110-AB2A-4BBB-A880-FE41995C9F82"
WIFI = ["AMFIPass.kext", "LegacyWiFiCompat.kext", "IOSkywalkFamily.kext", "IO80211FamilyLegacy.kext", "AirPortRTW.kext"]
BLUETOOTH = ["RealtekBluetoothFirmware.kext", "BlueToolFixup.kext"]
WEBCAM = ["WebcamD15.kext"]


def arret(message):
    sys.exit("\n=== ARRET : %s ===" % message)


def sha(donnees):
    return hashlib.sha256(donnees).hexdigest()


def telecharger(url, attendu, nom=None):
    CACHE.mkdir(exist_ok=True)
    cible = CACHE / (nom or url.rsplit("/", 1)[1])
    if cible.exists() and (attendu is None or sha(cible.read_bytes()) == attendu):
        return cible
    print("  telechargement :", cible.name)
    erreur = None
    for essai in range(3):
        try:
            demande = urllib.request.Request(url, headers={"User-Agent": "construire-efi"})
            with urllib.request.urlopen(demande, timeout=120) as r:
                donnees = r.read()
            break
        except OSError as e:
            erreur = e
            time.sleep(3)
    else:
        arret("telechargement impossible de %s (%s)" % (url, erreur))
    if attendu and sha(donnees) != attendu:
        arret("%s ne correspond pas a la version testee. Rien n'a ete utilise." % cible.name)
    cible.write_bytes(donnees)
    return cible


def extraire(archive, prefixe, cible):
    """Copie le dossier `prefixe` (dans le zip) vers `cible`."""
    n = 0
    with zipfile.ZipFile(archive) as z:
        for i in z.infolist():
            if i.is_dir() or not i.filename.startswith(prefixe):
                continue
            reste = PurePosixPath(i.filename[len(prefixe):])
            if ".." in reste.parts or reste.is_absolute():
                arret("archive suspecte : %s" % archive.name)
            dest = cible.joinpath(*reste.parts)
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_bytes(z.read(i))
            n += 1
    if not n:
        arret("%s introuvable dans %s" % (prefixe, archive.name))


def extraire_kext(archive, nom, cible):
    with zipfile.ZipFile(archive) as z:
        racines = {m.group(1) for m in (re.match(r"((?:[^/]+/)*?%s/)Contents/" % re.escape(nom), f) for f in z.namelist()) if m}
    racines = [r for r in racines if "dSYM" not in r and "__MACOSX" not in r and "Debug" not in r]
    if not racines:
        arret("%s introuvable dans %s" % (nom, archive.name))
    extraire(archive, min(racines, key=len), cible)


def outil(archive_oc, nom):
    """Extrait macserial ou ocvalidate pour ce systeme."""
    suffixe = {"Windows": ".exe", "Darwin": "", "Linux": ".linux"}.get(platform.system())
    if suffixe is None:
        arret("systeme non pris en charge")
    chemin = CACHE / "outils" / (nom + suffixe)
    chemin.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(archive_oc) as z:
        chemin.write_bytes(z.read("Utilities/%s/%s" % (nom, nom + suffixe)))
    chemin.chmod(chemin.stat().st_mode | stat.S_IXUSR)
    return str(chemin)


def identite(macserial, modele, serie_forcee, mlb_force):
    if serie_forcee:
        return serie_forcee, mlb_force
    while True:
        s = subprocess.run([macserial, "-m", modele, "-g", "-n", "1"], capture_output=True, text=True).stdout
        m = re.search(r"([A-Z0-9]{12})\s*\|\s*([A-Z0-9]{17})", s)
        if not m:
            arret("macserial n'a pas donne de numero")
        print("\n  Numero de serie propose :  %s\n" % m.group(1))
        print("  Collez-le sur https://checkcoverage.apple.com")
        print("   - Apple ne le reconnait pas : il est libre, repondez  libre")
        print("   - Apple affiche un Mac, une garantie ou une date : il est a quelqu'un, repondez  pris")
        while True:
            r = input("  libre ou pris ? ").strip().lower()
            if r in ("libre", "pris"):
                break
        if r == "libre":
            return m.group(1), m.group(2)


def verifier_carte_usb(chemin):
    p = chemin / "Contents" / "Info.plist"
    if not p.is_file():
        arret("%s n'est pas un kext UTBMap" % chemin)
    if "IOKitPersonalities" not in plistlib.loads(p.read_bytes()):
        arret("carte USB vide")


def main():
    a = argparse.ArgumentParser(description="Construit l'EFI du MateBook D15 Boh-WAQ9R pour macOS Tahoe 26.")
    a.add_argument("--mac", help="adresse MAC de la carte Wi-Fi du PC, ex. 4C:EB:BD:00:00:00 (conseille)")
    a.add_argument("--logo", action="store_true", help="demarrer avec la pomme, sans les lignes de texte (a garder pour la fin)")
    a.add_argument("--sans-wifi", action="store_true", help="ne pas installer le Wi-Fi Realtek (macOS garde plus de protections)")
    a.add_argument("--bluetooth", action="store_true", help="ajouter le Bluetooth Realtek (ATTENTION : il effondre le debit du Wi-Fi interne)")
    a.add_argument("--sans-webcam", action="store_true", help="ne pas installer le correctif de la webcam 13D3:56F9")
    a.add_argument("--coeurs", type=int, default=4, help="coeurs physiques du processeur (4 pour le Ryzen 5 3500U)")
    a.add_argument("--carte-usb", type=Path, help="UTBMap.kext fait sur VOTRE PC, si ce n'est pas un Boh-WAQ9R")
    a.add_argument("--serie", help="reutiliser un numero de serie deja verifie (avec --mlb)")
    a.add_argument("--mlb", help="numero de carte mere qui va avec --serie")
    o = a.parse_args()
    if bool(o.serie) != bool(o.mlb):
        arret("--serie et --mlb vont ensemble")
    if o.serie and not (re.fullmatch(r"[A-Z0-9]{12}", o.serie) and re.fullmatch(r"[A-Z0-9]{17}", o.mlb)):
        arret("numero de serie ou de carte mere mal forme")
    if not 1 <= o.coeurs <= 64:
        arret("nombre de coeurs incorrect")
    if o.mac:
        rom = re.sub(r"[^0-9A-Fa-f]", "", o.mac)
        if len(rom) != 12:
            arret("adresse MAC incorrecte")
        rom = bytes.fromhex(rom)
    else:
        rom = secrets.token_bytes(6)
    carte = o.carte_usb or ICI / "base" / "UTBMap.kext"
    verifier_carte_usb(carte)
    sortie = ICI / "EFI"
    if sortie.exists():
        arret("un dossier EFI existe deja ici : renommez-le ou effacez-le d'abord")
    if o.bluetooth and not o.sans_wifi:
        print("ATTENTION : avec --bluetooth, le Wi-Fi interne devient tres lent (voir docs/depannage.md).\n")
    c = json.loads((ICI / "composants.json").read_text(encoding="utf-8"))
    travail = ICI / "EFI-en-cours"
    shutil.rmtree(travail, ignore_errors=True)
    oc = travail / "OC"

    print("1/5  OpenCore")
    zoc = telecharger(c["opencore"]["url"], c["opencore"]["sha256"])
    extraire(zoc, "X64/EFI/BOOT/", travail / "BOOT")
    (oc / "Drivers").mkdir(parents=True)
    with zipfile.ZipFile(zoc) as z:
        for f in ("OpenCore.efi", ".contentFlavour", ".contentVisibility"):
            if "X64/EFI/OC/" + f in z.namelist():
                (oc / f).write_bytes(z.read("X64/EFI/OC/" + f))
        for f in ("OpenRuntime.efi", "OpenCanopy.efi", "ResetNvramEntry.efi"):
            (oc / "Drivers" / f).write_bytes(z.read("X64/EFI/OC/Drivers/" + f))
    d = c["ocbinarydata"]
    for f, empreinte in d["pilotes"].items():
        u = "https://raw.githubusercontent.com/acidanthera/OcBinaryData/%s/Drivers/%s" % (d["commit"], f)
        shutil.copyfile(telecharger(u, empreinte), oc / "Drivers" / f)
    z = telecharger("https://codeload.github.com/acidanthera/OcBinaryData/zip/" + d["commit"], None, "OcBinaryData.zip")
    for s in ("Font", "Image", "Label"):
        extraire(z, "OcBinaryData-%s/Resources/%s/" % (d["commit"], s), oc / "Resources" / s)
    lignes = "".join("%s  %s\n" % (sha((oc / "Resources" / n[2:]).read_bytes()), n)
                     for n in sorted("./" + p.relative_to(oc / "Resources").as_posix() for p in (oc / "Resources").rglob("*") if p.is_file()))
    if sha(lignes.encode()) != d["ressources"]:
        (CACHE / "OcBinaryData.zip").unlink()
        arret("ressources graphiques inattendues, relancez")

    print("2/5  Pilotes (kexts)")
    exclus = ({"wifi"} if o.sans_wifi else set()) | (set() if o.bluetooth else {"bluetooth"})
    for k in c["kexts"]:
        if k.get("groupe") in exclus:
            continue
        u = k.get("url") or "https://raw.githubusercontent.com/dortania/OpenCore-Legacy-Patcher/%s/payloads/Kexts/%s" % (c["oclp_commit"], k["oclp"])
        archive = telecharger(u, k["sha256"], re.sub(r"[^A-Za-z0-9]+", "-", k["nom"]) + ".zip")
        for nom in k["prendre"]:
            dest = oc / "Kexts" / k.get("renommer", nom)
            extraire_kext(archive, nom, dest)
            for r in k.get("retirer", []):
                shutil.rmtree(dest / r)
    shutil.copytree(carte, oc / "Kexts" / "UTBMap.kext")
    shutil.copytree(ICI / "base" / "ACPI", oc / "ACPI")
    if not o.sans_webcam:
        shutil.copytree(ICI / "base" / "WebcamD15.kext", oc / "Kexts" / "WebcamD15.kext")
        if sha((oc / "Kexts" / c["webcam"]["fichier"]).read_bytes()) != c["webcam"]["sha256"]:
            arret("correctif webcam abime")

    if not o.sans_wifi:
        print("3/5  Correctif Wi-Fi pour AMD (interruption MSI)")
        w = c["correctif_wifi"]
        f = oc / "Kexts" / w["fichier"]
        b = bytearray(f.read_bytes())
        ancien, nouveau, p = bytes.fromhex(w["ancien"]), bytes.fromhex(w["nouveau"]), w["position"]
        if sha(b) != w["avant"] or b[p:p + len(ancien)] != ancien:
            arret("pilote Wi-Fi inattendu")
        b[p:p + len(ancien)] = nouveau
        if sha(b) != w["apres"]:
            arret("correctif Wi-Fi rate")
        f.write_bytes(b)
    else:
        print("3/5  Wi-Fi laisse de cote")

    print("4/5  Identite du Mac et configuration")
    conf = plistlib.loads((ICI / "base" / "config.modele.plist").read_bytes())
    g = conf["PlatformInfo"]["Generic"]
    g["SystemSerialNumber"], g["MLB"] = identite(outil(zoc, "macserial"), g["SystemProductName"], o.serie, o.mlb)
    g["SystemUUID"], g["ROM"] = str(uuid.uuid4()).upper(), rom
    retires = (WIFI if o.sans_wifi else []) + ([] if o.bluetooth else BLUETOOTH) + (WEBCAM if o.sans_webcam else [])
    conf["Kernel"]["Add"] = [k for k in conf["Kernel"]["Add"] if k["BundlePath"] not in retires]
    if o.sans_wifi:
        conf["Kernel"]["Block"] = [b for b in conf["Kernel"]["Block"] if b["Identifier"] != "com.apple.iokit.IOSkywalkFamily"]
    for p in conf["Kernel"]["Patch"]:
        if "cpuid_cores_per_package" in p["Comment"]:
            p["Replace"] = p["Replace"][:1] + bytes([o.coeurs]) + p["Replace"][2:]
    if o.logo:
        n = conf["NVRAM"]["Add"][GUID]
        n["boot-args"] = " ".join(x for x in n["boot-args"].split() if x != "-v")
    (oc / "config.plist").write_bytes(plistlib.dumps(conf, sort_keys=False))

    print("5/5  Controle final")
    for k in conf["Kernel"]["Add"]:
        for cle in ("PlistPath", "ExecutablePath"):
            if k[cle] and not (oc / "Kexts" / k["BundlePath"] / k[cle]).is_file():
                arret("fichier manquant : %s/%s" % (k["BundlePath"], k[cle]))
    for x in conf["ACPI"]["Add"]:
        if not (oc / "ACPI" / x["Path"]).is_file():
            arret("fichier manquant : " + x["Path"])
    for x in conf["UEFI"]["Drivers"]:
        if not (oc / "Drivers" / x["Path"]).is_file():
            arret("fichier manquant : " + x["Path"])
    v = subprocess.run([outil(zoc, "ocvalidate"), str(oc / "config.plist")], capture_output=True, text=True)
    if v.returncode != 0 or "No issues found" not in v.stdout:
        print(v.stdout)
        arret("OpenCore trouve un defaut dans la configuration")
    telecharger(c["unplugged"]["url"], c["unplugged"]["sha256"])
    travail.rename(sortie)
    print("\n=== REUSSI : dossier EFI pret ===\n%s" % sortie)
    print("Il contient VOTRE numero de serie : ne le publiez jamais.")


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        arret("annule")
