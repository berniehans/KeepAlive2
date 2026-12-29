<# :
@echo off
chcp 65001 >nul
set "KEEPALIVE_SELF=%~f0"
set "KEEPALIVE_ARGS=%*"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$code = [System.IO.File]::ReadAllText($env:KEEPALIVE_SELF, [System.Text.Encoding]::UTF8); Invoke-Expression $code"
exit /b %ERRORLEVEL%
#>

# ==============================================================================
#  PAC-GHOST KEEPALIVE - Retro Arcade Edition (CMD + PowerShell 5.1 Polyglot)
# ==============================================================================

$ErrorActionPreference = 'Stop'

# --- Win32 P/Invoke Helpers ---------------------------------------------------
$script:NativeOk = $true
if (-not ('GhostNative' -as [type])) {
    $nativeSource = @'
using System;
using System.Runtime.InteropServices;

public static class GhostNative
{
    [StructLayout(LayoutKind.Sequential)]
    private struct LASTINPUTINFO
    {
        public uint cbSize;
        public uint dwTime;
    }

    [DllImport("user32.dll")]
    private static extern bool GetLastInputInfo(ref LASTINPUTINFO plii);

    [DllImport("user32.dll")]
    private static extern short GetAsyncKeyState(int vKey);

    [DllImport("kernel32.dll")]
    private static extern uint SetThreadExecutionState(uint esFlags);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern IntPtr GetStdHandle(int nStdHandle);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool GetConsoleMode(IntPtr hConsoleHandle, out uint lpMode);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool SetConsoleMode(IntPtr hConsoleHandle, uint dwMode);

    [StructLayout(LayoutKind.Sequential)]
    private struct SYSTEM_POWER_STATUS
    {
        public byte ACLineStatus;
        public byte BatteryFlag;
        public byte BatteryLifePercent;
        public byte SystemStatusFlag;
        public int BatteryLifeTime;
        public int BatteryFullLifeTime;
    }

    [DllImport("kernel32.dll")]
    private static extern bool GetSystemPowerStatus(out SYSTEM_POWER_STATUS lpSystemPowerStatus);

    [DllImport("powrprof.dll")]
    private static extern uint PowerGetActiveScheme(IntPtr UserRootPowerKey, out IntPtr ActivePolicyGuid);

    [DllImport("powrprof.dll")]
    private static extern uint PowerReadACValueIndex(IntPtr RootPowerKey, ref Guid SchemeGuid, ref Guid SubGroupOfPowerSettingsGuid, ref Guid PowerSettingGuid, out uint AcValueIndex);

    [DllImport("powrprof.dll")]
    private static extern uint PowerReadDCValueIndex(IntPtr RootPowerKey, ref Guid SchemeGuid, ref Guid SubGroupOfPowerSettingsGuid, ref Guid PowerSettingGuid, out uint DcValueIndex);

    [DllImport("kernel32.dll")]
    private static extern IntPtr LocalFree(IntPtr hMem);

    private const uint ES_CONTINUOUS = 0x80000000u;
    private const uint ES_SYSTEM_REQUIRED = 0x00000001u;
    private const uint ES_DISPLAY_REQUIRED = 0x00000002u;
    private const int STD_OUTPUT_HANDLE = -11;
    private const uint ENABLE_VIRTUAL_TERMINAL_PROCESSING = 0x0004u;

    public static uint GetIdleMilliseconds()
    {
        LASTINPUTINFO info = new LASTINPUTINFO();
        info.cbSize = (uint)Marshal.SizeOf(typeof(LASTINPUTINFO));
        if (!GetLastInputInfo(ref info))
        {
            return 0u;
        }
        uint now = unchecked((uint)Environment.TickCount);
        return unchecked(now - info.dwTime);
    }

    public static uint SetKeepAwake(bool enable)
    {
        uint flags = enable
            ? (ES_CONTINUOUS | ES_SYSTEM_REQUIRED | ES_DISPLAY_REQUIRED)
            : ES_CONTINUOUS;
        return SetThreadExecutionState(flags);
    }

    public static bool EnableVirtualTerminal()
    {
        try
        {
            IntPtr handle = GetStdHandle(STD_OUTPUT_HANDLE);
            if (handle == IntPtr.Zero || handle == new IntPtr(-1))
            {
                return false;
            }
            uint mode;
            if (!GetConsoleMode(handle, out mode))
            {
                return false;
            }
            if ((mode & ENABLE_VIRTUAL_TERMINAL_PROCESSING) != 0)
            {
                return true;
            }
            return SetConsoleMode(handle, mode | ENABLE_VIRTUAL_TERMINAL_PROCESSING);
        }
        catch
        {
            return false;
        }
    }

    public static bool IsModifierPressed()
    {
        int[] vks = new int[] { 0x10, 0x11, 0x12, 0x5B, 0x5C };
        for (int i = 0; i < vks.Length; i++)
        {
            if ((GetAsyncKeyState(vks[i]) & 0x8000) != 0)
            {
                return true;
            }
        }
        return false;
    }

    public static bool GetPowerTimeoutInfo(out bool onAc, out uint displaySec, out uint sleepSec)
    {
        onAc = true;
        displaySec = 0u;
        sleepSec = 0u;
        try
        {
            SYSTEM_POWER_STATUS sps;
            if (GetSystemPowerStatus(out sps))
            {
                onAc = (sps.ACLineStatus != 0);
            }

            IntPtr pGuid = IntPtr.Zero;
            uint rc = PowerGetActiveScheme(IntPtr.Zero, out pGuid);
            if (rc != 0u || pGuid == IntPtr.Zero)
            {
                return false;
            }
            try
            {
                Guid scheme = (Guid)Marshal.PtrToStructure(pGuid, typeof(Guid));
                Guid subVideo = new Guid("7516b95f-f776-4464-8c53-06167f40cc99");
                Guid videoIdle = new Guid("3c0bc021-c8a8-4e07-a973-6b14cbcb2b7e");
                Guid subSleep = new Guid("238c9fa8-0aad-41ed-83f4-97be242c8f20");
                Guid standbyIdle = new Guid("29f6c1db-86da-48c5-9fdb-f2b67b1f44da");

                if (onAc)
                {
                    PowerReadACValueIndex(IntPtr.Zero, ref scheme, ref subVideo, ref videoIdle, out displaySec);
                    PowerReadACValueIndex(IntPtr.Zero, ref scheme, ref subSleep, ref standbyIdle, out sleepSec);
                }
                else
                {
                    PowerReadDCValueIndex(IntPtr.Zero, ref scheme, ref subVideo, ref videoIdle, out displaySec);
                    PowerReadDCValueIndex(IntPtr.Zero, ref scheme, ref subSleep, ref standbyIdle, out sleepSec);
                }
                return true;
            }
            finally
            {
                LocalFree(pGuid);
            }
        }
        catch
        {
            return false;
        }
    }
}
'@
    try {
        Add-Type -TypeDefinition $nativeSource -Language CSharp -ErrorAction Stop
    }
    catch {
        $script:NativeOk = $false
    }
}

# --- Save & Configure Console Encoding / VT -----------------------------------
$origEncoding = [Console]::OutputEncoding
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }

$origTitle = ''
try { $origTitle = $Host.UI.RawUI.WindowTitle } catch { }

$script:ESC = [char]27
$script:vtEnabled = $false
if ($script:NativeOk) {
    try {
        $isRedirected = [Console]::IsOutputRedirected
        if (-not $isRedirected) {
            $script:vtEnabled = [GhostNative]::EnableVirtualTerminal()
        }
    }
    catch {
        $script:vtEnabled = $false
    }
}

# --- ANSI / Color Helpers -----------------------------------------------------
function New-FgAnsi {
    param([int[]]$Rgb)
    if (-not $script:vtEnabled) { return '' }
    return "${script:ESC}[38;2;$($Rgb[0]);$($Rgb[1]);$($Rgb[2])m"
}

function New-FgBgAnsi {
    param([int[]]$Fg, [int[]]$Bg)
    if (-not $script:vtEnabled) { return '' }
    return "${script:ESC}[38;2;$($Fg[0]);$($Fg[1]);$($Fg[2]);48;2;$($Bg[0]);$($Bg[1]);$($Bg[2])m"
}

function Get-ResetAnsi {
    if (-not $script:vtEnabled) { return '' }
    return "${script:ESC}[0m"
}

$script:C_RESET     = Get-ResetAnsi
$script:C_MAZE      = New-FgAnsi @(45, 95, 255)
$script:C_TITLE     = New-FgAnsi @(255, 230, 70)
$script:C_DIM       = New-FgAnsi @(120, 130, 165)
$script:C_TEXT      = New-FgAnsi @(225, 232, 248)
$script:C_GREEN     = New-FgAnsi @(40, 255, 95)
$script:C_CYAN      = New-FgAnsi @(0, 230, 255)
$script:C_YELLOW    = New-FgAnsi @(255, 220, 65)
$script:C_ORANGE    = New-FgAnsi @(255, 175, 55)
$script:C_SLATE     = New-FgAnsi @(110, 135, 190)
$script:C_PELLET    = New-FgAnsi @(255, 195, 155)
$script:C_STAR_DIM  = New-FgAnsi @(95, 110, 155)
$script:C_STAR_BR   = New-FgAnsi @(210, 235, 255)
$script:C_SHADOW    = New-FgAnsi @(65, 85, 145)
$script:C_WAVE      = New-FgAnsi @(80, 255, 195)
$script:C_KEY       = New-FgAnsi @(255, 225, 110)

# Palette for pixel rendering
$script:RGB_WHITE   = @(255, 255, 255)
$script:RGB_PUPIL   = @(30, 65, 255)
$script:RGB_PULSE1  = @(40, 255, 95)
$script:RGB_PULSE1H = @(180, 255, 200)
$script:RGB_PULSE2  = @(150, 255, 220)
$script:RGB_PULSE2H = @(230, 255, 245)
$script:RGB_SLEEP   = @(90, 115, 170)
$script:RGB_SLEEPH  = @(145, 170, 220)

