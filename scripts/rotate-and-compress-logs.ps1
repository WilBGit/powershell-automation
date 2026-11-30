[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]
param(
    [Parameter(Mandatory = $true)]
    [ValidateScript({ Test-Path -LiteralPath $_ -PathType Container })]
    [string]$SourcePath,

    [Parameter(Mandatory = $true)]
    [string]$ArchivePath,

    [ValidateRange(1, 3650)]
    [int]$OlderThanDays = 30,

    [switch]$DeleteSource
)

$ErrorActionPreference = 'Stop'
$source = (Resolve-Path -LiteralPath $SourcePath).Path
$archive = [IO.Path]::GetFullPath($ArchivePath)
$cutoff = (Get-Date).AddDays(-$OlderThanDays)
$files = Get-ChildItem -LiteralPath $source -File -Recurse |
    Where-Object { $_.LastWriteTime -lt $cutoff }

$results = [System.Collections.Generic.List[object]]::new()
foreach ($file in $files) {
    $relative = $file.FullName.Substring($source.Length).TrimStart([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar)
    $relativeDirectory = Split-Path -Path $relative -Parent
    $destinationDirectory = if ($relativeDirectory) {
        Join-Path -Path $archive -ChildPath $relativeDirectory
    } else {
        $archive
    }
    $destination = Join-Path -Path $destinationDirectory -ChildPath ($file.Name + '.zip')
    $counter = 1
    while (Test-Path -LiteralPath $destination) {
        $destination = Join-Path -Path $destinationDirectory -ChildPath ("{0}.{1}.zip" -f $file.BaseName, $counter)
        $counter++
    }

    $action = if ($DeleteSource) { 'archive and remove source' } else { 'archive' }
    if ($PSCmdlet.ShouldProcess($file.FullName, "$action to $destination")) {
        New-Item -ItemType Directory -Path $destinationDirectory -Force | Out-Null
        Compress-Archive -LiteralPath $file.FullName -DestinationPath $destination -Force
        if ($DeleteSource) {
            Remove-Item -LiteralPath $file.FullName -Force
        }
        $status = 'archived'
    } else {
        $status = 'would_archive'
    }

    $results.Add([pscustomobject]@{
        source = $file.FullName
        destination = $destination
        last_write_time = $file.LastWriteTime.ToString('o')
        status = $status
    })
}

[pscustomobject]@{
    source = $source
    archive = $archive
    cutoff = $cutoff.ToString('o')
    candidates = $files.Count
    results = $results
} | ConvertTo-Json -Depth 5
