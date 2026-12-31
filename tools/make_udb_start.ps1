# =============================================================
# FILE: make_udb_start.ps1
#
# DESCRIPTION:
# Make the file that Ultimate Doom Builder starts with F9.
#
# BRIEF:
# Ultimate Doom Builder can't start a program that lies in a
# OneDrive folder. So this script writes a small starter into
# the folder FighterVex of the user, outside of OneDrive. The
# starter runs the game in this folder, so there is no copy.
#
# AUTHOR: Kevin Thomas
# CREATION DATE: December 26, 2026
# UPDATE DATE: December 26, 2026
# =============================================================

# Folder of the starter, it must lie outside of OneDrive
param([string]$Folder = "$env:USERPROFILE\FighterVex")

# Stop at the first failed command
$ErrorActionPreference = "Stop"

# The game, one folder above this script
$Game = Join-Path (Split-Path $PSScriptRoot) "FighterVex.exe"

# The starter gives everything from the editor to the game
$Start = Join-Path $Folder "FighterVex.bat"
$Lines = "@echo off", "chcp 65001 > nul", "`"$Game`" %*"

# Write it
New-Item -ItemType Directory -Force -Path $Folder | Out-Null
Set-Content -Path $Start -Value $Lines -Encoding utf8NoBOM
Write-Host "Choose this file in Ultimate Doom Builder: $Start" -ForegroundColor Green