$script:Themes = @(
    @{ Name = 'INKY';   Body = @(0, 230, 255);   Highlight = @(160, 255, 255); AutoCycle = $false },
    @{ Name = 'BLINKY'; Body = @(255, 45, 45);   Highlight = @(255, 150, 150); AutoCycle = $false },
    @{ Name = 'PINKY';  Body = @(255, 140, 255); Highlight = @(255, 215, 255); AutoCycle = $false },
    @{ Name = 'CLYDE';  Body = @(255, 175, 55);  Highlight = @(255, 230, 155); AutoCycle = $false },
    @{ Name = 'ARCADE'; Body = @(0, 230, 255);   Highlight = @(160, 255, 255); AutoCycle = $true  }
)

# --- 14x14 Pixel-Art Pac-Man Ghost Sprites (strictly 14 rows x 14 cols) -------
# Legend: '.' transparent | 'B' body | 'H' highlight | 'W' white | 'P' pupil
$script:Sprites = @{
    'RightA' = @(
        '....BBBBBB....',
        '..BBHHBBBBBB..',
        '.BHBBBBBBBBBB.',
        '.BHBWWBBBBWWB.',
        'BBBWWWWBBWWWWB',
        'BBBWWPPBBWWPPB',
        'BBBWWPPBBWWPPB',
        'BBBBWWBBBBWWBB',
        'BBBBBBBBBBBBBB',
        'BBBBBBBBBBBBBB',
        'BBBBBBBBBBBBBB',
        'BBBBBBBBBBBBBB',
        'BBBB.BBBB.BBBB',
        'BB...BBBB...BB'
    )
    'RightB' = @(
        '....BBBBBB....',
        '..BBHHBBBBBB..',
        '.BHBBBBBBBBBB.',
        '.BHBWWBBBBWWB.',
        'BBBWWWWBBWWWWB',
        'BBBWWPPBBWWPPB',
        'BBBWWPPBBWWPPB',
        'BBBBWWBBBBWWBB',
        'BBBBBBBBBBBBBB',
        'BBBBBBBBBBBBBB',
        'BBBBBBBBBBBBBB',
        'BBBBBBBBBBBBBB',
        '.BBBB.BB.BBBB.',
        '..BB..BB..BB..'
    )
    'LeftA' = @(
        '....BBBBBB....',
        '..BBHHBBBBBB..',
        '.BHBBBBBBBBBB.',
        '.BWWBBBBWWBBB.',
        'BWWWWBBWWWWBBB',
        'BPPWWBBPPWWBBB',
        'BPPWWBBPPWWBBB',
        'BBWWBBBBWWBBBB',
        'BBBBBBBBBBBBBB',
        'BBBBBBBBBBBBBB',
        'BBBBBBBBBBBBBB',
        'BBBBBBBBBBBBBB',
        'BBBB.BBBB.BBBB',
        'BB...BBBB...BB'
    )
    'LeftB' = @(
        '....BBBBBB....',
        '..BBHHBBBBBB..',
        '.BHBBBBBBBBBB.',
        '.BWWBBBBWWBBB.',
        'BWWWWBBWWWWBBB',
        'BPPWWBBPPWWBBB',
        'BPPWWBBPPWWBBB',
        'BBWWBBBBWWBBBB',
        'BBBBBBBBBBBBBB',
        'BBBBBBBBBBBBBB',
        'BBBBBBBBBBBBBB',
        'BBBBBBBBBBBBBB',
        '.BBBB.BB.BBBB.',
        '..BB..BB..BB..'
    )
    'BlinkA' = @(
        '....BBBBBB....',
        '..BBHHBBBBBB..',
        '.BHBBBBBBBBBB.',
        '.BHBBBBBBBBBB.',
        'BBBBBBBBBBBBBB',
        'BBWWWWBBWWWWBB',
        'BBBBBBBBBBBBBB',
        'BBBBBBBBBBBBBB',
        'BBBBBBBBBBBBBB',
        'BBBBBBBBBBBBBB',
        'BBBBBBBBBBBBBB',
        'BBBBBBBBBBBBBB',
        'BBBB.BBBB.BBBB',
        'BB...BBBB...BB'
    )
    'BlinkB' = @(
        '....BBBBBB....',
        '..BBHHBBBBBB..',
        '.BHBBBBBBBBBB.',
        '.BHBBBBBBBBBB.',
        'BBBBBBBBBBBBBB',
        'BBWWWWBBWWWWBB',
        'BBBBBBBBBBBBBB',
        'BBBBBBBBBBBBBB',
        'BBBBBBBBBBBBBB',
        'BBBBBBBBBBBBBB',
        'BBBBBBBBBBBBBB',
        'BBBBBBBBBBBBBB',
        '.BBBB.BB.BBBB.',
        '..BB..BB..BB..'
    )
    'PulseA' = @(
        '....BBBBBB....',
        '..BBHHBBBBBB..',
        '.BHBBBBBBBBBB.',
        '.BHBBBBBBBBBB.',
        'BBBBWWBBWWBBBB',
        'BBBBWWBBWWBBBB',
        'BBBBBBBBBBBBBB',
        'BBBBBBBBBBBBBB',
        'BBBWWBBBBWWBBB',
        'BBWBBWWWWBBWBB',
        'BBBBBBBBBBBBBB',
        'BBBBBBBBBBBBBB',
        'BBBB.BBBB.BBBB',
        'BB...BBBB...BB'
    )
    'PulseB' = @(
        '....BBBBBB....',
        '..BBHHBBBBBB..',
        '.BHBBBBBBBBBB.',
        '.BHBBBBBBBBBB.',
        'BBBBWWBBWWBBBB',
        'BBBBWWBBWWBBBB',
        'BBBBBBBBBBBBBB',
        'BBBBBBBBBBBBBB',
        'BBBWWBBBBWWBBB',
        'BBWBBWWWWBBWBB',
        'BBBBBBBBBBBBBB',
        'BBBBBBBBBBBBBB',
        '.BBBB.BB.BBBB.',
        '..BB..BB..BB..'
    )
    'SleepA' = @(
        '....BBBBBB....',
        '..BBHHBBBBBB..',
        '.BHBBBBBBBBBB.',
        '.BHBBBBBBBBBB.',
        'BBBBBBBBBBBBBB',
        'BBWWWWBBWWWWBB',
        'BBBBBBBBBBBBBB',
        'BBBBBBBBBBBBBB',
        'BBBBBBWWBBBBBB',
        'BBBBBBWWBBBBBB',
        'BBBBBBBBBBBBBB',
        'BBBBBBBBBBBBBB',
        'BBBB.BBBB.BBBB',
        'BB...BBBB...BB'
    )
}

# --- Input Parsing & Formatting Helpers ---------------------------------------
function Parse-IntervalInput {
    param([string]$Text)
    if ($null -eq $Text) { return $null }
    $t = $Text.Trim().ToLowerInvariant() -replace '\s+', ''
    if ($t -eq '') { return $null }

    $total = 0
    if ($t -match '^\d+$') {
        $total = [int]$t
    }
    elseif ($t -match '^(?:(\d+)h)?(?:(\d+)m)?(?:(\d+)s)?$') {
        $hStr = $Matches[1]
        $mStr = $Matches[2]
        $sStr = $Matches[3]
        if ([string]::IsNullOrEmpty($hStr) -and [string]::IsNullOrEmpty($mStr) -and [string]::IsNullOrEmpty($sStr)) {
            return $null
        }
        if (-not [string]::IsNullOrEmpty($hStr)) { $total += ([int]$hStr) * 3600 }
        if (-not [string]::IsNullOrEmpty($mStr)) { $total += ([int]$mStr) * 60 }
        if (-not [string]::IsNullOrEmpty($sStr)) { $total += [int]$sStr }
    }
    else {
        return $null
    }

    if ($total -lt 5 -or $total -gt 3600) {
        return $null
    }
    return $total
}

function Parse-AutoStopInput {
    param([string]$Text)
    if ($null -eq $Text) { return $null }
    $t = $Text.Trim().ToLowerInvariant() -replace '\s+', ''
    if ($t -eq '' -or $t -eq '0') { return $null }

    # Clock time HH:mm
    if ($t -match '^(\d{1,2}):(\d{2})$') {
        $hh = [int]$Matches[1]
        $mm = [int]$Matches[2]
        if ($hh -lt 0 -or $hh -gt 23 -or $mm -lt 0 -or $mm -gt 59) {
            return 'INVALID'
        }
        $target = [datetime]::Today.AddHours($hh).AddMinutes($mm)
        if ($target -le (Get-Date)) {
            $target = $target.AddDays(1)
        }
        return $target
    }

    # Decimal hours e.g. 1.5h or 2h
    $tDot = $t -replace ',', '.'
    if ($tDot -match '^(\d+(?:\.\d+)?)h$') {
        $hours = 0.0
        if ([double]::TryParse($Matches[1], [System.Globalization.NumberStyles]::Float, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$hours)) {
            if ($hours -gt 0 -and $hours -le 72) {
                return (Get-Date).AddHours($hours)
            }
        }
        return 'INVALID'
    }

    # Duration h / m e.g. 2h30m, 90m, 45m
    if ($t -match '^(?:(\d+)h)?(?:(\d+)m)?$') {
        $hStr = $Matches[1]
        $mStr = $Matches[2]
        if ([string]::IsNullOrEmpty($hStr) -and [string]::IsNullOrEmpty($mStr)) {
            return 'INVALID'
        }
        $mins = 0
        if (-not [string]::IsNullOrEmpty($hStr)) { $mins += ([int]$hStr) * 60 }
        if (-not [string]::IsNullOrEmpty($mStr)) { $mins += [int]$mStr }
        if ($mins -le 0 -or $mins -gt 4320) {
            return 'INVALID'
        }
        return (Get-Date).AddMinutes($mins)
    }

    return 'INVALID'
}

function Format-MmSs {
    param([double]$Seconds)
    $s = [int][Math]::Max(0, [Math]::Ceiling($Seconds))
    $hh = [int][Math]::Floor($s / 3600)
    $mm = [int][Math]::Floor(($s % 3600) / 60)
    $ss = $s % 60
    if ($hh -gt 0) {
        return ('{0:D2}:{1:D2}:{2:D2}' -f $hh, $mm, $ss)
    }
    return ('{0:D2}:{1:D2}' -f $mm, $ss)
}

function Format-Uptime {
    param([TimeSpan]$Span)
    $totalHours = [int][Math]::Floor($Span.TotalHours)
    return ('{0:D2}:{1:D2}:{2:D2}' -f $totalHours, $Span.Minutes, $Span.Seconds)
}

