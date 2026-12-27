# Creation de la cle d'installation macOS Tahoe 26 (OpenCore + UnPlugged)
# Rien n'est efface avant la fin des telechargements et la saisie de EFFACER.
param([string]$Racine = (Split-Path (Split-Path $PSScriptRoot)))
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.Numerics

$Catalogue = 'https://swscan.apple.com/content/catalogs/others/index-26-15-14-13-12-10.16-10.15-10.14-10.13-10.12-10.11-10.10-10.9-mountainlion-lion-snowleopard-leopard.merged-1.sucatalog'
$Recup     = 'http://osrecovery.apple.com'
$Monterey  = 'Mac-FFE5EF870D7BA81A'
$Efi       = Join-Path $Racine 'EFI'
$Hors_Ligne    = Join-Path $Racine 'telechargements\UnPlugged.command'
$Cache     = Join-Path $Racine 'telechargements\macOS'
$Cle_Apple = 'C3E748CAD9CD384329E10E25A91E43E1A762FF529ADE578C935BDDF9B13F2179D4855E6FC89E9E29CA12517D17DFA1EDCE0BEBF0EA7B461FFE61D94E2BDF72C196F89ACD3536B644064014DAE25A15DB6BB0852ECBD120916318D1CCDEA3C84C92ED743FC176D0BACA920D3FCF3158AFF731F88CE0623182A8ED67E650515F75745909F07D415F55FC15A35654D118C55A462D37A3ACDA08612F3F3F6571761EFCCBCC299AEE99B3A4FD6212CCFFF5EF37A2C334E871191F7E1C31960E010A54E86FA3F62E6D6905E1CD57732410A3EB0C6B4DEFDABE9F59BF1618758C751CD56CEF851D1C0EAA1C558E37AC108DA9089863D20E2E7E4BF475EC66FE6B3EFDCF'

function Etape($t) { Write-Host "`n=== $t" -ForegroundColor Cyan }
function Curl-Ok([string[]]$a) {
    & curl.exe @a
    if ($LASTEXITCODE -ne 0) { throw "Echec du telechargement (curl, code $LASTEXITCODE). Relancez le script : il reprendra ou il s'est arrete." }
}

function Trouver-Cle([int]$Numero = -1) {
    # Seuls les disques USB sont proposes, jamais celui de Windows.
    $sys = $env:SystemDrive.Substring(0,1)
    $n = @(Get-Disk | Where-Object {
        "$($_.BusType)" -eq 'USB' -and -not $_.IsBoot -and -not $_.IsSystem -and $_.Size -gt 20GB -and
        (@(Get-Partition -DiskNumber $_.Number -ErrorAction SilentlyContinue | ForEach-Object { "$($_.DriveLetter)" }) -notcontains $sys)
    })
    if ($n.Count -eq 0) { throw 'Aucune cle USB de plus de 20 Go trouvee.' }
    if ($Numero -lt 0) {
        foreach ($d in $n) {
            $noms = (@(Get-Partition -DiskNumber $d.Number -ErrorAction SilentlyContinue | Get-Volume -ErrorAction SilentlyContinue | ForEach-Object { "$($_.DriveLetter): $($_.FileSystemLabel)" }) -join ', ')
            Write-Host ("  [{0}] {1}, {2:N1} Go  ({3})" -f $d.Number, $d.FriendlyName, ($d.Size / 1GB), $noms)
        }
        $rep = Read-Host 'Numero de la cle a utiliser'
        if ($rep -notmatch '^\d+$') { throw 'Numero incorrect.' }
        $Numero = [int]$rep
    }
    $choix = @($n | Where-Object { $_.Number -eq $Numero })
    if ($choix.Count -ne 1) { throw "Le disque $Numero n'est pas une cle USB utilisable." }
    return $choix[0]
}

