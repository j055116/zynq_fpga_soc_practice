[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$buildDir = Join-Path $PSScriptRoot 'build'
$sources = @(
    (Join-Path $PSScriptRoot 'rtl/axi_lite_regs_accel.v')
    (Join-Path $PSScriptRoot 'rtl/axis_add.v')
    (Join-Path $PSScriptRoot 'tb/tb_soc_accel.v')
)

$null = New-Item -ItemType Directory -Path $buildDir -Force
Push-Location -LiteralPath $buildDir
try {
    iverilog -g2012 -Wall -s tb_soc_accel -o sim.vvp @sources
    if ($LASTEXITCODE -ne 0) {
        throw "Icarus Verilog compilation failed (exit code $LASTEXITCODE)."
    }

    $simulationOutput = @()
    vvp sim.vvp | Tee-Object -Variable simulationOutput
    $simulationExitCode = $LASTEXITCODE
    [IO.File]::WriteAllLines((Join-Path $buildDir 'simulation.log'), [string[]]$simulationOutput)

    if ($simulationExitCode -ne 0) {
        throw "Simulation failed (exit code $simulationExitCode). See build/simulation.log."
    }
    if ($simulationOutput -notcontains 'ALL TESTS PASSED') {
        throw 'Simulation did not report ALL TESTS PASSED. See build/simulation.log.'
    }
} finally {
    Pop-Location
}
