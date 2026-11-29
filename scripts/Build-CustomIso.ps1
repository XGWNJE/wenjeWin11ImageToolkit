[CmdletBinding()]
param(
    [string]$SourceIso = '',
    [string]$OutputIso = '',
    [string]$WorkDir = '',
    [switch]$EmbedPea,
    [string]$PeaDistDir = '',
    [string]$ConfigPath = '',
    [string]$SecretsPath = '',
    [string]$OscdimgPath = '',
    [string]$LogPath = '',
    [switch]$KeepWorkDir,
    [switch]$ResumeFromExport
)

$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($ConfigPath)) { $ConfigPath = Join-Path $PSScriptRoot '..\local.config.json' }
if ([string]::IsNullOrWhiteSpace($SecretsPath)) { $SecretsPath = Join-Path $PSScriptRoot '..\local.secrets.json' }
if ([string]::IsNullOrWhiteSpace($LogPath)) { $LogPath = Join-Path $PSScriptRoot '..\logs\build-iso.log' }

$cfg = $null
if (Test-Path -LiteralPath $ConfigPath) {
    $cfg = Get-Content -LiteralPath $ConfigPath -Raw | ConvertFrom-Json
}
if ([string]::IsNullOrWhiteSpace($SourceIso) -and $cfg) { $SourceIso = [string]$cfg.source_iso }
if ([string]::IsNullOrWhiteSpace($OutputIso) -and $cfg) { $OutputIso = [string]$cfg.output_iso }
if ([string]::IsNullOrWhiteSpace($WorkDir)) {
    if ($cfg -and -not [string]::IsNullOrWhiteSpace([string]$cfg.work_dir)) { $WorkDir = [string]$cfg.work_dir }
    else { $WorkDir = 'D:\IsoBuild' }
}
$usePea = $EmbedPea.IsPresent -or ($cfg -and $cfg.embed_pea -eq $true)
if ([string]::IsNullOrWhiteSpace($PeaDistDir) -and $cfg) { $PeaDistDir = [string]$cfg.pea_dist_dir }
if ([string]::IsNullOrWhiteSpace($OscdimgPath) -and $cfg) { $OscdimgPath = [string]$cfg.oscdimg_path }

