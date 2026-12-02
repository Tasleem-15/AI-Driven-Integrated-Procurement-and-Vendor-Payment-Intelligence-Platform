# Windows launcher: PowerShell -ExecutionPolicy Bypass -File .\start-all.ps1
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path

docker compose -f "$root\docker-compose.yml" up -d postgres
Start-Sleep -Seconds 8

$envFile = "$root\backend\.env"
$envLoad = ""
if (Test-Path $envFile) {
  Get-Content $envFile | Where-Object { $_ -match '^\s*[^#].*=' } | ForEach-Object {
    $k, $v = $_ -split '=', 2
    $envLoad += "`$env:$($k.Trim())='$($v.Trim())'; "
  }
}

function Start-Py($dir, $title) {
  $cmd = "cd '$root\$dir'; if (!(Test-Path .venv)) { python -m venv .venv }; .\.venv\Scripts\Activate.ps1; pip install -q -r requirements.txt; python app.py"
  Start-Process powershell -ArgumentList "-NoExit","-Command","`$Host.UI.RawUI.WindowTitle='$title'; $cmd"
}

Start-Process powershell -ArgumentList "-NoExit","-Command","`$Host.UI.RawUI.WindowTitle='backend'; $envLoad cd '$root\backend'; mvn spring-boot:run"
Start-Py "analytics-service" "analytics-service"
Start-Sleep -Seconds 5
Start-Py "ai-service" "ai-service"
Start-Py "delivery-image-service" "delivery-image-service"
Start-Process powershell -ArgumentList "-NoExit","-Command","`$Host.UI.RawUI.WindowTitle='frontend'; cd '$root\frontend'; if (!(Test-Path node_modules)) { npm install }; npm run dev"

Write-Host "Open http://localhost:5173"
