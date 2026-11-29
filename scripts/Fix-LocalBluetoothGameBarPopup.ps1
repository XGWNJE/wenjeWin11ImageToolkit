[CmdletBinding()]
param(
    [string]$TargetUserSid = ([Security.Principal.WindowsIdentity]::GetCurrent().User.Value),
    [string]$LogPath = ''
)

$ErrorActionPreference = 'Continue'
if ([string]::IsNullOrWhiteSpace($LogPath)) { $LogPath = Join-Path $PSScriptRoot '..\logs\local-fix.log' }
$logDir = Split-Path -Parent $LogPath
New-Item -ItemType Directory -Force -Path $logDir | Out-Null

$results = [System.Collections.Generic.List[string]]::new()
function Log($msg) {
    $line = "[$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')] $msg"
    $results.Add($line)
}

function Enable-Privilege([string]$Privilege) {
    if (-not ('PrivHelper.TokenPriv' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace PrivHelper {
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
    return [PrivHelper.TokenPriv]::Enable($Privilege)
}

function Set-ProtectedRegDword {
    param([Microsoft.Win32.RegistryHive]$Hive, [string]$SubKey, [string]$Name, [int]$Value)
    try {
        Enable-Privilege 'SeTakeOwnershipPrivilege' | Out-Null
        Enable-Privilege 'SeRestorePrivilege' | Out-Null
        $baseKey = [Microsoft.Win32.RegistryKey]::OpenBaseKey($Hive, [Microsoft.Win32.RegistryView]::Registry64)
        $adminSid = New-Object System.Security.Principal.SecurityIdentifier('S-1-5-32-544')
        $key = $baseKey.OpenSubKey($SubKey, [Microsoft.Win32.RegistryKeyPermissionCheck]::ReadWriteSubTree, [System.Security.AccessControl.RegistryRights]::TakeOwnership)
        if ($null -eq $key) {
            Log "SKIP (not found): $Hive\$SubKey"
            return $true
        }
        $acl = $key.GetAccessControl([System.Security.AccessControl.AccessControlSections]::Owner)
        $acl.SetOwner($adminSid)
        $key.SetAccessControl($acl)
        $key.Close()

        $key2 = $baseKey.OpenSubKey($SubKey, [Microsoft.Win32.RegistryKeyPermissionCheck]::ReadWriteSubTree, [System.Security.AccessControl.RegistryRights]::ChangePermissions)
        $acl2 = $key2.GetAccessControl()
        $rule = New-Object System.Security.AccessControl.RegistryAccessRule($adminSid, [System.Security.AccessControl.RegistryRights]::FullControl, [System.Security.AccessControl.InheritanceFlags]::ContainerInherit, [System.Security.AccessControl.PropagationFlags]::None, [System.Security.AccessControl.AccessControlType]::Allow)
        $acl2.SetAccessRule($rule)
        $key2.SetAccessControl($acl2)
        $key2.Close()

        $key3 = $baseKey.OpenSubKey($SubKey, [Microsoft.Win32.RegistryKeyPermissionCheck]::ReadWriteSubTree)
        $key3.SetValue($Name, $Value, [Microsoft.Win32.RegistryValueKind]::DWord)
        $key3.Close()
        $baseKey.Close()
        Log "OK: $Hive\$SubKey\$Name = $Value"
        return $true
    } catch {
        Log "FAIL: $Hive\$SubKey\$Name -> $($_.Exception.Message)"
        return $false
    }
}

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
Log "Started. IsAdmin=$isAdmin TargetUserSid=$TargetUserSid"
if (-not $isAdmin) {
    Log "ERROR: Script is not running as Administrator."
    [IO.File]::WriteAllLines($LogPath, $results, (New-Object Text.UTF8Encoding($false)))
    exit 1
}

$allOk = $true

# 1. Protocol handlers
foreach ($proto in @('ms-gamebar', 'ms-gamingoverlay', 'ms-gamebarservices')) {
    try {
        $base = "HKLM:\SOFTWARE\Classes\$proto"
        New-Item -Path $base -Force -ErrorAction Stop | Out-Null
        Set-ItemProperty -Path $base -Name '(Default)' -Value "URL:$proto" -ErrorAction Stop
        Set-ItemProperty -Path $base -Name 'URL Protocol' -Value '' -ErrorAction Stop
        Set-ItemProperty -Path $base -Name 'NoOpenWith' -Value '' -ErrorAction Stop
        New-Item -Path "$base\shell\open\command" -Force -ErrorAction Stop | Out-Null
        Set-ItemProperty -Path "$base\shell\open\command" -Name '(Default)' -Value 'rundll32.exe' -ErrorAction Stop
        Log "OK: Protocol $proto registered to rundll32.exe"
    } catch {
        Log "FAIL: Protocol $proto -> $($_.Exception.Message)"
        $allOk = $false
    }
}

# 2. PresenceWriter ActivationType = 0
$pwOk = Set-ProtectedRegDword -Hive LocalMachine -SubKey 'SOFTWARE\Microsoft\WindowsRuntime\ActivatableClassId\Windows.Gaming.GameBar.PresenceServer.Internal.PresenceWriter' -Name 'ActivationType' -Value 0
if (-not $pwOk) { $allOk = $false }

# 3. Policy AllowGameDVR = 0
try {
    $pol = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\GameDVR'
    New-Item -Path $pol -Force -ErrorAction Stop | Out-Null
    Set-ItemProperty -Path $pol -Name 'AllowGameDVR' -Value 0 -Type DWord -ErrorAction Stop
    Log "OK: HKLM\...\Policies\Microsoft\Windows\GameDVR\AllowGameDVR = 0"
} catch {
    Log "FAIL: Policy AllowGameDVR -> $($_.Exception.Message)"
    $allOk = $false
}

# 4. Target user HKCU / HKEY_USERS keys
$userBase = "Registry::HKEY_USERS\$TargetUserSid"
if (-not (Test-Path -LiteralPath $userBase)) { $userBase = 'HKCU:' }
foreach ($entry in @(
    @{ Path = "$userBase\Software\Microsoft\GameBar"; Name = 'UseNexusForGameBarEnabled'; Val = 0 },
    @{ Path = "$userBase\Software\Microsoft\GameBar"; Name = 'ShowStartupPanel'; Val = 0 },
    @{ Path = "$userBase\Software\Microsoft\Windows\CurrentVersion\GameDVR"; Name = 'AppCaptureEnabled'; Val = 0 },
    @{ Path = "$userBase\System\GameConfigStore"; Name = 'GameDVR_Enabled'; Val = 0 }
)) {
    try {
        New-Item -Path $entry.Path -Force -ErrorAction Stop | Out-Null
        Set-ItemProperty -Path $entry.Path -Name $entry.Name -Value $entry.Val -Type DWord -ErrorAction Stop
        Log "OK: $($entry.Path)\$($entry.Name) = $($entry.Val)"
    } catch {
        Log "FAIL: $($entry.Path)\$($entry.Name) -> $($_.Exception.Message)"
        $allOk = $false
    }
}

Log "Finished. AllOk=$allOk"
[IO.File]::WriteAllLines($LogPath, $results, (New-Object Text.UTF8Encoding($false)))
if ($allOk) { exit 0 } else { exit 2 }