function Fit-Text {
    param([string]$Text, [int]$Width)
    if ($Text.Length -gt $Width) {
        return $Text.Substring(0, $Width)
    }
    return $Text.PadRight($Width)
}

$script:Rng = New-Object System.Random

function Get-WindowsTimeoutInfo {
    $onAc = $true
    [uint32]$dispSec = 0
    [uint32]$sleepSec = 0
    $ssSec = 0
    $gpoSec = 0

    if ($script:NativeOk) {
        try {
            [void][GhostNative]::GetPowerTimeoutInfo([ref]$onAc, [ref]$dispSec, [ref]$sleepSec)
        }
        catch { }
    }

    try {
        $desk = Get-ItemProperty -Path 'HKCU:\Control Panel\Desktop' -Name ScreenSaveActive, ScreenSaveTimeOut -ErrorAction SilentlyContinue
        if ($null -ne $desk -and "$($desk.ScreenSaveActive)" -eq '1') {
            $parsedSs = 0
            if ([int]::TryParse("$($desk.ScreenSaveTimeOut)", [ref]$parsedSs) -and $parsedSs -gt 0) {
                $ssSec = $parsedSs
            }
        }
    }
    catch { }

    try {
        $pol = Get-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System' -Name InactivityTimeoutSecs -ErrorAction SilentlyContinue
        if ($null -ne $pol -and $null -ne $pol.InactivityTimeoutSecs) {
            $parsedGpo = 0
            if ([int]::TryParse("$($pol.InactivityTimeoutSecs)", [ref]$parsedGpo) -and $parsedGpo -gt 0) {
                $gpoSec = $parsedGpo
            }
        }
    }
    catch { }

    $lockCandidates = @($ssSec, $gpoSec) | Where-Object { $_ -gt 0 }
    $lockSec = if ($lockCandidates.Count -gt 0) { [int](($lockCandidates | Measure-Object -Minimum).Minimum) } else { 0 }

    $allCandidates = @([int]$dispSec, [int]$sleepSec, $ssSec, $gpoSec) | Where-Object { $_ -gt 0 }
    $minTimeoutSec = if ($allCandidates.Count -gt 0) { [int](($allCandidates | Measure-Object -Minimum).Minimum) } else { 0 }
    $safeMaxSec = if ($minTimeoutSec -gt 0) { [Math]::Max(10, $minTimeoutSec - 20) } else { 0 }

    return @{
        OnAC          = $onAc
        DisplaySec    = [int]$dispSec
        SleepSec      = [int]$sleepSec
        LockSec       = [int]$lockSec
        MinTimeoutSec = [int]$minTimeoutSec
        SafeMaxSec    = [int]$safeMaxSec
    }
}

function Get-AutoPcInterval {
    param([int]$MinTimeoutSec)
    if ($MinTimeoutSec -le 0) {
        return 120
    }
    $val = [int][Math]::Round($MinTimeoutSec * 0.55)
    if ($val -lt 30) { $val = 30 }
    if ($val -gt 240) { $val = 240 }
    $cap = [Math]::Max(15, $MinTimeoutSec - 20)
    if ($val -gt $cap) { $val = $cap }
    return $val
}

function Get-NextTargetSeconds {
    param(
        [int]$BaseSec,
        [bool]$HumanMode,
        [int]$SafeMaxSec = 0,
        [int]$PrevTarget = 0
    )
    if (-not $HumanMode) {
        return $BaseSec
    }

    $center = $BaseSec
    if ($SafeMaxSec -gt 0 -and $center -gt $SafeMaxSec) {
        $center = [Math]::Max(10, [int][Math]::Round($SafeMaxSec * 0.85))
    }
    $delta = [Math]::Max(5, [int][Math]::Round($center * 0.25))

    $cand = $center
    for ($attempt = 0; $attempt -lt 4; $attempt++) {
        $u = ($script:Rng.NextDouble() + $script:Rng.NextDouble()) - 1.0
        $cand = [int][Math]::Round($center + ($u * $delta))
        if ($cand -lt 5) { $cand = 5 }
        if ($cand -gt 3600) { $cand = 3600 }
        if ($SafeMaxSec -gt 0 -and $cand -gt $SafeMaxSec) { $cand = $SafeMaxSec }
        if ($PrevTarget -le 0 -or [Math]::Abs($cand - $PrevTarget) -gt 4 -or $delta -lt 6) {
            return $cand
        }
    }
    return $cand
}

function Format-HotkeyLine {
    param([string]$PlainText)
    $padded = Fit-Text $PlainText 60
    if (-not $script:vtEnabled) {
        return $padded
    }
    $sbLine = New-Object System.Text.StringBuilder 256
    $parts = [regex]::Split($padded, '(\[[^\]]+\])')
    foreach ($part in $parts) {
        if ($part -eq '') { continue }
        if ($part.StartsWith('[') -and $part.EndsWith(']')) {
            [void]$sbLine.Append("${script:C_KEY}${part}")
        }
        else {
            [void]$sbLine.Append("${script:C_DIM}${part}")
        }
    }
    [void]$sbLine.Append($script:C_RESET)
    return $sbLine.ToString()
}

# --- Console Window Sizing (66x28) --------------------------------------------
$script:TARGET_COLS = 66
$script:TARGET_ROWS = 28

function Set-ConsoleWindowSize {
    param(
        [int]$Cols = $script:TARGET_COLS,
        [int]$Rows = $script:TARGET_ROWS
    )
    try {
        if ([Console]::IsOutputRedirected) { return }
        $maxW = [Console]::LargestWindowWidth
        $maxH = [Console]::LargestWindowHeight
        if ($maxW -le 0 -or $maxH -le 0) { return }
        $targetW = [Math]::Min($Cols, $maxW)
        $targetH = [Math]::Min($Rows, $maxH)

        $bufW = [Math]::Max([Console]::BufferWidth, $targetW)
        $bufH = [Math]::Max([Console]::BufferHeight, $targetH)
        if ($bufW -ne [Console]::BufferWidth -or $bufH -ne [Console]::BufferHeight) {
            [Console]::SetBufferSize($bufW, $bufH)
        }
        [Console]::SetWindowPosition(0, 0)
        [Console]::SetWindowSize($targetW, $targetH)
        [Console]::SetBufferSize($targetW, $targetH)
    }
    catch { }
}

