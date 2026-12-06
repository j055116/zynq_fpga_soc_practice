[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$compiler = Get-Command iverilog -CommandType Application -ErrorAction Stop
$runtime = Get-Command vvp -CommandType Application -ErrorAction Stop
$buildDir = Join-Path $PSScriptRoot 'build'
$sources = @(
    (Join-Path $PSScriptRoot 'axis_fifo.v')
    (Join-Path $PSScriptRoot 'tb_axis_fifo.v')
)

$null = New-Item -ItemType Directory -Path $buildDir -Force
Push-Location -LiteralPath $buildDir
try {
    & $compiler.Source -g2012 -Wall -s tb_axis_fifo -o sim.vvp @sources
    if ($LASTEXITCODE -ne 0) {
        throw "Icarus Verilog compilation failed (exit code $LASTEXITCODE)."
    }

    if (Test-Path -LiteralPath axis_fifo.vcd) { Remove-Item -LiteralPath axis_fifo.vcd }
    $simulationOutput = @()
    & $runtime.Source sim.vvp | Tee-Object -Variable simulationOutput
    $simulationExitCode = $LASTEXITCODE
    [IO.File]::WriteAllLines((Join-Path $buildDir 'simulation.log'), [string[]]$simulationOutput)

    if ($simulationExitCode -ne 0) {
        throw "Simulation failed (exit code $simulationExitCode). See build/simulation.log."
    }
    if (-not ($simulationOutput -match '^ALL TESTS PASSED: 12 beats, 3 packets, cycles=\d+$')) {
        throw 'Simulation did not report PASS. See build/simulation.log.'
    }
    if (-not (Test-Path -LiteralPath axis_fifo.vcd -PathType Leaf)) {
        throw 'Simulation did not produce build/axis_fifo.vcd.'
    }
} finally {
    Pop-Location
}
