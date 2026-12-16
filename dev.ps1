<#
.SYNOPSIS
    Builds, tests and runs the game from the command line, with a portable Godot.

.DESCRIPTION
    On first use, downloads a portable copy of Godot and its web export templates into .tools\
    (git-ignored) and checks their SHA-512 checksums. Later runs reuse them. Nothing is installed
    system-wide, and the editor's own template folder isn't touched: export_presets.cfg points
    its custom templates at .tools\.

.EXAMPLE
    .\dev.ps1                 # play the game in a window
.EXAMPLE
    .\dev.ps1 -Setup          # download Godot and the web templates if missing, then import
.EXAMPLE
    .\dev.ps1 -Test           # run the headless test suite (exit code 1 on any failure)
.EXAMPLE
    .\dev.ps1 -Balance        # balance report: seeded bot runs at each skill tier
.EXAMPLE
    .\dev.ps1 -Balance --runs=50 --out=docs/balance-latest.md
.EXAMPLE
    .\dev.ps1 -Puzzles        # solve the puzzle floes with the bot: par walls and solutions
.EXAMPLE
    .\dev.ps1 -Sounds         # regenerate the synthesised sounds and music in audio/ (about a minute)
.EXAMPLE
    .\dev.ps1 -Shots --out=C:/temp/shots   # screenshot tour of every screen
.EXAMPLE
    .\dev.ps1 -Film --seed=7  # film a bot-played run to build\video\iced-in-gameplay.mp4 (needs ffmpeg)
.EXAMPLE
    .\dev.ps1 -Template       # build the small web engine from source (Emscripten; about 10 min, once)
.EXAMPLE
    .\dev.ps1 -Web            # export the web build to build\web
.EXAMPLE
    .\dev.ps1 -WebTest        # export the test build (persona playtest hooks) to build\web-test
.EXAMPLE
    .\dev.ps1 -Editor         # open the project in the Godot editor
.EXAMPLE
    .\dev.ps1 -Godot --version   # run the Godot console binary with any arguments
.EXAMPLE
    .\dev.ps1 --seed=42       # extra arguments are passed to the game after --
#>
[CmdletBinding()]
param(
    [switch]$Setup,
    [switch]$Test,
    [switch]$Balance,
    [switch]$Puzzles,
    [switch]$Sounds,
    [switch]$Shots,
    [switch]$Film,
    [switch]$Template,
    [switch]$Web,
    [switch]$WebTest,
    [switch]$Editor,
    [switch]$Godot,
    [Parameter(ValueFromRemainingArguments = $true)]
    [object[]]$ExtraArgs
)

# PowerShell reads an unquoted comma as a list, so --tune=limit:1.4,lives:5 arrives as two items
# (and as [string] they'd be joined with a space). Put the commas back, one string per argument.
$ExtraArgs = if ($ExtraArgs) {
    [string[]]@($ExtraArgs | ForEach-Object { if ($_ -is [System.Collections.IList]) { $_ -join ',' } else { "$_" } })
} else { [string[]]@() }

$ErrorActionPreference = 'Stop'

$GodotVersion = '4.7.2-stable'
$ZipName = "Godot_v${GodotVersion}_win64.exe.zip"
$ZipUrl = "https://github.com/godotengine/godot/releases/download/$GodotVersion/$ZipName"
# From the release's SHA512-SUMS.txt. Change this together with $GodotVersion.
$ZipSha512 = '83decd58fdf67b9d657958a1ae6bf1929c20785315a81effe245874cdc57acb709bf868e00778a96984338c1b29dafdb453c6847747694621c6ecf5da2259993'

$ProjectDir = $PSScriptRoot
$ToolsDir = Join-Path $ProjectDir '.tools'
$GodotDir = Join-Path $ToolsDir "godot-$GodotVersion"
$GodotExe = Join-Path $GodotDir "Godot_v${GodotVersion}_win64.exe"
# The console build prints the game's log and errors to this terminal.
$GodotConsole = Join-Path $GodotDir "Godot_v${GodotVersion}_win64_console.exe"

