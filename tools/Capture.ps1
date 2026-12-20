<#
.SYNOPSIS
  Saves verification screenshots without touching the user's mouse, keyboard or focus.
.DESCRIPTION
  Runs a capture tour (default res://tools/capture.gd) in a real renderer on a
  separate Windows desktop of its own that is never shown: no window, console or
  taskbar entry reaches the user's desktop, and it cannot take focus or input. No
  audio. Input reaches the game as engine events, never OS input. Godot's
  --headless cannot be used: it always runs the dummy renderer, so there is no
  image to save. Godot's output goes to a log file, printed when the tour ends.
  Never launch Godot directly with a capture script: that opens a window.

  The game's one capture size and any fixed arguments live in its project.godot:
    [hatchery]
    capture/size="1920x1080"
    capture/args="--seed=12"
    capture/screens_tour="res://tools/capture_quick.gd"
  Without them the capture uses the project's viewport size (its design size).
  -Screens a,b runs the game's screens tour (capture/screens_tour) with
  --screens=a,b: a quick capture of just the screens a change touches.
  The game always receives --no-save and --size=<WxH> after --.

  A copy of the toolkit's templates/Capture.ps1, kept in the game's tools/ by
  Sync-Project.ps1 (which overwrites it): change the toolkit's copy, not this one.
.EXAMPLE
  .\tools\Capture.ps1
  .\tools\Capture.ps1 -Tour res://tools/capture_settings.gd
  .\tools\Capture.ps1 -Screens lab,shop -GameArgs '--text-size=1'
  .\tools\Capture.ps1 -Resolution 1920x1080
#>
param(
    [string]$Tour = 'res://tools/capture.gd',
    [string[]]$Screens = @(),
    [string]$Resolution = '',
    [string[]]$GameArgs = @(),
    [string]$GodotExe = '',
    [int]$TimeoutSeconds = 300
)
$ErrorActionPreference = 'Stop'
$project = Split-Path -Parent $PSScriptRoot
$config = Get-Content -LiteralPath (Join-Path $project 'project.godot')

function Get-ProjectValue([string]$Key) {
    $line = $config | Where-Object { $_ -match ('^' + [regex]::Escape($Key) + '=') } | Select-Object -First 1
    if ($line) { return ($line -replace ('^' + [regex]::Escape($Key) + '='), '').Trim('"') }
    return ''
}

if (-not $Resolution) { $Resolution = Get-ProjectValue 'capture/size' }
if (-not $Resolution) {
    $width = Get-ProjectValue 'window/size/viewport_width'
    $height = Get-ProjectValue 'window/size/viewport_height'
    $Resolution = if ($width -and $height) { "${width}x${height}" } else { '1920x1080' }
}
if ($Resolution -notmatch '^\d+x\d+$') { throw "Capture size must be WIDTHxHEIGHT, not '$Resolution'." }
$fixed = Get-ProjectValue 'capture/args'
$extra = @()
if ($fixed) { $extra += $fixed -split '\s+' | Where-Object { $_ } }
if ($Screens.Count -gt 0) {
    $Tour = Get-ProjectValue 'capture/screens_tour'
    if (-not $Tour) { throw 'This game has no screens tour: set [hatchery] capture/screens_tour in project.godot, or pass -Tour.' }
    $extra += '--screens=' + ($Screens -join ',')
}
$extra += $GameArgs

if (-not $GodotExe) {
    $installed = Get-ChildItem -Path 'C:\Program Files\Godot' -Filter 'Godot_v4.7.*-stable_win64_console.exe' -ErrorAction SilentlyContinue |
        Sort-Object { [version]($_.Name -replace '^Godot_v(\d+\.\d+(\.\d+)?)-.*', '$1') } -Descending | Select-Object -First 1
    if ($installed) { $GodotExe = $installed.FullName }
}
if (-not $GodotExe -or -not (Test-Path -LiteralPath $GodotExe -PathType Leaf)) {
    throw 'Godot executable not found. Pass -GodotExe with the path to your installed Godot 4.7 executable.'
}
Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
using System.Text;
public static class HatcheryHiddenDesktop {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct STARTUPINFO {
        public int cb; public IntPtr lpReserved; public IntPtr lpDesktop; public IntPtr lpTitle;
        public int dwX, dwY, dwXSize, dwYSize, dwXCountChars, dwYCountChars, dwFillAttribute, dwFlags;
        public short wShowWindow, cbReserved2; public IntPtr lpReserved2, hStdInput, hStdOutput, hStdError;
    }
    [StructLayout(LayoutKind.Sequential)]
    struct PROCESS_INFORMATION { public IntPtr hProcess, hThread; public int dwProcessId, dwThreadId; }
    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern IntPtr CreateDesktopW(string name, IntPtr device, IntPtr devmode, int flags, uint access, IntPtr attributes);
    [DllImport("user32.dll")] static extern bool CloseDesktop(IntPtr desktop);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern bool CreateProcessW(string app, StringBuilder cmd, IntPtr pa, IntPtr ta, bool inherit, uint flags, IntPtr env, string dir, ref STARTUPINFO si, out PROCESS_INFORMATION pi);
    [DllImport("kernel32.dll")] static extern uint WaitForSingleObject(IntPtr h, uint ms);
    [DllImport("kernel32.dll")] static extern bool GetExitCodeProcess(IntPtr h, out uint code);
    [DllImport("kernel32.dll")] static extern bool TerminateProcess(IntPtr h, uint code);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);

    // Runs `command` on a new desktop nobody sees; its exit code, or -1 after `timeoutMs`.
    public static int Run(string command, string dir, int timeoutMs) {
        string name = "hatchery_capture_" + Guid.NewGuid().ToString("N").Substring(0, 8);
        IntPtr desk = CreateDesktopW(name, IntPtr.Zero, IntPtr.Zero, 0, 0x10000000, IntPtr.Zero);
        if (desk == IntPtr.Zero) throw new Win32Exception(Marshal.GetLastWin32Error(), "CreateDesktop");
        IntPtr deskName = Marshal.StringToHGlobalUni(name);
        try {
            var si = new STARTUPINFO();
            si.cb = Marshal.SizeOf(typeof(STARTUPINFO));
            si.lpDesktop = deskName;
            PROCESS_INFORMATION pi;
            // CREATE_NO_WINDOW: the console executable opens no console either.
            if (!CreateProcessW(null, new StringBuilder(command), IntPtr.Zero, IntPtr.Zero, false, 0x08000000, IntPtr.Zero, dir, ref si, out pi))
                throw new Win32Exception(Marshal.GetLastWin32Error(), "CreateProcess");
            try {
                if (WaitForSingleObject(pi.hProcess, (uint)timeoutMs) != 0) { TerminateProcess(pi.hProcess, 1); return -1; }
                uint code; GetExitCodeProcess(pi.hProcess, out code);
                return (int)code;
            } finally { CloseHandle(pi.hProcess); CloseHandle(pi.hThread); }
        } finally { Marshal.FreeHGlobal(deskName); CloseDesktop(desk); }
    }
}
'@

function Format-Argument([string]$Value) {
    if ($Value -match '[\s"]') { return '"' + ($Value -replace '"', '\"') + '"' }
    return $Value
}

$log = Join-Path ([IO.Path]::GetTempPath()) ('hatchery_capture_' + [guid]::NewGuid().ToString('N') + '.log')
$arguments = @('--path', $project, '--resolution', $Resolution, '--audio-driver', 'Dummy', '--log-file', $log,
    '--script', $Tour, '--', '--no-save', "--size=$Resolution") + $extra
$command = (@($GodotExe) + $arguments | ForEach-Object { Format-Argument $_ }) -join ' '
try {
    $code = [HatcheryHiddenDesktop]::Run($command, $project, $TimeoutSeconds * 1000)
    if (Test-Path -LiteralPath $log) { Get-Content -LiteralPath $log | Write-Host }
} finally {
    Remove-Item -LiteralPath $log -ErrorAction SilentlyContinue
}
if ($code -eq -1) { throw "The capture tour did not finish within $TimeoutSeconds seconds." }
exit $code
