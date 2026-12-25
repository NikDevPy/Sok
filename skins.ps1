$script:classicLogo=$logo.Source
$script:originalStyle=$window.Resources.MergedDictionaries[0]
$script:emerald=@{
 '#B9935D'='#248E55';'#40382D'='#1C3529';'#E2D9CB'='#D4E5DC';'#AA9065'='#51BD76'
 '#211E18'='#07130A';'#24211C'='#0C1911';'#373025'='#142D1D';'#483D2E'='#2A4433'
 '#B9AE9A'='#9CB5A9';'#C6BDAF'='#A7C6B4';'#F8EFDC'='#DDF9E8';'#C9C0B1'='#ACCCBB'
 '#181713'='#050A08';'#292720'='#101D19';'#24231F'='#0D1915';'#393023'='#153D2C'
 '#F6EFDC'='#DCEDE5';'#FAF3E4'='#E9FFF2';'#D1C9BA'='#ADC7BE';'#D7AE72'='#60E4A1'
 '#DCAD69'='#68FFAC';'#F1BE74'='#82FFC2';'#D6A75F'='#38FF91';'#3D372B'='#174530'
 '#564D3D'='#35584A';'#A58A5C'='#4BCE93';'#7D715A'='#348460';'#685940'='#305644'
 '#B4AC9D'='#A7C3B6';'#BDB5A6'='#9DB8A9';'#443D30'='#294539';'#C8C0B1'='#ACD4C1'
}
function Set-Skin {
 $script:epic=$script:preferences.skin -eq 'epic'
 if($script:epic){
  $xml=$styleXml.OuterXml
  foreach($key in $script:emerald.Keys){$xml=$xml.Replace($key,$script:emerald[$key])}
  $window.Resources.MergedDictionaries[0]=[Windows.Markup.XamlReader]::Parse($xml)
  $window.Background='#050A08'
  $window.Foreground='#DCFFEC'
  $logo.Source=[Windows.Media.Imaging.BitmapImage]::new([uri]"$PSScriptRoot\player\crypt.png")
  $logo.Width=52
  $logo.Height=36
  $logo.Stretch='UniformToFill'
  $title.Foreground='#83FFC0'
 } else {
  $window.Resources.MergedDictionaries[0]=$script:originalStyle
  $window.Background='#181713'
  $window.Foreground='#F6EFDC'
  $logo.Source=$script:classicLogo
  $logo.Width=$logo.Height=27
  $logo.Stretch='Uniform'
  $title.Foreground='#F6EFDC'
 }
 Set-StoneFrame
 $searchProgress.Style=$window.FindResource('SearchProgress')
 $nowPlaying.Foreground=if($script:epic){'#72FFAB'}else{'#DCAD69'}
}
function Add-SkinPicker {
 Add-Note (Get-UiText 'Скины' 'Skins')
 $tiles=New-Object Windows.Controls.Primitives.UniformGrid
 $tiles.Columns=2
 $tiles.Margin='-4,0,-4,14'
 foreach($id in 'original','epic'){
  $chosen=($id -eq 'epic') -eq $script:epic
  $stack=New-Object Windows.Controls.StackPanel
  $img=New-Object Windows.Controls.Image
  $img.Height=78
  $img.Stretch='Uniform'
  $file=if($id -eq 'epic'){'player\crypt.png'}else{'original.png'}
  $img.Source=[Windows.Media.Imaging.BitmapImage]::new([uri]"$PSScriptRoot\$file")
  [void]$stack.Children.Add($img)
  $label=New-Object Windows.Controls.TextBlock
  $label.Text=if($id -eq 'epic'){'Winamp Epic'}else{'Original'}
  $label.TextAlignment='Center'
  $label.FontSize=12
  $label.Margin='0,5,0,0'
  $label.TextWrapping='Wrap'
  [void]$stack.Children.Add($label)
  $tile=New-ActionButton $stack {
   param($sender,$eventArgs)
   $script:preferences.skin=$sender.Tag
   Save-Preferences
   Set-Skin
   if($script:epic){Open-Epic}else{Show-Settings}
  }
  $tile.Tag=$id
  $tile.HorizontalContentAlignment='Stretch'
  $tile.Padding='4,6'
  $tile.Margin='4,0'
  $tile.BorderThickness='2'
  if($chosen){$tile.BorderBrush=if($script:epic){'#65FFAD'}else{'#F1BE74'}}
  [void]$tiles.Children.Add($tile)
 }
 [void]$cards.Children.Add($tiles)
 if($script:player){Add-Note (Get-UiText 'Оформление плеера сменится при следующем запуске альбома.' 'Player changes apply when you next open an album.')}
}
function Send-TrackData($description) {
 $data=@{kind='album';title=$nowPlaying.Text;description=$description}|ConvertTo-Json -Compress
 $script:player.CoreWebView2.PostWebMessageAsJson($data)
}
function Stop-Deck {
 if($script:deckTimer){$script:deckTimer.Stop()}
 if($script:metaClient){$script:metaClient.Dispose();$script:metaClient=$null}
 $script:metaTask=$null
 $script:meter=$null
 $script:deckMode=$false
}
function Start-Deck {
 Send-TrackData ''
 $script:metaClient=[Net.WebClient]::new()
 $script:metaClient.Encoding=[Text.Encoding]::UTF8
 $script:metaTask=$script:metaClient.DownloadStringTaskAsync([uri]("https://www.youtube.com/watch?v="+$script:player.Tag))
 $script:deadline=[datetime]::UtcNow.AddSeconds(12)
 $script:nextMeter=[datetime]::MinValue
 if(!$script:mini){$script:player.CoreWebView2.PostWebMessageAsJson('{"kind":"fold","folded":true}')}
 $script:deckTimer.Start()
}
$script:deckTimer=New-Object Windows.Threading.DispatcherTimer
$script:deckTimer.Interval=[timespan]::FromMilliseconds(33)
$script:deckTimer.Add_Tick({
 if(!$script:player){Stop-Deck;return}
 if($script:metaTask -and ($script:metaTask.IsCompleted -or [datetime]::UtcNow -gt $script:deadline)){
  try{
   if($script:metaTask.Status -eq 'RanToCompletion' -and $script:metaTask.Result -match '"shortDescription":("(?:[^"\\]|\\.)*")'){
    $desc=ConvertFrom-Json -InputObject $Matches[1]
    Send-TrackData $desc
   }
  }catch{}finally{$script:metaTask=$null;$script:metaClient.Dispose();$script:metaClient=$null}
 }
 try{
  if([datetime]::UtcNow -ge $script:nextMeter){
   $script:nextMeter=[datetime]::UtcNow.AddSeconds(3)
   if(!$script:devices){
    foreach($part in 'Core','Wasapi'){[void][Reflection.Assembly]::LoadFrom("$PSScriptRoot\NAudio.$part.dll")}
    $script:devices=[NAudio.CoreAudioApi.MMDeviceEnumerator]::new()
   }
   $ids=@($script:player.CoreWebView2.Environment.GetProcessInfos()|ForEach-Object {[int]$_.ProcessId})
   $script:meter=$null
   $dev=$script:devices.GetDefaultAudioEndpoint(0,1)
   $sessions=$dev.AudioSessionManager.Sessions
   for($j=0;$j -lt $sessions.Count;$j++){
    $session=$sessions[$j]
    if($ids -contains [int]$session.GetProcessID -and [int]$session.State -eq 1){$script:meter=$session.AudioMeterInformation;break}
   }
   $dev.Dispose()
   if(!$script:meter){$script:nextMeter=[datetime]::UtcNow.AddMilliseconds(450)}
  }
  if($script:meter){
   $value=$script:meter.MasterPeakValue
   $script:player.CoreWebView2.PostWebMessageAsJson($value.ToString([Globalization.CultureInfo]::InvariantCulture))
  }
 }catch{$script:meter=$null}
})
$script:classicKeys=@($add.Content,$historyButton.Content,$gear.Content)
$script:keyCache=@{}
function Get-StoneKey([int]$index){
 if(!$script:keyCache.ContainsKey($index)){
  $atlas=if($index -lt 9){'keys'}else{'controls'}
  if(!$script:keyCache.ContainsKey($atlas)){
   $script:keyCache[$atlas]=[Windows.Media.Imaging.BitmapImage]::new([uri]"$PSScriptRoot\player\$atlas.png")
  }
  $source=$script:keyCache[$atlas]
  $edge=[int]($source.PixelWidth/3)
  $rect=[Windows.Int32Rect]::new(($index%3)*$edge,[math]::Floor(($index%9)/3)*$edge,$edge,$edge)
  $pic=[Windows.Media.Imaging.CroppedBitmap]::new($source,$rect)
  $pic.Freeze()
  $script:keyCache[$index]=$pic
 }
 return $script:keyCache[$index]
}
function Set-StoneKey($button,$index,$size=30){
 $img=New-Object Windows.Controls.Image
 $img.Source=Get-StoneKey $index
 $img.Width=$img.Height=$size
 [Windows.Media.RenderOptions]::SetBitmapScalingMode($img,'HighQuality')
 $button.Padding='0'
 $button.BorderThickness='0'
 $button.Content=$img
 $button.HorizontalContentAlignment='Center'
}
function Set-StoneFrame {
 $keys=@($add,$historyButton,$gear)
 if($script:epic){
  $frame=[Windows.Media.ImageBrush]::new([Windows.Media.Imaging.BitmapImage]::new([uri]"$PSScriptRoot\player\frame.png"))
  $frame.Stretch='Fill'
  $window.Background=$frame
  $layout.Margin="31,37,31,37"
  $scroll.Margin='0,0,-6,0'
  $cards.Margin='0,0,6,0'
  $header.Margin='9,0,11,7'
  $title.FontFamily='Palatino Linotype'
  $title.FontWeight='Bold'
  for($i=0;$i -lt 3;$i++){Set-StoneKey $keys[$i] $i 32}
  Set-StoneKey $closePlayer 8
  $closePlayer.Width=32
  $script:slab=[Windows.Media.ImageBrush]::new((Get-StoneKey 16))
  $script:slab.Stretch='Fill'
  $script:slab.Opacity=.85
 }else{
  $layout.Margin='22'
  $scroll.Margin='0,0,-12,0'
  $cards.Margin='0,0,12,0'
  $header.Margin='0,0,0,8'
  $title.FontFamily='Georgia'
  $title.FontWeight='Normal'
  for($i=0;$i -lt 3;$i++){$keys[$i].Content=$script:classicKeys[$i]}
  $closePlayer.Content='×'
  $closePlayer.Width=[double]::NaN
  $closePlayer.Padding='8,2'
  $closePlayer.BorderThickness='1'
 }
 Update-MiniButton
}
