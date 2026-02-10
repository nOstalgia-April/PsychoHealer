param(
    [string]$BaseRef = "HEAD"
)

# Guard: forbid adding NEW files directly under legacy roots scripts/ and tscns/.
# Existing/moved files are fine during migration; this only targets added paths.

$added = git diff --name-only --diff-filter=A $BaseRef --
if (-not $added) {
    Write-Output "No added files detected from $BaseRef."
    exit 0
}

$violations = @()
foreach ($path in $added) {
    if ($path -match '^scripts/[^/]+$' -or $path -match '^tscns/[^/]+$') {
        $violations += $path
    }
}

if ($violations.Count -gt 0) {
    Write-Error "Legacy root guard failed. New files under scripts/ or tscns/ root are not allowed:`n$($violations -join "`n")"
    exit 1
}

Write-Output "Legacy root guard passed."
