param(
    [Parameter(Mandatory = $true)][string]$BuildDirectory,
    [Parameter(Mandatory = $true)][string]$Destination,
    [string]$Version = '0.1.0',
    [switch]$Preview
)
$ErrorActionPreference = 'Stop'
if ($Version -notmatch '^[0-9A-Za-z.-]+$') { throw 'Invalid version' }
$project = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$build = (Resolve-Path -LiteralPath $BuildDirectory).Path
$destinationRoot = [IO.Path]::GetFullPath($Destination)
$target = Join-Path $destinationRoot ('KuroSokoban-Demo-' + $Version)
$archive = $target + '.zip'
if ((Test-Path -LiteralPath $target) -or (Test-Path -LiteralPath $archive)) { throw 'Release already exists; choose another version or destination' }
foreach ($file in @('KuroSokoban.exe','KuroSokoban.pck','ENGINE-LICENSES.txt')) {
    if (-not (Test-Path -LiteralPath (Join-Path $build $file) -PathType Leaf)) { throw "Missing build file: $file" }
}
$commit = (& git -C $project rev-parse HEAD | Out-String).Trim()
if ($LASTEXITCODE -ne 0) { throw 'No frozen source commit' }
$dirty = [bool]((& git -C $project status --porcelain | Out-String).Trim())
if ($dirty -and -not $Preview) { throw 'Freeze source to a clean commit before packaging' }
if ($Preview -and -not $Version.EndsWith('-preview')) { throw 'Preview output must carry the -preview version suffix' }
$snapshot = [ordered]@{}
if ($Preview) {
    $verifiedSource = Join-Path (Split-Path $build -Parent) 'game'
    if (-not (Test-Path -LiteralPath (Join-Path $verifiedSource 'project.godot'))) { throw 'Preview requires an isolated verified build source' }
    $projectManifest = Join-Path (Split-Path $build -Parent) 'SOURCE-PROJECT.sha256'
    $projectHash = (Get-FileHash -LiteralPath (Join-Path $project 'project.godot') -Algorithm SHA256).Hash.ToLowerInvariant()
    if (-not (Test-Path -LiteralPath $projectManifest) -or (Get-Content -LiteralPath $projectManifest -Raw).Trim() -ne $projectHash) { throw 'Project configuration changed since verification, or the original project manifest is missing; rebuild first' }
    $snapshot['project.godot'] = $projectHash
    foreach ($folder in @('scripts','scenes','data','assets')) {
        foreach ($file in Get-ChildItem -LiteralPath (Join-Path $project $folder) -Recurse -File | Where-Object { $_.Extension -ne '.uid' } | Sort-Object FullName) {
            $relative = $file.FullName.Substring($project.Length + 1)
            $copy = Join-Path $verifiedSource $relative
            $hash = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
            if (-not (Test-Path -LiteralPath $copy) -or (Get-FileHash -LiteralPath $copy -Algorithm SHA256).Hash.ToLowerInvariant() -ne $hash) { throw ('Runtime changed since verification: ' + $relative) }
            $snapshot[$relative.Replace('\','/')] = $hash
        }
    }
}
New-Item -ItemType Directory -Path $target -Force | Out-Null
foreach ($file in @('KuroSokoban.exe','KuroSokoban.pck','ENGINE-LICENSES.txt')) { Copy-Item -LiteralPath (Join-Path $build $file) -Destination $target }
Copy-Item -LiteralPath (Join-Path $project 'assets/fonts/OFL.txt') -Destination (Join-Path $target 'FONT-OFL.txt')
Copy-Item -LiteralPath (Join-Path $project 'assets/fonts/source.json') -Destination (Join-Path $target 'FONT-SOURCE.json')
Copy-Item -LiteralPath (Join-Path $project 'docs/demo-play.md') -Destination (Join-Path $target '试玩说明.md')
Copy-Item -LiteralPath (Join-Path $project 'docs/demo-playtest.md') -Destination (Join-Path $target '试玩反馈表.md')
$sourceCommit = if ($dirty) { $null } else { $commit }
if ($Preview) { $snapshot | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $target 'SOURCE-SNAPSHOT.json') -Encoding utf8 }
[ordered]@{ version=$Version; source_commit=$sourceCommit; base_commit=$commit; working_tree_preview=$dirty;  engine='4.7.2.stable.official.ed1daf0bf'; platform='Windows x64'; renderer='Mobile / D3D12'; chapters=5; levels=17; external_playtest='pending_user'; built_utc=[DateTime]::UtcNow.ToString('o') } | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $target 'VERSION.json') -Encoding utf8
$sums = foreach ($file in Get-ChildItem -LiteralPath $target -File | Sort-Object Name) { '{0}  {1}' -f (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant(), $file.Name }
$sums | Set-Content -LiteralPath (Join-Path $target 'SHA256SUMS.txt') -Encoding utf8
Compress-Archive -LiteralPath $target -DestinationPath $archive -CompressionLevel Optimal
('{0}  {1}' -f (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant(), [IO.Path]::GetFileName($archive)) | Set-Content -LiteralPath ($archive+'.sha256') -Encoding utf8
Write-Output ('Demo folder: ' + $target)
Write-Output ('Demo archive: ' + $archive)
