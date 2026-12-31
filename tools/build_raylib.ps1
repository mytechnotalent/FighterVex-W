# =============================================================
# FILE: build_raylib.ps1
#
# DESCRIPTION:
# Build lib\libraylib.a with OpenGL 4.3 from vendor\raylib.
#
# BRIEF:
# Compiles the modules of raylib with gcc and packs them into one
# library for Windows. Needed once, before the first build.ps1.
#
# AUTHOR: Kevin Thomas
# CREATION DATE: December 26, 2026
# UPDATE DATE: December 26, 2026
# =============================================================

# Folder of gcc.exe and ar.exe
param([string]$Mingw = "C:\msys64\mingw64\bin")

# Stop at the first failed command
$ErrorActionPreference = "Stop"

# Folders of the project, the raylib source and the object files
$Root = Split-Path -Parent $PSScriptRoot
$Source = Join-Path $Root "vendor\raylib\src"
$Build = Join-Path $Root "build\raylib"

# Modules of raylib that make up the library
$Modules = "rcore", "rshapes", "rtextures", "rtext", "rmodels", "raudio", "rglfw"

# Compiler options: OpenGL 4.3, and the picture and sound formats of WAD files
$Options = @(
    "-c", "-O2", "-std=gnu99", "-w", "-DPLATFORM_DESKTOP", "-DPLATFORM_DESKTOP_GLFW",
    "-DGRAPHICS_API_OPENGL_43", "-DSUPPORT_FILEFORMAT_JPG=1",
    "-DSUPPORT_FILEFORMAT_TGA=1", "-DSUPPORT_FILEFORMAT_FLAC=1",
    "-I$Source", "-I$Source\external\glfw\include")

# Compile one module
function Build-Module {
    param([string]$Name)
    & gcc @Options "$Source\$Name.c" -o "$Build\$Name.o"
    if ($LASTEXITCODE -ne 0) { throw "Compiling $Name failed" }
}

# Compile all modules
$env:PATH = "$Mingw;$env:PATH"
New-Item -ItemType Directory -Force $Build, (Join-Path $Root "lib") | Out-Null
$Modules | ForEach-Object { Build-Module $_ }

# Pack the library
Remove-Item (Join-Path $Root "lib\libraylib.a") -ErrorAction Ignore
& ar rcs (Join-Path $Root "lib\libraylib.a") ($Modules | ForEach-Object { "$Build\$_.o" })
if ($LASTEXITCODE -ne 0) { throw "Making libraylib.a failed" }
Write-Host "Built: lib\libraylib.a (OpenGL 4.3)" -ForegroundColor Green