function Ensure-WindowSize {
    param(
        [bool]$AlreadySized = $false,
        [string[]]$ForwardTokens = @()
    )
    try {
        if ($AlreadySized) { return $false }
        if ([Console]::IsOutputRedirected -or [Console]::IsInputRedirected) { return $false }

        $curW = [Console]::WindowWidth
        $curH = [Console]::WindowHeight
        if ($curW -ge 62 -and $curW -le 72 -and $curH -ge 26 -and $curH -le 30) {
            return $false
        }

        $useWt = -not [string]::IsNullOrEmpty($env:WT_SESSION)
        if (-not $useWt) {
            Set-ConsoleWindowSize -Cols $script:TARGET_COLS -Rows $script:TARGET_ROWS
            $newW = [Console]::WindowWidth
            $newH = [Console]::WindowHeight
            if ($newW -ge 62 -and $newW -le 72 -and $newH -ge 26 -and $newH -le 30) {
                return $false
            }
            $useWt = $true
        }

        if ($useWt) {
            $wtCmd = Get-Command wt.exe -ErrorAction SilentlyContinue
            if ($null -ne $wtCmd -and -not [string]::IsNullOrEmpty($env:KEEPALIVE_SELF)) {
                $safeSelf = $env:KEEPALIVE_SELF -replace ';', '\;'
                $extra = if ($ForwardTokens.Count -gt 0) { ' ' + ($ForwardTokens -join ' ') } else { '' }
                $wtArgLine = "-w new --size $($script:TARGET_COLS),$($script:TARGET_ROWS) new-tab -- cmd.exe /c `"$safeSelf`" --sized$extra"
                Start-Process -FilePath $wtCmd.Source -ArgumentList $wtArgLine | Out-Null
                return $true
            }
        }
    }
    catch { }
    return $false
}

function Get-PixelRgb {
    param(
        [char]$Pixel,
        [int[]]$BodyRgb,
        [int[]]$HighlightRgb
    )
    switch ($Pixel) {
        'B' { return $BodyRgb }
        'H' { return $HighlightRgb }
        'W' { return $script:RGB_WHITE }
        'P' { return $script:RGB_PUPIL }
        default { return $null }
    }
}

# --- Playfield / Frame Renderer (62 cols wide x 25 rows tall) -----------------
$script:PLAYFIELD_W = 58
$script:PLAYFIELD_H = 11
$script:BAR_WIDTH   = 24
$script:BORDER_TOP  = '╔' + ('═' * 60) + '╗'
$script:BORDER_MID  = '╠' + ('═' * 60) + '╣'
$script:BORDER_BOT  = '╚' + ('═' * 60) + '╝'

# Twinkling stars: (row, col, phase)
$script:Stars = @(
    @(0,  3, 0), @(0, 14, 3), @(0, 27, 6), @(0, 41, 2), @(0, 53, 5),
    @(1,  9, 4), @(1, 22, 1), @(1, 35, 7), @(1, 48, 3),
    @(2,  2, 2), @(2, 18, 6), @(2, 31, 0), @(2, 55, 4),
    @(3,  7, 5), @(3, 25, 2), @(3, 44, 7), @(3, 52, 1),
    @(4,  4, 3), @(4, 16, 7), @(4, 37, 4), @(4, 49, 0),
    @(5, 11, 1), @(5, 29, 5), @(5, 46, 2),
    @(6,  2, 6), @(6, 20, 3), @(6, 39, 7), @(6, 54, 1),
    @(7,  6, 0), @(7, 33, 4), @(7, 50, 6)
)

function Build-GhostFrame {
    param(
        [int]$TargetSec,
        [int]$BaseIntervalSec,
        [double]$RemainingSec,
        [double]$OsIdleSec,
        [TimeSpan]$Uptime,
        [int]$PulseCount,
        [string]$StartTimeStr,
        [string]$LastSentStr,
        [bool]$IsPaused,
        [bool]$SmartMode,
        [bool]$HumanMode,
        [bool]$AutoPcMode,
        [hashtable]$PcInfo,
        [string]$ActiveKey,
        [int]$ThemeIndex,
        [int]$ArcadeColorIndex,
        [object]$AutoStopAt,
        [int]$PulseAnimLeft,
        [int]$FrameTick,
        [int]$GhostX,
        [int]$GhostY,
        [int]$DirX,
        [int]$BlinkLeft
    )

    $EOL = if ($script:vtEnabled) { "${script:C_RESET}${script:ESC}[K`n" } else { "`n" }
    $EOF = if ($script:vtEnabled) { "${script:C_RESET}${script:ESC}[K${script:ESC}[J" } else { '' }
    $MZ  = $script:C_MAZE
    $RS  = $script:C_RESET

    $sb = New-Object System.Text.StringBuilder 8192
    if ($script:vtEnabled) {
        [void]$sb.Append("${script:ESC}[H")
    }

    # Resolve current theme and sprite colors
    $theme = $script:Themes[$ThemeIndex]
    $themeName = $theme.Name
    if ($theme.AutoCycle) {
        $subTheme = $script:Themes[$ArcadeColorIndex % 4]
        $bodyRgb = $subTheme.Body
        $hiRgb   = $subTheme.Highlight
    }
    else {
        $bodyRgb = $theme.Body
        $hiRgb   = $theme.Highlight
    }
    $badgeAnsi = New-FgAnsi $bodyRgb

    $skirtSuffix = if (($FrameTick % 6) -lt 3) { 'A' } else { 'B' }
    if ($PulseAnimLeft -gt 0) {
        $spriteKey = "Pulse$skirtSuffix"
        if (($PulseAnimLeft % 2) -eq 0) {
            $bodyRgb = $script:RGB_PULSE1
            $hiRgb   = $script:RGB_PULSE1H
        }
        else {
            $bodyRgb = $script:RGB_PULSE2
            $hiRgb   = $script:RGB_PULSE2H
        }
    }
    elseif ($IsPaused) {
        $spriteKey = 'SleepA'
        $bodyRgb = $script:RGB_SLEEP
        $hiRgb   = $script:RGB_SLEEPH
    }
    elseif ($BlinkLeft -gt 0) {
        $spriteKey = "Blink$skirtSuffix"
    }
    elseif ($DirX -lt 0) {
        $spriteKey = "Left$skirtSuffix"
    }
    else {
        $spriteKey = "Right$skirtSuffix"
    }
    $sprite = $script:Sprites[$spriteKey]

    # Row 0: Top Border
    [void]$sb.Append("${MZ}$($script:BORDER_TOP)${EOL}")

    # Row 1: Header (58 inner chars + 1 space each side = 60 inside box)
    $tPart  = 'PAC-GHOST KEEPALIVE'
    $gBadge = "[$themeName]".PadRight(8)
    $kBadge = "[$ActiveKey]"
    if ($PulseAnimLeft -gt 0) {
        $stPlain = '[* PULSO ]'
        $stColor = $script:C_GREEN
    }
    elseif ($IsPaused) {
        $stPlain = '[= PAUSA ]'
        $stColor = $script:C_SLATE
    }
    else {
        $stPlain = '[● ACTIVO]'
        $stColor = $script:C_GREEN
    }
    # Layout inside ║...║ = 60 chars:
    # "   " (3) + title (19) + "  " (2) + theme (8) + "  " (2) + key (5) + "         " (9) + status (10) + "  " (2) = 60
    $hdrMid = '  '
    $hdrSp2 = '  '
    $hdrSp3 = '         '
    [void]$sb.Append("${MZ}║${RS}   ${script:C_TITLE}${tPart}${RS}${hdrMid}${badgeAnsi}${gBadge}${RS}${hdrSp2}${script:C_KEY}${kBadge}${RS}${hdrSp3}${stColor}${stPlain}${RS}  ${MZ}║${EOL}")

    # Row 2: Divider
    [void]$sb.Append("${MZ}$($script:BORDER_MID)${EOL}")

    # --- Build 11x58 Playfield Buffers ---
    $pfChars = New-Object 'char[,]' $script:PLAYFIELD_H, $script:PLAYFIELD_W
    $pfFg    = New-Object 'object[,]' $script:PLAYFIELD_H, $script:PLAYFIELD_W
    $pfBg    = New-Object 'object[,]' $script:PLAYFIELD_H, $script:PLAYFIELD_W

    for ($r = 0; $r -lt $script:PLAYFIELD_H; $r++) {
        for ($c = 0; $c -lt $script:PLAYFIELD_W; $c++) {
            $pfChars[$r, $c] = ' '
        }
    }

    # 1) Twinkling stars (rows 0..7)
    foreach ($star in $script:Stars) {
        $sr = $star[0]; $sc = $star[1]; $ph = $star[2]
        $phaseVal = ($FrameTick + $ph * 3) % 24
        if ($phaseVal -lt 8) {
            $pfChars[$sr, $sc] = '.'
            $pfFg[$sr, $sc] = $script:C_STAR_DIM
        }
        elseif ($phaseVal -lt 14) {
            $pfChars[$sr, $sc] = '+'
            $pfFg[$sr, $sc] = $script:C_STAR_BR
        }
        elseif ($phaseVal -lt 17) {
            $pfChars[$sr, $sc] = '*'
            $pfFg[$sr, $sc] = $script:C_TITLE
        }
    }

    # 2) Trail sparkles behind the ghost when flying
    if (-not $IsPaused) {
        $trailDir = if ($DirX -ge 0) { -1 } else { 1 }
        $trailStart = if ($trailDir -lt 0) { $GhostX - 1 } else { $GhostX + 14 }
        for ($t = 0; $t -lt 3; $t++) {
            $tc = $trailStart + ($t * $trailDir * 2)
            $tr = $GhostY + 2 + (($FrameTick + $t) % 3)
            if ($tc -ge 0 -and $tc -lt $script:PLAYFIELD_W -and $tr -ge 0 -and $tr -le 8) {
                $tChar = if ($t -eq 0) { '░' } else { '·' }
                $pfChars[$tr, $tc] = $tChar
                $pfFg[$tr, $tc] = $badgeAnsi
            }
        }
    }

    # 3) Ghost 14x14 sprite mapped to 7 half-block rows (GhostY .. GhostY+6)
    $fgCache = @{}
    for ($sr = 0; $sr -lt 7; $sr++) {
        $dstR = $GhostY + $sr
        if ($dstR -lt 0 -or $dstR -ge $script:PLAYFIELD_H) { continue }
        $topRow = $sprite[$sr * 2]
        $botRow = $sprite[$sr * 2 + 1]
        for ($sc = 0; $sc -lt 14; $sc++) {
            $dstC = $GhostX + $sc
            if ($dstC -lt 0 -or $dstC -ge $script:PLAYFIELD_W) { continue }
            $topPx = Get-PixelRgb -Pixel $topRow[$sc] -BodyRgb $bodyRgb -HighlightRgb $hiRgb
            $botPx = Get-PixelRgb -Pixel $botRow[$sc] -BodyRgb $bodyRgb -HighlightRgb $hiRgb

            if ($null -eq $topPx -and $null -eq $botPx) {
                continue
            }
            elseif ($null -ne $topPx -and $null -eq $botPx) {
                $pfChars[$dstR, $dstC] = '▀'
                $key = "f:$($topPx[0]),$($topPx[1]),$($topPx[2])"
                if (-not $fgCache.ContainsKey($key)) { $fgCache[$key] = New-FgAnsi $topPx }
                $pfFg[$dstR, $dstC] = $fgCache[$key]
                $pfBg[$dstR, $dstC] = $null
            }
            elseif ($null -eq $topPx -and $null -ne $botPx) {
                $pfChars[$dstR, $dstC] = '▄'
                $key = "f:$($botPx[0]),$($botPx[1]),$($botPx[2])"
                if (-not $fgCache.ContainsKey($key)) { $fgCache[$key] = New-FgAnsi $botPx }
                $pfFg[$dstR, $dstC] = $fgCache[$key]
                $pfBg[$dstR, $dstC] = $null
            }
            else {
                $same = ($topPx[0] -eq $botPx[0]) -and ($topPx[1] -eq $botPx[1]) -and ($topPx[2] -eq $botPx[2])
                if ($same) {
                    $pfChars[$dstR, $dstC] = '█'
                    $key = "f:$($topPx[0]),$($topPx[1]),$($topPx[2])"
                    if (-not $fgCache.ContainsKey($key)) { $fgCache[$key] = New-FgAnsi $topPx }
                    $pfFg[$dstR, $dstC] = $fgCache[$key]
                    $pfBg[$dstR, $dstC] = $null
                }
                else {
                    $pfChars[$dstR, $dstC] = '▀'
                    $key = "fb:$($topPx[0]),$($topPx[1]),$($topPx[2])|$($botPx[0]),$($botPx[1]),$($botPx[2])"
                    if (-not $fgCache.ContainsKey($key)) { $fgCache[$key] = New-FgBgAnsi $topPx $botPx }
                    $pfFg[$dstR, $dstC] = $fgCache[$key]
                    $pfBg[$dstR, $dstC] = 'PAIR'
                }
            }
        }
    }

    # 4) Pulse shockwaves & retro score popup
    if ($PulseAnimLeft -gt 0) {
        $spread = [int][Math]::Floor((12 - $PulseAnimLeft) / 2)
        $waveColor = if (($PulseAnimLeft % 2) -eq 0) { $script:C_GREEN } else { $script:C_WAVE }
        $leftStr  = if ($spread -lt 3) { '((' } else { '(' }
        $rightStr = if ($spread -lt 3) { '))' } else { ')' }
        $wRows = @(($GhostY + 2), ($GhostY + 3), ($GhostY + 4))
        foreach ($wr in $wRows) {
            if ($wr -lt 0 -or $wr -ge 9) { continue }
            $lx = $GhostX - 2 - $spread
            for ($i = 0; $i -lt $leftStr.Length; $i++) {
                $cc = $lx + $i
                if ($cc -ge 0 -and $cc -lt $script:PLAYFIELD_W) {
                    $pfChars[$wr, $cc] = $leftStr[$i]
                    $pfFg[$wr, $cc] = $waveColor
                    $pfBg[$wr, $cc] = $null
                }
            }
            $rx = $GhostX + 15 + $spread
            for ($i = 0; $i -lt $rightStr.Length; $i++) {
                $cc = $rx + $i
                if ($cc -ge 0 -and $cc -lt $script:PLAYFIELD_W) {
                    $pfChars[$wr, $cc] = $rightStr[$i]
                    $pfFg[$wr, $cc] = $waveColor
                    $pfBg[$wr, $cc] = $null
                }
            }
        }

        $popup = "+100 $ActiveKey!"
        $popR = if ($PulseAnimLeft -gt 6) { 1 } else { 0 }
        $popC = [Math]::Max(1, [Math]::Min($script:PLAYFIELD_W - $popup.Length - 1, $GhostX + 2))
        for ($i = 0; $i -lt $popup.Length; $i++) {
            $pfChars[$popR, ($popC + $i)] = $popup[$i]
            $pfFg[$popR, ($popC + $i)] = $script:C_TITLE
            $pfBg[$popR, ($popC + $i)] = $null
        }
    }

    # 5) Sleep z/Z/z bubbles when paused
    if ($IsPaused) {
        $zStep = [int][Math]::Floor($FrameTick / 3) % 4
        $zCoords = @(
            @(($GhostY + 1), ($GhostX + 15), 'z'),
            @(($GhostY),     ($GhostX + 17), 'Z'),
            @([Math]::Max(0, $GhostY - 1), ($GhostX + 19), 'z')
        )
        for ($zi = 0; $zi -lt $zCoords.Count; $zi++) {
            $visible = (($zi + 1) -le (($zStep % 3) + 1)) -or ($zStep -eq 3)
            if ($visible) {
                $zr = $zCoords[$zi][0]; $zc = $zCoords[$zi][1]; $ch = [char]$zCoords[$zi][2]
                if ($zr -ge 0 -and $zr -lt 9 -and $zc -ge 0 -and $zc -lt $script:PLAYFIELD_W) {
                    $pfChars[$zr, $zc] = $ch
                    $pfFg[$zr, $zc] = $script:C_SLATE
                    $pfBg[$zr, $zc] = $null
                }
            }
        }
    }

    # 6) Row 9: Pac-Man dots & blinking Power Pellets
    $pelletOn = (($FrameTick % 8) -lt 5)
    for ($c = 2; $c -lt ($script:PLAYFIELD_W - 2); $c += 4) {
        if ($c -eq 2 -or $c -eq 54) {
            if ($pelletOn) {
                $pfChars[9, $c] = '●'
                $pfFg[9, $c] = $script:C_PELLET
            }
        }
        else {
            $pfChars[9, $c] = '·'
            $pfFg[9, $c] = $script:C_PELLET
        }
    }

    # 7) Row 10: Dynamic ground shadow tracking GhostX & height (GhostY)
    $shadowStr = if ($GhostY -ge 2) { '░░▒▒▒▒▒▒░░' } else { '░░▒▒░░' }
    $shadowOffset = if ($GhostY -ge 2) { 2 } else { 4 }
    $shX = $GhostX + $shadowOffset
    for ($i = 0; $i -lt $shadowStr.Length; $i++) {
        $cc = $shX + $i
        if ($cc -ge 0 -and $cc -lt $script:PLAYFIELD_W) {
            $pfChars[10, $cc] = $shadowStr[$i]
            $pfFg[10, $cc] = $script:C_SHADOW
        }
    }

    # Flush 11 playfield rows into StringBuilder (with ANSI run coalescing)
    for ($r = 0; $r -lt $script:PLAYFIELD_H; $r++) {
        [void]$sb.Append("${MZ}║${RS} ")
        $lastCode = ''
        $lastHadBg = $false
        for ($c = 0; $c -lt $script:PLAYFIELD_W; $c++) {
            $ch = $pfChars[$r, $c]
            $code = $pfFg[$r, $c]
            $hasBg = ($pfBg[$r, $c] -eq 'PAIR')
            if ($script:vtEnabled) {
                if ($ch -eq ' ' -and -not $hasBg) {
                    if ($lastHadBg -or $lastCode -ne '') {
                        [void]$sb.Append($RS)
                        $lastCode = ''
                        $lastHadBg = $false
                    }
                    [void]$sb.Append(' ')
                }
                else {
                    if ($code -ne $lastCode -or ($lastHadBg -and -not $hasBg)) {
                        if ($lastHadBg -and -not $hasBg) {
                            [void]$sb.Append($RS)
                        }
                        if ($null -ne $code) {
                            [void]$sb.Append($code)
                        }
                        $lastCode = $code
                        $lastHadBg = $hasBg
                    }
                    [void]$sb.Append($ch)
                }
            }
            else {
                [void]$sb.Append($ch)
            }
        }
        if ($script:vtEnabled -and ($lastCode -ne '' -or $lastHadBg)) {
            [void]$sb.Append($RS)
        }
        [void]$sb.Append(" ${MZ}║${EOL}")
    }

    # Row 14: Divider
    [void]$sb.Append("${MZ}$($script:BORDER_MID)${EOL}")

    # Row 15: Progress Bar (tracks this cycle's TargetSec)
    $elapsedInCycle = [Math]::Max(0, [Math]::Min($TargetSec, $TargetSec - $RemainingSec))
    $ratio = if ($TargetSec -gt 0) { $elapsedInCycle / $TargetSec } else { 0 }
    $filled = [int][Math]::Round($ratio * $script:BAR_WIDTH)
    if ($filled -lt 0) { $filled = 0 }
    if ($filled -gt $script:BAR_WIDTH) { $filled = $script:BAR_WIDTH }
    $empty = $script:BAR_WIDTH - $filled
    $barFilledStr = '█' * $filled
    $barEmptyStr  = '░' * $empty
    $barColor = if ($PulseAnimLeft -gt 0) { $script:C_GREEN } elseif ($IsPaused) { $script:C_SLATE } elseif ($ratio -ge 0.8) { $script:C_YELLOW } else { $script:C_CYAN }
    $timeRatio = ("{0} / {1}" -f (Format-MmSs $elapsedInCycle), (Format-MmSs $TargetSec)).PadLeft(19)
    # Inner width = 60: "  Progreso  [" (13) + bar (24) + "] " (2) + timeRatio (19) + "  " (2) = 60
    [void]$sb.Append("${MZ}║${RS}  ${script:C_TEXT}Progreso${RS}  ${script:C_DIM}[${RS}${barColor}${barFilledStr}${RS}${script:C_DIM}${barEmptyStr}]${RS} ${script:C_TITLE}${timeRatio}${RS}  ${MZ}║${EOL}")

    # Row 16: Divider
    [void]$sb.Append("${MZ}$($script:BORDER_MID)${EOL}")

    # Rows 17..21: 2-Column Stats Table (each side exact 29 chars + '│' + 30 chars = 60!)
    $upStr = Format-Uptime $Uptime
    if (-not $script:NativeOk -or -not $SmartMode) {
        $modeStr = if ($HumanMode) { 'Siempre + Humano' } else { 'Siempre (Fijo)' }
        $modeCol = $script:C_ORANGE
    }
    else {
        $modeStr = if ($HumanMode) { 'Smart + Humano' } else { 'Smart (Fijo)' }
        $modeCol = $script:C_GREEN
    }

    if ($AutoPcMode) {
        $baseStr = "~$(Format-MmSs $BaseIntervalSec) (Auto-PC)"
        $baseCol = $script:C_CYAN
    }
    elseif ($HumanMode) {
        $humTag = if ($BaseIntervalSec -ge 3600) { '(Hum)' } else { '(Humano)' }
        $baseStr = "~$(Format-MmSs $BaseIntervalSec) $humTag"
        $baseCol = $script:C_CYAN
    }
    else {
        $baseStr = "$(Format-MmSs $BaseIntervalSec) (Fijo)"
        $baseCol = $script:C_TEXT
    }

    if ($null -eq $PcInfo) {
        $pcStr = 'N/A'
        $pcCol = $script:C_DIM
    }
    else {
        $pwrTag = if ($PcInfo.OnAC) { 'AC' } else { 'Bat' }
        if ($PcInfo.MinTimeoutSec -gt 0) {
            $pcStr = "$(Format-MmSs $PcInfo.MinTimeoutSec) ($pwrTag)"
            $pcCol = $script:C_YELLOW
        }
        else {
            $pcStr = "Sin limite ($pwrTag)"
            $pcCol = $script:C_DIM
        }
    }

    $idleStr = if ($script:NativeOk) { Format-MmSs $OsIdleSec } else { 'N/A' }
    $nextStr = if ($IsPaused) { 'PAUSADO' } else { Format-MmSs $RemainingSec }
    $nextCol = if ($IsPaused) { $script:C_SLATE } else { $script:C_YELLOW }

    if ($null -eq $AutoStopAt) {
        $autoStr = 'Sin limite'
        $autoCol = $script:C_DIM
    }
    else {
        $leftOff = ($AutoStopAt - (Get-Date)).TotalSeconds
        $autoStr = ('{0} ({1})' -f $AutoStopAt.ToString('HH:mm'), (Format-MmSs $leftOff))
        $autoCol = $script:C_ORANGE
    }

    # Left half:  "  Label   : " (12) + Value (16) + " " (1) = 29
    # Separator:  "│" (1)
    # Right half: "  Label   : " (12) + Value (16) + "  " (2) = 30
    # Total inside box = 29 + 1 + 30 = 60 (62 including outer ║ borders)
    $r1L = Fit-Text $StartTimeStr 16
    $r1R = Fit-Text $upStr 16
    [void]$sb.Append("${MZ}║${RS}  ${script:C_DIM}Inicio  :${RS} ${script:C_CYAN}${r1L}${RS} ${MZ}│${RS}  ${script:C_DIM}Activo  :${RS} ${script:C_TEXT}${r1R}${RS}  ${MZ}║${EOL}")

    $r2L = Fit-Text ("$PulseCount") 16
    $r2R = Fit-Text $LastSentStr 16
    [void]$sb.Append("${MZ}║${RS}  ${script:C_DIM}Pulsos  :${RS} ${script:C_GREEN}${r2L}${RS} ${MZ}│${RS}  ${script:C_DIM}Ultimo  :${RS} ${script:C_TEXT}${r2R}${RS}  ${MZ}║${EOL}")

    $r3L = Fit-Text $modeStr 16
    $r3R = Fit-Text $baseStr 16
    [void]$sb.Append("${MZ}║${RS}  ${script:C_DIM}Modo    :${RS} ${modeCol}${r3L}${RS} ${MZ}│${RS}  ${script:C_DIM}Base    :${RS} ${baseCol}${r3R}${RS}  ${MZ}║${EOL}")

    $r4L = Fit-Text $pcStr 16
    $r4R = Fit-Text $idleStr 16
    [void]$sb.Append("${MZ}║${RS}  ${script:C_DIM}PC Limit:${RS} ${pcCol}${r4L}${RS} ${MZ}│${RS}  ${script:C_DIM}Inactivo:${RS} ${script:C_CYAN}${r4R}${RS}  ${MZ}║${EOL}")

    $r5L = Fit-Text $autoStr 16
    $r5R = Fit-Text $nextStr 16
    [void]$sb.Append("${MZ}║${RS}  ${script:C_DIM}Auto-Off:${RS} ${autoCol}${r5L}${RS} ${MZ}│${RS}  ${script:C_DIM}Proximo :${RS} ${nextCol}${r5R}${RS}  ${MZ}║${EOL}")

    # Row 22: Divider
    [void]$sb.Append("${MZ}$($script:BORDER_MID)${EOL}")

    # Rows 23..24: Compact Hotkey Bar (60 inner chars each)
    $hk1 = Format-HotkeyLine '  [+/-] Tiempo  [P] Pausa  [F] Pulso  [S] Smart  [H] Humano'
    $hk2 = Format-HotkeyLine '  [A] Auto-PC  [C] Color  [K] Tecla  [T] Auto-Off  [Q] Salir'
    [void]$sb.Append("${MZ}║${RS}${hk1}${MZ}║${EOL}")
    [void]$sb.Append("${MZ}║${RS}${hk2}${MZ}║${EOL}")

    # Row 25: Bottom Border (no trailing newline to avoid scrolling at height 26)
    [void]$sb.Append("${MZ}$($script:BORDER_BOT)${EOF}")

    return $sb.ToString()
}

function Show-Help {
    Write-Host ''
    Write-Host 'PAC-GHOST KEEPALIVE - Retro Arcade Edition' -ForegroundColor Cyan
    Write-Host 'Mantiene activo el equipo y aplicaciones (Teams/Slack) enviando F16/F15.' -ForegroundColor Gray
    Write-Host ''
    Write-Host 'USO:' -ForegroundColor Yellow
    Write-Host '  keepalive2.cmd                      Menu con inicio auto en 5s (2m + Humano)'
    Write-Host '  keepalive2.cmd auto [off]           Modo Auto-PC (adaptado al limite de Windows)'
    Write-Host '  keepalive2.cmd <intervalo>          Inicia directo (ej. 45, 45s, 2m, 1m30s)'
    Write-Host '  keepalive2.cmd <intervalo> <off>    Con auto-apagado (ej. 60 18:00 o 2m 2h)'
    Write-Host '  keepalive2.cmd --inline [args]      Ejecuta en la ventana actual sin redimensionar'
    Write-Host '  keepalive2.cmd --help | -h | /?     Muestra esta ayuda'
    Write-Host ''
    Write-Host 'RANGOS:' -ForegroundColor Yellow
    Write-Host '  Intervalo   : 5s a 3600s (1h). Default: 2m (120s) con jitter Humano (+/-25%)'
    Write-Host '  Auto-Off    : 2h, 1.5h, 90m, 2h30m, HH:mm (ej. 18:00) o 0 (sin limite)'
    Write-Host '  Ventana     : Ajuste automatico a 66x28 (Windows Terminal / CMD clasico)'
    Write-Host ''
    Write-Host 'ATAJOS EN VIVO:' -ForegroundColor Yellow
    Write-Host '  + / - / Flechas Arriba/Abajo   Ajustar intervalo base en +/-10s'
    Write-Host '  P / Espacio                    Pausar / Reanudar (libera anti-suspension)'
    Write-Host '  F                              Disparar pulso manual ahora'
    Write-Host '  S                              Alternar modo Smart (deteccion de inactividad)'
    Write-Host '  H                              Alternar modo Humano/casual (+/-25%) vs Fijo'
    Write-Host '  A                              Alternar modo Auto-PC (tiempo de Windows)'
    Write-Host '  C                              Cambiar fantasma (INKY/BLINKY/PINKY/CLYDE/ARCADE)'
    Write-Host '  K                              Alternar tecla enviada (F16 <-> F15)'
    Write-Host '  T                              Configurar o quitar auto-apagado'
    Write-Host '  Q / Esc / Ctrl+C               Salir limpiamente'
    Write-Host ''
}

function Show-StartupBanner {
    $cyan  = $script:C_CYAN
    $maze  = $script:C_MAZE
    $title = $script:C_TITLE
    $white = New-FgAnsi $script:RGB_WHITE
    $pupil = New-FgAnsi $script:RGB_PUPIL
    $rs    = $script:C_RESET
    Write-Host ''
    Write-Host "${maze}╔════════════════════════════════════════════════════════════╗${rs}"
    Write-Host "${maze}║${rs}     ${title}PAC-GHOST KEEPALIVE${rs}  -  Retro Arcade Edition          ${maze}║${rs}"
    Write-Host "${maze}╚════════════════════════════════════════════════════════════╝${rs}"
    Write-Host "               ${cyan}▄▄██████▄▄${rs}"
    Write-Host "             ${cyan}▄████████████▄${rs}"
    Write-Host "            ${cyan}███${white}▀▀${cyan}████${white}▀▀${cyan}█████${rs}"
    Write-Host "            ${cyan}███${white}▀${pupil}▄${cyan}████${white}▀${pupil}▄${cyan}█████${rs}"
    Write-Host "            ${cyan}████████████████${rs}"
    Write-Host "            ${cyan}██▀████▀▀████▀██${rs}"
    Write-Host ''
}

# --- Parse CLI Arguments ------------------------------------------------------
function Prompt-AutoOff {
    while ($true) {
        $offInput = Read-Host 'Auto-apagado opcional (ej. 2h, 90m, 18:00; Enter = sin limite)'
        $parsedOff = Parse-AutoStopInput -Text $offInput
        if ($parsedOff -is [string] -and $parsedOff -eq 'INVALID') {
            Write-Host 'Formato invalido. Usa 2h, 1.5h, 90m, 2h30m, HH:mm (ej. 18:00) o Enter.' -ForegroundColor Red
            continue
        }
        return $parsedOff
    }
}

$pcInfo = Get-WindowsTimeoutInfo
$rawArgs = if ($null -ne $env:KEEPALIVE_ARGS) { $env:KEEPALIVE_ARGS.Trim() } else { '' }
$cliTokens = @()
if ($rawArgs.Length -gt 0) {
    $cliTokens = @($rawArgs -split '\s+' | Where-Object { $_ -ne '' })
}

$isSized = $false
$forwardTokens = @()
foreach ($tok in $cliTokens) {
    $lowTok = $tok.ToLowerInvariant()
    if ($lowTok -eq '--sized' -or $lowTok -eq '--inline') {
        $isSized = $true
    }
    else {
        $forwardTokens += $tok
    }
}

$IntervalSeconds = 120
$humanMode = $true
$autoPcMode = $false
$autoStopAt = $null
$skipMenu = $false

if ($forwardTokens.Count -gt 0) {
    $first = $forwardTokens[0].ToLowerInvariant()
    if ($first -in @('--help', '-h', '/?', '-?')) {
        Show-Help
        try { [Console]::OutputEncoding = $origEncoding } catch { }
        exit 0
    }

    if ($first -eq 'auto') {
        $autoPcMode = $true
        $IntervalSeconds = Get-AutoPcInterval -MinTimeoutSec $pcInfo.MinTimeoutSec
        $skipMenu = $true
    }
    else {
        $parsedInt = Parse-IntervalInput -Text $forwardTokens[0]
        if ($null -eq $parsedInt) {
            Write-Host "Error: intervalo invalido '$($forwardTokens[0])'. Usa 'auto' o valores entre 5s y 3600s (ej. 45, 2m, 1m30s)." -ForegroundColor Red
            try { [Console]::OutputEncoding = $origEncoding } catch { }
            exit 1
        }
        $IntervalSeconds = $parsedInt
        $skipMenu = $true
    }

    if ($forwardTokens.Count -ge 2) {
        $parsedOff = Parse-AutoStopInput -Text $forwardTokens[1]
        if ($parsedOff -is [string] -and $parsedOff -eq 'INVALID') {
            Write-Host "Error: auto-apagado invalido '$($forwardTokens[1])'. Ejemplos: 2h, 90m, 18:00 o 0." -ForegroundColor Red
            try { [Console]::OutputEncoding = $origEncoding } catch { }
            exit 1
        }
        $autoStopAt = $parsedOff
    }
}

# --- Auto-size Console Window (66x28) before menu / main loop -----------------
if (Ensure-WindowSize -AlreadySized $isSized -ForwardTokens $forwardTokens) {
    try { [Console]::OutputEncoding = $origEncoding } catch { }
    exit 0
}
try { $Host.UI.RawUI.WindowTitle = 'Pac-Ghost KeepAlive' } catch { }

# --- Interactive Startup Menu (5s Auto-Start -> 2m + Humano) ------------------
if (-not $skipMenu) {
    try { Clear-Host } catch { }
    Show-StartupBanner

    $pwrLabel = if ($pcInfo.OnAC) { 'AC' } else { 'Bateria' }
    if ($pcInfo.MinTimeoutSec -gt 0) {
        $dispTxt  = if ($pcInfo.DisplaySec -gt 0) { Format-MmSs $pcInfo.DisplaySec } else { 'Nunca' }
        $sleepTxt = if ($pcInfo.SleepSec -gt 0) { Format-MmSs $pcInfo.SleepSec } else { 'Nunca' }
        $minTxt   = Format-MmSs $pcInfo.MinTimeoutSec
        $autoRec  = Format-MmSs (Get-AutoPcInterval -MinTimeoutSec $pcInfo.MinTimeoutSec)
        Write-Host "Energia PC ($pwrLabel): Pant $dispTxt | Susp $sleepTxt" -ForegroundColor Cyan
        if ($pcInfo.LockSec -gt 0) {
            Write-Host "Bloq $(Format-MmSs $pcInfo.LockSec) | Limite: $minTxt | Auto-PC: ~$autoRec" -ForegroundColor Cyan
        }
        else {
            Write-Host "Limite: $minTxt | Auto-PC: ~$autoRec" -ForegroundColor Cyan
        }
    }
    else {
        Write-Host "Energia PC ($pwrLabel): Sin limite (Auto-PC: ~02:00)" -ForegroundColor DarkCyan
    }
    Write-Host ''

    Write-Host 'Selecciona el intervalo base:' -ForegroundColor Yellow
    Write-Host '  [1] 30s'
    Write-Host '  [2] 60s'
    Write-Host '  [3] 2m   (120s - Default)'
    Write-Host '  [4] 5m   (300s)'
    Write-Host '  [5] Personalizado'
    Write-Host '  [A] Auto-PC (adaptado al tiempo de Windows)'
    Write-Host ''

    $inputRedirected = $false
    try { $inputRedirected = [Console]::IsInputRedirected } catch { $inputRedirected = $true }

    $menuKey = $null
    if (-not $inputRedirected) {
        $cdWatch = [System.Diagnostics.Stopwatch]::StartNew()
        $lastShownSec = -1
        while ($cdWatch.ElapsedMilliseconds -lt 5000) {
            $secsLeft = [int][Math]::Ceiling((5000 - $cdWatch.ElapsedMilliseconds) / 1000.0)
            if ($secsLeft -ne $lastShownSec) {
                $lastShownSec = $secsLeft
                Write-Host -NoNewline ("`rAuto en ${secsLeft}s (2m+Humano) [Enter=Ya | 1-5/A | T=Off]  ") -ForegroundColor Yellow
            }
            $keyAvail = $false
            try { $keyAvail = [Console]::KeyAvailable } catch { break }
            if ($keyAvail) {
                $menuKey = [Console]::ReadKey($true)
                break
            }
            Start-Sleep -Milliseconds 50
        }
        Write-Host ''
    }

    if ($null -eq $menuKey) {
        # 5s elapsed (or redirected input): auto-start with 2m + Smart + Humano
        $IntervalSeconds = 120
        $humanMode = $true
        $autoPcMode = $false
        $autoStopAt = $null
    }
    else {
        $mVk = $menuKey.Key
        $mCh = [char]::ToUpperInvariant($menuKey.KeyChar)

        if ($mVk -eq [ConsoleKey]::Enter) {
            $IntervalSeconds = 120
            $humanMode = $true
            $autoPcMode = $false
            $autoStopAt = $null
        }
        elseif ($mCh -eq 'Q' -or $mVk -eq [ConsoleKey]::Escape) {
            try { [Console]::OutputEncoding = $origEncoding } catch { }
            try { if ($origTitle -ne '') { $Host.UI.RawUI.WindowTitle = $origTitle } } catch { }
            Write-Host 'Inicio cancelado.' -ForegroundColor Yellow
            exit 0
        }
        elseif ($mCh -eq '1') {
            $IntervalSeconds = 30
            $autoStopAt = Prompt-AutoOff
        }
        elseif ($mCh -eq '2') {
            $IntervalSeconds = 60
            $autoStopAt = Prompt-AutoOff
        }
        elseif ($mCh -eq '3') {
            $IntervalSeconds = 120
            $autoStopAt = Prompt-AutoOff
        }
        elseif ($mCh -eq '4') {
            $IntervalSeconds = 300
            $autoStopAt = Prompt-AutoOff
        }
        elseif ($mCh -eq 'A') {
            $autoPcMode = $true
            $IntervalSeconds = Get-AutoPcInterval -MinTimeoutSec $pcInfo.MinTimeoutSec
            Write-Host "Auto-PC activado -> intervalo base: $(Format-MmSs $IntervalSeconds) (+ modo Humano)" -ForegroundColor Green
            $autoStopAt = Prompt-AutoOff
        }
        elseif ($mCh -eq '5') {
            while ($true) {
                $custom = Read-Host 'Ingresa intervalo (5s a 3600s, ej. 45, 2m, 1m30s)'
                $parsed = Parse-IntervalInput -Text $custom
                if ($null -ne $parsed) {
                    $IntervalSeconds = $parsed
                    break
                }
                Write-Host 'Valor invalido. Usa entre 5s y 3600s (ej. 45, 2m, 1m30s).' -ForegroundColor Red
            }
            $autoStopAt = Prompt-AutoOff
        }
        elseif ($mCh -eq 'T') {
            $IntervalSeconds = 120
            $autoStopAt = Prompt-AutoOff
        }
        else {
            # Any other key: cancel countdown and fall back to full interactive choice
            while ($true) {
                $choice = Read-Host 'Opcion o valor directo (Enter = 2m, A = Auto-PC, ej. 45, 90s, 3m)'
                if ($null -eq $choice) { $choice = '' }
                $choice = $choice.Trim()

                if ($choice -eq '' -or $choice -eq '3') {
                    $IntervalSeconds = 120
                    break
                }
                elseif ($choice -eq '1') { $IntervalSeconds = 30; break }
                elseif ($choice -eq '2') { $IntervalSeconds = 60; break }
                elseif ($choice -eq '4') { $IntervalSeconds = 300; break }
                elseif ($choice.ToUpperInvariant() -eq 'A') {
                    $autoPcMode = $true
                    $IntervalSeconds = Get-AutoPcInterval -MinTimeoutSec $pcInfo.MinTimeoutSec
                    break
                }
                elseif ($choice -eq '5') {
                    $custom = Read-Host 'Ingresa intervalo (5s a 3600s, ej. 45, 2m, 1m30s)'
                    $parsed = Parse-IntervalInput -Text $custom
                    if ($null -ne $parsed) {
                        $IntervalSeconds = $parsed
                        break
                    }
                    Write-Host 'Valor invalido. Usa entre 5s y 3600s (ej. 45, 2m, 1m30s).' -ForegroundColor Red
                }
                else {
                    $parsed = Parse-IntervalInput -Text $choice
                    if ($null -ne $parsed) {
                        $IntervalSeconds = $parsed
                        break
                    }
                    Write-Host 'Opcion invalida. Elige 1-5, A, o escribe un tiempo (ej. 45, 2m).' -ForegroundColor Red
                }
            }
            Write-Host ''
            $autoStopAt = Prompt-AutoOff
        }
    }
}

