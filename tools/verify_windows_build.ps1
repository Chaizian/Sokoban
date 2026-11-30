param(
    [Parameter(Mandatory = $true)][string]$Godot,
    [Parameter(Mandatory = $true)][string]$ReleaseTemplate,
    [string]$Project = (Join-Path $PSScriptRoot '..'),
    [switch]$Graphics
)
$ErrorActionPreference = 'Stop'
$enginePath = (Resolve-Path -LiteralPath $Godot).Path
$templatePath = (Resolve-Path -LiteralPath $ReleaseTemplate).Path
$sourceProject = (Resolve-Path -LiteralPath $Project).Path
$version = (& $enginePath --version | Out-String).Trim()
if ($LASTEXITCODE -ne 0 -or $version -ne '4.7.2.stable.official.ed1daf0bf') { throw "Unexpected Godot: $version" }
$runRoot = Join-Path (Split-Path $sourceProject -Parent) ('.dev-checks/windows_' + [guid]::NewGuid().ToString('N'))
$copyProject = Join-Path $runRoot 'game'
$emptyDirectory = Join-Path $runRoot 'empty'
$outputDirectory = Join-Path $runRoot 'output'
New-Item -ItemType Directory -Path $copyProject, $emptyDirectory, $outputDirectory -Force | Out-Null
$isolatedAppData = Join-Path $runRoot 'appdata'
New-Item -ItemType Directory -Path $isolatedAppData -Force | Out-Null
Get-ChildItem -LiteralPath $sourceProject -Force | Where-Object { $_.Name -notin @('.git', '.godot', '.dev-logs', '.dev-checks', 'build', 'builds') } | Copy-Item -Destination $copyProject -Recurse
# QA准备会替换主场景，提前记录普通游戏的原始工程配置摘要。
(Get-FileHash -LiteralPath (Join-Path $copyProject 'project.godot') -Algorithm SHA256).Hash.ToLowerInvariant() | Set-Content -LiteralPath (Join-Path $runRoot 'SOURCE-PROJECT.sha256') -Encoding ascii
function Invoke-NativeStage([string]$stage, [string]$program, [string[]]$engineArguments) {
    $logPath = Join-Path $runRoot ($stage + '.log')
    $logArguments = @('--log-file', ('"' + $logPath + '"'))
    $separator = [array]::IndexOf($engineArguments, '--')
    if ($separator -ge 0) { $engineArguments = $engineArguments[0..($separator - 1)] + $logArguments + $engineArguments[$separator..($engineArguments.Count - 1)] }
    else { $engineArguments += $logArguments }
    $previousAppData = $env:APPDATA
    try {
        $env:APPDATA = $isolatedAppData
        $process = Start-Process -FilePath $program -ArgumentList $engineArguments -WorkingDirectory $emptyDirectory -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $runRoot ($stage + '.stdout')) -RedirectStandardError (Join-Path $runRoot ($stage + '.stderr'))
    } finally { $env:APPDATA = $previousAppData }
    $finished = $process.WaitForExit(120000)
    if (-not $finished) { $process.Kill(); $process.WaitForExit(); throw "Native stage timeout: $stage; $runRoot" }
    $process.Refresh()
    $stageLogs = @($logPath, (Join-Path $runRoot ($stage + '.stdout')), (Join-Path $runRoot ($stage + '.stderr'))) | Where-Object { Test-Path -LiteralPath $_ }
    $issues = @(Select-String -LiteralPath $stageLogs -Pattern '^SCRIPT ERROR|^ERROR:|FAIL:|^FAIL ')
    if ($process.ExitCode -ne 0 -or $issues.Count -gt 0) { throw "Native stage failed: $stage; $runRoot" }
    if ($stage -eq 'qa' -and -not (Select-String -LiteralPath (Join-Path $runRoot 'qa.stdout') -Pattern 'PACKED_BUILD: \d+ checks, 0 failures')) { throw "No native QA completion marker; $runRoot" }
    Write-Output ("WINDOWS {0}: PASS" -f $stage)
}
$projectArguments = @('--headless', '--path', ('"' + $copyProject + '"'))
Invoke-NativeStage 'import' $enginePath ($projectArguments + @('--import'))
Invoke-NativeStage 'configure' $enginePath ($projectArguments + @('-s', ('"' + (Join-Path $PSScriptRoot 'configure_windows_export.gd') + '"'), '--', ('"' + $templatePath + '"')))
$executable = Join-Path $outputDirectory 'KuroSokoban.exe'
Invoke-NativeStage 'export' $enginePath ($projectArguments + @('--export-release', '"Windows Desktop"', ('"' + $executable + '"')))
if (-not (Test-Path -LiteralPath $executable)) { throw 'No exported executable' }
Invoke-NativeStage 'prepare-qa' $enginePath ($projectArguments + @('-s', ('"' + (Join-Path $PSScriptRoot 'prepare_native_qa.gd') + '"')))
$qaExecutable = Join-Path $outputDirectory 'KuroSokobanQA.exe'
Invoke-NativeStage 'export-qa' $enginePath ($projectArguments + @('--export-release', '"Windows Desktop"', ('"' + $qaExecutable + '"')))
$qaArguments = @('--', '--directory', ('"' + (Join-Path $runRoot 'saves') + '"'), '--chapter-report', ('"' + (Join-Path $copyProject 'docs/chapter04/c04_01-witness.json') + '"'), '--tag-report', ('"' + (Join-Path $copyProject 'docs/tagged-goals-witness.json') + '"'), '--minimum')
if ($Graphics) { $qaArguments += '--capture' } else { $qaArguments = @('--headless') + $qaArguments }
if (Test-Path -LiteralPath (Join-Path $copyProject 'docs/power-resources-witness.json')) { $qaArguments += @('--power-report', ('"' + (Join-Path $copyProject 'docs/power-resources-witness.json') + '"')) }
if (Test-Path -LiteralPath (Join-Path $copyProject 'docs/contextual-climbing-witness.json')) { $qaArguments += @('--climb-report', ('"' + (Join-Path $copyProject 'docs/contextual-climbing-witness.json') + '"')) }
if (Test-Path -LiteralPath (Join-Path $copyProject 'docs/explicit-controls-witness.json')) { $qaArguments += @('--station-report', ('"' + (Join-Path $copyProject 'docs/explicit-controls-witness.json') + '"')) }
$qaArguments += @('--chapter02-report', ('"' + (Join-Path $copyProject 'docs/chapter02/witnesses.json') + '"'))
$qaArguments += @('--chapter03-report', ('"' + (Join-Path $copyProject 'docs/chapter03/witnesses.json') + '"'), '--chapter04-reports', ('"' + (Join-Path $copyProject 'docs/chapter04') + '"'))
if (Test-Path -LiteralPath (Join-Path $copyProject 'docs/automatic-mechanisms-witness.json')) { $qaArguments += @('--auto-report', ('"' + (Join-Path $copyProject 'docs/automatic-mechanisms-witness.json') + '"')) }
$qaArguments += @('--chapter05-reports', ('"' + (Join-Path $copyProject 'docs/chapter05') + '"'))
Invoke-NativeStage 'qa' $qaExecutable $qaArguments
Invoke-NativeStage 'licenses' $enginePath ($projectArguments + @('-s', ('"' + (Join-Path $PSScriptRoot 'dump_engine_licenses.gd') + '"'), '--', ('"' + (Join-Path $outputDirectory 'ENGINE-LICENSES.txt') + '"')))
Write-Output ("Native Windows evidence: {0}" -f $runRoot)
