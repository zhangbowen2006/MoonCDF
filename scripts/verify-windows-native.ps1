param([switch]$Registry)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
Push-Location $projectRoot
try {
    $vswherePath = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
    if (-not (Test-Path -LiteralPath $vswherePath)) { throw 'MSVC discovery requires vswhere and Visual Studio C++ tools' }
    $visualStudioRoot = & $vswherePath -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if ($LASTEXITCODE -ne 0 -or -not $visualStudioRoot) { throw 'No Visual Studio C++ toolchain found' }
    $vcvarsScript = Join-Path $visualStudioRoot 'VC/Auxiliary/Build/vcvars64.bat'
    if (-not (Test-Path -LiteralPath $vcvarsScript)) { throw 'vcvars64.bat is missing' }
    # Import into this process only. Never print or persist cmd's complete
    # environment, which may contain CI credentials unrelated to compilation.
    # Use the raw cmd command line: Windows PowerShell and pwsh otherwise quote
    # nested native arguments differently when the VS path contains spaces.
    $compilerStart = New-Object System.Diagnostics.ProcessStartInfo
    $compilerStart.FileName = $env:ComSpec
    $compilerStart.Arguments = '/d /s /c ""' + $vcvarsScript + '" >nul && set"'
    $compilerStart.UseShellExecute = $false
    $compilerStart.CreateNoWindow = $true
    $compilerStart.RedirectStandardOutput = $true
    $compilerStart.RedirectStandardError = $true
    $compilerProcess = [System.Diagnostics.Process]::Start($compilerStart)
    try {
        $stdoutTask = $compilerProcess.StandardOutput.ReadToEndAsync()
        $stderrTask = $compilerProcess.StandardError.ReadToEndAsync()
        $compilerProcess.WaitForExit()
        $compilerOutput = $stdoutTask.GetAwaiter().GetResult()
        $compilerError = $stderrTask.GetAwaiter().GetResult()
        if ($compilerProcess.ExitCode -ne 0) { throw ('Failed to initialize MSVC and Windows SDK: ' + $compilerError) }
        $compilerEnvironment = $compilerOutput -split '\r?\n'
    } finally { $compilerProcess.Dispose() }
    foreach ($entry in $compilerEnvironment) {
        if ($entry -match '^([^=]+)=(.*)$') {
            [Environment]::SetEnvironmentVariable($Matches[1], $Matches[2], 'Process')
        }
    }
    $env:MOON_CC = 'cl.exe'
    Get-Command cl.exe -CommandType Application -ErrorAction Stop | Out-Null
    if (-not $env:WindowsSdkDir -or -not $env:LIB -or -not $env:INCLUDE) {
        throw 'MSVC requires Windows SDK, LIB and INCLUDE'
    }
    & python scripts/verify-host-evidence.py --group windows-native
    if ($LASTEXITCODE -ne 0) { throw 'Windows Native source/package verification failed' }
    if ($Registry) {
        & python scripts/verify-host-evidence.py --group windows-registry
        if ($LASTEXITCODE -ne 0) { throw 'Windows Native registry verification failed' }
    }
} finally { Pop-Location }