function Chercher-Tahoe {
    $f = Join-Path $Cache 'catalogue.xml'
    Curl-Ok @('-sSL','--fail','--retry','5','-o',$f,$Catalogue)
    $brut = [IO.File]::ReadAllBytes($f)
    if ($brut[0] -eq 0x1f -and $brut[1] -eq 0x8b) {
        $g = New-Object IO.Compression.GZipStream((New-Object IO.MemoryStream(,$brut)), [IO.Compression.CompressionMode]::Decompress)
        $txt = (New-Object IO.StreamReader($g)).ReadToEnd()
    } else { $txt = [Text.Encoding]::UTF8.GetString($brut) }
    # Decoupage par produit, puis tri du plus recent au plus ancien.
    $deb = [regex]::Matches($txt, '<key>\d{3}-\d{4,6}</key>\s*<dict>')
    $liste = for ($i = 0; $i -lt $deb.Count; $i++) {
        $fin = if ($i + 1 -lt $deb.Count) { $deb[$i + 1].Index } else { $txt.Length }
        $bloc = $txt.Substring($deb[$i].Index, $fin - $deb[$i].Index)
        if ($bloc -notmatch 'com\.apple\.pkg\.InstallAssistant\.macOSTahoe<') { continue }
        $u = [regex]::Match($bloc, '<string>(https?://[^<]+/InstallAssistant\.pkg)</string>')
        $d = [regex]::Match($bloc, '<key>PostDate</key>\s*<date>([^<]+)</date>')
        if (-not $u.Success -or -not $d.Success) { continue }
        $o = $bloc.LastIndexOf('<dict>', $u.Index); $f2 = $bloc.IndexOf('</dict>', $u.Index)
        $t = [regex]::Match($bloc.Substring($o, $f2 - $o), '<key>Size</key>\s*<integer>(\d+)</integer>')
        if (-not $t.Success) { continue }
        [pscustomobject]@{ Id = [regex]::Match($bloc, '\d{3}-\d{4,6}').Value; Date = $d.Groups[1].Value; Url = ($u.Groups[1].Value -replace '^http:', 'https:')
            Taille = [int64]$t.Groups[1].Value; Dist = [regex]::Match($bloc, '<string>(https?://[^<]+English\.dist)</string>').Groups[1].Value }
    }
    foreach ($c in @($liste | Sort-Object Date -Descending)) {
        $version = ''; $titre = 'macOS Tahoe'
        if ($c.Dist) {
            $df = Join-Path $Cache 'produit.dist'
            & curl.exe -sSL --fail --retry 5 -o $df ($c.Dist -replace '^http:', 'https:')
            if ($LASTEXITCODE -eq 0) {
                $dt = [IO.File]::ReadAllText($df)
                $version = [regex]::Match($dt, '<key>(?:macOSProductVersion|VERSION)</key>\s*<string>([\d.]+)</string>').Groups[1].Value
                if ($dt -match '<title>([^<]*beta[^<]*)</title>') { continue }
                if ($version -and $version -notmatch '^26(\.|$)') { continue }
            }
        }
        if (-not $version) { $version = "26-$($c.Id)" }
        return [pscustomobject]@{ Version = $version; Titre = $titre; Url = $c.Url; Taille = $c.Taille }
    }
    throw "Aucun installateur macOS 26 trouve dans le catalogue d'Apple."
}

function Verifier-Recup($dmg, $liste) {
    # Meme controle que macrecovery.py : signature RSA d'Apple, puis SHA-256 de chaque bloc.
    $b = [IO.File]::ReadAllBytes($liste)
    if ([Text.Encoding]::ASCII.GetString($b, 0, 4) -ne 'CNKL' -or $b[10] -ne 1) { return $false }
    $nb = [int][BitConverter]::ToUInt64($b, 12); $o = [int][BitConverter]::ToUInt64($b, 20); $s = [int][BitConverter]::ToUInt64($b, 28)
    if ($nb -le 0 -or $o -ne 36 -or $s -ne (36 + 36 * $nb) -or $b.Length -ne ($s + 256)) { return $false }
    $sha = [Security.Cryptography.SHA256]::Create()
    $h = $sha.ComputeHash($b, 0, $s)
    $sig = New-Object byte[] 257; [Array]::Copy($b, $s, $sig, 0, 256)
    $mod = [Numerics.BigInteger]::Parse('0' + $Cle_Apple, [Globalization.NumberStyles]::HexNumber)
    $clair = [Numerics.BigInteger]::ModPow((New-Object Numerics.BigInteger(,$sig)), 65537, $mod)
    $hex = '01' + ('f' * 404) + '003031300d060960864801650304020105000420' + (($h | ForEach-Object { $_.ToString('x2') }) -join '')
    if ($clair -ne [Numerics.BigInteger]::Parse($hex, [Globalization.NumberStyles]::HexNumber)) { return $false }
    $fs = [IO.File]::OpenRead($dmg)
    try {
        for ($i = 0; $i -lt $nb; $i++) {
            $p = $o + 36 * $i; $n = [int][BitConverter]::ToUInt32($b, $p)
            $buf = New-Object byte[] $n; $lu = 0
            while ($lu -lt $n) { $r = $fs.Read($buf, $lu, $n - $lu); if ($r -le 0) { return $false }; $lu += $r }
            if ([BitConverter]::ToString($sha.ComputeHash($buf)) -ne [BitConverter]::ToString($b, $p + 4, 32)) { return $false }
        }
        return ($fs.ReadByte() -eq -1)
    } finally { $fs.Dispose() }
}

