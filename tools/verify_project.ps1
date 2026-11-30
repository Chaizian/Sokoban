param(
    [Parameter(Mandatory = $true)][string]$Godot,
    [switch]$Graphics,
    [ValidateRange(10, 300)][int]$TimeoutSeconds = 300,
    [string]$FromScript = ''
)
$ErrorActionPreference = 'Stop'
$projectDirectory = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$enginePath = (Resolve-Path -LiteralPath $Godot).Path
$version = (& $enginePath --version | Out-String).Trim()
if ($LASTEXITCODE -ne 0 -or $version -ne '4.7.2.stable.official.ed1daf0bf') {
    throw "Expected Godot 4.7.2.stable.official.ed1daf0bf; found: $version"
}
$runDirectory = Join-Path (Split-Path $projectDirectory -Parent) ('.dev-logs/verify_' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $runDirectory -Force | Out-Null
$isolatedAppData = Join-Path $runDirectory 'appdata'
New-Item -ItemType Directory -Path $isolatedAppData -Force | Out-Null
$checks = @(
    'tools/check_scripts_compile.gd',
    'tests/run_all.gd',
    'tests/test_voxel_core.gd',
    'tests/test_chapter01_voxel.gd',
    'tests/test_campaign_store.gd',
    'tests/test_boxworld.gd',
    'tests/test_resume_summary.gd',
    'tests/test_restore_job.gd',
    'tests/test_deferred_resume.gd',
    'tests/test_save_scaling.gd',
    'tests/test_background_save.gd',
    'tests/test_save_cache_handoff.gd',
    'tests/test_height_rules.gd',
    'tests/test_wall_climb.gd',
    'tests/test_spring_rules.gd',
    'tests/test_spring_data.gd',
    'tests/test_spring_editor.gd',
    'tests/test_ice_rules.gd',
    'tests/test_ice_data.gd',
    'tests/test_ice_editor.gd',
    'tests/test_portal_rules.gd',
    'tests/test_portal_data.gd',
    'tests/test_portal_editor.gd',
    'tests/test_glue_rules.gd',
    'tests/test_glue_data.gd',
    'tests/test_glue_editor.gd',
    'tests/test_group_ice.gd',
    'tests/test_group_portals.gd',
    'tests/test_glue_timer.gd',
    'tests/test_group_materials_data.gd',
    'tests/test_impact_rules.gd',
    'tests/test_impact_falls.gd',
    'tests/test_impact_editor.gd',
    'tests/test_water_rules.gd',
    'tests/test_water_data.gd',
    'tests/test_water_editor.gd',
    'tests/test_fire_rules.gd',
    'tests/test_fire_data.gd',
    'tests/test_fire_editor.gd',
    'tests/test_freeze_rules.gd',
    'tests/test_freeze_data.gd',
    'tests/test_freeze_editor.gd',
    'tests/test_magnet_rules.gd',
    'tests/test_magnet_data.gd',
    'tests/test_magnet_editor.gd',
    'tests/test_chapter03.gd',
    'tests/test_chapter04_first.gd',
    'tests/test_chapter04_second.gd',
    'tests/test_chapter04_third.gd',
    'tests/test_chapter04_editor.gd',
    'tests/test_chapter04_campaign.gd',
    'tests/test_tagged_goals.gd',
    'tests/test_tagged_editor.gd',
    'tests/test_weighted_boxes.gd',
    'tests/test_weighted_editor.gd',
    'tests/test_power_resources.gd',
    'tests/test_power_preview.gd',
    'tests/test_contextual_climbing.gd',
    'tests/test_explicit_controls.gd',
    'tests/test_automatic_mechanisms.gd',
    'tests/test_tutorial_guide.gd',
    'tests/test_chapter05.gd',
    'tests/test_chapter05_third.gd',
    'tests/test_chapter05_fourth.gd',
    'tests/test_command_preview.gd',
    'tests/test_auto_chains.gd',
    'tests/test_solution_witness.gd',
    'tests/test_action_feedback.gd',
    'tests/test_collapse_rules.gd',
    'tests/test_falling_rocks.gd',
    'tests/test_hazard_jets.gd',
    'tests/test_chapter02.gd',
    'tests/test_chapter02_new_controls.gd',
    'tests/test_chapter02_migration.gd',
    'tests/test_chapter03_new_controls.gd',
    'tests/test_chapter04_new_controls.gd',
    'tests/test_chapter03_migration.gd',
    'tests/test_chapter04_migration.gd',
    'tests/test_editor_document.gd',
    'tests/test_build_mode.gd',
    'tests/editor_data_safety.gd',
    'tests/test_level_solver.gd',
    'tests/test_custom_scores.gd'
    'tests/test_terrain_markers.gd'
)
if ($Graphics) {
    $checks += @('tests/app_smoke.gd', 'tests/chapter02_ui_smoke.gd', 'tests/editor_ui_smoke.gd', 'tests/jets_ui_smoke.gd', 'tests/simplified_controls.gd', 'tests/spring_ui_smoke.gd', 'tests/ice_ui_smoke.gd', 'tests/portal_ui_smoke.gd', 'tests/witness_ui_smoke.gd', 'tests/glue_ui_smoke.gd', 'tests/chapter03_ui_smoke.gd', 'tests/group_materials_ui_smoke.gd', 'tests/impact_ui_smoke.gd', 'tests/water_ui_smoke.gd', 'tests/fire_ui_smoke.gd', 'tests/freeze_ui_smoke.gd', 'tests/magnet_ui_smoke.gd', 'tests/chapter04_first_ui_smoke.gd', 'tests/chapter04_second_ui_smoke.gd', 'tests/chapter04_third_ui_smoke.gd')
}
$graphicsOnly = @('tests/chapter04_campaign_ui.gd', 'tests/tagged_goals_ui.gd', 'tests/weighted_boxes_ui.gd', 'tests/power_resources_ui.gd', 'tests/contextual_climbing_ui.gd', 'tests/explicit_controls_ui.gd')
if ($Graphics) { $checks += $graphicsOnly }
if ($Graphics) { $checks += 'tests/automatic_mechanisms_ui.gd'; $graphicsOnly += 'tests/automatic_mechanisms_ui.gd' }
if ($Graphics) { $checks += @('tests/clarity_ui.gd','tests/preview_ui.gd','tests/editor_workspace_ui.gd'); $graphicsOnly += @('tests/clarity_ui.gd','tests/preview_ui.gd','tests/editor_workspace_ui.gd') }
if ($Graphics) { $checks += 'tests/polish_ui.gd'; $graphicsOnly += 'tests/polish_ui.gd' }
if ($Graphics) { $checks += 'tests/assets_visual_smoke.gd'; $graphicsOnly += 'tests/assets_visual_smoke.gd' }
if ($Graphics) { $checks += 'tests/chapter05_ui.gd'; $graphicsOnly += 'tests/chapter05_ui.gd' }
if ($Graphics) { $checks += 'tests/save_frame_profile.gd'; $graphicsOnly += 'tests/save_frame_profile.gd' }
if ($Graphics) { $checks += 'tests/background_save_ui.gd'; $graphicsOnly += 'tests/background_save_ui.gd' }
if ($Graphics) { $checks += 'tests/demo_menu_ui.gd'; $graphicsOnly += 'tests/demo_menu_ui.gd' }
if ($Graphics) { $checks += @('tests/settings_menu_v2.gd','tests/editor_palette_access_ui.gd','tests/player_guidance_ui.gd'); $graphicsOnly += @('tests/settings_menu_v2.gd','tests/editor_palette_access_ui.gd','tests/player_guidance_ui.gd') }
if ($Graphics) { $checks += @('tests/demo_navigation_polish_ui.gd','tests/editor_canvas_navigation_ui.gd','tests/demo_visual_quality.gd'); $graphicsOnly += @('tests/demo_navigation_polish_ui.gd','tests/editor_canvas_navigation_ui.gd','tests/demo_visual_quality.gd') }
if ($Graphics) { $checks += 'tests/demo_play_polish_ui.gd'; $graphicsOnly += 'tests/demo_play_polish_ui.gd' }
if ($Graphics) { $checks += 'tests/terrain_readability_ui.gd'; $graphicsOnly += 'tests/terrain_readability_ui.gd' }
if ($Graphics) { $checks += 'tests/demo_continue_safety_ui.gd'; $graphicsOnly += 'tests/demo_continue_safety_ui.gd' }
if ($Graphics) { $checks += 'tests/editor_shortcuts_ui.gd'; $graphicsOnly += 'tests/editor_shortcuts_ui.gd' }
if ($Graphics) { $checks += 'tests/game_shortcut_isolation_ui.gd'; $graphicsOnly += 'tests/game_shortcut_isolation_ui.gd' }
if ($Graphics) { $checks += @('tests/settings_first_use_ui.gd','tests/window_settings_geometry_ui.gd','tests/editor_overview_ui.gd','tests/inspection_readability_ui.gd','tests/inspection_mechanisms_ui.gd'); $graphicsOnly += @('tests/settings_first_use_ui.gd','tests/window_settings_geometry_ui.gd','tests/editor_overview_ui.gd','tests/inspection_readability_ui.gd','tests/inspection_mechanisms_ui.gd') }
if ($Graphics) { $checks += 'tests/inspection_glue_ui.gd'; $graphicsOnly += 'tests/inspection_glue_ui.gd' }
if ($Graphics) { $checks += 'tests/editor_file_dialog_ui.gd'; $graphicsOnly += 'tests/editor_file_dialog_ui.gd' }
if ($Graphics) { $checks += 'tests/restore_loading_ui.gd'; $graphicsOnly += 'tests/restore_loading_ui.gd' }
if ($Graphics) { $checks += 'tests/deferred_resume_ui.gd'; $graphicsOnly += 'tests/deferred_resume_ui.gd' }
if ($Graphics) { $checks += 'tests/quit_save_failure_ui.gd'; $graphicsOnly += 'tests/quit_save_failure_ui.gd' }
if ($Graphics) { $checks += 'tests/hud_visual_polish_ui.gd'; $graphicsOnly += 'tests/hud_visual_polish_ui.gd' }
if ($Graphics) { $checks += 'tests/boxworld_ui.gd'; $graphicsOnly += 'tests/boxworld_ui.gd' }
if ($Graphics) { $checks += 'tests/classic_selection_polish_ui.gd'; $graphicsOnly += 'tests/classic_selection_polish_ui.gd' }
if ($Graphics) { $checks += 'tests/onboarding_result_feedback_ui.gd'; $graphicsOnly += 'tests/onboarding_result_feedback_ui.gd' }
if ($FromScript -ne '') {
    $startIndex = [array]::IndexOf($checks, $FromScript)
    if ($startIndex -lt 0) { throw "Unknown check for this invocation: $FromScript" }
    $checks = @($checks | Select-Object -Skip $startIndex)
}
$results = @()
foreach ($script in $checks) {
    $name = [IO.Path]::GetFileNameWithoutExtension($script)
    $log = Join-Path $runDirectory ($name + '.log')
    $arguments = @('--path', ('"' + $projectDirectory + '"'), '--log-file', ('"' + $log + '"'), '-s', ('"res://' + $script + '"'))
    if ($script -eq 'tests/save_frame_profile.gd') { $arguments += @('--', '--background') }
    if ($script -in @('tests/test_tagged_editor.gd', 'tests/test_weighted_editor.gd')) { $arguments += @('--', '--playable') }
    if ($script -notin $graphicsOnly -and $script -notin @('tests/app_smoke.gd', 'tests/chapter02_ui_smoke.gd', 'tests/editor_ui_smoke.gd', 'tests/jets_ui_smoke.gd', 'tests/simplified_controls.gd', 'tests/spring_ui_smoke.gd', 'tests/ice_ui_smoke.gd', 'tests/portal_ui_smoke.gd', 'tests/witness_ui_smoke.gd', 'tests/glue_ui_smoke.gd', 'tests/chapter03_ui_smoke.gd', 'tests/group_materials_ui_smoke.gd', 'tests/impact_ui_smoke.gd', 'tests/water_ui_smoke.gd', 'tests/fire_ui_smoke.gd', 'tests/freeze_ui_smoke.gd', 'tests/magnet_ui_smoke.gd', 'tests/chapter04_first_ui_smoke.gd', 'tests/chapter04_second_ui_smoke.gd', 'tests/chapter04_third_ui_smoke.gd')) {
        $arguments = @('--headless') + $arguments
    }
    $watch = [Diagnostics.Stopwatch]::StartNew()
    # 子进程的user://必须留在本轮证据目录，避免真实玩家目录权限与其他聊天测试互相影响。
    $previousAppData = $env:APPDATA
    try {
        $env:APPDATA = $isolatedAppData
        $process = Start-Process -FilePath $enginePath -ArgumentList $arguments -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $runDirectory ($name + '.stdout')) -RedirectStandardError (Join-Path $runDirectory ($name + '.stderr'))
    } finally {
        $env:APPDATA = $previousAppData
    }
    $finished = $process.WaitForExit($TimeoutSeconds * 1000)
    if (-not $finished) { $process.Kill(); $process.WaitForExit() }
    $watch.Stop()
    $process.Refresh()
    $code = if ($finished) { $process.ExitCode } else { -1 }
    $issues = @()
    foreach ($path in @($log, (Join-Path $runDirectory ($name + '.stderr')))) {
        if (Test-Path -LiteralPath $path) {
            $issues += @(Select-String -LiteralPath $path -Pattern '^SCRIPT ERROR|^ERROR:|^BROKEN |FAIL:')
        }
    }
    $passed = $finished -and $code -eq 0 -and $issues.Count -eq 0
    $results += [pscustomobject]@{ script = $script; passed = $passed; exit_code = $code; timeout = -not $finished; elapsed_ms = $watch.ElapsedMilliseconds; log = $log }
    $results | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $runDirectory 'summary.json') -Encoding UTF8
    Write-Output ("{0}: {1}" -f $name, $(if ($passed) { 'PASS' } else { 'FAIL' }))
    if (-not $passed) { throw "Check failed; inspect $runDirectory" }
}
Write-Output ("Verified {0} entries. Evidence: {1}" -f $results.Count, $runDirectory)
