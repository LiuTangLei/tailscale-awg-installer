# Offline regression checks for Windows release selection and pinning.
# The installer is parsed and only the selected helper functions are imported, so
# no download or system change happens here.
[CmdletBinding()]
param(
  [string]$InstallerPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'install-windows.ps1')
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$resolvedInstallerPath = (Resolve-Path -LiteralPath $InstallerPath).Path
$tokens = $null
$parseErrors = $null
$script:InstallerAst = [System.Management.Automation.Language.Parser]::ParseFile(
  $resolvedInstallerPath,
  [ref]$tokens,
  [ref]$parseErrors
)
if ($parseErrors.Count -ne 0) {
  $details = ($parseErrors | ForEach-Object { $_.Message }) -join '; '
  throw "PowerShell parser errors in ${resolvedInstallerPath}: $details"
}

function Import-InstallerFunction([string]$Name) {
  $matches = @($script:InstallerAst.FindAll({
    param($node)
    return ($node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $Name)
  }, $true))
  if ($matches.Count -ne 1) {
    throw "Expected exactly one function named '$Name' in $resolvedInstallerPath; found $($matches.Count)"
  }

  $definition = $matches[0].Extent.Text
  $pattern = '(?i)^\s*function\s+' + [regex]::Escape($Name)
  $definition = [regex]::Replace($definition, $pattern, "function script:$Name", 1)
  Invoke-Expression $definition
}

foreach ($name in @(
    'Get-ReleaseArchitecture',
    'Get-VerifiedReleaseAsset',
    'Assert-ReleaseDigest',
    'Get-ForkBinaryVersion',
    'Get-WindowsGuiVersion',
    'Get-VersionObjectFromTag',
    'Get-ReleasePublishedAt',
    'Select-FirstItem',
    'Get-ReleaseTagName',
    'Select-HighestVersionRelease'
  )) {
  Import-InstallerFunction -Name $name
}

function Assert-Equal($Actual, $Expected, [string]$Label) {
  if ($Actual -ne $Expected) {
    throw "FAIL: ${Label}: got '$Actual', expected '$Expected'"
  }
}

function New-Release([string]$Tag, [bool]$Prerelease = $false, [datetime]$Published = [datetime]'2026-01-01T00:00:00') {
  return [pscustomobject]@{
    tag_name     = $Tag
    prerelease   = $Prerelease
    published_at = $Published
  }
}

$binary = Get-ForkBinaryVersion 'v1.106.7'
Assert-Equal $binary '1.106.7' 'verify both fork binaries at the requested version'
Assert-Equal (Get-WindowsGuiVersion $binary) '1.106.6' 'reuse the installed Windows GUI for the Android-only release'
Assert-Equal (Get-WindowsGuiVersion '1.106.8') '1.106.8' 'other versions require the matching GUI'

$plain = @(
  New-Release 'v1.106.11-r1'
  New-Release 'v1.106.9'
  New-Release 'v1.106.10'
)
$selected = Select-HighestVersionRelease -Releases $plain -Prerelease $false
Assert-Equal (Get-ReleaseTagName -Release $selected) 'v1.106.10' 'stable tags use numeric upstream versions'

$mixed = @(
  New-Release 'v1.106.6'
  New-Release 'v1.106.5-rc1' -Prerelease $true
)
$selected = Select-HighestVersionRelease -Releases $mixed -Prerelease $true
Assert-Equal (Get-ReleaseTagName -Release $selected) 'v1.106.5-rc1' 'prerelease selection stays filtered'
$selected = Select-HighestVersionRelease -Releases $mixed -Prerelease $false
Assert-Equal (Get-ReleaseTagName -Release $selected) 'v1.106.6' 'stable selection ignores prerelease'

$stable = @( (New-Release 'v1.106.7'), (New-Release 'v1.106.6-fix.1') )
$selected = Select-HighestVersionRelease -Releases $stable -Prerelease $false
Assert-Equal (Get-ReleaseTagName -Release $selected) 'v1.106.7' 'select plain release'
$selected = Select-HighestVersionRelease -Releases ($stable + (New-Release 'v1.106.8')) -Prerelease $false
Assert-Equal (Get-ReleaseTagName -Release $selected) 'v1.106.8' 'select newest stable version'

$noPrerelease = Select-HighestVersionRelease -Releases @(New-Release 'v1.106.6') -Prerelease $true
if ($null -ne $noPrerelease) {
  throw 'FAIL: prerelease-only selection must return null when no prerelease exists'
}

# When tags are equal, the newest publication wins.
$sameVersion = @(
  New-Release 'v1.106.6' -Published ([datetime]'2026-01-01T00:00:00')
  New-Release 'v1.106.6' -Published ([datetime]'2026-02-01T00:00:00')
)
$selected = Select-HighestVersionRelease -Releases $sameVersion -Prerelease $false
Assert-Equal ($selected.published_at.Ticks) (([datetime]'2026-02-01T00:00:00').Ticks) 'publication tie-breaker'

function Write-Ok([string]$Message) {}
function Assert-Rejected([scriptblock]$Action) {
  try { & $Action } catch { return }
  throw "Invalid release accepted by $Action"
}
Assert-Equal (Get-ReleaseArchitecture @(9, 9)) 'amd64' 'two x64 processors'
Assert-Equal (Get-ReleaseArchitecture @(12)) 'arm64' 'arm64'
Assert-Rejected { Get-ReleaseArchitecture @(9, 12) }
Assert-Rejected { Get-ReleaseArchitecture @(0) }

$asset = [pscustomobject]@{name='tailscale-windows-amd64.exe'; digest='sha256:' + (Get-FileHash $resolvedInstallerPath -Algorithm SHA256).Hash}
$release = [pscustomobject]@{tag_name='v1.106.6'; assets=@($asset)}
$verified = Get-VerifiedReleaseAsset $release 'v1.106.6' $asset.name
Assert-ReleaseDigest $resolvedInstallerPath $verified.name $verified.digest
Assert-Rejected { Assert-ReleaseDigest $resolvedInstallerPath $asset.name ('sha256:' + ('0' * 64)) }
Assert-Rejected { Get-VerifiedReleaseAsset $release 'v1.106.4' $asset.name }
Assert-Rejected { Get-VerifiedReleaseAsset $release 'v1.106.6' 'tailscale-windows-arm64.exe' }
$release.assets = @($asset, $asset)
Assert-Rejected { Get-VerifiedReleaseAsset $release 'v1.106.6' $asset.name }
$release.assets = @($asset)
foreach ($bad in @('', $null, 'sha256:bad', ($verified.digest + [char]10))) {
  $asset.digest = $bad
  Assert-Rejected { Get-VerifiedReleaseAsset $release 'v1.106.6' $asset.name }
  Assert-Rejected { Assert-ReleaseDigest $resolvedInstallerPath $asset.name $bad }
}

Write-Host 'All Windows release selection and pinning checks passed.'
