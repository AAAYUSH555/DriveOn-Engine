param([Parameter(Mandatory)][string]$Label, [string[]]$Cases = @('4','12','4r','12r'), [string]$Editor='', [string]$Lab=$PSScriptRoot)
$ErrorActionPreference = 'Stop'
$base=Split-Path -Parent $PSScriptRoot
if (!$Editor) {$Editor = Join-Path $base 'bin\godot.windows.editor.x86_64.llvm.driveon.mono.exe'}
$folder=Join-Path $base '.driveon\profiles'
New-Item -ItemType Directory -Force -Path $folder | Out-Null
$saved = @{}
foreach ($name in 'DOTNET_ROOT','PATH','APPDATA','LOCALAPPDATA','DRIVEON_PROFILE') {
    $saved[$name] = [Environment]::GetEnvironmentVariable($name, 'Process')
}
try {
    $env:DOTNET_ROOT="$env:LOCALAPPDATA\Microsoft\dotnet"
    $env:PATH="$env:DOTNET_ROOT;$env:PATH"
    $env:APPDATA="$folder\userdata"
    $env:LOCALAPPDATA="$folder\userdata\local"
    foreach ($case in $Cases) {
        if ($case -notmatch '^(4|12)r?f?$' -or $Label -notmatch '^[a-zA-Z0-9_-]+$') {throw 'Invalid profile label or case'}
        $n = [int]($case -replace '[^0-9]','')
        $prefix = "$folder\$Label-$case"
        $env:DRIVEON_PROFILE = "$prefix.csv"
        $mode = if ($case.Contains('r')) { '--windowed --position -2500,0 --resolution 960x540 --disable-vsync --fixed-fps 30' } else {'--headless --fixed-fps 120'}
        $flag = if ($case.Contains('f')) {'full'} else {''}
        $argsList = "--path . $mode --script res://profile.gd --quit-after 4000 -- $n $flag"
        $p = Start-Process -FilePath $Editor -ArgumentList $argsList -WorkingDirectory $Lab -WindowStyle Hidden -RedirectStandardOutput "$prefix.log" -RedirectStandardError "$prefix.err" -PassThru
        if (!$p.WaitForExit(300000)) { $p.Kill(); throw "Timeout $case" }
        $log=Get-Content "$prefix.log"
        if ($p.ExitCode -or !(Test-Path "$prefix.csv") -or (Select-String -Path "$prefix.err" -Pattern 'ERROR:') -or !($log -contains 'BENCH_DONE')) {
            Get-Content "$prefix.err" -TotalCount 12
            throw "Benchmark failed $case"
        }
        "$case completed  $($log[-2])"
    }
} finally {
    foreach ($name in $saved.Keys) {
        [Environment]::SetEnvironmentVariable($name, $saved[$name], 'Process')
    }
}
