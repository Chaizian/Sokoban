param(
    [Parameter(Mandatory = $true)][string]$BuildDirectory,
    [Parameter(Mandatory = $true)][string]$Destination,
    [string]$Version = '0.1.0'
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
if ((& git -C $project status --porcelain | Out-String).Trim()) { throw 'Freeze source to a clean commit before packaging' }
New-Item -ItemType Directory -Path $target -Force | Out-Null
foreach ($file in @('KuroSokoban.exe','KuroSokoban.pck','ENGINE-LICENSES.txt')) { Copy-Item -LiteralPath (Join-Path $build $file) -Destination $target }
Copy-Item -LiteralPath (Join-Path $project 'assets/fonts/OFL.txt') -Destination (Join-Path $target 'FONT-OFL.txt')
Copy-Item -LiteralPath (Join-Path $project 'assets/fonts/source.json') -Destination (Join-Path $target 'FONT-SOURCE.json')
Copy-Item -LiteralPath (Join-Path $project 'docs/demo-play.md') -Destination (Join-Path $target '试玩说明.md')
Copy-Item -LiteralPath (Join-Path $project 'docs/demo-playtest.md') -Destination (Join-Path $target '试玩反馈表.md')
[ordered]@{ version=$Version; source_commit=$commit; engine='4.7.2.stable.official.ed1daf0bf'; platform='Windows x64'; renderer='Mobile / D3D12'; chapters=5; levels=17; external_playtest='pending_user'; built_utc=[DateTime]::UtcNow.ToString('o') } | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $target 'VERSION.json') -Encoding utf8
$sums = foreach ($file in Get-ChildItem -LiteralPath $target -File | Sort-Object Name) { '{0}  {1}' -f (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant(), $file.Name }
$sums | Set-Content -LiteralPath (Join-Path $target 'SHA256SUMS.txt') -Encoding utf8
Compress-Archive -LiteralPath $target -DestinationPath $archive -CompressionLevel Optimal
('{0}  {1}' -f (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant(), [IO.Path]::GetFileName($archive)) | Set-Content -LiteralPath ($archive+'.sha256') -Encoding utf8
Write-Output ('Demo folder: ' + $target)
Write-Output ('Demo archive: ' + $archive)