$TemplatesName = "Godot_v${GodotVersion}_export_templates.tpz"
$TemplatesUrl = "https://github.com/godotengine/godot/releases/download/$GodotVersion/$TemplatesName"
# From the release's SHA512-SUMS.txt. Change this together with $GodotVersion.
$TemplatesSha512 = 'ca4d71c4d7b81dfc15d1a98baa07534aa95b03fdda78a0075b06672e1648d2e5f40980c9adc28d23e1b92e732ee7bf3461997aa804af74ec2fcd7a93ccb84079'
# Only the single-threaded web templates are kept: they need no special server headers.
$TemplatesDir = Join-Path $ToolsDir "export-templates-$GodotVersion"
$WebTemplates = @('web_nothreads_debug.zip', 'web_nothreads_release.zip')
$WebPreset = 'Web'
# The release builds export with a smaller web engine built from Godot's source (-Template):
# size-optimised, with the modules and servers the game never uses left out (see
# Build-SmallTemplate). export_presets.cfg points both presets' release template at it.
$SmallTemplateDir = Join-Path $ToolsDir 'web-template-small'
$SmallTemplate = Join-Path $SmallTemplateDir 'web_nothreads_release.zip'
$GodotSourceDir = Join-Path $ToolsDir 'godot-src'
$EmsdkDir = Join-Path $ToolsDir 'emsdk'
# Godot's own web builds use this Emscripten (.github/workflows/web_builds.yml at the tag).
$EmscriptenVersion = '4.0.11'
$BuildEnvDir = Join-Path $ToolsDir 'buildenv'
# Exports go under build\, which holds a .gdignore so Godot never imports what's in it.
$BuildDir = Join-Path $ProjectDir 'build'
$WebDir = Join-Path $ProjectDir 'build\web'
# The same game with the persona playtest hooks on (feature test_hooks; scripts/test_hooks.gd).
$WebTestPreset = 'Web Test'
$MusicPreset = 'Music'
$WebTestDir = Join-Path $ProjectDir 'build\web-test'
$BuildIdFile = Join-Path $ProjectDir 'build_id.txt'


function Invoke-Download {
    param([string]$Url, [string]$OutFile)
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $previousProgress = $ProgressPreference
    $ProgressPreference = 'SilentlyContinue'  # the progress bar makes Invoke-WebRequest very slow
    try {
        Invoke-WebRequest -Uri $Url -OutFile $OutFile -UseBasicParsing
    } finally {
        $ProgressPreference = $previousProgress
    }
}


function Assert-Checksum {
    param([string]$Path, [string]$Expected)
    $hash = (Get-FileHash -Path $Path -Algorithm SHA512).Hash.ToLowerInvariant()
    if ($hash -ne $Expected) {
        Remove-Item $Path -Force
        throw "Checksum mismatch for $(Split-Path $Path -Leaf); the download was deleted. Expected $Expected, got $hash."
    }
}


function Initialize-ToolsDir {
    New-Item -ItemType Directory -Force $ToolsDir | Out-Null
    # Keep Godot from scanning the downloaded tools as project files.
    $gdignore = Join-Path $ToolsDir '.gdignore'
    if (-not (Test-Path $gdignore)) {
        Set-Content -Path $gdignore -Value '' -Encoding ascii
    }
}


function Install-Godot {
    if ((Test-Path $GodotExe) -and (Test-Path $GodotConsole)) {
        return
    }
    Initialize-ToolsDir
    Write-Host "Downloading Godot $GodotVersion (about 85 MB, first run only)..."
    $zipPath = Join-Path $ToolsDir $ZipName
    Invoke-Download $ZipUrl $zipPath
    Assert-Checksum $zipPath $ZipSha512
    Write-Host 'Checksum OK, unpacking...'
    if (Test-Path $GodotDir) {
        Remove-Item $GodotDir -Recurse -Force
    }
    Expand-Archive -Path $zipPath -DestinationPath $GodotDir
    Remove-Item $zipPath -Force
}


