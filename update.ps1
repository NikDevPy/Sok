param([Parameter(Mandatory)][int]$WidgetId)
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$base = 'https://github.com/NikDevPy/Sok/releases'
$folder = Join-Path $env:TEMP ("Sok-" + [guid]::NewGuid())
$restart = $false
function Read-ReleaseText($url) {
 $data = (Invoke-WebRequest $url -UseBasicParsing -TimeoutSec 20).Content
 if ($data -is [byte[]]) { return [Text.Encoding]::ASCII.GetString($data) }
 return $data
}
try {
 $widget = Get-Process -Id $WidgetId
 $installed = [version](Get-Content "$root\VERSION" -Raw).Trim()
 $tag = (Read-ReleaseText "$base/latest/download/VERSION").Trim()
 if ($tag -notmatch '^\d+\.\d+\.\d+$' -or [version]$tag -le $installed) { return }
 $url = "$base/download/v$tag"
 $sums = Read-ReleaseText "$url/SHA256SUMS.txt"
 if ($sums -notmatch '(?im)^([a-f0-9]{64})  Sok-Setup\.exe\r?$') { throw 'Missing setup checksum' }
 $expected = $Matches[1]
 New-Item -ItemType Directory -Path $folder | Out-Null
 $exe = "$folder\Sok-Setup.exe"
 $ProgressPreference = 'SilentlyContinue'
 Invoke-WebRequest "$url/Sok-Setup.exe" -OutFile $exe -UseBasicParsing -TimeoutSec 150
 if ((Get-FileHash $exe).Hash -ne $expected) { throw 'Invalid checksum' }
 $ready = [Threading.EventWaitHandle]::OpenExisting("Local\Sok.Update.$WidgetId")
 $ready.Set() | Out-Null
 $ready.Dispose()
 $widget.WaitForExit()
 $restart = $true
 if ((Get-FileHash $exe).Hash -ne $expected) { throw 'Setup changed while waiting' }
 $setup = Start-Process $exe -ArgumentList "/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /UPDATE=1 /DIR=""$root""" -WindowStyle Hidden -PassThru -Wait
 if ($setup.ExitCode -ne 0) { throw "Setup exit $($setup.ExitCode)" }
} catch {
 Set-Content "$root\update.log" "$(Get-Date -Format s) $($_.Exception.Message)" -Encoding UTF8
} finally {
 if ($restart) { Start-Process "$env:WINDIR\System32\wscript.exe" -ArgumentList """$root\launch-widget.vbs""" -WindowStyle Hidden }
 if (Test-Path "$folder\Sok-Setup.exe") { Remove-Item -LiteralPath "$folder\Sok-Setup.exe" }
 if (Test-Path $folder) { [IO.Directory]::Delete($folder) }
}
