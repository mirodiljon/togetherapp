param(
    [string]$BuildDir = "build/web"
)

$indexFile = Join-Path $BuildDir "index.html"

if (-not (Test-Path -LiteralPath $indexFile)) {
    Write-Host "ERROR: index.html not found at $indexFile" -ForegroundColor Red
    exit 1
}

$key = $env:GOOGLE_MAPS_API_KEY
if ([string]::IsNullOrWhiteSpace($key)) {
    Write-Host "WARNING: GOOGLE_MAPS_API_KEY environment variable is not set or empty. Maps will not load." -ForegroundColor Yellow
    exit 0
}

$content = [System.IO.File]::ReadAllText($indexFile)
if ($content -notmatch '__GOOGLE_MAPS_API_KEY_PLACEHOLDER__') {
    Write-Host "ERROR: placeholder not found in $indexFile" -ForegroundColor Red
    exit 1
}

$content = $content.Replace('__GOOGLE_MAPS_API_KEY_PLACEHOLDER__', $key)
[System.IO.File]::WriteAllText($indexFile, $content)

Write-Host "Successfully injected Google Maps API key into $indexFile (key value not shown)." -ForegroundColor Green
exit 0