function Hex($n) { -join (1..$n | ForEach-Object { '{0:X}' -f (Get-Random -Maximum 16) }) }

function Telecharger-Recup {
    $dmg = Join-Path $Cache 'BaseSystem.dmg'; $liste = Join-Path $Cache 'BaseSystem.chunklist'
    if ((Test-Path $dmg) -and (Test-Path $liste) -and (Verifier-Recup $dmg $liste)) { Write-Host 'Deja telecharge et verifie.'; return }
    $ua = 'InternetRecovery/1.0'
    $ent = Join-Path $Cache 'entetes.txt'; $corps = Join-Path $Cache 'corps.txt'; $rep = Join-Path $Cache 'reponse.txt'
    Curl-Ok @('-sS','--fail','-A',$ua,'-D',$ent,'-o',$rep,"$Recup/")
    $ses = [regex]::Match([IO.File]::ReadAllText($ent), '(?im)^set-cookie:\s*(session=[^;\r\n]+)').Groups[1].Value
    if (-not $ses) { throw "Pas de session du serveur de recuperation d'Apple." }
    [IO.File]::WriteAllText($corps, "cid=$(Hex 16)`nsn=00000000000000000`nbid=$Monterey`nk=$(Hex 64)`nfg=$(Hex 64)`nos=default")
    Curl-Ok @('-sS','--fail','-A',$ua,'-H',"Cookie: $ses",'-H','Content-Type: text/plain','--data-binary',"@$corps",'-o',$rep,"$Recup/InstallationPayload/RecoveryImage")
    $i = @{}
    foreach ($l in ([IO.File]::ReadAllText($rep) -split "`n")) { $k = $l.IndexOf(': '); if ($k -gt 0) { $i[$l.Substring(0, $k)] = $l.Substring($k + 2).Trim() } }
    foreach ($k in 'AU','AT','CU','CT') { if (-not $i[$k]) { throw "Reponse incomplete d'Apple ($k)." } }
    Curl-Ok @('-sS','--fail','-A',$ua,'-H',"Cookie: AssetToken=$($i.CT)",'-o',$liste,$i.CU)
    Curl-Ok @('--fail','-A',$ua,'-H',"Cookie: AssetToken=$($i.AT)",'-o',$dmg,$i.AU)
    if (-not (Verifier-Recup $dmg $liste)) { throw 'Image de recuperation invalide. Relancez le script.' }
    Write-Host "Image authentique (signature d'Apple verifiee)." -ForegroundColor Green
}

