<# : hybrid batch + powershell script
@set "WTG_SCRIPT=%~f0"&set "WTG_ARGS=%*"
@powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -Command "iex ([IO.File]::ReadAllText($env:WTG_SCRIPT,[Text.Encoding]::UTF8))"&exit /b

#   WinBoot Studio - bootable USB for Windows Setup, WinPE and Windows To Go   (multilingual)
#   https://github.com/abdullah-erturk/
#   https://erturk-dev.netlify.app
#>
