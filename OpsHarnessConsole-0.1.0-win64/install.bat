@echo off
setlocal
set "SOURCE=%~dp0"
set "TARGET=%LOCALAPPDATA%\OpsHarness"
if not exist "%TARGET%" mkdir "%TARGET%"
copy /Y "%SOURCE%OpsHarnessConsole.exe" "%TARGET%\" >nul
copy /Y "%SOURCE%README-Windows.txt" "%TARGET%\" >nul
if exist "%SOURCE%CONFIG-INDEX.md" copy /Y "%SOURCE%CONFIG-INDEX.md" "%TARGET%\" >nul

powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$ws = New-Object -ComObject WScript.Shell;" ^
  "$desktop = [Environment]::GetFolderPath('Desktop');" ^
  "$s = $ws.CreateShortcut((Join-Path $desktop 'OPS HARNESS.lnk'));" ^
  "$s.TargetPath = Join-Path '%TARGET%' 'OpsHarnessConsole.exe';" ^
  "$s.WorkingDirectory = '%TARGET%';" ^
  "$s.Save();" ^
  "$programs = [Environment]::GetFolderPath('Programs');" ^
  "$s2 = $ws.CreateShortcut((Join-Path $programs 'OPS HARNESS.lnk'));" ^
  "$s2.TargetPath = Join-Path '%TARGET%' 'OpsHarnessConsole.exe';" ^
  "$s2.WorkingDirectory = '%TARGET%';" ^
  "$s2.Save()"

echo.
echo 已安装到: %TARGET%
echo 桌面和开始菜单已创建 OPS HARNESS 快捷方式。
echo 首次启动请到「配置」页填写 Linux 控制面地址、令牌和岗位 ID。
echo.
pause
