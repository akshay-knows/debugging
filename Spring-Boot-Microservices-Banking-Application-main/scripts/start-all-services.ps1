<#
.SYNOPSIS
  Starts all seven banking Spring Boot microservices in separate PowerShell windows.

.DESCRIPTION
  Run this script from any directory. It resolves the application modules relative
  to its own location, starts services in the documented dependency order, and
  waits for each service TCP port before starting the next one.

  MySQL is expected on localhost:3306. Keycloak is expected on localhost:8571
  for authentication flows, but is treated as optional during application startup.
  This script starts the Java services only; it does not start MySQL, Keycloak,
  Zipkin, Loki, Alloy, Prometheus, or Grafana.

.EXAMPLE
  .\scripts\start-all-services.ps1

.EXAMPLE
  .\scripts\start-all-services.ps1 -StartupTimeoutSeconds 180

.EXAMPLE
  .\scripts\start-all-services.ps1 -SkipDependencyChecks
#>

[CmdletBinding()]
param(
    [ValidateRange(30, 600)]
    [int]$StartupTimeoutSeconds = 150,

    [switch]$SkipDependencyChecks
)

$ErrorActionPreference = "Stop"
$scriptDirectory = $PSScriptRoot

$services = @(
    [pscustomobject]@{ Name = "Service Registry"; Folder = "Service-Registry"; Port = 8761 },
    [pscustomobject]@{ Name = "Sequence Generator"; Folder = "Sequence-Generator"; Port = 8083 },
    [pscustomobject]@{ Name = "User Service"; Folder = "User-Service"; Port = 8082 },
    [pscustomobject]@{ Name = "Account Service"; Folder = "Account-Service"; Port = 8081 },
    [pscustomobject]@{ Name = "Transaction Service"; Folder = "Transaction-Service"; Port = 8084 },
    [pscustomobject]@{ Name = "Fund Transfer"; Folder = "Fund-Transfer"; Port = 8085 },
    [pscustomobject]@{ Name = "API Gateway"; Folder = "API-Gateway"; Port = 8080 }
)

# Auto-detect the application root. The repository may be cloned into a folder
# with the same name as its nested application directory, creating an extra
# project-folder level between the Git root and the service modules.
$candidateRoots = @(
    (Split-Path -Parent $scriptDirectory),
    (Split-Path -Parent (Split-Path -Parent $scriptDirectory)),
    (Join-Path (Split-Path -Parent $scriptDirectory) "Spring-Boot-Microservices-Banking-Application-main")
) | Select-Object -Unique

$appRoot = $null
foreach ($candidateRoot in $candidateRoots) {
    $allModulesFound = $true
    foreach ($service in $services) {
        $candidatePom = Join-Path (Join-Path $candidateRoot $service.Folder) "pom.xml"
        if (-not (Test-Path -LiteralPath $candidatePom)) {
            $allModulesFound = $false
            break
        }
    }
    if ($allModulesFound) {
        $appRoot = $candidateRoot
        break
    }
}

if (-not $appRoot) {
    $checkedRoots = $candidateRoots -join [Environment]::NewLine
    throw ("Could not locate all seven service modules. Checked these folders:" + [Environment]::NewLine + $checkedRoots + [Environment]::NewLine + "Expected each folder to contain its own pom.xml.")
}

function Test-TcpPort {
    param(
        [string]$ComputerName = "127.0.0.1",
        [int]$Port
    )

    $client = New-Object System.Net.Sockets.TcpClient
    try {
        $asyncResult = $client.BeginConnect($ComputerName, $Port, $null, $null)
        $connected = $asyncResult.AsyncWaitHandle.WaitOne(1000, $false)
        if ($connected -and $client.Connected) {
            $client.EndConnect($asyncResult)
            return $true
        }
        return $false
    }
    catch {
        return $false
    }
    finally {
        $client.Close()
    }
}

function Wait-ForServicePort {
    param(
        [string]$ServiceName,
        [int]$Port,
        [int]$TimeoutSeconds
    )

    Write-Host "Waiting for $ServiceName on port $Port ..." -ForegroundColor Cyan
    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    while ((Get-Date) -lt $deadline) {
        if (Test-TcpPort -Port $Port) {
            Write-Host "  READY: $ServiceName is listening on port $Port." -ForegroundColor Green
            return $true
        }
        Start-Sleep -Seconds 2
    }
    return $false
}

