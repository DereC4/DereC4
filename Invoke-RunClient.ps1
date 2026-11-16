function Invoke-RunClient {
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [string]$Version = "1.20.1",

        [Parameter(Position = 1)]
        [string]$Loader = "fabric"
    )

    # Helper: Detect Java version specified by the project
    function Get-ProjectJavaVersion {
        param([string]$Dir, [string]$McVersion)
        $searchDirs = @($Dir)
        $parent = Split-Path $Dir -Parent
        if ($parent -and (Test-Path $parent)) { $searchDirs += $parent }

        foreach ($d in $searchDirs) {
            # 1. Check gradle.properties (e.g. java_version=17)
            $props = Join-Path $d "gradle.properties"
            if (Test-Path $props) {
                $raw = Get-Content $props -Raw -ErrorAction SilentlyContinue
                if ($raw -match '(?i)java(?:_|\.)version\s*=\s*(\d+)') { return [int]$matches[1] }
            }
            # 2. Check build.gradle (e.g. options.release = 17, VERSION_17, of(17))
            $build = Join-Path $d "build.gradle"
            if (Test-Path $build) {
                $raw = Get-Content $build -Raw -ErrorAction SilentlyContinue
                if ($raw -match 'options\.release\s*=\s*(\d+)') { return [int]$matches[1] }
                if ($raw -match 'JavaVersion\.VERSION_(\d+)') { return [int]$matches[1] }
                if ($raw -match 'JavaLanguageVersion\.of\((\d+)\)') { return [int]$matches[1] }
            }
            # 3. Check fabric.mod.json (e.g. "java": ">=17")
            $fmod = Join-Path $d "src\main\resources\fabric.mod.json"
            if (Test-Path $fmod) {
                $raw = Get-Content $fmod -Raw -ErrorAction SilentlyContinue
                if ($raw -match '"java"\s*:\s*">=(\d+)"') { return [int]$matches[1] }
            }
        }
        # Fallback based on Minecraft version
        if ($McVersion -match '^1\.(?:[0-9]|1[0-6])(?:\..*)?$') { return 8 }
        if ($McVersion -match '^1\.(?:1[7-9]|20(?:\.[0-4])?)$') { return 17 }
        return 21
    }

    # Helper: Find the best matching installed JDK in C:\Program Files\Java
    function Resolve-InstalledJdk {
        param([int]$MajorVersion)
        $javaDir = "C:\Program Files\Java"
        if (-not (Test-Path $javaDir)) { return $env:JAVA_HOME }

        $filter = if ($MajorVersion -eq 8) { "jdk1.8*" } else { "jdk-$MajorVersion*" }
        $match = Get-ChildItem -Directory $javaDir -Filter $filter -ErrorAction SilentlyContinue | Sort-Object Name -Descending | Select-Object -First 1
        if ($match) { return $match.FullName }

        # Fallback to closest installed LTS
        if ($MajorVersion -le 17) {
            $fallback17 = Get-ChildItem -Directory $javaDir -Filter "jdk-17*" -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($fallback17) { return $fallback17.FullName }
        }
        $fallback21 = Get-ChildItem -Directory $javaDir -Filter "jdk-21*" -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($fallback21) { return $fallback21.FullName }

        return $env:JAVA_HOME
    }

    # 1. Standalone root project
    if ((Test-Path ".\gradlew.bat") -and (-not (Test-Path ".\fabric") -and -not (Test-Path ".\versions"))) {
        $detectedJava = Get-ProjectJavaVersion -Dir (Get-Location).Path -McVersion $Version
        $env:JAVA_HOME = Resolve-InstalledJdk -MajorVersion $detectedJava
        Write-Host "Running root client with Java $detectedJava ($($env:JAVA_HOME))..." -ForegroundColor Cyan
        .\gradlew runClient
        return
    }

    # 2. Multi-project / subfolder search
    $target = Get-ChildItem -Recurse -Depth 4 -Filter "gradlew.bat" | Where-Object { 
        $_.DirectoryName -match [regex]::Escape($Version) -and $_.DirectoryName -match [regex]::Escape($Loader) 
    } | Select-Object -First 1

    if ($target) {
        $detectedJava = Get-ProjectJavaVersion -Dir $target.DirectoryName -McVersion $Version
        $env:JAVA_HOME = Resolve-InstalledJdk -MajorVersion $detectedJava
        Write-Host "Launching Minecraft $Version ($Loader) using Java $detectedJava ($($env:JAVA_HOME))..." -ForegroundColor Cyan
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
