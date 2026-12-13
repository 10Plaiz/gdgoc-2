# Keep Continue so PowerShell 5.1 does not abort on expected stderr from
# probe commands (docker ps, docker inspect, supabase status); every required
# step checks $LASTEXITCODE explicitly via Assert-LastExitCode.
$ErrorActionPreference = 'Continue'

function Assert-LastExitCode {
  param([string]$Step)
  if ($LASTEXITCODE -ne 0) {
    Write-Error "Step failed ($Step) with exit code $LASTEXITCODE."
    exit $LASTEXITCODE
  }
}

$gdgocDir = Split-Path -Parent $PSScriptRoot
Push-Location $gdgocDir
try {
  docker ps *> $null
  if ($LASTEXITCODE -ne 0) {
    Write-Host 'Starting Docker Desktop...'
    docker desktop start
    Assert-LastExitCode 'docker desktop start'
    $dockerReady = $false
    for ($i = 0; $i -lt 45; $i++) {
      docker ps *> $null
      if ($LASTEXITCODE -eq 0) {
        $dockerReady = $true
        break
      }
      Start-Sleep -Seconds 2
    }
    if (-not $dockerReady) {
      Write-Error 'Docker daemon did not become ready within 90s.'
      exit 1
    }
  }

  for ($i = 0; $i -lt 30; $i++) {
    $health = docker inspect -f '{{.State.Health.Status}}' supabase_db_gdgoc 2>$null
    if ($LASTEXITCODE -ne 0 -or -not $health -or $health -eq 'healthy') {
      break
    }
    Start-Sleep -Seconds 2
  }

  npx supabase status *> $null
  if ($LASTEXITCODE -ne 0) {
    npx supabase start
    Assert-LastExitCode 'supabase start'
  }

  npx supabase db reset
  Assert-LastExitCode 'supabase db reset'

  npx supabase test db
  Assert-LastExitCode 'supabase test db'

  npx supabase db advisors --local
  Assert-LastExitCode 'supabase db advisors --local'
} finally {
  Pop-Location
}
