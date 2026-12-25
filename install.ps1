$ErrorActionPreference = 'Stop'
$directory = Join-Path $env:LOCALAPPDATA 'Sok'
New-Item -ItemType Directory -Force -Path $directory | Out-Null
foreach ($file in 'VERSION','epic.ps1','skins.ps1','original.png','NAudio-LICENSE.md','RELEASE.md','update.ps1','Sok.ico','widget.ps1','library.ps1','discovery.ps1','add-albums.ps1','launch-search.vbs','launch-widget.vbs','player','NAudio.Core.dll','NAudio.Wasapi.dll','Microsoft.Web.WebView2.Core.dll','Microsoft.Web.WebView2.Wpf.dll','WebView2Loader.dll','WebView2-LICENSE.txt','README.md') {
 Copy-Item -LiteralPath (Join-Path $PSScriptRoot $file) -Destination $directory -Recurse -Force
}
$catalog = Join-Path $directory 'albums.json'
if (-not (Test-Path $catalog)) { Set-Content $catalog '{"albums":[]}' -Encoding UTF8 }
$shell = New-Object -ComObject WScript.Shell
foreach ($folder in 'Desktop','Startup') {
 $link = $shell.CreateShortcut((Join-Path ([Environment]::GetFolderPath($folder)) 'Сок.lnk'))
 $link.TargetPath = Join-Path $env:WINDIR 'System32\wscript.exe'
 $link.Arguments = '"' + (Join-Path $directory 'launch-widget.vbs') + '"'
 $link.WorkingDirectory = $directory
 $link.IconLocation = (Join-Path $directory 'Sok.ico') + ',0'
 $link.Save()
}
Start-Process -FilePath $link.TargetPath -ArgumentList $link.Arguments -WindowStyle Hidden
