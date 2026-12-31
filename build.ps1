# =============================================================
# FILE: build.ps1
#
# DESCRIPTION:
# Build FighterVex.exe from the assembler files in src.
#
# BRIEF:
# NASM assembles every file in src, windres prepares the icon and
# gcc links everything with our own raylib. gcc compiles nothing.
# Run tools\build_raylib.ps1 once before the first build.
#
# AUTHOR: Kevin Thomas
# CREATION DATE: December 26, 2026
# UPDATE DATE: December 26, 2026
# =============================================================

# Folder of gcc.exe and windres.exe
param([string]$Mingw = "C:\msys64\mingw64\bin")

# Stop at the first failed command
$ErrorActionPreference = "Stop"

# Folder of the object files
$Build = Join-Path $PSScriptRoot "build\engine"

# Libraries of Windows that raylib and the network need
$Libraries = "-lopengl32", "-lgdi32", "-lwinmm", "-lws2_32"

# Stop if the last program failed
function Assert-Success {
    param([string]$Step)
    if ($LASTEXITCODE -ne 0) { throw "$Step failed with exit code $LASTEXITCODE" }
}

# Assemble one file
function Build-Source {
    param([System.IO.FileInfo]$File)
    & nasm -f win64 -Werror "-I$PSScriptRoot\src\" "-I$PSScriptRoot\" $File.FullName -o "$Build\$($File.BaseName).o"
    Assert-Success "Assembling $($File.Name)"
}

# Link all parts to FighterVex.exe
function Join-Engine {
    & windres icon.rc -O coff -o "$Build\icon.o"
    Assert-Success "Preparing the icon"
    $Parts = (Get-ChildItem $Build -Filter *.o).FullName
    & gcc -s -static -mwindows -o FighterVex.exe @Parts -Llib -lraylib @Libraries
    Assert-Success "Linking"
}

# Empty folder for the object files
$env:PATH = "$Mingw;$env:PATH"
if (Test-Path $Build) { Remove-Item "$Build\*.o" }
New-Item -ItemType Directory -Force $Build | Out-Null

# Build
Push-Location $PSScriptRoot
try {
    Get-ChildItem src -Filter *.asm | ForEach-Object { Build-Source $_ }
    Join-Engine
}
finally { Pop-Location }
Write-Host "Built: FighterVex.exe" -ForegroundColor Green
