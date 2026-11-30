param(
    [Parameter(Mandatory = $true)][string]$Godot,
    [ValidateRange(10, 120)][int]$TimeoutSeconds = 60
)
# NATIVE-CLOSE-001：显式运行才启动GUI，须与性能测试串行。只向本次子进程的精确标题窗口发WM_CLOSE。
$ErrorActionPreference = 'Stop'
$projectDirectory = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$enginePath = (Resolve-Path -LiteralPath $Godot).Path
$runDirectory = Join-Path (Split-Path $projectDirectory -Parent) ('.dev-logs/native_close_' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $runDirectory | Out-Null
$token = [guid]::NewGuid().ToString('N')
$fixture = $null
$verifier = $null
$report = [ordered]@{ task = 'NATIVE-CLOSE-001'; ok = $false; directory = $runDirectory; token = $token; method = 'PostMessageW WM_CLOSE to verified HWND/PID/title'; error = $null }

function Quote-Argument([string]$Value) {
    if ($Value.Contains('"') -or $Value.EndsWith('\')) { throw 'Unsupported quoted argument or trailing backslash' }
    return '"' + $Value + '"'
}

function Wait-OwnedProcess($OwnedProcess, [string]$Phase) {
    if (-not $OwnedProcess.WaitForExit($TimeoutSeconds * 1000)) { throw "$Phase exceeded external timeout" }
    $OwnedProcess.WaitForExit()
    if ($OwnedProcess.ExitCode -ne 0) { throw "$Phase exited with code $($OwnedProcess.ExitCode)" }
}

try {
    if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) { throw 'Windows required' }
    if ([IO.Path]::GetFileName($enginePath).EndsWith('_console.exe')) { throw 'Use the direct Godot window executable, without _console.exe, so the owned PID is the actual game window process' }
    if (-not ('NativeCloseOwnedWindow' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
public static class NativeCloseOwnedWindow {
    private static bool MatchesTitle(string actual, string expected) {
        return actual == expected || actual == expected + " (DEBUG)";
    }
    private delegate bool EnumProc(IntPtr hwnd, IntPtr data);
    [DllImport("user32.dll")] private static extern bool EnumWindows(EnumProc callback, IntPtr data);
    [DllImport("user32.dll")] private static extern uint GetWindowThreadProcessId(IntPtr hwnd, out uint pid);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] private static extern int GetWindowTextW(IntPtr hwnd, StringBuilder text, int count);
    [DllImport("user32.dll", SetLastError=true)] private static extern bool PostMessageW(IntPtr hwnd, uint message, IntPtr wparam, IntPtr lparam);
    public static IntPtr[] Find(uint owner, string title) {
        var matches = new List<IntPtr>();
        EnumWindows((hwnd, data) => {
            uint pid; GetWindowThreadProcessId(hwnd, out pid);
            if (pid != owner) return true;
            var text = new StringBuilder(512); GetWindowTextW(hwnd, text, text.Capacity);
            if (MatchesTitle(text.ToString(), title)) matches.Add(hwnd);
            return true;
        }, IntPtr.Zero);
        return matches.ToArray();
    }
    public static bool Close(IntPtr hwnd, uint owner, string title) {
        uint pid; GetWindowThreadProcessId(hwnd, out pid);
        var text = new StringBuilder(512); GetWindowTextW(hwnd, text, text.Capacity);
        if (pid != owner || !MatchesTitle(text.ToString(), title)) return false;
        return PostMessageW(hwnd, 0x0010, IntPtr.Zero, IntPtr.Zero);
    }
}
'@
    }
    $common = '--path ' + (Quote-Argument $projectDirectory) + ' --script res://tests/native_close_fixture.gd -- ' + (Quote-Argument ('--directory=' + $runDirectory)) + ' --token=' + $token
    $fixture = Start-Process -FilePath $enginePath -ArgumentList $common -WorkingDirectory $projectDirectory -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $runDirectory 'fixture.stdout.log') -RedirectStandardError (Join-Path $runDirectory 'fixture.stderr.log')
    $report.fixture_pid = $fixture.Id
    $deadline = [DateTime]::UtcNow.AddSeconds($TimeoutSeconds)
    $readyPath = Join-Path $runDirectory 'ready.json'
    while (-not (Test-Path -LiteralPath $readyPath)) {
        $fixture.Refresh()
        if ($fixture.HasExited) { throw 'Fixture exited before ready handshake' }
        if ([DateTime]::UtcNow -ge $deadline) { throw 'Ready handshake exceeded external timeout' }
        Start-Sleep -Milliseconds 100
    }
    $ready = Get-Content -LiteralPath $readyPath -Raw | ConvertFrom-Json
    if ($ready.token -ne $token -or $ready.pid -ne $fixture.Id -or $ready.window_title -ne ('NATIVE-CLOSE-001-' + $token)) {
        throw 'Handshake PID/token/title mismatch; use the direct Godot executable, not a launcher'
    }
    $windows = @([NativeCloseOwnedWindow]::Find([uint32]$fixture.Id, [string]$ready.window_title))
    if ($windows.Count -ne 1) { throw 'Expected one exact owned Godot window; refusing console/other-window fallback' }
    $report.hwnd = $windows[0].ToInt64()
    $report.window_title = $ready.window_title
    $report.wm_close_posted = [NativeCloseOwnedWindow]::Close($windows[0], [uint32]$fixture.Id, [string]$ready.window_title)
    if (-not $report.wm_close_posted) { throw 'Native WM_CLOSE dispatch failed ownership/title validation or PostMessage' }
    Wait-OwnedProcess $fixture 'Native-close fixture'
    $report.fixture_exit_code = $fixture.ExitCode
    $verifier = Start-Process -FilePath $enginePath -ArgumentList ('--headless ' + $common + ' --verify') -WorkingDirectory $projectDirectory -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $runDirectory 'verify.stdout.log') -RedirectStandardError (Join-Path $runDirectory 'verify.stderr.log')
    $report.verifier_pid = $verifier.Id
    Wait-OwnedProcess $verifier 'Cold restore verifier'
    $report.verifier_exit_code = $verifier.ExitCode
    $result = Get-Content -LiteralPath (Join-Path $runDirectory 'verify.json') -Raw | ConvertFrom-Json
    if (-not $result.ok -or $result.token -ne $token -or $result.pid -ne $verifier.Id) { throw 'Cold restore verification failed or handshake mismatch' }
    foreach ($log in @('fixture.stdout.log', 'fixture.stderr.log', 'verify.stdout.log', 'verify.stderr.log')) {
        if (Select-String -LiteralPath (Join-Path $runDirectory $log) -Pattern 'SCRIPT ERROR|ERROR:' -Quiet) { throw "Engine error in $log" }
    }
    $report.verification = $result
    $report.ok = $true
} catch {
    $report.error = $_.Exception.Message
    Write-Warning $report.error
} finally {
    # 仅保留本工具启动返回的Process对象；无按名称查杀、无其他窗口关闭。
    foreach ($owned in @($fixture, $verifier)) {
        if ($null -ne $owned) {
            $owned.Refresh()
            if (-not $owned.HasExited) {
                $report.ok = $false
                $owned.Kill()
                $owned.WaitForExit(5000) | Out-Null
            }
            $owned.Dispose()
        }
    }
    $report | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath (Join-Path $runDirectory 'runner.json') -Encoding UTF8
}
Write-Output ('NATIVE_CLOSE result=' + (Join-Path $runDirectory 'runner.json'))
if (-not $report.ok) { exit 1 }
exit 0
