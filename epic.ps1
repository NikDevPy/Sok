function Send-Epic($obj){
 if($script:epicReady){$script:epicBrowser.CoreWebView2.PostWebMessageAsJson((ConvertTo-Json -InputObject $obj -Depth 6 -Compress))}
}
function Send-EpicState($action=''){
 $script:epicAlbums=@((Get-Content $path -Raw -Encoding UTF8|ConvertFrom-Json).albums | Where-Object {$_})
 $script:epicWrite=[IO.File]::GetLastWriteTimeUtc($path)
 $notesPath=Join-Path $PSScriptRoot 'RELEASE.md'
 if($script:updateState -eq 'ready' -and (Test-Path "$PSScriptRoot\pending.md")){$notesPath="$PSScriptRoot\pending.md"}
 Send-Epic @{kind='state';action=$action;albums=$script:epicAlbums;ratings=@(Read-Ratings);seen=@($script:library.seen);later=@($script:library.later);prefs=$script:preferences;version=(Get-Content "$PSScriptRoot\VERSION" -Raw).Trim();notes=[IO.File]::ReadAllText($notesPath);update=$script:updateState}
}
function Sync-EpicOutline {
 if($script:epicBrowser){
  [DesktopWidgetNative]::Shape([Windows.Interop.WindowInteropHelper]::new($window).Handle,$true,[bool]$script:epicMini)
 }
}
$window.Add_SizeChanged({Sync-EpicOutline})
$window.Add_DpiChanged({[void]$window.Dispatcher.BeginInvoke([Action]{Sync-EpicOutline})})
function Resize-Epic {
 $handle=[Windows.Interop.WindowInteropHelper]::new($window).Handle
 $area=[Windows.Forms.Screen]::FromHandle($handle).WorkingArea
 $dpi=[Windows.Media.VisualTreeHelper]::GetDpi($window).DpiScaleY
 $h=if($script:epicMini){752}else{980}
 $factor=[Math]::Min(.0072*$script:preferences.scale,($area.Height/$dpi-6)/$h)
 $window.Width=[math]::Round(500*$factor)
 $window.Height=[math]::Round($h*$factor)
 $window.Top=[math]::Max($area.Top/$dpi,[math]::Min($window.Top,$area.Bottom/$dpi-$window.Height))
 $window.Left=[math]::Max($area.Left/$dpi,[math]::Min($window.Left,$area.Right/$dpi-$window.Width))
}
function Exit-Epic {
 [DesktopWidgetNative]::Shape([Windows.Interop.WindowInteropHelper]::new($window).Handle,$false,$false)
 Stop-Deck
 $script:player=$null
 $script:epicReady=$false
 $script:epicMini=$false
 $script:epicStatus.Stop()
 $window.Content=$layout
 if($script:epicBrowser){$script:epicBrowser.Dispose();$script:epicBrowser=$null}
 $script:preferences.skin='original'
 Save-Preferences
 Set-Skin
 Set-HeaderLanguage
 Apply-Preferences
 Show-Collection $false
}
function Invoke-EpicCommand($msg){
 $album=$null
 if($msg.key){$album=$script:epicAlbums | Where-Object {(Get-AlbumKey $_) -eq $msg.key}|Select-Object -First 1}
 switch($msg.cmd){
  'ready' {
   $script:epicReady=$true
   $script:epicLast=''
   Send-EpicState
   $script:epicStatus.Start()
  }
  'original' {Exit-Epic}
  'drag' {
   $script:epicOrigin=[Windows.Forms.Cursor]::Position
   $script:epicLeft=$window.Left
   $script:epicTop=$window.Top
   $script:dragging=$true
   $script:epicDrag.Start()
  }
  'mini' {$script:epicMini=[bool]$msg.value;Resize-Epic}
  'stop' {Stop-Deck;$script:player=$null}
  'check' {
   if($script:updateState -eq 'ready'){$script:restartRequested=$true}
   elseif(!$script:checker){$script:nextCheck=[DateTime]::MinValue}
  }
  'pref' {
   $k=[string]$msg.k
   $v=$msg.v
   switch($k){
    'language' {if($v -notin 'ru','en'){return}}
    'genres' {if($v -isnot [string] -or !$v.Trim() -or $v.Length -gt 300){return}}
    'model' {if($v -notmatch '^gpt-[a-z0-9.-]+$'){return}}
    'compact' {$v=[bool]$v}
    {$_ -in 'text','scale'} {$v=[int]$v;if($v -lt 80 -or $v -gt 160){return}}
    {$_ -in 'discovery','depth'} {if($v -notin 0,1,2){return}}
    default {return}
   }
   $script:preferences[$k]=$v
   Save-Preferences
   if($k -eq 'scale'){Resize-Epic}
  }
  'search' {
   if($msg.mode -eq 'similar' -and $album){$script:currentAlbum=$album;Start-Discovery 'similar'}
   elseif($msg.mode -eq 'surprise'){Start-Discovery 'surprise'}
   else{Start-Discovery 'regular'}
  }
  'seen' {
   $url=($album.links|Where-Object {$_.freeFullRelease -and $_.url -match '^https://www\.youtube\.com/watch\?v=[\w-]{11}$'}|Select-Object -First 1).url
   if($url){
    if($script:linkClient){$script:linkClient.Dispose()}
    $script:linkKey=$msg.key
    $script:linkClient=[Net.WebClient]::new()
    $script:linkCheck=$script:linkClient.DownloadStringTaskAsync([uri]('https://www.youtube.com/oembed?format=json&url='+[uri]::EscapeDataString($url)))
   }
   if($album -and $script:library.seen -notcontains $msg.key){$script:library.seen=@($script:library.seen)+$msg.key;Save-Library}
  }
  'save' {
   if(!$album){return}
   if($script:library.later -contains $msg.key){$script:library.later=@($script:library.later|Where-Object {$_ -ne $msg.key})}
   else{$script:library.later=@($script:library.later)+$msg.key}
   Save-Library
   Send-EpicState 'saved'
  }
  'rate' {
   if(!$album -or [int]$msg.value -notin (1..10)){return}
   $script:currentAlbum=$album
   $script:dislike=[pscustomobject]@{SelectedIndex=[int][bool]$msg.reason;SelectedItem=[string]$msg.reason}
   Save-Rating ([int]$msg.value)
   Send-EpicState 'rated'
  }
  'source' {
   if(!$album){return}
   $url=$album.source
   if(!$url -and $album.story -match '\]\((https://[^\s)]+)\)'){$url=$Matches[1]}
   if($url -match '^https://[a-zA-Z0-9.-]+(/[^"\s]*)?$'){Start-Process -FilePath $url}
  }
  {$_ -in 'listen','external'} {
   if(!$album){return}
   $link=$album.links|Where-Object {$_.freeFullRelease -and $_.url -match '^https://www\.youtube\.com/watch\?v=[\w-]{11}$'}|Select-Object -First 1
   if(!$link){return}
   if($msg.cmd -eq 'external'){Start-Process -FilePath $link.url;return}
   Stop-Deck
   $script:player=$script:epicBrowser
   $script:player.Tag=$link.url.Split('=')[-1]
   $nowPlaying.Text=$album.title
   Start-Deck
  }
 }
}
$script:epicDrag=New-Object Windows.Threading.DispatcherTimer
$script:epicDrag.Interval=[timespan]::FromMilliseconds(16)
$script:epicDrag.Add_Tick({
 if([Windows.Forms.Control]::MouseButtons -ne [Windows.Forms.MouseButtons]::Left){
  $script:epicDrag.Stop()
  $script:dragging=$false
  Resize-Epic
  @{left=$window.Left;top=$window.Top}|ConvertTo-Json|Set-Content -LiteralPath $positionPath -Encoding UTF8
  Send-Behind
  return
 }
 $point=[Windows.Forms.Cursor]::Position
 $dpi=[Windows.Media.VisualTreeHelper]::GetDpi($window).DpiScaleY
 $window.Left=$script:epicLeft+($point.X-$script:epicOrigin.X)/$dpi
 $window.Top=$script:epicTop+($point.Y-$script:epicOrigin.Y)/$dpi
})
$script:epicStatus=New-Object Windows.Threading.DispatcherTimer
$script:epicStatus.Interval=[timespan]::FromMilliseconds(400)
$script:epicStatus.Add_Tick({
 try{
  if(!$script:epicReady){return}
  if($script:linkCheck -and $script:linkCheck.IsCompleted){
   if($script:linkCheck.IsFaulted -and [int]$script:linkCheck.Exception.GetBaseException().Response.StatusCode -in 401,403,404,410){
    Send-Epic @{kind='missing';key=$script:linkKey}
   }
   $script:linkCheck=$null
   $script:linkClient.Dispose()
   $script:linkClient=$null
  }
  if([IO.File]::GetLastWriteTimeUtc($path) -ne $script:epicWrite){Send-EpicState 'refresh'}
  $line=if($searchStatus.Visibility -eq 'Visible'){$searchStatus.Text}else{''}
  $sig="$($script:updateState)|$($add.IsEnabled)|$line"
  if($sig -ne $script:epicLast){
   if($script:updateState -eq 'ready' -and $script:epicLast -notlike 'ready|*'){Send-EpicState}
   Send-Epic @{kind='status';busy=(!$add.IsEnabled);text=$line;update=$script:updateState}
   $script:epicLast=$sig
  }
 }catch{Set-Content "$PSScriptRoot\epic.log" $_.Exception.Message}
})
function Open-Epic {
 if($script:epicBrowser){return}
 if($script:player){Stop-AlbumPlayer}
 try{
  Add-Type -AssemblyName System.Windows.Forms
  foreach($part in 'Core','Wpf'){[void][Reflection.Assembly]::LoadFrom("$PSScriptRoot\Microsoft.Web.WebView2.$part.dll")}
  $script:epicBrowser=New-Object Microsoft.Web.WebView2.Wpf.WebView2
  $web=$script:epicBrowser
  $web.DefaultBackgroundColor=[Drawing.Color]::FromArgb(7,9,8)
  $web.CreationProperties=New-Object Microsoft.Web.WebView2.Wpf.CoreWebView2CreationProperties
  $web.CreationProperties.UserDataFolder=Join-Path $env:LOCALAPPDATA 'FridayRecords\Player'
  $web.Add_CoreWebView2InitializationCompleted({
   param($view,$initEvent)
   if(!$initEvent.IsSuccess){Set-Content "$PSScriptRoot\epic.log" $initEvent.InitializationException.Message;Exit-Epic;return}
   $core=$view.CoreWebView2
   $core.Settings.AreDefaultContextMenusEnabled=$false
   $core.Settings.IsZoomControlEnabled=$false
   $core.Settings.IsStatusBarEnabled=$false
   $core.Settings.AreDevToolsEnabled=$false
   foreach($site in 'sok.example','stream.sok.example'){$core.SetVirtualHostNameToFolderMapping($site,"$PSScriptRoot\player",'DenyCors')}
   $core.Add_NavigationStarting({param($source,$nav) if($nav.Uri -ne 'https://sok.example/epic.html'){$nav.Cancel=$true}})
   $core.Add_NewWindowRequested({param($source,$nav) $nav.Handled=$true;if($nav.Uri -match '^https://(www\.)?youtube\.com/'){Start-Process -FilePath $nav.Uri}})
   $view.Add_WebMessageReceived({
    param($source,$message)
    if($message.Source -ne 'https://sok.example/epic.html'){return}
    try{Invoke-EpicCommand ($message.WebMessageAsJson|ConvertFrom-Json -ErrorAction Stop)}
    catch{Set-Content "$PSScriptRoot\epic.log" "$($_.Exception.Message) $($_.ScriptStackTrace)";Send-Epic @{kind='notice';text=(Get-UiText 'Не удалось выполнить действие' 'Action failed')}}
   })
   $core.Navigate('https://sok.example/epic.html')
  })
  $window.Content=$web
  Resize-Epic
  Sync-EpicOutline
  [void]$web.EnsureCoreWebView2Async($null)
 }catch{Set-Content "$PSScriptRoot\epic.log" "$($_.Exception.Message) $($_.ScriptStackTrace)";Exit-Epic}
}
