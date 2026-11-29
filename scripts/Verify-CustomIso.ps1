[CmdletBinding()]
param(
    [string]$IsoPath = '',
    [string]$ConfigPath = '',
    [string]$SevenZip = ''
)

$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($ConfigPath)) { $ConfigPath = Join-Path $PSScriptRoot '..\local.config.json' }
if ([string]::IsNullOrWhiteSpace($IsoPath) -and (Test-Path -LiteralPath $ConfigPath)) {
    $cfg = Get-Content -LiteralPath $ConfigPath -Raw | ConvertFrom-Json
    $IsoPath = [string]$cfg.output_iso
}
if ([string]::IsNullOrWhiteSpace($IsoPath)) { throw 'IsoPath is required. Pass -IsoPath or configure output_iso in local.config.json.' }
if (-not (Test-Path -LiteralPath $IsoPath)) { throw "ISO not found: $IsoPath" }

if ([string]::IsNullOrWhiteSpace($SevenZip)) {
    $cmd7z = Get-Command 7z.exe -ErrorAction SilentlyContinue
    if ($cmd7z) { $SevenZip = $cmd7z.Source }
    elseif (Test-Path 'C:\Program Files\7-Zip\7z.exe') { $SevenZip = 'C:\Program Files\7-Zip\7z.exe' }
    elseif (Test-Path 'C:\Program Files (x86)\7-Zip\7z.exe') { $SevenZip = 'C:\Program Files (x86)\7-Zip\7z.exe' }
    else { throw '7z.exe not found. Install via: winget install --id 7zip.7zip -e' }
}

$scratch = Join-Path $PSScriptRoot '..\logs\verify_tmp'
if (Test-Path -LiteralPath $scratch) { Remove-Item -LiteralPath $scratch -Recurse -Force }
New-Item -ItemType Directory -Force -Path $scratch | Out-Null

$img = $null
try {
    $img = Mount-DiskImage -ImagePath $IsoPath -PassThru
    $vol = $img | Get-Volume
    $drv = "$($vol.DriveLetter):"
    $isoSize = [math]::Round((Get-Item -LiteralPath $IsoPath).Length / 1GB, 2)
    $wimSize = [math]::Round((Get-Item -LiteralPath "$drv\sources\install.wim").Length / 1GB, 2)
    $bootSize = [math]::Round((Get-Item -LiteralPath "$drv\sources\boot.wim").Length / 1GB, 2)
    Write-Host "ISO: $isoSize GB | install.wim: $wimSize GB | boot.wim: $bootSize GB"

    $wimOut = & $SevenZip l "$drv\sources\install.wim" "Tools\PEA\*" "Windows\System32\pea.cmd" "Users\Public\Desktop\PEA.cmd" "Program Files (x86)\Microsoft\Edge\*" "Windows\System32\OneDriveSetup.exe" "Windows\System32\Microsoft-Edge-WebView\msedgewebview2.exe" 2>&1
    $hasRefWarn = ($wimOut -join "`n") -match 'incorrect reference count'
    Write-Host "7z ReferenceCountWarning: $hasRefWarn"
    $wimOut | Select-String 'pea\.exe|pea\.json|pea\.cmd|PEA\.cmd|msedgewebview2\.exe|OneDriveSetup\.exe|Program Files \(x86\)\\Microsoft\\Edge\\' | ForEach-Object { Write-Host "  FILE: $_" }

    & $SevenZip x "$drv\sources\install.wim" -o"$scratch" -y "Windows\System32\config\SOFTWARE" "Users\Default\NTUSER.DAT" "Tools\PEA\pea.json" | Out-Null

    @'
import os, json
from Registry import Registry
base = r'__SCRATCH__'
sw = Registry.Registry(os.path.join(base, r'Windows\System32\config\SOFTWARE'))
nt = Registry.Registry(os.path.join(base, r'Users\Default\NTUSER.DAT'))

for p in ['Classes\\ms-gamebar\\shell\\open\\command', 'Classes\\ms-gamingoverlay\\shell\\open\\command', 'Classes\\ms-gamebarservices\\shell\\open\\command']:
    k = sw.open(p)
    print('PROTO', p, '->', {v.name() or '(Default)': v.value() for v in k.values()})

pw = sw.open(r'Microsoft\WindowsRuntime\ActivatableClassId\Windows.Gaming.GameBar.PresenceServer.Internal.PresenceWriter')
print('PresenceWriter ActivationType ->', pw.value('ActivationType').value())

pol = sw.open(r'Policies\Microsoft\Windows\GameDVR')
print('Policy AllowGameDVR ->', pol.value('AllowGameDVR').value())

gb = nt.open(r'Software\Microsoft\GameBar')
print('Default GameBar ->', {v.name(): v.value() for v in gb.values()})

pea_json = os.path.join(base, r'Tools\PEA\pea.json')
if os.path.exists(pea_json):
    with open(pea_json, 'r', encoding='utf-8') as f:
        cfg = json.load(f)
    print('PEA active:', cfg.get('active'), '| providers:', [p.get('name') for p in cfg.get('providers', [])], '| key_len:', len(cfg['providers'][0]['api_key']))
else:
    print('PEA: not embedded')
'@.Replace('__SCRATCH__', $scratch) | python -
} finally {
    if ($img) { Dismount-DiskImage -ImagePath $IsoPath | Out-Null }
    if (Test-Path -LiteralPath $scratch) { Remove-Item -LiteralPath $scratch -Recurse -Force }
}
