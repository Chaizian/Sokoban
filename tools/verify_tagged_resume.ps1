param([Parameter(Mandatory = $true)][string]$Godot, [ValidateSet('tagged_goals_demo', 'weighted_boxes_demo', 'power_resources_demo', 'contextual_climbing_demo', 'explicit_controls_demo', 'automatic_mechanisms_demo')][string]$Demo = 'tagged_goals_demo')
$ErrorActionPreference = 'Stop'
$enginePath = (Resolve-Path -LiteralPath $Godot).Path
$version = (& $enginePath --version | Out-String).Trim()
if ($LASTEXITCODE -ne 0 -or $version -ne '4.7.2.stable.official.ed1daf0bf') { throw "Expected Godot 4.7.2.stable.official.ed1daf0bf; found: $version" }
$sourceProject = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$runRoot = Join-Path (Split-Path $sourceProject -Parent) ('.dev-checks/tagged_resume_' + [guid]::NewGuid().ToString('N'))
$copyProject = Join-Path $runRoot 'game'
New-Item -ItemType Directory -Path $copyProject -Force | Out-Null
$isolatedAppData = Join-Path $runRoot 'appdata'
New-Item -ItemType Directory -Path $isolatedAppData -Force | Out-Null
# 只新增隔离副本，不修改真实源码目录、内置目录或玩家存档。
Get-ChildItem -LiteralPath $sourceProject -Force | Where-Object { $_.Name -notin @('.git', '.godot', '.dev-logs', 'build', 'builds') } | Copy-Item -Destination $copyProject -Recurse
Copy-Item -LiteralPath (Join-Path $copyProject ('data/demos/' + $Demo + '.json')) -Destination (Join-Path $copyProject 'data/levels/tagged_resume.json')
$catalogPath = Join-Path $runRoot 'catalog.json'
@{ schema_version = 2; chapters = @(@{id = 'demo_test'; title = '独立恢复测试'; levels = @(@{id = $Demo; path = 'res://data/levels/tagged_resume.json'; requires = @()})}) } | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $catalogPath -Encoding UTF8
$reportPath = switch ($Demo) { 'automatic_mechanisms_demo' { 'res://docs/automatic-mechanisms-witness.json' }; 'explicit_controls_demo' { 'res://docs/explicit-controls-witness.json' }; 'contextual_climbing_demo' { 'res://docs/contextual-climbing-witness.json' }; 'power_resources_demo' { 'res://docs/power-resources-witness.json' }; 'weighted_boxes_demo' { 'res://docs/weighted-boxes-witness.json' }; default { 'res://docs/tagged-goals-witness.json' } }
$saveDirectory = Join-Path $runRoot 'saves'
foreach ($phase in @('import', 'save', 'restore', 'confirm')) {
    $logPath = Join-Path $runRoot ($phase + '.log')
    $arguments = @('--headless', '--path', ('"' + $copyProject + '"'), '--log-file', ('"' + $logPath + '"'))
    if ($phase -eq 'import') { $arguments += '--import' }
    else { $arguments += @('-s', 'res://tests/tagged_resume_process.gd', '--', ('--' + $phase), '--directory', ('"' + $saveDirectory + '"'), '--catalog', ('"' + $catalogPath + '"'), '--report', $reportPath) }
    $previousAppData = $env:APPDATA
    try {
        $env:APPDATA = $isolatedAppData
        $process = Start-Process -FilePath $enginePath -ArgumentList $arguments -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $runRoot ($phase + '.stdout')) -RedirectStandardError (Join-Path $runRoot ($phase + '.stderr'))
    } finally { $env:APPDATA = $previousAppData }
    $finished = $process.WaitForExit(120000)
    if (-not $finished) { $process.Kill(); $process.WaitForExit(); throw "Tagged resume timeout: $phase; $runRoot" }
    $process.Refresh()
    $issues = @(Select-String -LiteralPath $logPath, (Join-Path $runRoot ($phase + '.stderr')) -Pattern '^SCRIPT ERROR|^ERROR:|FAIL:')
    if ($process.ExitCode -ne 0 -or $issues.Count -gt 0) { throw "Tagged resume failed: $phase; $runRoot" }
    Write-Output ("TAGGED_RESUME {0}: PASS" -f $phase)
}
Write-Output ("Independent-process evidence: {0}" -f $runRoot)
