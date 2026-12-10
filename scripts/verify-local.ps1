param([switch]$Browser, [switch]$PublicSample)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
Push-Location $projectRoot
try {
    New-Item -ItemType Directory -Path generated/verification -Force | Out-Null
    $verificationLog = Join-Path $projectRoot ('generated/verification/' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.log')
    function Invoke-MoonCDFCheck([string]$executable, [string[]]$commandArgs) {
        ('COMMAND ' + $executable + ' ' + ($commandArgs -join ' ')) | Tee-Object -FilePath $verificationLog -Append
        Get-Command $executable -CommandType Application -ErrorAction Stop | Out-Null
        $previousErrorPreference = $ErrorActionPreference
        try {
            # Windows PowerShell 5.1 wraps native stderr in error records even
            # when the executable exits successfully. Judge the exit code.
            $ErrorActionPreference = 'Continue'
            $commandOutput = & $executable @commandArgs 2>&1
            $commandExitCode = $LASTEXITCODE
        } finally {
            $ErrorActionPreference = $previousErrorPreference
        }
        $commandOutput | ForEach-Object { $_.ToString() } | Tee-Object -FilePath $verificationLog -Append
        if ($commandExitCode -ne 0) { throw ('Failed: ' + $executable + ' ' + ($commandArgs -join ' ')) }
    }
    $pythonExecutable = if (Test-Path generated/venv/Scripts/python.exe) { Join-Path $projectRoot 'generated/venv/Scripts/python.exe' } else { 'python' }
    Invoke-MoonCDFCheck $pythonExecutable @('scripts/test-host-evidence.py')
    Invoke-MoonCDFCheck 'moon' @('fmt','--check')
    Invoke-MoonCDFCheck 'moon' @('check','--target','all','--deny-warn')
    foreach ($target in @('js','wasm','wasm-gc')) {
        Invoke-MoonCDFCheck 'moon' @('test','--target',$target,'--deny-warn')
    }
    Invoke-MoonCDFCheck 'moon' @('run','cmd/demo')
    Invoke-MoonCDFCheck 'node' @('scripts/build.mjs')
    Invoke-MoonCDFCheck 'node' @('--test','tests/build.test.mjs','tests/cli.test.mjs','tests/sdk.test.mjs','tests/cf-validity.test.mjs','tests/float-validity.test.mjs','tests/numeric-016.test.mjs')
    Invoke-MoonCDFCheck 'node' @('examples/scenarios.mjs','js')
    Invoke-MoonCDFCheck 'node' @('examples/scenarios.mjs','wasm-gc')
    Invoke-MoonCDFCheck 'node' @('tests/falsification.mjs')
    Invoke-MoonCDFCheck $pythonExecutable @('scripts/verify-distribution-licenses.py')
    Invoke-MoonCDFCheck $pythonExecutable @('scripts/test-license-gate.py')
    Invoke-MoonCDFCheck $pythonExecutable @('scripts/verify-external.py')
    Invoke-MoonCDFCheck $pythonExecutable @('scripts/verify-float-fixtures.py')
    Invoke-MoonCDFCheck $pythonExecutable @('scripts/verify-numeric-oracle.py')
    Invoke-MoonCDFCheck $pythonExecutable @('scripts/generate-large-file-tests.py')
    Invoke-MoonCDFCheck 'node' @('--max-old-space-size=2048','tests/large-files.mjs')
    if ($PublicSample) { Invoke-MoonCDFCheck $pythonExecutable @('scripts/verify-public-sample.py') }
    if ($Browser) { Invoke-MoonCDFCheck $pythonExecutable @('tests/browser.py') }
    Invoke-MoonCDFCheck 'moon' @('package')
    Invoke-MoonCDFCheck $pythonExecutable @('scripts/test-package.py')
    Invoke-MoonCDFCheck $pythonExecutable @('scripts/compare-ecosystem.py')
    Invoke-MoonCDFCheck $pythonExecutable @('scripts/source-metrics.py')
    Write-Output ('Complete: ' + $verificationLog)
} finally { Pop-Location }