function Creer-Cle {
    $adm = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $adm) { throw 'Lancez creer-cle.cmd et acceptez la demande administrateur.' }

    Etape '1/6  Controles (rien n''est efface)'
    foreach ($f in "$Efi\OC\config.plist", "$Efi\OC\OpenCore.efi", "$Efi\BOOT\BOOTx64.efi", $Hors_Ligne) { if (-not (Test-Path $f)) { throw "Fichier manquant : $f. Lancez d'abord construire.py." } }
    $cle = Trouver-Cle
    $id = "$($cle.UniqueId)|$($cle.SerialNumber)|$($cle.Size)"
    Write-Host ("Cle reconnue : disque {0}, {1}, {2:N1} Go" -f $cle.Number, $cle.FriendlyName, ($cle.Size / 1GB))
    New-Item -ItemType Directory -Force $Cache | Out-Null

    Etape "2/6  Recherche de la derniere version de macOS 26 chez Apple"
    $t = Chercher-Tahoe
    Write-Host ("{0} {1} - {2:N1} Go" -f $t.Titre, $t.Version, ($t.Taille / 1GB))
    if ($cle.Size -lt ($t.Taille + 1500MB)) { throw ("Cle trop petite : il faut au moins {0:N0} Go. Rien n'a ete efface." -f (($t.Taille + 1500MB) / 1GB)) }
    $pkg = Join-Path $Cache "InstallAssistant-$($t.Version).pkg"
    $deja = 0; if (Test-Path $pkg) { $deja = (Get-Item $pkg).Length }
    $libre = (New-Object IO.DriveInfo([IO.Path]::GetPathRoot($Cache))).AvailableFreeSpace
    if ($libre -lt ($t.Taille - $deja + 2GB)) { throw ("Pas assez de place sur le PC : il faut {0:N0} Go libres." -f (($t.Taille - $deja + 2GB) / 1GB)) }

    Etape '3/6  Telechargement de macOS (long, reprise possible)'
    if ($deja -gt $t.Taille) { Remove-Item $pkg; $deja = 0 }
    if ($deja -lt $t.Taille) { Curl-Ok @('-L','--fail','--retry','20','--retry-delay','5','-C','-','-o',$pkg,$t.Url) }
    if ((Get-Item $pkg).Length -ne $t.Taille) { throw 'Taille incorrecte. Relancez le script.' }
    $fs = [IO.File]::OpenRead($pkg); $e = New-Object byte[] 4; [void]$fs.Read($e, 0, 4); $fs.Dispose()
    if ([Text.Encoding]::ASCII.GetString($e) -ne 'xar!') { throw "Le fichier n'est pas un installateur Apple." }

    Etape '4/6  Telechargement du mode de recuperation (Monterey)'
    Telecharger-Recup

    Etape '5/6  Effacement de la cle'
    $cle = Trouver-Cle $cle.Number
    if ("$($cle.UniqueId)|$($cle.SerialNumber)|$($cle.Size)" -ne $id) { throw 'La cle a change depuis le debut : arret.' }
    Write-Host ("TOUT sera efface sur : disque {0}, {1}, {2:N1} Go" -f $cle.Number, $cle.FriendlyName, ($cle.Size / 1GB)) -ForegroundColor Yellow
    if ((Read-Host 'Tapez EFFACER pour continuer') -cne 'EFFACER') { Write-Host 'Annule, rien n''a ete efface.'; return }
    $dp = Join-Path $Cache 'diskpart.txt'
    @("select disk $($cle.Number)", 'clean', 'convert mbr noerr', 'create partition primary size=1024', 'format fs=fat32 quick label=OPENCORE', 'assign',
      'create partition primary', 'format fs=exfat unit=128K quick label=UnPlugged', 'assign', 'exit') | Set-Content -Encoding ASCII $dp
    & diskpart.exe /s $dp
    if ($LASTEXITCODE -ne 0) { throw "Echec du formatage (diskpart, code $LASTEXITCODE). Fermez les fenetres ouvertes sur la cle, puis relancez." }
    Start-Sleep 3
    $vol = @{}
    foreach ($p in (Get-Partition -DiskNumber $cle.Number)) { $v = $p | Get-Volume -ErrorAction SilentlyContinue; if ($v -and "$($p.DriveLetter)" -match '^[A-Z]$') { $vol[$v.FileSystemLabel] = "$($p.DriveLetter):\" } }
    if (-not $vol['OPENCORE'] -or -not $vol['UnPlugged']) { throw 'Partitions sans lettre. Rebranchez la cle et relancez.' }

    Etape '6/6  Copie et verification'
    & robocopy.exe $Efi (Join-Path $vol['OPENCORE'] 'EFI') /E /R:2 /W:2 /NFL /NDL /NJH /NJS /NP
    if ($LASTEXITCODE -ge 8) { throw 'Echec de la copie de l''EFI.' }
    $boot = Join-Path $vol['OPENCORE'] 'com.apple.recovery.boot'
    New-Item -ItemType Directory -Force $boot | Out-Null
    Copy-Item (Join-Path $Cache 'BaseSystem.dmg'), (Join-Path $Cache 'BaseSystem.chunklist') $boot
    Copy-Item $Hors_Ligne $vol['UnPlugged']
    Write-Host 'Copie de macOS sur la cle, patientez...'
    $dest = Join-Path $vol['UnPlugged'] 'InstallAssistant.pkg'
    Copy-Item $pkg $dest
    Write-Host 'Verification...'
    if ((Get-FileHash $pkg).Hash -ne (Get-FileHash $dest).Hash) { throw 'Copie de macOS abimee : la cle est peut-etre defectueuse.' }
    if (-not (Verifier-Recup (Join-Path $boot 'BaseSystem.dmg') (Join-Path $boot 'BaseSystem.chunklist'))) { throw 'Copie du mode de recuperation abimee.' }
    foreach ($f in (Get-ChildItem $Efi -Recurse -File -Force)) {
        $d = Join-Path (Join-Path $vol['OPENCORE'] 'EFI') $f.FullName.Substring($Efi.Length + 1)
        if ((Get-FileHash $f.FullName).Hash -ne (Get-FileHash $d).Hash) { throw "Copie abimee : $d" }
    }
    Write-Host "`nCLE PRETE. Ejectez-la proprement avant de la retirer." -ForegroundColor Green
}

if (-not $env:TEST_CLE) {
    try { Creer-Cle } catch { Write-Host "`nARRET : $($_.Exception.Message)" -ForegroundColor Red }
    Read-Host "`nAppuyez sur Entree pour fermer"
}
