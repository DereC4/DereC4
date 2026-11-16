function Invoke-RunClient {
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [string]$Version = "1.20.1",

        [Parameter(Position = 1)]
        [string]$Loader = "fabric"
    )

    $env:JAVA_HOME = "C:\Program Files\Java\jdk-21"

    # 1. Check if the current root directory itself is a standalone project
    if ((Test-Path ".\gradlew.bat") -and (-not (Test-Path ".\fabric") -and -not (Test-Path ".\versions"))) {
        Write-Host "Running client from root directory..." -ForegroundColor Cyan
        .\gradlew runClient
        return
    }

    # 2. Search dynamically for any subfolder structure (e.g. fabric/1.20.1, versions/1.20.1/fabric, fabric/fabric-1.20.1)
    $target = Get-ChildItem -Recurse -Depth 4 -Filter "gradlew.bat" | Where-Object { 
        $_.DirectoryName -match [regex]::Escape($Version) -and $_.DirectoryName -match [regex]::Escape($Loader) 
    } | Select-Object -First 1

    if ($target) {
        Write-Host "Launching Minecraft $Version ($Loader) from: $($target.DirectoryName)" -ForegroundColor Cyan
        Push-Location $target.DirectoryName
        try {
            .\gradlew runClient
        }
        finally {
            Pop-Location
        }
    } else {
        Write-Error "No matching subproject found for Version='$Version' and Loader='$Loader'."
    }
}

Set-Alias -Name runclient -Value Invoke-RunClient
