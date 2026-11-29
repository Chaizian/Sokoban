param([Parameter(Mandatory = $true)][string]$Godot, [switch]$Graphics, [switch]$Minimum)
$ErrorActionPreference = 'Stop'
$enginePath = (Resolve-Path -LiteralPath $Godot).Path
$version = (& $enginePath --version | Out-String).Trim()
if ($LASTEXITCODE -ne 0 -or $version -ne '4.7.2.stable.official.ed1daf0bf') { throw "Expected Godot 4.7.2.stable.official.ed1daf0bf; found: $version" }
$sourceProject = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$runRoot = Join-Path (Split-Path $sourceProject -Parent) ('.dev-checks/packed_' + [guid]::NewGuid().ToString('N'))
$copyProject = Join-Path $runRoot 'game'
$emptyDirectory = Join-Path $runRoot 'empty'
New-Item -ItemType Directory -Path $copyProject, $emptyDirectory -Force | Out-Null
$isolatedAppData = Join-Path $runRoot 'appdata'
New-Item -ItemType Directory -Path $isolatedAppData -Force | Out-Null
Get-ChildItem -LiteralPath $sourceProject -Force | Where-Object { $_.Name -notin @('.git', '.godot', '.dev-logs', 'build', 'builds') } | Copy-Item -Destination $copyProject -Recurse
function Invoke-EngineStage([string]$stage, [string[]]$engineArguments) {
    $logPath = Join-Path $runRoot ($stage + '.log')
    $logArguments = @('--log-file', ('"' + $logPath + '"'))
    $separator = [array]::IndexOf($engineArguments, '--')
    if ($separator -ge 0) { $engineArguments = $engineArguments[0..($separator - 1)] + $logArguments + $engineArguments[$separator..($engineArguments.Count - 1)] }
    else { $engineArguments += $logArguments }
    $previousAppData = $env:APPDATA
    try {
        $env:APPDATA = $isolatedAppData
        $process = Start-Process -FilePath $enginePath -ArgumentList $engineArguments -WorkingDirectory $emptyDirectory -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $runRoot ($stage + '.stdout')) -RedirectStandardError (Join-Path $runRoot ($stage + '.stderr'))
    } finally { $env:APPDATA = $previousAppData }
    $finished = $process.WaitForExit(120000)
    if (-not $finished) { $process.Kill(); $process.WaitForExit(); throw "Packed build timeout: $stage; $runRoot" }
    $process.Refresh()
    $issues = @(Select-String -LiteralPath $logPath, (Join-Path $runRoot ($stage + '.stderr')) -Pattern '^SCRIPT ERROR|^ERROR:|FAIL:')
    if ($process.ExitCode -ne 0 -or $issues.Count -gt 0) { throw "Packed build failed: $stage; $runRoot" }
    Write-Output ("PACKED {0}: PASS" -f $stage)
}
Invoke-EngineStage 'import' @('--headless', '--path', ('"' + $copyProject + '"'), '--import')
$packPath = Join-Path $runRoot 'KuroSokoban.pck'
Invoke-EngineStage 'export' @('--headless', '--path', ('"' + $copyProject + '"'), '--export-pack', '"Windows Desktop"', ('"' + $packPath + '"'))
if (-not (Test-Path -LiteralPath $packPath) -or (Get-Item -LiteralPath $packPath).Length -eq 0) { throw 'No exported data pack' }
$qaArguments = @('--path', ('"' + $emptyDirectory + '"'), '--main-pack', ('"' + $packPath + '"'), '-s', ('"' + (Join-Path $copyProject 'tests/packed_build_smoke.gd') + '"'))
if (-not $Graphics) { $qaArguments = @('--headless') + $qaArguments }
$qaArguments += @('--', '--directory', ('"' + (Join-Path $runRoot 'saves') + '"'), '--chapter-report', ('"' + (Join-Path $copyProject 'docs/chapter04/c04_01-witness.json') + '"'), '--tag-report', ('"' + (Join-Path $copyProject 'docs/tagged-goals-witness.json') + '"'))
if ($Minimum) { $qaArguments += '--minimum' }
if ($Graphics) { $qaArguments += '--capture' }
if (Test-Path -LiteralPath (Join-Path $copyProject 'docs/power-resources-witness.json')) { $qaArguments += @('--power-report', ('"' + (Join-Path $copyProject 'docs/power-resources-witness.json') + '"')) }
if (Test-Path -LiteralPath (Join-Path $copyProject 'docs/contextual-climbing-witness.json')) { $qaArguments += @('--climb-report', ('"' + (Join-Path $copyProject 'docs/contextual-climbing-witness.json') + '"')) }
if (Test-Path -LiteralPath (Join-Path $copyProject 'docs/explicit-controls-witness.json')) { $qaArguments += @('--station-report', ('"' + (Join-Path $copyProject 'docs/explicit-controls-witness.json') + '"')) }
$qaArguments += @('--chapter02-report', ('"' + (Join-Path $copyProject 'docs/chapter02/witnesses.json') + '"'))
$qaArguments += @('--chapter03-report', ('"' + (Join-Path $copyProject 'docs/chapter03/witnesses.json') + '"'), '--chapter04-reports', ('"' + (Join-Path $copyProject 'docs/chapter04') + '"'))
if (Test-Path -LiteralPath (Join-Path $copyProject 'docs/automatic-mechanisms-witness.json')) { $qaArguments += @('--auto-report', ('"' + (Join-Path $copyProject 'docs/automatic-mechanisms-witness.json') + '"')) }
$qaArguments += @('--chapter05-reports', ('"' + (Join-Path $copyProject 'docs/chapter05') + '"'))
Invoke-EngineStage 'qa' $qaArguments
Write-Output ("Packed build evidence: {0}" -f $runRoot)
