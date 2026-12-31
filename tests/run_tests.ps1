# Runs every gameplay suite headless and in parallel, the longest first. Exit code 0 = all passed.
param([string[]]$Suites = @('swap_bay', 'road_trip', 'road_life', 'road_save', 'actions', 'actions+third', 'actions_work', 'actions_work+third', 'third_person', 'wheels+third', 'fluids+third', 'battery+third', 'station+third', 'interact+third', 'seat', 'first_person', 'character', 'models', 'houses', 'broken_save', 'guards', 'gamepad', 'pad_menus', 'main_menu', 'controls', 'swap_body', 'swap_corners', 'upgrades', 'traffic_1', 'traffic_3', 'traffic_4', 'people_1', 'traffic_2', 'people_2',
        'weather', 'dealer', 'job_by_hand', 'traffic_meets', 'swap_under', 'station', 'world', 'player', 'interact', 'entry',
        'drive', 'topspeed', 'handling', 'surfaces', 'offroad', 'offroad@finch_900', 'offroad@bison_4x4', 'offroad@harrier_gt', 'hazards', 'hazards_drive', 'hazards_drive@finch_900', 'hazards_drive@bison_4x4', 'hazards_drive@harrier_gt', 'find_brakes', 'find_brakes@harrier_gt', 'crash', 'manual', 'start', 'fuel', 'oil', 'cooling',
        'electrical', 'wear', 'damage', 'effects', 'persist', 'perf', 'inventory', 'battery', 'wheels', 'fluids',
        'unfitted', 'money', 'shop', 'jobs', 'persist_jobs', 'career', 'persist_career', 'people_meet', 'shelter', 'daylight',
        'signals', 'city', 'art', 'looks', 'graphics', 'bodies', 'persist_world', 'model@finch_900', 'model@marlin_1300', 'model@bison_4x4', 'model@harrier_gt', 'swap_bay@finch_900', 'swap_bay@bison_4x4', 'swap_bay@harrier_gt',
        'swap_body@finch_900', 'swap_body@bison_4x4', 'swap_body@harrier_gt', 'swap_under@finch_900', 'swap_under@bison_4x4', 'swap_under@harrier_gt', 'swap_corners@finch_900', 'swap_corners@bison_4x4', 'swap_corners@harrier_gt', 'cost'),
      [int]$TimeoutSeconds = 240, [int]$MaxParallel = [Math]::Max(2, [int]([Environment]::ProcessorCount / 2)))
$root = Split-Path $PSScriptRoot -Parent
$godot = Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages" -Recurse -Filter 'Godot*win64_console.exe' -ErrorAction SilentlyContinue |
    Select-Object -First 1 -ExpandProperty FullName
if (-not $godot) { $godot = (Get-Command godot_console, godot -ErrorAction Stop | Select-Object -First 1).Source }
$logs = Join-Path $env:TEMP "car_sim_tests_$PID"
New-Item -ItemType Directory -Force $logs | Out-Null
$clock = [Diagnostics.Stopwatch]::StartNew()
$import = Start-Process $godot "--headless --path `"$root`" --import" -PassThru -Wait -WindowStyle Hidden -RedirectStandardOutput "$logs\import.txt" -RedirectStandardError "$logs\import.err"
$queue = [Collections.Queue]::new($Suites); $running = @(); $failed = @()
while ($queue.Count -or $running.Count) {
    # 'cost' measures time, so it runs when nothing else does
    while ($queue.Count -and $running.Count -lt $MaxParallel -and $running.Name -notcontains 'cost' -and -not ($queue.Peek() -eq 'cost' -and $running.Count)) {
        $name = $queue.Dequeue()
        $p = Start-Process $godot "--headless --fixed-fps 120 --path `"$root`" res://tests/test_runner.tscn -- --suite=$name" -PassThru -WindowStyle Hidden -RedirectStandardOutput "$logs\$name.txt" -RedirectStandardError "$logs\$name.err"
        $null = $p.Handle
        $running += [pscustomobject]@{ Name = $name; Process = $p; Started = $clock.Elapsed.TotalSeconds }
    }
    Start-Sleep -Milliseconds 200
    $still = @()
    foreach ($job in $running) {
        $age = $clock.Elapsed.TotalSeconds - $job.Started
        # A script error stops the suite for good, so there is no point in waiting for the timeout
        $broken = Select-String -Path "$logs\$($job.Name).err" -Pattern 'SCRIPT ERROR|Failed to load script' -Quiet
        if (-not $job.Process.HasExited -and $age -lt $TimeoutSeconds -and -not $broken) { $still += $job; continue }
        $timedOut = -not $job.Process.HasExited
        if ($timedOut) { taskkill /PID $job.Process.Id /T /F 2>$null | Out-Null }
        "== $($job.Name) ($([int]$age) s)"
        Get-Content "$logs\$($job.Name).txt" | Where-Object { $_ -match '^\s+(ok|FAIL)|^RESULT' }
        $errors = Get-Content "$logs\$($job.Name).err", "$logs\$($job.Name).txt" | Where-Object { $_ -match 'ERROR' } | Select-Object -Unique -First 12
        $errors
        if ($timedOut) { "TIMEOUT" }
        if ($timedOut -or $errors -or $job.Process.ExitCode -ne 0) { $failed += $job.Name }
    }
    $running = $still
}
Remove-Item -Recurse -Force $logs
"TOTAL $([int]$clock.Elapsed.TotalSeconds) s. " + $(if ($failed) { "FAILED: $($failed -join ', ')" } else { "All $($Suites.Count) suites passed." })
exit [int]($failed.Count -gt 0)
