[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$compiler = Get-Command iverilog -CommandType Application -ErrorAction Stop
$runtime = Get-Command vvp -CommandType Application -ErrorAction Stop
$buildDir = Join-Path $PSScriptRoot 'build'
$sources = @(
    (Join-Path $PSScriptRoot 'rtl/axis_increment.v')
    (Join-Path $PSScriptRoot 'tb/tb_axis_increment.sv')
)

$null = New-Item -ItemType Directory -Path $buildDir -Force
Push-Location -LiteralPath $buildDir
try {
    & $compiler.Source -g2012 -Wall -s tb_axis_increment -o sim.vvp @sources
    if ($LASTEXITCODE -ne 0) {
        throw "Icarus Verilog compilation failed (exit code $LASTEXITCODE)."
    }

    $simulationOutput = @()
    & $runtime.Source sim.vvp | Tee-Object -Variable simulationOutput
    $simulationExitCode = $LASTEXITCODE
    [IO.File]::WriteAllLines((Join-Path $buildDir 'simulation.log'), [string[]]$simulationOutput)

    if ($simulationExitCode -ne 0) {
        throw "Simulation failed (exit code $simulationExitCode). See build/simulation.log."
    }
    if ($simulationOutput -notcontains 'PASS: 12 beats, 3 packets, backpressure, simultaneous transfer, overflow') {
        throw 'Simulation did not report PASS. See build/simulation.log.'
    }
} finally {
    Pop-Location
}