# --- Main Loop State ----------------------------------------------------------
$wshell = New-Object -ComObject WScript.Shell
$pulseCount = 0
$startDateTime = Get-Date
$startTimeStr = $startDateTime.ToString('HH:mm:ss')
$lastSentStr = 'Esperando...'
$activeKey = 'F16'
$smartMode = $script:NativeOk
$isPaused = $false
$themeIndex = 0
$arcadeColorIndex = 0
$pulseAnimLeft = 0
$blinkLeft = 0
$frameTick = 0
$lastTitleUpdate = -1.0
$exitReason = 'Detenido por usuario'
$forceExit = $false
$currentTargetSec = Get-NextTargetSeconds -BaseSec $IntervalSeconds -HumanMode $humanMode -SafeMaxSec $pcInfo.SafeMaxSec -PrevTarget 0

$uptimeWatch       = [System.Diagnostics.Stopwatch]::StartNew()
$pulseWatch        = [System.Diagnostics.Stopwatch]::StartNew()
$powerRefreshWatch = [System.Diagnostics.Stopwatch]::StartNew()
$tickWatch         = New-Object System.Diagnostics.Stopwatch

$prevWinW = -1
$prevWinH = -1
$prevCompact = $false
$prevGhostX = 22
$dirX = 1

try {
    try { [Console]::CursorVisible = $false } catch { }
    try { Clear-Host } catch { }

    if ($script:NativeOk) {
        [void][GhostNative]::SetKeepAwake($true)
    }

    while ($true) {
        $tickWatch.Restart()

        # 1) Check Auto-Stop
        if ($null -ne $autoStopAt -and (Get-Date) -ge $autoStopAt) {
            $exitReason = "Auto-apagado programado ($($autoStopAt.ToString('HH:mm')))"
            break
        }

        # 2) Handle non-blocking hotkeys
        $forcePulse = $false
        $hasKey = $false
        try { $hasKey = [Console]::KeyAvailable } catch { $hasKey = $false }
        while ($hasKey) {
            $keyInfo = [Console]::ReadKey($true)
            $vk = $keyInfo.Key
            $ch = [char]::ToUpperInvariant($keyInfo.KeyChar)

            # Ignore self-sent F15/F16 pulses
            if ($vk -eq [ConsoleKey]::F15 -or $vk -eq [ConsoleKey]::F16) {
                try { $hasKey = [Console]::KeyAvailable } catch { $hasKey = $false }
                continue
            }

            if ($ch -eq 'Q' -or $vk -eq [ConsoleKey]::Escape) {
                $exitReason = 'Salida solicitada por usuario'
                $forceExit = $true
                break
            }
            elseif ($ch -eq '+' -or $ch -eq '=' -or $vk -eq [ConsoleKey]::UpArrow) {
                $autoPcMode = $false
                $IntervalSeconds = [Math]::Min(3600, $IntervalSeconds + 10)
                $currentTargetSec = Get-NextTargetSeconds -BaseSec $IntervalSeconds -HumanMode $humanMode -SafeMaxSec $pcInfo.SafeMaxSec -PrevTarget 0
            }
            elseif ($ch -eq '-' -or $ch -eq '_' -or $vk -eq [ConsoleKey]::DownArrow) {
                $autoPcMode = $false
                $IntervalSeconds = [Math]::Max(5, $IntervalSeconds - 10)
                $currentTargetSec = Get-NextTargetSeconds -BaseSec $IntervalSeconds -HumanMode $humanMode -SafeMaxSec $pcInfo.SafeMaxSec -PrevTarget 0
            }
            elseif ($ch -eq 'P' -or $vk -eq [ConsoleKey]::Spacebar) {
                $isPaused = -not $isPaused
                if ($isPaused) {
                    $pulseWatch.Stop()
                    if ($script:NativeOk) { [void][GhostNative]::SetKeepAwake($false) }
                }
                else {
                    $pulseWatch.Start()
                    if ($script:NativeOk) { [void][GhostNative]::SetKeepAwake($true) }
                }
            }
            elseif ($ch -eq 'F') {
                if (-not $isPaused) {
                    $forcePulse = $true
                }
            }
            elseif ($ch -eq 'S') {
                if ($script:NativeOk) {
                    $smartMode = -not $smartMode
                }
            }
            elseif ($ch -eq 'H') {
                $humanMode = -not $humanMode
                $currentTargetSec = Get-NextTargetSeconds -BaseSec $IntervalSeconds -HumanMode $humanMode -SafeMaxSec $pcInfo.SafeMaxSec -PrevTarget $currentTargetSec
            }
            elseif ($ch -eq 'A') {
                $autoPcMode = -not $autoPcMode
                if ($autoPcMode) {
                    $pcInfo = Get-WindowsTimeoutInfo
                    $powerRefreshWatch.Restart()
                    $IntervalSeconds = Get-AutoPcInterval -MinTimeoutSec $pcInfo.MinTimeoutSec
                    $currentTargetSec = Get-NextTargetSeconds -BaseSec $IntervalSeconds -HumanMode $humanMode -SafeMaxSec $pcInfo.SafeMaxSec -PrevTarget $currentTargetSec
                }
            }
            elseif ($ch -eq 'C') {
                $themeIndex = ($themeIndex + 1) % $script:Themes.Count
            }
            elseif ($ch -eq 'K') {
                $activeKey = if ($activeKey -eq 'F16') { 'F15' } else { 'F16' }
            }
            elseif ($ch -eq 'T') {
                try {
                    [Console]::CursorVisible = $true
                    $promptRow = [Math]::Min(26, [Math]::Max(0, [Console]::WindowHeight - 1))
                    [Console]::SetCursorPosition(0, $promptRow)
                    Write-Host -NoNewline (" " * [Math]::Max(1, [Console]::WindowWidth - 1))
                    [Console]::SetCursorPosition(0, $promptRow)
                    $newOff = Read-Host 'Auto-Off (2h, 30m, 18:00, 0=quitar, Enter=cancel)'
                    if ($null -ne $newOff -and $newOff.Trim() -ne '') {
                        $parsedNewOff = Parse-AutoStopInput -Text $newOff
                        if ($parsedNewOff -is [string] -and $parsedNewOff -eq 'INVALID') {
                            Write-Host 'Formato invalido. Se mantiene configuracion actual.' -ForegroundColor Red
                            Start-Sleep -Milliseconds 800
                        }
                        else {
                            $autoStopAt = $parsedNewOff
                        }
                    }
                    [Console]::CursorVisible = $false
                    Clear-Host
                }
                catch { }
            }

            try { $hasKey = [Console]::KeyAvailable } catch { $hasKey = $false }
        }
        if ($forceExit) { break }

        # 2.5) Periodically refresh Windows power/lock timeout (AC <-> Battery)
        if ($powerRefreshWatch.Elapsed.TotalSeconds -ge 60.0) {
            $powerRefreshWatch.Restart()
            $pcInfo = Get-WindowsTimeoutInfo
            if ($autoPcMode) {
                $IntervalSeconds = Get-AutoPcInterval -MinTimeoutSec $pcInfo.MinTimeoutSec
            }
            if ($humanMode -and $pcInfo.SafeMaxSec -gt 0 -and $currentTargetSec -gt $pcInfo.SafeMaxSec) {
                $currentTargetSec = $pcInfo.SafeMaxSec
            }
        }

        # 3) Compute idle / countdown / pulse firing
        $osIdleSec = 0.0
        if ($script:NativeOk) {
            $osIdleSec = [GhostNative]::GetIdleMilliseconds() / 1000.0
        }
        $sincePulseSec = $pulseWatch.Elapsed.TotalSeconds

        if ($smartMode -and $script:NativeOk) {
            $effectiveIdle = [Math]::Min($osIdleSec, $sincePulseSec)
        }
        else {
            $effectiveIdle = $sincePulseSec
        }
        $remainingSec = [Math]::Max(0.0, $currentTargetSec - $effectiveIdle)

        $shouldSend = $false
        if (-not $isPaused) {
            if ($forcePulse) {
                $shouldSend = $true
            }
            elseif ($effectiveIdle -ge $currentTargetSec) {
                $overdue = $effectiveIdle - $currentTargetSec
                $modHeld = if ($script:NativeOk) { [GhostNative]::IsModifierPressed() } else { $false }
                if (-not $modHeld -or $overdue -gt 3.0) {
                    $shouldSend = $true
                }
            }
        }

        if ($shouldSend) {
            $wshell.SendKeys("{$activeKey}")
            $pulseCount++
            $lastSentStr = (Get-Date).ToString('HH:mm:ss')
            $pulseWatch.Restart()
            $pulseAnimLeft = 12
            if ($script:Themes[$themeIndex].AutoCycle) {
                $arcadeColorIndex = ($arcadeColorIndex + 1) % 4
            }
            $currentTargetSec = Get-NextTargetSeconds -BaseSec $IntervalSeconds -HumanMode $humanMode -SafeMaxSec $pcInfo.SafeMaxSec -PrevTarget $currentTargetSec
            $remainingSec = [double]$currentTargetSec
        }

        # 4) Update 2D ghost flight physics
        if ($isPaused) {
            $ghostX = 22
            $ghostY = 2
            $dirX = 1
        }
        else {
            $phase = $frameTick * 0.065
            $ghostX = [int][Math]::Round(22 + 20 * [Math]::Sin($phase))
            if ($ghostX -lt 2) { $ghostX = 2 }
            if ($ghostX -gt 42) { $ghostX = 42 }
            if ($ghostX -gt $prevGhostX) { $dirX = 1 }
            elseif ($ghostX -lt $prevGhostX) { $dirX = -1 }
            $prevGhostX = $ghostX

            $bob = [Math]::Sin($frameTick * 0.22)
            $ghostY = if ($bob -ge 0.0) { 1 } else { 2 }

            if ($blinkLeft -gt 0) {
                $blinkLeft--
            }
            elseif ($pulseAnimLeft -eq 0 -and ($frameTick % 45) -eq 38) {
                $blinkLeft = 2
            }
        }

        # 5) Check console dimensions and render
        $winW = 80; $winH = 30
        try {
            $winW = [Console]::WindowWidth
            $winH = [Console]::WindowHeight
        }
        catch { }

        if ($winW -ne $prevWinW -or $winH -ne $prevWinH) {
            if ($prevWinW -ne -1) {
                try { Clear-Host } catch { }
            }
            $prevWinW = $winW
            $prevWinH = $winH
        }

        $isCompact = ($winW -lt 62 -or $winH -lt 26)
        if ($isCompact) {
            if (-not $prevCompact) {
                try { Clear-Host } catch { }
                $prevCompact = $true
            }
            $stLabel = if ($isPaused) { 'PAUSA' } else { 'ACTIVO' }
            $compactMsg = "PAC-GHOST [$stLabel] | $activeKey | Pulsos: $pulseCount | Prox: $(Format-MmSs $remainingSec) | (Q salir)"
            $maxLen = [Math]::Max(1, $winW - 1)
            if ($compactMsg.Length -gt $maxLen) { $compactMsg = $compactMsg.Substring(0, $maxLen) }
            if ($script:vtEnabled) {
                [Console]::Write("${script:ESC}[H${compactMsg}${script:ESC}[K${script:ESC}[J")
            }
            else {
                try { [Console]::SetCursorPosition(0, 0) } catch { }
                [Console]::Write($compactMsg.PadRight($maxLen))
            }
        }
        else {
            if ($prevCompact) {
                try { Clear-Host } catch { }
                $prevCompact = $false
            }
            $frameStr = Build-GhostFrame `
                -TargetSec $currentTargetSec `
                -BaseIntervalSec $IntervalSeconds `
                -RemainingSec $remainingSec `
                -OsIdleSec $osIdleSec `
                -Uptime $uptimeWatch.Elapsed `
                -PulseCount $pulseCount `
                -StartTimeStr $startTimeStr `
                -LastSentStr $lastSentStr `
                -IsPaused $isPaused `
                -SmartMode $smartMode `
                -HumanMode $humanMode `
                -AutoPcMode $autoPcMode `
                -PcInfo $pcInfo `
                -ActiveKey $activeKey `
                -ThemeIndex $themeIndex `
                -ArcadeColorIndex $arcadeColorIndex `
                -AutoStopAt $autoStopAt `
                -PulseAnimLeft $pulseAnimLeft `
                -FrameTick $frameTick `
                -GhostX $ghostX `
                -GhostY $ghostY `
                -DirX $dirX `
                -BlinkLeft $blinkLeft

            if (-not $script:vtEnabled) {
                try { [Console]::SetCursorPosition(0, 0) } catch { }
            }
            [Console]::Write($frameStr)
        }

        # 6) Dynamic window title (~1x per second)
        $nowUptimeSec = $uptimeWatch.Elapsed.TotalSeconds
        if (($nowUptimeSec - $lastTitleUpdate) -ge 1.0) {
            $lastTitleUpdate = $nowUptimeSec
            $titleState = if ($isPaused) { '[PAUSED]' } else { '[ON]' }
            $titleOff = if ($null -ne $autoStopAt) { " | Off: $($autoStopAt.ToString('HH:mm'))" } else { '' }
            try {
                $Host.UI.RawUI.WindowTitle = "Ghost Mode $titleState | Next: $(Format-MmSs $remainingSec) | Pulses: $pulseCount | $activeKey$titleOff"
            }
            catch { }
        }

        if ($pulseAnimLeft -gt 0) { $pulseAnimLeft-- }
        $frameTick++

        # 7) Target ~100ms per frame (10 FPS)
        $sleepMs = [int](100 - $tickWatch.ElapsedMilliseconds)
        if ($sleepMs -gt 5) {
            Start-Sleep -Milliseconds $sleepMs
        }
    }
}
finally {
    if ($script:NativeOk) {
        try { [void][GhostNative]::SetKeepAwake($false) } catch { }
    }
    try { [Console]::CursorVisible = $true } catch { }
    if ($script:vtEnabled) {
        [Console]::Write("${script:C_RESET}")
    }
    try {
        if ($origTitle -ne '') {
            $Host.UI.RawUI.WindowTitle = $origTitle
        }
    }
    catch { }
    try { [Console]::OutputEncoding = $origEncoding } catch { }
    if ($null -ne $wshell) {
        try { [System.Runtime.Interopservices.Marshal]::ReleaseComObject($wshell) | Out-Null } catch { }
    }
    $totalUp = if ($null -ne $uptimeWatch) { Format-Uptime $uptimeWatch.Elapsed } else { '00:00:00' }
    Write-Host ''
    Write-Host "Ghost Mode desactivado: $exitReason" -ForegroundColor Green
    Write-Host "Tiempo: $totalUp | Pulsos: $pulseCount | Tecla: $activeKey" -ForegroundColor Cyan
}
