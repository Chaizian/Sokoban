param(
    [Parameter(Mandatory = $true)][string]$Archive,
    [Parameter(Mandatory = $true)][string]$Godot,
    [switch]$Graphics
)
$ErrorActionPreference = 'Stop'
$engine = (Resolve-Path -LiteralPath $Godot).Path
$version = (& $engine --version | Out-String).Trim()
if ($LASTEXITCODE -ne 0 -or $version -ne '4.7.2.stable.official.ed1daf0bf') { throw "Unexpected engine: $version" }
$zip = (Resolve-Path -LiteralPath $Archive).Path
$workspace = Split-Path ([IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))) -Parent
$evidence = Join-Path $workspace ('.dev-checks/source_' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $evidence | Out-Null
Expand-Archive -LiteralPath $zip -DestinationPath (Join-Path $evidence 'extracted')
$roots = @(Get-ChildItem -LiteralPath (Join-Path $evidence 'extracted') -Directory)
if ($roots.Count -ne 1) { throw 'Source archive must have exactly one project folder' }
$project = $roots[0].FullName
if (Test-Path -LiteralPath (Join-Path $project '.godot')) { throw 'Source archive contains imported cache' }
$info = Get-Content -LiteralPath (Join-Path $project 'BUILD-INFO.json') -Raw | ConvertFrom-Json
$hashes = Get-Content -LiteralPath (Join-Path $project 'SOURCE-FILES.json') -Raw | ConvertFrom-Json -AsHashtable
if ($hashes.Count -ne $info.source_files) { throw 'Source file count does not match metadata' }
foreach ($file in Get-ChildItem -LiteralPath $project -Recurse -Force -File) {
    $relative = $file.FullName.Substring($project.Length+1).Replace('\','/')
    if (-not $hashes.ContainsKey($relative) -and $relative -notin @('BUILD-INFO.json','SOURCE-FILES.json','RUNTIME-SNAPSHOT.json')) { throw "Unlisted file in source archive: $relative" }
}
foreach ($relative in $hashes.Keys) {
    $path = [IO.Path]::GetFullPath((Join-Path $project $relative))
    if (-not $path.StartsWith($project + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) { throw "Unsafe source path: $relative" }
    if (-not (Test-Path -LiteralPath $path -PathType Leaf) -or (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant() -ne $hashes[$relative]) { throw "Source digest mismatch: $relative" }
}
$results = @()
function Invoke-SourceStage([string]$name, [string[]]$arguments) {
    $log = Join-Path $evidence ($name + '.log')
    $stdout = Join-Path $evidence ($name + '.stdout')
    $stderr = Join-Path $evidence ($name + '.stderr')
    $previousAppData = $env:APPDATA
    try {
        $env:APPDATA = Join-Path $evidence 'appdata'
        New-Item -ItemType Directory -Path $env:APPDATA -Force | Out-Null
        $process = Start-Process -FilePath $engine -ArgumentList ($arguments + @('--log-file',('"' + $log + '"'))) -WorkingDirectory $evidence -WindowStyle Hidden -PassThru -RedirectStandardOutput $stdout -RedirectStandardError $stderr
    } finally { $env:APPDATA = $previousAppData }
    $finished = $process.WaitForExit(300000)
    if (-not $finished) { $process.Kill(); $process.WaitForExit() }
    $process.Refresh()
    $issues = @(Select-String -LiteralPath $log,$stdout,$stderr -Pattern '^SCRIPT ERROR|^ERROR:|^BROKEN |FAIL:')
    $passed = $finished -and $process.ExitCode -eq 0 -and $issues.Count -eq 0
    $script:results += [pscustomobject]@{ stage=$name; passed=$passed; exit_code=$process.ExitCode; timeout=-not $finished; log=$log }
    $script:results | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $evidence 'summary.json') -Encoding utf8
    if (-not $passed) { throw "Source stage failed: $name; evidence $evidence" }
    Write-Output ($name + ': PASS')
}
$base = @('--headless','--path',('"' + $project + '"'))
Invoke-SourceStage 'import' ($base + @('--import'))
Invoke-SourceStage 'compile' ($base + @('-s','res://tools/check_scripts_compile.gd'))
Invoke-SourceStage 'rules' ($base + @('-s','res://tests/run_all.gd'))
Invoke-SourceStage 'store' ($base + @('-s','res://tests/test_campaign_store.gd'))
$startup = if ($Graphics) { @('--path',('"' + $project + '"')) } else { $base }
Invoke-SourceStage 'main' ($startup + @('--quit-after','60'))
Write-Output ('Verified source files: ' + $hashes.Count)
Write-Output ('Evidence: ' + $evidence)