if ([string]::IsNullOrWhiteSpace($OscdimgPath)) {
    $cmdOsc = Get-Command oscdimg.exe -ErrorAction SilentlyContinue
    if ($cmdOsc) { $OscdimgPath = $cmdOsc.Source }
}
if ([string]::IsNullOrWhiteSpace($OscdimgPath)) {
    $candidates = @(
        (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Links\oscdimg.exe'),
        'C:\Program Files (x86)\Windows Kits\10\Assessment and Deployment Kit\Deployment Tools\amd64\Oscdimg\oscdimg.exe',
        'C:\Program Files (x86)\Windows Kits\11\Assessment and Deployment Kit\Deployment Tools\amd64\Oscdimg\oscdimg.exe'
    )
    foreach ($c in $candidates) {
        if (Test-Path -LiteralPath $c) { $OscdimgPath = $c; break }
    }
}

$logDir = Split-Path -Parent $LogPath
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$logLines = [System.Collections.Generic.List[string]]::new()

function Write-Log([string]$Message, [string]$Level = 'INFO') {
    $line = "[$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')] [$Level] $Message"
    $logLines.Add($line)
    Write-Host $line
    [IO.File]::WriteAllLines($LogPath, $logLines, $utf8NoBom)
}

function Invoke-NativeChecked([string]$Exe, [string[]]$ArgumentList, [string]$Desc) {
    Write-Log "Running: $Exe $($ArgumentList -join ' ')"
    & $Exe @ArgumentList
    $code = $LASTEXITCODE
    if ($code -ne 0) {
        throw "$Desc failed with exit code $code."
    }
}

function Enable-Privilege([string]$Privilege) {
    if (-not ('IsoPrivHelper.TokenPriv' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace IsoPrivHelper {
    public static class TokenPriv {
        [DllImport("advapi32.dll", SetLastError = true)]
        static extern bool OpenProcessToken(IntPtr ProcessHandle, uint DesiredAccess, out IntPtr TokenHandle);
        [DllImport("advapi32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
        static extern bool LookupPrivilegeValue(string lpSystemName, string lpName, out LUID lpLuid);
        [DllImport("advapi32.dll", SetLastError = true)]
        static extern bool AdjustTokenPrivileges(IntPtr TokenHandle, bool DisableAllPrivileges, ref TOKEN_PRIVILEGES NewState, uint BufferLength, IntPtr PreviousState, IntPtr ReturnLength);
        [DllImport("kernel32.dll")]
        static extern IntPtr GetCurrentProcess();
        [DllImport("kernel32.dll")]
        static extern bool CloseHandle(IntPtr hObject);
        [StructLayout(LayoutKind.Sequential)]
        struct LUID { public uint LowPart; public int HighPart; }
        [StructLayout(LayoutKind.Sequential)]
        struct TOKEN_PRIVILEGES { public uint PrivilegeCount; public LUID Luid; public uint Attributes; }
        public static bool Enable(string priv) {
            IntPtr hToken;
            if (!OpenProcessToken(GetCurrentProcess(), 0x0028, out hToken)) return false;
            try {
                LUID luid;
                if (!LookupPrivilegeValue(null, priv, out luid)) return false;
                var tp = new TOKEN_PRIVILEGES { PrivilegeCount = 1, Luid = luid, Attributes = 2 };
                return AdjustTokenPrivileges(hToken, false, ref tp, 0, IntPtr.Zero, IntPtr.Zero) && Marshal.GetLastWin32Error() == 0;
            } finally { CloseHandle(hToken); }
        }
    }
}
'@
    }
    return [IsoPrivHelper.TokenPriv]::Enable($Privilege)
}

function Set-OfflineProtectedDword {
    param([string]$SubKeyUnderHKLM, [string]$Name, [int]$Value)
    try {
        Enable-Privilege 'SeTakeOwnershipPrivilege' | Out-Null
        Enable-Privilege 'SeRestorePrivilege' | Out-Null
        $baseKey = [Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]::LocalMachine, [Microsoft.Win32.RegistryView]::Registry64)
        $adminSid = New-Object System.Security.Principal.SecurityIdentifier('S-1-5-32-544')
        $key = $baseKey.OpenSubKey($SubKeyUnderHKLM, [Microsoft.Win32.RegistryKeyPermissionCheck]::ReadWriteSubTree, [System.Security.AccessControl.RegistryRights]::TakeOwnership)
        if ($null -eq $key) {
            Write-Log "Offline key not found (skipping): HKLM\$SubKeyUnderHKLM" 'WARN'
            $baseKey.Close()
            return
        }
        $acl = $key.GetAccessControl([System.Security.AccessControl.AccessControlSections]::Owner)
        $acl.SetOwner($adminSid)
        $key.SetAccessControl($acl)
        $key.Close()

        $key2 = $baseKey.OpenSubKey($SubKeyUnderHKLM, [Microsoft.Win32.RegistryKeyPermissionCheck]::ReadWriteSubTree, [System.Security.AccessControl.RegistryRights]::ChangePermissions)
        $acl2 = $key2.GetAccessControl()
        $rule = New-Object System.Security.AccessControl.RegistryAccessRule($adminSid, [System.Security.AccessControl.RegistryRights]::FullControl, [System.Security.AccessControl.InheritanceFlags]::ContainerInherit, [System.Security.AccessControl.PropagationFlags]::None, [System.Security.AccessControl.AccessControlType]::Allow)
        $acl2.SetAccessRule($rule)
        $key2.SetAccessControl($acl2)
        $key2.Close()

        $key3 = $baseKey.OpenSubKey($SubKeyUnderHKLM, [Microsoft.Win32.RegistryKeyPermissionCheck]::ReadWriteSubTree)
        $key3.SetValue($Name, $Value, [Microsoft.Win32.RegistryValueKind]::DWord)
        $key3.Close()
        $baseKey.Close()
        Write-Log "Set HKLM\$SubKeyUnderHKLM\$Name = $Value"
    } catch {
        Write-Log "Could not update HKLM\$SubKeyUnderHKLM\$Name : $($_.Exception.Message)" 'WARN'
    }
}

function Remove-ProtectedPath([string]$TargetPath) {
    if (-not (Test-Path -LiteralPath $TargetPath)) {
        Write-Log "Path absent (skip): $TargetPath"
        return
    }
    Write-Log "Removing: $TargetPath"
    $isDir = Test-Path -LiteralPath $TargetPath -PathType Container
    if ($isDir) {
        & takeown.exe /F $TargetPath /A /R /D Y | Out-Null
        & icacls.exe $TargetPath /grant '*S-1-5-32-544:(OI)(CI)F' /T /C /Q | Out-Null
        Remove-Item -LiteralPath $TargetPath -Recurse -Force
    } else {
        & takeown.exe /F $TargetPath /A | Out-Null
        & icacls.exe $TargetPath /grant '*S-1-5-32-544:F' /C /Q | Out-Null
        Remove-Item -LiteralPath $TargetPath -Force
    }
    if (Test-Path -LiteralPath $TargetPath) {
        throw "Failed to remove $TargetPath"
    }
}

$mountedIso = $null
$wimMounted = $false
$swLoaded = $false
$ntLoaded = $false
$isoRoot = Join-Path $WorkDir 'iso_root'
$mountDir = Join-Path $WorkDir 'mount'

try {
    $isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $isAdmin) { throw 'Build-CustomIso.ps1 must be run as Administrator.' }

    if ([string]::IsNullOrWhiteSpace($SourceIso) -or [string]::IsNullOrWhiteSpace($OutputIso)) {
        throw "SourceIso and OutputIso are required. Copy config.example.json to local.config.json or pass -SourceIso / -OutputIso."
    }
    if (-not (Test-Path -LiteralPath $SourceIso)) { throw "SourceIso not found: $SourceIso" }
    if ([string]::IsNullOrWhiteSpace($OscdimgPath) -or -not (Test-Path -LiteralPath $OscdimgPath)) {
        throw "oscdimg.exe not found. Install via: winget install --id Microsoft.OSCDIMG -e"
    }

    $apiKey = ''
    if ($usePea -and -not $ResumeFromExport) {
        $peaExe = Join-Path $PeaDistDir 'pea-amd64.exe'
        if ([string]::IsNullOrWhiteSpace($PeaDistDir) -or -not (Test-Path -LiteralPath $peaExe)) {
            throw "PEA binary not found: $peaExe"
        }
        if (-not (Test-Path -LiteralPath $SecretsPath)) {
            throw "Secrets file not found: $SecretsPath (copy local.secrets.example.json to local.secrets.json)"
        }
        $secrets = Get-Content -LiteralPath $SecretsPath -Raw | ConvertFrom-Json
        $apiKey = [string]$secrets.deepseek_api_key
        if ([string]::IsNullOrWhiteSpace($apiKey)) { throw "deepseek_api_key is missing in $SecretsPath" }
    }

    Write-Log "=== Build-CustomIso Started ==="
    Write-Log "SourceIso: $SourceIso"
    Write-Log "OutputIso: $OutputIso"
    Write-Log "WorkDir:   $WorkDir"
    Write-Log "EmbedPea:  $usePea"

    $installWim = Join-Path $isoRoot 'sources\install.wim'
    $bootWim = Join-Path $isoRoot 'sources\boot.wim'

    if ($ResumeFromExport) {
        Write-Log "=== Resuming Build-CustomIso from WIM Export & ISO Pack ==="
        if (-not (Test-Path -LiteralPath $installWim) -or -not (Test-Path -LiteralPath $bootWim)) {
            throw "Cannot resume: $installWim or $bootWim is missing."
        }
        $mountedInfo = (& dism.exe /Get-MountedImageInfo) -join "`n"
        if ($mountedInfo -match [regex]::Escape($mountDir)) {
            throw "Cannot resume: $mountDir is still mounted. Run full build or unmount first."
        }
    } else {
        $mountedInfo = (& dism.exe /Get-MountedImageInfo) -join "`n"
        if ($mountedInfo -match [regex]::Escape($mountDir)) {
            Write-Log "Discarding stale mount at $mountDir" 'WARN'
            & dism.exe /Unmount-Image /MountDir:"$mountDir" /Discard | Out-Null
        }
        if (Test-Path -LiteralPath $WorkDir) {
            Write-Log "Cleaning previous WorkDir: $WorkDir"
            Remove-Item -LiteralPath $WorkDir -Recurse -Force
        }
        New-Item -ItemType Directory -Force -Path $isoRoot, $mountDir | Out-Null

        # 1. Mount & copy ISO
        Write-Log "Mounting source ISO..."
        $mountedIso = Mount-DiskImage -ImagePath $SourceIso -PassThru
        $vol = $mountedIso | Get-Volume
        $srcDrive = "$($vol.DriveLetter):\"
        Write-Log "Copying ISO contents from $srcDrive to $isoRoot ..."
        $null = & robocopy.exe $srcDrive.TrimEnd('\') $isoRoot /E /NFL /NDL /NJH /NJS /NC /NS /NP
        if ($LASTEXITCODE -ge 8) { throw "robocopy failed with exit code $LASTEXITCODE" }
        & attrib.exe -R "$isoRoot\*.*" /S /D | Out-Null
        Dismount-DiskImage -ImagePath $SourceIso | Out-Null
        $mountedIso = $null
        Write-Log "Source ISO copied and dismounted."

        # 2. Mount install.wim
        Invoke-NativeChecked 'dism.exe' @('/Mount-Image', "/ImageFile:$installWim", '/Index:1', "/MountDir:$mountDir") 'Mount install.wim'
        $wimMounted = $true

        # 3. Optional: Embed PEA mini-agent
        if ($usePea) {
            Write-Log "Embedding PEA mini-agent into image..."
            $peaTargetDir = Join-Path $mountDir 'Tools\PEA'
            New-Item -ItemType Directory -Force -Path $peaTargetDir | Out-Null
            Copy-Item -LiteralPath (Join-Path $PeaDistDir 'pea-amd64.exe') -Destination (Join-Path $peaTargetDir 'pea.exe') -Force

            $peaConfig = [ordered]@{
                active    = 'deepseek'
                providers = @(
                    [ordered]@{
                        name     = 'deepseek'
                        base_url = 'https://api.deepseek.com/v1'
                        api_key  = $apiKey
                        model    = 'deepseek-chat'
                    },
                    [ordered]@{
                        name     = 'openai'
                        base_url = 'https://api.openai.com/v1'
                        api_key  = 'sk-replace-me'
                        model    = 'gpt-4o-mini'
                    }
                )
            }
            [IO.File]::WriteAllText((Join-Path $peaTargetDir 'pea.json'), ($peaConfig | ConvertTo-Json -Depth 5), $utf8NoBom)

            $sys32Cmd = Join-Path $mountDir 'Windows\System32\pea.cmd'
            [IO.File]::WriteAllText($sys32Cmd, "@echo off`r`n`"C:\Tools\PEA\pea.exe`" %*`r`n", [System.Text.Encoding]::ASCII)

            $desktopDir = Join-Path $mountDir 'Users\Public\Desktop'
            New-Item -ItemType Directory -Force -Path $desktopDir | Out-Null
            $desktopCmd = Join-Path $desktopDir 'PEA.cmd'
            [IO.File]::WriteAllText($desktopCmd, "@echo off`r`ntitle PEA - Portable Emergency Agent`r`ncd /d `"%USERPROFILE%\Desktop`"`r`n`"C:\Tools\PEA\pea.exe`"`r`npause`r`n", [System.Text.Encoding]::ASCII)
            Write-Log "PEA embedded at Tools\PEA\pea.exe, Windows\System32\pea.cmd, Users\Public\Desktop\PEA.cmd."
        } else {
            Write-Log "EmbedPea is disabled; skipping PEA embedding."
        }

        # 4. Offline registry tweaks
        $swHive = Join-Path $mountDir 'Windows\System32\config\SOFTWARE'
        $ntHive = Join-Path $mountDir 'Users\Default\NTUSER.DAT'
        Invoke-NativeChecked 'reg.exe' @('load', 'HKLM\OFFLINE_SW', $swHive) 'Load offline SOFTWARE hive'
        $swLoaded = $true
        Invoke-NativeChecked 'reg.exe' @('load', 'HKLM\OFFLINE_NT', $ntHive) 'Load offline Default NTUSER.DAT'
        $ntLoaded = $true

        try {
            foreach ($proto in @('ms-gamebar', 'ms-gamingoverlay', 'ms-gamebarservices')) {
                $base = "HKLM:\OFFLINE_SW\Classes\$proto"
                New-Item -Path $base -Force | Out-Null
                Set-ItemProperty -Path $base -Name '(Default)' -Value "URL:$proto"
                Set-ItemProperty -Path $base -Name 'URL Protocol' -Value ''
                Set-ItemProperty -Path $base -Name 'NoOpenWith' -Value ''
                New-Item -Path "$base\shell\open\command" -Force | Out-Null
                Set-ItemProperty -Path "$base\shell\open\command" -Name '(Default)' -Value 'rundll32.exe'
            }
            New-Item -Path 'HKLM:\OFFLINE_SW\Policies\Microsoft\Windows\GameDVR' -Force | Out-Null
            Set-ItemProperty -Path 'HKLM:\OFFLINE_SW\Policies\Microsoft\Windows\GameDVR' -Name 'AllowGameDVR' -Value 0 -Type DWord

            Set-OfflineProtectedDword -SubKeyUnderHKLM 'OFFLINE_SW\Microsoft\WindowsRuntime\ActivatableClassId\Windows.Gaming.GameBar.PresenceServer.Internal.PresenceWriter' -Name 'ActivationType' -Value 0

            New-Item -Path 'HKLM:\OFFLINE_SW\Microsoft\EdgeUpdate' -Force | Out-Null
            Set-ItemProperty -Path 'HKLM:\OFFLINE_SW\Microsoft\EdgeUpdate' -Name 'DoNotUpdateToEdgeWithChromium' -Value 1 -Type DWord
            New-Item -Path 'HKLM:\OFFLINE_SW\Policies\Microsoft\EdgeUpdate' -Force | Out-Null
            Set-ItemProperty -Path 'HKLM:\OFFLINE_SW\Policies\Microsoft\EdgeUpdate' -Name 'InstallDefault' -Value 0 -Type DWord
            Set-ItemProperty -Path 'HKLM:\OFFLINE_SW\Policies\Microsoft\EdgeUpdate' -Name 'UpdateDefault' -Value 0 -Type DWord

            New-Item -Path 'HKLM:\OFFLINE_NT\Software\Microsoft\GameBar' -Force | Out-Null
            Set-ItemProperty -Path 'HKLM:\OFFLINE_NT\Software\Microsoft\GameBar' -Name 'UseNexusForGameBarEnabled' -Value 0 -Type DWord
            Set-ItemProperty -Path 'HKLM:\OFFLINE_NT\Software\Microsoft\GameBar' -Name 'ShowStartupPanel' -Value 0 -Type DWord
            New-Item -Path 'HKLM:\OFFLINE_NT\Software\Microsoft\Windows\CurrentVersion\GameDVR' -Force | Out-Null
            Set-ItemProperty -Path 'HKLM:\OFFLINE_NT\Software\Microsoft\Windows\CurrentVersion\GameDVR' -Name 'AppCaptureEnabled' -Value 0 -Type DWord
            New-Item -Path 'HKLM:\OFFLINE_NT\System\GameConfigStore' -Force | Out-Null
            Set-ItemProperty -Path 'HKLM:\OFFLINE_NT\System\GameConfigStore' -Name 'GameDVR_Enabled' -Value 0 -Type DWord

            $ntRun = 'HKLM:\OFFLINE_NT\Software\Microsoft\Windows\CurrentVersion\Run'
            if (Test-Path -LiteralPath $ntRun) {
                if ($null -ne (Get-ItemProperty -LiteralPath $ntRun -Name 'OneDriveSetup' -ErrorAction SilentlyContinue)) {
                    Remove-ItemProperty -LiteralPath $ntRun -Name 'OneDriveSetup' -Force
                    Write-Log "Removed Default User Run\OneDriveSetup."
                }
            }
            Write-Log "Offline registry tweaks applied."
        } finally {
            [GC]::Collect()
            [GC]::WaitForPendingFinalizers()
            Start-Sleep -Milliseconds 300
            if ($ntLoaded) {
                Invoke-NativeChecked 'reg.exe' @('unload', 'HKLM\OFFLINE_NT') 'Unload offline NTUSER.DAT'
                $ntLoaded = $false
            }
            if ($swLoaded) {
                Invoke-NativeChecked 'reg.exe' @('unload', 'HKLM\OFFLINE_SW') 'Unload offline SOFTWARE'
                $swLoaded = $false
            }
        }

        # 5. Remove Edge Browser (keep WebView2!) & OneDriveSetup.exe
        Remove-ProtectedPath (Join-Path $mountDir 'Program Files (x86)\Microsoft\Edge')
        Remove-ProtectedPath (Join-Path $mountDir 'Program Files (x86)\Microsoft\EdgeUpdate')
        foreach ($lnk in @(
            (Join-Path $mountDir 'ProgramData\Microsoft\Windows\Start Menu\Programs\Microsoft Edge.lnk'),
            (Join-Path $mountDir 'Users\Public\Desktop\Microsoft Edge.lnk')
        )) {
            if (Test-Path -LiteralPath $lnk) { Remove-ProtectedPath $lnk }
        }
        Remove-ProtectedPath (Join-Path $mountDir 'Windows\System32\OneDriveSetup.exe')
        $syswowOneDrive = Join-Path $mountDir 'Windows\SysWOW64\OneDriveSetup.exe'
        if (Test-Path -LiteralPath $syswowOneDrive) { Remove-ProtectedPath $syswowOneDrive }

        # 6. WinSxS cleanup
        Write-Log "Running DISM /StartComponentCleanup /ResetBase (this may take several minutes)..."
        & dism.exe /Image:"$mountDir" /Cleanup-Image /StartComponentCleanup /ResetBase
        if ($LASTEXITCODE -ne 0) {
            Write-Log "/ResetBase returned exit code $LASTEXITCODE; retrying /StartComponentCleanup without /ResetBase..." 'WARN'
            Invoke-NativeChecked 'dism.exe' @("/Image:$mountDir", '/Cleanup-Image', '/StartComponentCleanup') 'DISM StartComponentCleanup'
        }

        # 7a. Unmount & Commit install.wim
        Invoke-NativeChecked 'dism.exe' @('/Unmount-Image', "/MountDir:$mountDir", '/Commit') 'Unmount and commit install.wim'
        $wimMounted = $false
    }

    $installClean = Join-Path $WorkDir 'install_clean.wim'
    if (Test-Path -LiteralPath $installClean) { Remove-Item -LiteralPath $installClean -Force }
    Invoke-NativeChecked 'dism.exe' @('/Export-Image', "/SourceImageFile:$installWim", '/SourceIndex:1', "/DestinationImageFile:$installClean", '/Compress:max') 'Export install.wim'
    Move-Item -LiteralPath $installClean -Destination $installWim -Force

    $bootClean = Join-Path $WorkDir 'boot_clean.wim'
    if (Test-Path -LiteralPath $bootClean) { Remove-Item -LiteralPath $bootClean -Force }
    Invoke-NativeChecked 'dism.exe' @('/Export-Image', "/SourceImageFile:$bootWim", '/SourceIndex:1', "/DestinationImageFile:$bootClean", '/Compress:max') 'Export boot.wim index 1'
    Invoke-NativeChecked 'dism.exe' @('/Export-Image', "/SourceImageFile:$bootWim", '/SourceIndex:2', "/DestinationImageFile:$bootClean", '/Compress:max', '/Bootable') 'Export boot.wim index 2'
    Move-Item -LiteralPath $bootClean -Destination $bootWim -Force

    $installSizeGB = [math]::Round((Get-Item -LiteralPath $installWim).Length / 1GB, 2)
    $bootSizeGB = [math]::Round((Get-Item -LiteralPath $bootWim).Length / 1GB, 2)
    Write-Log "Exported install.wim: $installSizeGB GB | boot.wim: $bootSizeGB GB"

    # 8. Build bootable ISO via oscdimg.exe
    if (Test-Path -LiteralPath $OutputIso) { Remove-Item -LiteralPath $OutputIso -Force }
    $etfs = Join-Path $isoRoot 'boot\etfsboot.com'
    $efisys = Join-Path $isoRoot 'efi\microsoft\boot\efisys.bin'
    $bootData = "2#p0,e,b$etfs#pEF,e,b$efisys"
    Invoke-NativeChecked $OscdimgPath @('-m', '-o', '-u2', '-udfver102', "-bootdata:$bootData", $isoRoot, $OutputIso) 'Create ISO with oscdimg'

    $isoSizeGB = [math]::Round((Get-Item -LiteralPath $OutputIso).Length / 1GB, 2)
    Write-Log "=== SUCCESS: Built $OutputIso ($isoSizeGB GB) ==="

    if (-not $KeepWorkDir) {
        Write-Log "Removing temporary WorkDir: $WorkDir"
        Remove-Item -LiteralPath $WorkDir -Recurse -Force
    }
    exit 0
} catch {
    Write-Log "FAILED: $($_.Exception.Message)" 'ERROR'
    if ($ntLoaded) { [GC]::Collect(); [GC]::WaitForPendingFinalizers(); & reg.exe unload HKLM\OFFLINE_NT | Out-Null }
    if ($swLoaded) { [GC]::Collect(); [GC]::WaitForPendingFinalizers(); & reg.exe unload HKLM\OFFLINE_SW | Out-Null }
    if ($wimMounted) {
        Write-Log "Discarding mounted WIM after error..." 'WARN'
        & dism.exe /Unmount-Image /MountDir:"$mountDir" /Discard | Out-Null
    }
    if ($mountedIso) { Dismount-DiskImage -ImagePath $SourceIso -ErrorAction SilentlyContinue | Out-Null }
    exit 1
}
