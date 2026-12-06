@echo off
rem Run Russian Path of Building from source. Builds are shared with the installed version
rem through a junction src\Builds -> Documents\Path of Building\Builds.
if not exist "%~dp0src\Builds" if exist "%USERPROFILE%\Documents\Path of Building\Builds" mklink /J "%~dp0src\Builds" "%USERPROFILE%\Documents\Path of Building\Builds" >nul
start "" /D "%~dp0runtime" "%~dp0runtime\Path{space}of{space}Building.exe"
