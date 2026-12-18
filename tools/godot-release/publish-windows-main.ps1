# A single prerelease keeps the public download links stable and leaves
# the normal "latest" releases alone. Verify all assets before switching.
$ErrorActionPreference = 'Stop'
$repo = 'kirvin0/Apex-Universe'
$tag = 'windows-main'
$sha = $env:GITHUB_SHA
if ($env:GITHUB_REPOSITORY -ne $repo -or $env:GITHUB_REF -ne 'refs/heads/main' -or $sha -notmatch '^[a-f0-9]{40}$') {
    throw 'Only builds from the upstream main branch may be published.'
}
$versionLine = Select-String -Path 'games/apex-grand-prix-godot/project.godot' -Pattern '^config/version="(\d+\.\d+\.\d+)"'
$version = $versionLine.Matches[0].Groups[1].Value
$label = "main $sha $version"

function Invoke-GitHub {
    $result = & gh @args
    if ($LASTEXITCODE -ne 0) { throw "GitHub command failed ($($args[0]))."}
    return $result
}
function Read-Release {
    return Invoke-GitHub api "repos/$repo/releases/tags/$tag" | ConvertFrom-Json
}
. "$PSScriptRoot/windows-release-order.ps1"
function Test-Main {
    param($Channel)
    $remote = Invoke-GitHub api "repos/$repo/git/ref/heads/main" --jq '.object.sha'
    $asset = $Channel.assets | Where-Object name -eq 'APEXGrandPrix.exe'
    if ($asset -and -not $asset.label) { throw 'The live Windows build has no source label.' }
    $allowed = Test-WindowsReleaseOrder $sha $remote $version $asset.label {
        param($baseId,$newId)
        $relation = Invoke-GitHub api "repos/$repo/compare/$baseId...$($newId)?per_page=1" --jq '.status'
        return $relation -eq 'ahead'
    }
    if (-not $allowed) {
        if ($remote -eq $sha) { throw 'Refusing a Windows release that would roll back the channel.' }
        Write-Host 'Skipping a superseded or unrelated build.'
    }
    return $allowed
}
function Rename-Asset($asset, $name, $newLabel) {
    return Invoke-GitHub api --method PATCH "repos/$repo/releases/assets/$($asset.id)" -f "name=$name" -f "label=$newLabel" | ConvertFrom-Json
}
function Remove-Asset($asset) {
    Invoke-GitHub api --method DELETE "repos/$repo/releases/assets/$($asset.id)" | Out-Null
}
$existing = Invoke-GitHub api "repos/$repo/releases?per_page=100" --jq '.[] | select(.tag_name=="windows-main") | .id'
if (-not $existing) {
    Invoke-GitHub release create $tag --repo $repo --target $sha --prerelease --latest=false --title 'APEX Grand Prix · Windows main' --notes 'Continuous Windows x64 builds from main. Open APEXGrandPrix.exe directly or use Setup for a desktop shortcut. The asset label identifies its exact source revision.' | Out-Null
}
$release = Read-Release
if (-not $release.prerelease -or $release.draft) { throw 'Unexpected Windows channel configuration.' }
if (-not (Test-Main $release)) { return }

# Only the immediately preceding build needs a compressed patch. Older
# versions can fetch missing ranges directly using the same target index.
$game = (Get-Item 'games/apex-grand-prix-godot/build/APEXGrandPrix.exe').FullName
$index = [IO.Path]::ChangeExtension($game, 'blocks')
$patch = [IO.Path]::ChangeExtension($game, 'delta')
$migration = Join-Path (Split-Path $game) 'APEX-Update.exe'
$prior = $release.assets | Where-Object name -eq 'APEXGrandPrix.blocks'
if (-not $prior) {
    # Bootstrap the channel once from the pre-index EXE on the CI runner.
    $prior = $release.assets | Where-Object name -eq 'APEXGrandPrix.exe'
}
$indexArgs = @($game, $index)
$files = @()
if ($prior -and $prior.label -ne $label) {
    $previous = Join-Path ([IO.Path]::GetTempPath()) ("apex-" + [guid]::NewGuid())
    try {
        Invoke-GitHub release download $tag --repo $repo --pattern $prior.name --dir $previous | Out-Null
        $base = Join-Path $previous $prior.name
        if (('sha256:' + (Get-FileHash -Algorithm SHA256 -LiteralPath $base).Hash) -ne $prior.digest) {
            throw 'Previous asset checksum mismatch.'
        }
        if ($prior.name -eq 'APEXGrandPrix.exe') {
            go -C tools/windows-update run ./cmd/apex-index $base "$base.blocks"
            if ($LASTEXITCODE) { throw 'Could not index the previous release.' }
            $base = "$base.blocks"
        }
        $indexArgs += @($base, $patch)
        $files += $patch
    } catch {
        Write-Warning 'Previous index unavailable. This build will use verified byte ranges.'
    }
}
try {
    go -C tools/windows-update run ./cmd/apex-index @indexArgs
    if ($LASTEXITCODE) { throw 'Could not create the update index.' }
} finally {
    if ($previous -and (Test-Path -LiteralPath $previous)) { Remove-Item -LiteralPath $previous -Recurse -Force }
}
go -C tools/windows-update build -tags migration -trimpath -buildvcs=false -ldflags '-s -w' -o $migration .
if ($LASTEXITCODE) { throw 'Could not build the one-time Windows updater.' }
$files += @($index, $game, 'build/installer/APEX-Grand-Prix-Windows-x64-Setup.exe', $migration, 'build/APEX-services.zip')
$staged = @()
$number = "$($env:GITHUB_RUN_ID)-$($env:GITHUB_RUN_ATTEMPT)"
foreach ($path in $files) {
    $source = Get-Item -LiteralPath $path
    $digest = 'sha256:' + (Get-FileHash -Algorithm SHA256 -LiteralPath $source.FullName).Hash.ToLowerInvariant()
    $tempName = "staging-$number-$($source.Name)"
    $temp = Join-Path $source.DirectoryName $tempName
    New-Item -ItemType HardLink -Path $temp -Target $source.FullName | Out-Null
    Invoke-GitHub release upload $tag "$temp#$label" --repo $repo | Out-Null
    $asset = (Read-Release).assets | Where-Object name -eq $tempName
    if ($asset.digest -ne $digest -or $asset.size -ne $source.Length -or $asset.label -ne $label -or $asset.state -ne 'uploaded') {
        throw "GitHub did not confirm the digest for $($source.Name). The previous download is still active."
    }
    $staged += @{ new = $asset; name = $source.Name; old = ($release.assets | Where-Object name -eq $source.Name) }
}
if (-not (Test-Main (Read-Release))) {
    foreach ($entry in $staged) { Remove-Asset $entry.new }
    return
}
foreach ($entry in $staged) {
    if ($entry.old) { Rename-Asset $entry.old "previous-$number-$($entry.name)" $entry.old.label | Out-Null }
    try {
        $live = Rename-Asset $entry.new $entry.name $label
        if ($live.digest -ne $entry.new.digest -or $live.label -ne $label) { throw 'Published metadata mismatch.' }
    } catch {
        if ($entry.old) { Rename-Asset $entry.old $entry.name $entry.old.label | Out-Null }
        throw
    }
    Write-Host "Verified $($live.browser_download_url) $($live.digest)"
    if ($entry.old) { Remove-Asset $entry.old }
}
Invoke-GitHub release edit $tag --repo $repo --title "MOTERRAIN $version · Windows main · $($sha.Substring(0,8))" --prerelease --latest=false | Out-Null