# Godot only publishes the export templates in one archive with every platform's (about
# 1.3 GB), so this downloads it once, keeps the web templates (about 20 MB) and deletes the rest.
function Install-WebTemplates {
    $missing = $WebTemplates | Where-Object { -not (Test-Path (Join-Path $TemplatesDir $_)) }
    if (-not $missing) {
        return
    }
    Initialize-ToolsDir
    $tpzPath = Join-Path $ToolsDir $TemplatesName
    if (-not (Test-Path $tpzPath)) {
        Write-Host "Downloading Godot $GodotVersion export templates (about 1.3 GB, first web build only)..."
        Invoke-Download $TemplatesUrl $tpzPath
    }
    Assert-Checksum $tpzPath $TemplatesSha512
    Write-Host 'Checksum OK, unpacking the web templates...'
    New-Item -ItemType Directory -Force $TemplatesDir | Out-Null
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archive = [IO.Compression.ZipFile]::OpenRead($tpzPath)
    try {
        foreach ($name in $WebTemplates) {
            $entry = $archive.GetEntry("templates/$name")
            if (-not $entry) {
                throw "$TemplatesName has no templates/$name."
            }
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, (Join-Path $TemplatesDir $name), $true)
        }
    } finally {
        $archive.Dispose()
    }
    Remove-Item $tpzPath -Force
}


# Builds the small web engine (template_release, single-threaded) into .tools\web-template-small.
# Everything it needs goes in .tools too: Godot's source at the release's tag, Emscripten and a
# Python environment with SCons. Kept in: 3D (the board), GDScript, FreeType (the fonts), SVG
# (the HUD's sprites), WebP (imported images) and the fallback text server (Latin text only).
# Left out: 2D and 3D physics and navigation, XR, every other module, Brotli and minizip,
# deprecated APIs, and the unused classes listed in tools\web.gdbuild.
function Build-SmallTemplate {
    Initialize-ToolsDir
    if (-not (Test-Path $GodotSourceDir)) {
        Write-Host "Fetching Godot's source at $GodotVersion..."
        & git clone --depth 1 --branch $GodotVersion https://github.com/godotengine/godot.git $GodotSourceDir
        if ($LASTEXITCODE -ne 0) { throw 'Cloning the Godot source failed.' }
    }
    if (-not (Test-Path $EmsdkDir)) {
        & git clone --depth 1 https://github.com/emscripten-core/emsdk.git $EmsdkDir
        if ($LASTEXITCODE -ne 0) { throw 'Cloning emsdk failed.' }
    }
    $emsdk = Join-Path $EmsdkDir 'emsdk.bat'
    & $emsdk install $EmscriptenVersion
    if ($LASTEXITCODE -ne 0) { throw "Installing Emscripten $EmscriptenVersion failed." }
    & $emsdk activate $EmscriptenVersion | Out-Null
    . (Join-Path $EmsdkDir 'emsdk_env.ps1') | Out-Null
    $scons = Join-Path $BuildEnvDir 'Scripts\scons.exe'
    if (-not (Test-Path $scons)) {
        & python -m venv $BuildEnvDir
        & (Join-Path $BuildEnvDir 'Scripts\python.exe') -m pip install --quiet scons
        if ($LASTEXITCODE -ne 0) { throw 'Installing SCons failed.' }
    }
    $jobs = [Math]::Max(1, [Environment]::ProcessorCount - 2)
    Push-Location $GodotSourceDir
    try {
        & $scons platform=web target=template_release threads=no production=yes optimize=size lto=full deprecated=no `
            "build_profile=$(Join-Path $ProjectDir 'tools\web.gdbuild')" brotli=no minizip=no modules_enabled_by_default=no module_gdscript_enabled=yes module_freetype_enabled=yes `
            module_svg_enabled=yes module_text_server_fb_enabled=yes module_webp_enabled=yes "-j$jobs"
        if ($LASTEXITCODE -ne 0) { throw "The web engine build failed (SCons exit code $LASTEXITCODE)." }
    } finally {
        Pop-Location
    }
    New-Item -ItemType Directory -Force $SmallTemplateDir | Out-Null
    Copy-Item (Join-Path $GodotSourceDir 'bin\godot.web.template_release.wasm32.nothreads.zip') $SmallTemplate -Force
    Write-Host "Built the small web engine: $SmallTemplate"
}


function Install-SmallTemplate {
    if (-not (Test-Path $SmallTemplate)) {
        Write-Host 'The small web engine is not built yet: building it now (about 10 minutes, once).'
        Build-SmallTemplate
    }
}


