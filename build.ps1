$ErrorActionPreference = 'Stop'
$out = Join-Path $PSScriptRoot 'dist'
$stage = Join-Path $out 'Sok'
New-Item -ItemType Directory -Path $stage -Force | Out-Null
$files = 'Sok.ico','widget.ps1','library.ps1','discovery.ps1','add-albums.ps1','launch-search.vbs','launch-widget.vbs','install.ps1','Install.cmd','README.md'
foreach ($name in $files) {
 Copy-Item -LiteralPath (Join-Path $PSScriptRoot $name) -Destination $stage -Force
}
New-Item -Path (Join-Path $stage 'player') -ItemType Directory -Force | Out-Null
Copy-Item (Join-Path $PSScriptRoot 'player/index.html') (Join-Path $stage 'player/index.html') -Force
$package = Join-Path $out 'webview.zip'
Invoke-WebRequest 'https://api.nuget.org/v3-flatcontainer/microsoft.web.webview2/1.0.4402.50/microsoft.web.webview2.1.0.4402.50.nupkg' -OutFile $package
$archive = [IO.Compression.ZipFile]::OpenRead($package)
try {
 foreach ($entry in $archive.Entries) {
  if ($entry.FullName -match '^(lib/net462/Microsoft.Web.WebView2.(Core|Wpf).dll|runtimes/win-x64/native/WebView2Loader.dll)$') {
   [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,(Join-Path $stage $entry.Name),$true)
  }
  if ($entry.FullName -match '^LICENSE.txt$') {
   [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,(Join-Path $stage 'WebView2-LICENSE.txt'),$true)
  }
 }
} finally { $archive.Dispose() }
$files += 'player','Microsoft.Web.WebView2.Core.dll','Microsoft.Web.WebView2.Wpf.dll','WebView2Loader.dll','WebView2-LICENSE.txt'
$paths = $files | ForEach-Object {Join-Path $stage $_}
Compress-Archive -LiteralPath $paths -DestinationPath (Join-Path $out 'Sok-Windows-x64.zip') -Force
