# Only the Windows CI runner needs this toolchain. Download official,
# pinned binaries and extract just the x64 Windows export templates.
$ErrorActionPreference = 'Stop'
$engine = Join-Path $env:RUNNER_TEMP 'Godot'
$templates = Join-Path $env:APPDATA 'Godot\export_templates\4.7.2.stable'
New-Item -ItemType Directory -Force -Path $engine,$templates | Out-Null
function Get-VerifiedGodotFile([string]$Name,[string]$Sha256) {
    $file = Join-Path $env:RUNNER_TEMP $Name
    $url = "https://github.com/godotengine/godot-builds/releases/download/4.7.2-stable/$Name"
    curl.exe --fail --location --silent --show-error --retry 3 --output $file $url
    if ($LASTEXITCODE -or (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -ne $Sha256) {
        throw "Download failed or invalid digest for $Name."
    }
    return $file
}
$editor = Get-VerifiedGodotFile 'Godot_v4.7.2-stable_win64.exe.zip' '731980f9608d61333e5baf54a2ef17210acc7a538446c0cb9969f002aca1e953'
Expand-Archive -LiteralPath $editor -DestinationPath $engine -Force
$archive = Get-VerifiedGodotFile 'Godot_v4.7.2-stable_export_templates.tpz' 'f298490b8d44d934be425a5a65a51bf15f422428b229a06a6e11d9ffea248011'
$zip = [IO.Compression.ZipFile]::OpenRead($archive)
try {
    foreach ($file in @('version.txt','windows_release_x86_64.exe','windows_release_x86_64_console.exe','windows_debug_x86_64.exe','windows_debug_x86_64_console.exe')) {
        $entry = $zip.GetEntry("templates/$file")
        if (-not $entry) { throw "Missing template $file" }
        [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,(Join-Path $templates $file),$true)
    }
} finally { $zip.Dispose() }
$binary = Join-Path $engine 'Godot_v4.7.2-stable_win64_console.exe'
if (-not (Test-Path -LiteralPath $binary)) { throw "Missing Godot console executable" }
"GODOT_BIN=$binary" | Out-File -FilePath $env:GITHUB_ENV -Append -Encoding utf8