# Godot needs its import cache (.godot\) to resolve class_name scripts and resources. Rebuild
# it on the first run, or when any project file is newer than the cache.
function Update-ProjectCache {
    $cache = Join-Path $ProjectDir '.godot\global_script_class_cache.cfg'
    $stale = -not (Test-Path $cache)
    if (-not $stale) {
        $cacheTime = (Get-Item $cache).LastWriteTimeUtc
        # Never into .tools (Godot's source and Emscripten: big, and parts of it can't be read
        # while a build runs), build or .git.
        $roots = @(Get-ChildItem -Path $ProjectDir -Force | Where-Object { $_.Name -notin @('.tools', 'build', '.git', '.godot', 'node_modules') })
        $stale = [bool]($roots | ForEach-Object {
                if ($_.PSIsContainer) {
                    Get-ChildItem -Path $_.FullName -Recurse -Include *.gd, *.gdshader, *.tscn, *.tres, *.png, *.svg, *.wav, *.ogg -File -ErrorAction SilentlyContinue
                } elseif ($_.Name -eq 'project.godot') {
                    $_
                }
            } | Where-Object { $_.LastWriteTimeUtc -gt $cacheTime } | Select-Object -First 1)
    }
    if (-not $stale) {
        return
    }
    Write-Host 'Importing project...'
    $output = & $GodotConsole --headless --path $ProjectDir --import 2>&1
    if ($LASTEXITCODE -ne 0) {
        $output | Write-Host
        throw "Godot import failed with exit code $LASTEXITCODE."
    }
    # Godot leaves the cache untouched when nothing changed; mark it fresh so we don't re-import.
    if (Test-Path $cache) {
        (Get-Item $cache).LastWriteTimeUtc = [DateTime]::UtcNow
    }
}


# The build id: the commit, with "-dirty" when the working tree has changes. The game shows it
# in its state (window.boxedIn.build) and the receipt names it.
function Get-BuildId {
    $commit = (& git -C $ProjectDir rev-parse --short HEAD 2>$null)
    if (-not $commit) {
        return 'nogit'
    }
    $dirty = (& git -C $ProjectDir status --porcelain 2>$null)
    if ($dirty) {
        return "$commit-dirty"
    }
    return $commit
}


# Exports a preset in export_presets.cfg to a folder, with the build id baked in, then writes
# receipt.json beside it: the build id and the SHA-256 of every file, so a test can prove the
# server sent exactly this build.
function Export-Preset {
    param([string]$Preset, [string]$Dir)
    if (Test-Path $Dir) {
        Remove-Item $Dir -Recurse -Force
    }
    New-Item -ItemType Directory -Force $Dir | Out-Null
    New-Item -ItemType File -Force (Join-Path $BuildDir '.gdignore') | Out-Null
    $buildId = Get-BuildId
    [System.IO.File]::WriteAllText($BuildIdFile, $buildId)
    Write-Host "Exporting $Preset ($buildId)..."
    $output = & $GodotConsole --headless --path $ProjectDir --export-release $Preset (Join-Path $Dir 'index.html') 2>&1
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path (Join-Path $Dir 'index.pck'))) {
        $output | Write-Host
        throw "The $Preset export failed (Godot exit code $LASTEXITCODE)."
    }
    # Every music loop but the menu's goes in a second pack the game fetches once the title is up
    # (scripts/audio.gd, _fetch_music_pack), so the first load doesn't wait for it.
    $output = & $GodotConsole --headless --path $ProjectDir --export-pack $MusicPreset (Join-Path $Dir 'music.pck') 2>&1
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path (Join-Path $Dir 'music.pck'))) {
        $output | Write-Host
        throw "The $MusicPreset pack export failed (Godot exit code $LASTEXITCODE)."
    }
    $files = [ordered]@{}
    foreach ($file in Get-ChildItem $Dir -File | Sort-Object Name) {
        $files[$file.Name] = (Get-FileHash $file.FullName -Algorithm SHA256).Hash.ToLower()
    }
    $receipt = [ordered]@{ build = $buildId; preset = $Preset; exported = (Get-Date).ToUniversalTime().ToString('o'); files = $files }
    $json = $receipt | ConvertTo-Json -Depth 4
    [System.IO.File]::WriteAllText((Join-Path $Dir 'receipt.json'), $json, (New-Object System.Text.UTF8Encoding $false))
    $sizeMb = [math]::Round(((Get-ChildItem $Dir -File | Measure-Object Length -Sum).Sum) / 1MB, 1)
    Write-Host "Exported to $Dir ($sizeMb MB)"
}


