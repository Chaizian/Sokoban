param(
    [Parameter(Mandatory = $true)][string]$RuntimeDirectory,
    [Parameter(Mandatory = $true)][string]$Destination
)
$ErrorActionPreference = 'Stop'
$project = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$runtime = (Resolve-Path -LiteralPath $RuntimeDirectory).Path
$versionInfo = Get-Content -LiteralPath (Join-Path $runtime 'VERSION.json') -Raw | ConvertFrom-Json
$version = [string]$versionInfo.version
if ($version -notmatch '^[0-9A-Za-z.-]+$') { throw 'Invalid runtime version' }
$manifest = Get-Content -LiteralPath (Join-Path $runtime 'SOURCE-SNAPSHOT.json') -Raw | ConvertFrom-Json -AsHashtable
if (-not $manifest.ContainsKey('project.godot')) { throw 'Runtime has no original project manifest' }
$target = Join-Path ([IO.Path]::GetFullPath($Destination)) ('KuroSokoban-source-' + $version)
$archive = $target + '.zip'
if ((Test-Path -LiteralPath $target) -or (Test-Path -LiteralPath $archive)) { throw 'Source release already exists; choose another destination' }

# 只封装Git可见源码；先验证与已测运行包一致，防止把新源码配旧EXE。
function Assert-RuntimeSnapshot([string]$root) {
    foreach ($relative in $manifest.Keys) {
        $path = [IO.Path]::GetFullPath((Join-Path $root $relative))
        if (-not $path.StartsWith($root + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) { throw "Unsafe manifest path: $relative" }
        if (-not (Test-Path -LiteralPath $path -PathType Leaf) -or (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant() -ne $manifest[$relative]) { throw "Runtime snapshot mismatch: $relative" }
    }
    # 新增运行文件同样必须有摘要，不能遗漏在旧清单之外。
    foreach ($folder in @('scripts','scenes','data','assets')) {
        foreach ($file in Get-ChildItem -LiteralPath (Join-Path $root $folder) -Recurse -File | Where-Object { $_.Extension -ne '.uid' }) {
            $relative = $file.FullName.Substring($root.Length + 1).Replace('\','/')
            if (-not $manifest.ContainsKey($relative)) { throw "Runtime file missing from manifest: $relative" }
        }
    }
}
Assert-RuntimeSnapshot $project
$files = @(& git -C $project -c core.quotepath=false ls-files --cached --others --exclude-standard)
if ($LASTEXITCODE -ne 0 -or $files.Count -eq 0) { throw 'Cannot enumerate source files' }
$allowedRoots = @('scripts','scenes','data','assets','tests','tools','docs','.github')
$allowedFiles = @('project.godot','README.md','AGENTS.md','export_presets.cfg','icon.svg','icon.svg.import','.gitignore','.gitattributes','.editorconfig','LICENSE','LICENSE.md','NOTICE')
$sourceFiles = @($files | Sort-Object -Unique | Where-Object {
    $relative = $_.Replace('\','/')
    ($relative.Split('/')[0] -in $allowedRoots -or $relative -in $allowedFiles) -and
    $relative -notmatch '(^|/)(\.git|\.godot|\.dev-logs|\.dev-checks|node_modules)(/|$)' -and
    $relative -notmatch '\.(exe|pck|log|tmp|zip)$'
})
$baseCommit = (& git -C $project rev-parse HEAD | Out-String).Trim()
if ($LASTEXITCODE -ne 0 -or $baseCommit -ne $versionInfo.base_commit) { throw 'Source base differs from runtime package' }
$dirty = [bool]((& git -C $project status --porcelain | Out-String).Trim())
New-Item -ItemType Directory -Path $target | Out-Null
$hashes = [ordered]@{}
foreach ($relative in $sourceFiles) {
    $source = [IO.Path]::GetFullPath((Join-Path $project $relative))
    if (-not $source.StartsWith($project + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) { throw "Unsafe source path: $relative" }
    $copy = Join-Path $target $relative
    New-Item -ItemType Directory -Path (Split-Path $copy -Parent) -Force | Out-Null
    Copy-Item -LiteralPath $source -Destination $copy
    $hashes[$relative.Replace('\','/')] = (Get-FileHash -LiteralPath $copy -Algorithm SHA256).Hash.ToLowerInvariant()
}
Assert-RuntimeSnapshot $target
Copy-Item -LiteralPath (Join-Path $runtime 'SOURCE-SNAPSHOT.json') -Destination (Join-Path $target 'RUNTIME-SNAPSHOT.json')
$hashes | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $target 'SOURCE-FILES.json') -Encoding utf8
[ordered]@{ version=$version; engine=$versionInfo.engine; base_commit=$baseCommit; source_commit=$(if ($dirty) { $null } else { $baseCommit }); working_tree_preview=$dirty; source_files=$sourceFiles.Count; runtime_package=[IO.Path]::GetFileName($runtime); created_utc=[DateTime]::UtcNow.ToString('o') } | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $target 'BUILD-INFO.json') -Encoding utf8
# Compress-Archive会跳过Windows Hidden文件，包括本工程的.editorconfig。
# .NET按整个目录创建ZIP，保留必要配置，并由独立解压摘要检查兜底。
[IO.Compression.ZipFile]::CreateFromDirectory($target, $archive, [IO.Compression.CompressionLevel]::Optimal, $true)
('{0}  {1}' -f (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant(), [IO.Path]::GetFileName($archive)) | Set-Content -LiteralPath ($archive + '.sha256') -Encoding utf8
Write-Output ('Source archive: ' + $archive)
Write-Output ('Source files: ' + $sourceFiles.Count)