Write-Host ""
Write-Host "==============================================" -ForegroundColor Cyan
Write-Host " Banking Microservices - Start All Services" -ForegroundColor Cyan
Write-Host "==============================================" -ForegroundColor Cyan
Write-Host "Application root: $appRoot"
Write-Host ""

# Verify all module folders before launching any process.
foreach ($service in $services) {
    $modulePath = Join-Path $appRoot $service.Folder
    $pomPath = Join-Path $modulePath "pom.xml"
    if (-not (Test-Path -LiteralPath $pomPath)) {
        throw "Could not find $pomPath. Keep this script under the application's scripts folder."
    }
}

# Verify Java and warn if Maven is not installed globally.
if (-not (Get-Command java -ErrorAction SilentlyContinue)) {
    throw "Java was not found in PATH. Install/configure Java 17 and reopen PowerShell."
}
if (-not (Get-Command mvn -ErrorAction SilentlyContinue)) {
    throw "Maven was not found in PATH. This repository does not include Maven wrapper scripts in its service modules. Install Maven and reopen PowerShell."
}

$javaVersion = (& java -version 2>&1 | Out-String)
if ($javaVersion -notmatch 'version "17(\.|")|openjdk 17') {
    Write-Warning "This repository targets Java 17. Detected Java output: $($javaVersion.Trim())"
}

# MySQL is needed by the database-backed modules. Keycloak is optional for startup,
# but authentication/login flows need it.
if (-not $SkipDependencyChecks) {
    if (-not (Test-TcpPort -Port 3306)) {
        throw "MySQL is not reachable at localhost:3306. Start MySQL first, or use -SkipDependencyChecks only if your database is configured elsewhere."
    }
    if (-not (Test-TcpPort -Port 8571)) {
        Write-Warning "Keycloak was not detected on localhost:8571. Authentication/login flows may not work until Keycloak is available."
    }
}

# Each service gets a visible PowerShell window. Its working directory is its
# module folder so Logback writes to that module's ./logs directory.
foreach ($service in $services) {
    $modulePath = Join-Path $appRoot $service.Folder

    if (Test-TcpPort -Port $service.Port) {
        Write-Host "SKIP: $($service.Name) - port $($service.Port) is already in use." -ForegroundColor Yellow
        continue
    }

    Write-Host ""
    Write-Host "Starting $($service.Name) ..." -ForegroundColor Cyan

    $escapedModulePath = $modulePath.Replace("'", "''")
    $childCommand = @"
Set-Location -LiteralPath '$escapedModulePath'
Write-Host 'Starting $($service.Name) from $escapedModulePath' -ForegroundColor Green
mvn spring-boot:run
if (`$LASTEXITCODE -ne 0) {
    Write-Host 'The Maven process exited with an error. Review the output above.' -ForegroundColor Red
}
"@

    $encodedCommand = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($childCommand))
    Start-Process -FilePath "powershell.exe" -ArgumentList @("-NoExit", "-ExecutionPolicy", "Bypass", "-EncodedCommand", $encodedCommand) -WorkingDirectory $modulePath | Out-Null

    if (-not (Wait-ForServicePort -ServiceName $service.Name -Port $service.Port -TimeoutSeconds $StartupTimeoutSeconds)) {
        Write-Host ""
        Write-Warning "$($service.Name) did not open port $($service.Port) within $StartupTimeoutSeconds seconds."
        Write-Warning "Its PowerShell window is still open. Read the Maven/Spring Boot error there."
        throw "Startup stopped at $($service.Name). Fix the error, then rerun this script. Services already started are left running."
    }
}

Write-Host ""
Write-Host "==============================================" -ForegroundColor Green
Write-Host " Startup sequence completed" -ForegroundColor Green
Write-Host "==============================================" -ForegroundColor Green
Write-Host "API Gateway:       http://localhost:8080"
Write-Host "Service Registry:  http://localhost:8761"
Write-Host ""
Write-Host "Each service is running in its own PowerShell window."
Write-Host "Close a service window or press Ctrl+C in that window to stop that service."
Write-Host "Start the observability Compose stack separately for centralized logs, traces, and metrics."
Write-Host ""