function Export-Web {
    Export-Preset $WebPreset $WebDir
}


Install-Godot

if ($Godot) {
    & $GodotConsole @ExtraArgs
    exit $LASTEXITCODE
}

Update-ProjectCache

if ($Setup) {
    Install-WebTemplates
    Write-Host "Ready: Godot $GodotVersion and the web templates are in $ToolsDir"
} elseif ($Template) {
    Build-SmallTemplate
} elseif ($Web) {
    Install-WebTemplates
    Install-SmallTemplate
    Export-Web
} elseif ($WebTest) {
    Install-WebTemplates
    Install-SmallTemplate
    Export-Preset $WebTestPreset $WebTestDir
} elseif ($Test) {
    & $GodotConsole --headless --path $ProjectDir --script res://tests/run_tests.gd
} elseif ($Sounds) {
    & $GodotConsole --headless --path $ProjectDir --script res://scripts/dev/make_sounds.gd
    if ($LASTEXITCODE -eq 0) {
        # The five gameplay music tracks (about 40 s to render).
        & $GodotConsole --headless --path $ProjectDir --script res://scripts/dev/make_music.gd
    }
    if ($LASTEXITCODE -eq 0) {
        # Import the new files now, so the next run sees them.
        & $GodotConsole --headless --path $ProjectDir --import 2>&1 | Out-Null
    }
} elseif ($Shots) {
    & $GodotConsole --path $ProjectDir res://scenes/dev/shots.tscn -- @ExtraArgs
} elseif ($Film) {
    # Movie Maker steps the game 1/60 s per frame, whatever the machine's speed. The bot plays
    # (average tier unless --autoplay is given); scenes/dev/film.gd clicks for it.
    $frames = Join-Path $BuildDir 'film'
    if (Test-Path $frames) {
        Remove-Item $frames -Recurse -Force
    }
    New-Item -ItemType Directory -Force $frames | Out-Null
    New-Item -ItemType File -Force (Join-Path $BuildDir '.gdignore') | Out-Null
    $filmArgs = @('--persona=film', '--quiet') + $ExtraArgs
    if (-not ($ExtraArgs -match '^--autoplay=')) {
        $filmArgs += '--autoplay=average'
    }
    & $GodotConsole --path $ProjectDir --write-movie (Join-Path $frames 'frame.png') --fixed-fps 60 res://scenes/dev/film.tscn -- @filmArgs
    if ($LASTEXITCODE -ne 0) {
        throw "The film run failed (Godot exit code $LASTEXITCODE)."
    }
    $video = Join-Path $BuildDir 'video\iced-in-gameplay.mp4'
    New-Item -ItemType Directory -Force (Split-Path $video) | Out-Null
    & ffmpeg -v error -y -framerate 60 -i (Join-Path $frames 'frame%08d.png') -i (Join-Path $frames 'frame.wav') `
        -c:v libx264 -preset slow -crf 16 -pix_fmt yuv420p -vf 'scale=out_color_matrix=bt709' `
        -colorspace bt709 -color_primaries bt709 -color_trc bt709 `
        -af 'loudnorm=I=-14:TP=-1.5:LRA=11' -ar 48000 -c:a aac -b:a 192k -movflags +faststart -shortest $video
    if ($LASTEXITCODE -ne 0) {
        throw "ffmpeg failed (exit code $LASTEXITCODE); the frames are in $frames."
    }
    Remove-Item $frames -Recurse -Force
    Write-Host "Film written to $video"
} elseif ($Balance) {
    & $GodotConsole --headless --path $ProjectDir --script res://scripts/dev/balance.gd -- @ExtraArgs
} elseif ($Puzzles) {
    & $GodotConsole --headless --path $ProjectDir --script res://scripts/dev/solve_puzzles.gd -- @ExtraArgs
} elseif ($Editor) {
    & $GodotExe --path $ProjectDir --editor
} elseif ($ExtraArgs) {
    & $GodotConsole --path $ProjectDir -- @ExtraArgs
} else {
    & $GodotConsole --path $ProjectDir
}
exit $LASTEXITCODE
