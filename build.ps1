$ErrorActionPreference = 'Stop'
$out = Join-Path $PSScriptRoot 'dist'
$stage = Join-Path $out ('payload-' + [guid]::NewGuid())
New-Item -ItemType Directory -Path $stage -Force | Out-Null
$files = 'VERSION','epic.ps1','skins.ps1','original.png','NAudio-LICENSE.md','RELEASE.md','update.ps1','Sok.ico','widget.ps1','library.ps1','discovery.ps1','add-albums.ps1','launch-search.vbs','launch-widget.vbs','install.ps1','Install.cmd','README.md'
foreach ($name in $files) {
 Copy-Item -LiteralPath (Join-Path $PSScriptRoot $name) -Destination $stage -Force
}
New-Item -Path (Join-Path $stage 'player') -ItemType Directory -Force | Out-Null
foreach ($asset in 'index.html','deck.css','deck.js','epic.js','epic.html','epic.css','sheet1.png','sheet2.png','sheet3.png','sheet4.png','sheet5.png','sheet6.png','crypt.png','keys.png','controls.png','frame.png','energy.png') {
 Copy-Item "$PSScriptRoot/player/$asset" "$stage/player/$asset" -Force
}
$hashes = @{
 core='794645DBFD30E4880663D52D9D9224D55C301FA54228FF623C95D572C7887347'
 wasapi='C8396B8DBAB86A2619EDFD9158BEAF18C21CB86677099B5594950FD8651B9D1A'
}
foreach($n in 'Core','Wasapi'){
 $pkg="naudio.$($n.ToLowerInvariant())"
 $zip="$out/$pkg.zip"
 Invoke-WebRequest "https://api.nuget.org/v3-flatcontainer/$pkg/2.2.1/$pkg.2.2.1.nupkg" -OutFile $zip
 if ((Get-FileHash $zip).Hash -ne $hashes[$n]) { throw 'Invalid NAudio package' }
 $archive=[IO.Compression.ZipFile]::OpenRead($zip)
 $dll="NAudio.$n.dll"
 try { [IO.Compression.ZipFileExtensions]::ExtractToFile($archive.GetEntry("lib/netstandard2.0/$dll"),"$stage/$dll",$true) } finally { $archive.Dispose() }
 $files += $dll
}
Copy-Item "$stage/original.png" "$stage/player/original.png"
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

$version = (Get-Content "$PSScriptRoot\VERSION" -Raw).Trim()
if ($env:GITHUB_REF_TYPE -eq 'tag' -and $env:GITHUB_REF_NAME -ne "v$version") { throw 'Tag/version mismatch' }
$compiler = "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe"
if (!(Test-Path $compiler)) { $compiler = "$out\compiler\ISCC.exe" }
& $compiler /Qp "/DVersion=$version" "/DPayload=$stage" "$PSScriptRoot\setup.iss"
if ($LASTEXITCODE) { throw 'Setup build failed' }
Get-FileHash "$out\Sok-Windows-x64.zip","$out\Sok-Setup.exe" | ForEach-Object { "$($_.Hash)  $(Split-Path $_.Path -Leaf)" } | Set-Content "$out\SHA256SUMS.txt" -Encoding ascii
