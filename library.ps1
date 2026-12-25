$libraryPath = Join-Path $PSScriptRoot 'library.json'
$script:library = @{ seen = @(); later = @() }
if (Test-Path $libraryPath) {
 $script:library = Get-Content $libraryPath -Raw -Encoding UTF8 | ConvertFrom-Json
}
$script:page = 0
$script:laterView = $false
function Get-AlbumKey($album) { return "$($album.artist) / $($album.title)" }
function Save-Library {
 $tmp = "$libraryPath.tmp"
 $script:library | ConvertTo-Json -Depth 4 | Set-Content $tmp -Encoding UTF8 -ErrorAction Stop
 Move-Item -LiteralPath $tmp -Destination $libraryPath -Force -ErrorAction Stop
}
function New-ActionButton($text, $action) {
 $control = New-Object Windows.Controls.Button
 $control.Content = $text
 $control.Margin = '0,0,6,9'
 $control.Padding = '9,5'
 $control.Add_Click($action)
 return $control
}
function Add-Note($message) {
 $note = New-Object Windows.Controls.TextBlock
 $note.Text = $message
 $note.TextWrapping = 'Wrap'
 $note.Foreground = '#DCAD69'
 $note.Margin = '0,0,0,12'
 [void]$cards.Children.Add($note)
}
function Get-StyleNames($album) {
 $description = "$($album.genre) $($album.title)"
 if ($description -match 'джангл|jungle|drum and bass|драм-н-бейс') { 'джангл и драм-н-бейс' }
 if ($description -match 'dub|даб') { 'даб' }
 if ($description -match 'регги|reggae') { 'регги' }
 if ($description -match 'funk|фанк') { 'фанк' }
 if ($description -match 'джаз|jazz') { 'джаз' }
}
function Get-PreferencesSummary {
 $latestRatings = @(Read-Ratings | Group-Object artist,title | ForEach-Object { $_.Group[-1] })
 $script:favorites = @($latestRatings | Where-Object rating -ge 7 | Sort-Object rating -Descending)
 if (-not $script:favorites.Count) { return (Get-UiText 'Оцените альбомы, чтобы уточнить рекомендации.' 'Rate albums to refine your recommendations.') }
 $catalog = (Get-Content $path -Raw -Encoding UTF8 | ConvertFrom-Json).albums
 $lines = foreach ($favorite in $script:favorites) {
  $record = $catalog | Where-Object { $_.artist -eq $favorite.artist -and $_.title -eq $favorite.title } | Select-Object -First 1
  $favorite | Add-Member -NotePropertyName Styles -NotePropertyValue @(Get-StyleNames $record) -Force
  "$($favorite.rating)/10  $($favorite.artist) — $($favorite.title)"
 }
 $genres = @($script:favorites.Styles | Select-Object -Unique) -join ', '
 return "$genres`n`n$($lines -join "`n")"
}
function Show-Reason($album) {
 if ($album.reason) { Add-Note $album.reason; return }
 $null = Get-PreferencesSummary
 $styles = @(Get-StyleNames $album)
 foreach ($favorite in $script:favorites) {
  if ((Get-AlbumKey $favorite) -eq (Get-AlbumKey $album)) { continue }
  $common = $favorite.Styles | Where-Object { $_ -in $styles } | Select-Object -First 1
  if ($common) {
   Add-Note "Вам понравился «$($favorite.title)» ($($favorite.rating)/10). В обеих записях есть $common."
   return
  }
 }
 if (-not $script:showHistory) { Add-Note "Попробуйте новое направление · $($album.genre)" }
}
function Add-DiscoverySettings {
 $modeTitle = New-Object Windows.Controls.TextBlock
 $modeTitle.Text = (Get-UiText 'Режим открытия' 'Discovery mode')
 $modeTitle.FontWeight = 'SemiBold'
 $modeTitle.Foreground = '#E2D9CB'
 [void]$cards.Children.Add($modeTitle)
 $mode = New-Object Windows.Controls.ComboBox
 $mode.Style = $window.FindResource('ModelPicker')
 $mode.Margin = '0,8,0,18'
 $mode.ItemsSource = @((Get-UiText 'Ближе к моему вкусу' 'Close to my taste'),(Get-UiText 'Баланс' 'Balanced'),(Get-UiText 'Эксперименты' 'Experimental'))
 $mode.SelectedIndex = $script:preferences.discovery
 $mode.Add_SelectionChanged({
  param($sender,$eventArgs)
  $script:preferences.discovery = $sender.SelectedIndex
  $script:preferences | ConvertTo-Json | Set-Content $settingsPath -Encoding UTF8
 })
 [void]$cards.Children.Add($mode)
 $summary = Get-PreferencesSummary
 Add-Note (Get-UiText 'Мои вкусы' 'My taste')
 $genres = New-Object Windows.Controls.TextBlock
 $genres.Text = ($summary -split "`n")[0]
 $genres.TextWrapping = 'Wrap'
 $genres.Foreground = '#C6BDAF'
 $genres.Margin = '0,0,0,10'
 [void]$cards.Children.Add($genres)
 foreach ($record in $script:favorites) {
  $row = New-Object Windows.Controls.DockPanel
  $row.Margin = '0,0,0,8'
  $score = New-Object Windows.Controls.TextBlock
  $score.Text = "★ $($record.rating)"
  $score.Foreground = '#DCAD69'
  $score.Margin = '0,0,14,0'
  [void]$row.Children.Add($score)
  $name = New-Object Windows.Controls.TextBlock
  $name.Text = "$($record.artist) — $($record.title)"
  $name.TextWrapping = 'Wrap'
  [void]$row.Children.Add($name)
  [void]$cards.Children.Add($row)
 }
}
function New-LibraryIcon($name,$geometry,$action,$active=$false) {
 $glyph = New-Object Windows.Shapes.Path
 $glyph.Data = [Windows.Media.Geometry]::Parse($geometry)
 $glyph.Stroke = if ($active) { '#F1BE74' } else { '#C8C0B1' }
 $glyph.StrokeThickness = 1.6
 $glyph.StrokeLineJoin = 'Round'
 $glyph.Width = 18
 $glyph.Height = 18
 $control = New-ActionButton $glyph $action
 $control.Width = 31
 $control.Height = 29
 $control.Margin = '0'
 $control.Padding = '0'
 $control.HorizontalContentAlignment = 'Center'
 $control.BorderThickness = '0'
 $control.Background = if ($active) { '#393023' } else { 'Transparent' }
 $control.ToolTip = $name
 [Windows.Automation.AutomationProperties]::SetName($control,$name)
 return $control
}
function Add-LibraryControls {
 $actions = New-Object Windows.Controls.DockPanel
 $actions.Margin = '0,0,0,13'
 $actions.LastChildFill = $false
 $views = New-Object Windows.Controls.StackPanel
 $views.Orientation = 'Horizontal'
 [Windows.Controls.DockPanel]::SetDock($views,'Right')
 $change = {
  param($sender,$eventArgs)
  $scroll.ScrollToTop()
  $script:preferences.compact = $sender.Tag
  $script:preferences | ConvertTo-Json | Set-Content $settingsPath -Encoding UTF8
  $script:page = 0
  Update-Cards
 }
 $list = New-LibraryIcon (Get-UiText 'Список' 'List') 'M2,4 H4 M6,4 H16 M2,9 H4 M6,9 H16 M2,14 H4 M6,14 H16' $change (-not $script:preferences.compact)
 $single = New-LibraryIcon (Get-UiText 'По одной' 'One at a time') 'M3,2 H15 V13 H3 Z M5,16 H13' $change $script:preferences.compact
 if($script:epic){
  Set-StoneKey $list 9 29
  Set-StoneKey $single 10 29
  if($script:preferences.compact){$list.Opacity=.55}else{$single.Opacity=.55}
 }
 $list.Tag = $false
 $list.Margin = '0,0,7,0'
 $single.Tag = $true
 [void]$views.Children.Add($list)
 [void]$views.Children.Add($single)
 [void]$actions.Children.Add($views)
 foreach ($later in @($false,$true)) {
  $text = if ($later) { (Get-UiText 'На потом' 'Later') + "  $(@($script:library.later).Count)" } else { (Get-UiText 'Новинки' 'New') }
  $tab = New-ActionButton $text {
   param($sender,$eventArgs)
   $script:laterView = $sender.Tag
   $script:page = 0
   Update-Cards
  }
  $tab.Tag = $later
  $tab.Template = $window.FindResource('LibraryTab')
  $tab.BorderBrush = 'Transparent'
  $tab.Margin = '0,0,10,0'
  $tab.Padding = '2,5'
  $tab.FontSize = 11
  $tab.Background = 'Transparent'
  $tab.BorderThickness = '0'
  $tab.Foreground = '#B4AC9D'
  if ($later -eq $script:laterView) {
   $tab.Foreground = '#F1BE74'
   $tab.FontWeight = 'SemiBold'
   $tab.BorderBrush = '#D6A75F'
   $tab.BorderThickness = '0,0,0,2'
  }
  [void]$actions.Children.Add($tab)
 }
 $libraryBar.Content = $actions
}
function Show-SingleCard {
 $total = $cards.Children.Count
 $script:page = (($script:page % $total) + $total) % $total
 $album = $cards.Children[$script:page].Tag
 $cards.Children.Clear()
 $nav = New-Object Windows.Controls.DockPanel
 if ($total -gt 1) {
  $prev = New-LibraryIcon (Get-UiText 'Предыдущий альбом' 'Previous album') 'M12,2 L5,9 L12,16' { $script:page--; Update-Cards }
  $next = New-LibraryIcon (Get-UiText 'Следующий альбом' 'Next album') 'M6,2 L13,9 L6,16' { $script:page++; Update-Cards }
  if($script:epic){Set-StoneKey $prev 12 27;Set-StoneKey $next 13 27}
  [Windows.Controls.DockPanel]::SetDock($next,'Right')
  [void]$nav.Children.Add($prev)
  [void]$nav.Children.Add($next)
 }
 $cover = New-Cover $album.cover 224
 if ($album.cover -match 'ytimg\.com/.+/hqdefault') {
  $cover.RenderTransformOrigin = '0.5,0.5'
  $cover.RenderTransform = [Windows.Media.ScaleTransform]::new(1.34,1.34)
 }
 $cover.Margin = '0'
 $frame = New-Object Windows.Controls.Grid
 $frame.ClipToBounds = $true
 [void]$frame.Children.Add($cover)
 $open = New-ActionButton $frame { param($sender,$eventArgs) Show-Album $sender.Tag }
 $open.Padding = '0'
 $open.BorderThickness = '0'
 $open.Margin = '0'
 $open.ToolTip = (Get-UiText 'Открыть альбом' 'Open album')
 $open.Tag = $album
 $open.HorizontalAlignment = 'Center'
 [void]$nav.Children.Add($open)
 [void]$cards.Children.Add($nav)
 $dot = if ($script:library.seen -notcontains (Get-AlbumKey $album)) { '● ' } else { '' }
 foreach ($part in @(
  @{text=$album.title; size=18; color='#F8EFDC'; margin='0,13,0,3'}
  @{text=$album.artist; size=12; color='#C9C0B1'; margin='0,0,0,9'}
  @{text="$dot$($script:page+1) / $total"; size=10; color='#DCAD69'; margin='0,0,0,4'}
 )) {
  $caption = New-Object Windows.Controls.TextBlock
  $caption.Text = $part.text
  $caption.TextAlignment = 'Center'
  $caption.TextWrapping = 'Wrap'
  $caption.FontSize = $part.size
  $caption.Foreground = $part.color
  $caption.Margin = $part.margin
  if ($part.size -eq 18) { $caption.FontFamily = 'Georgia' }
  [void]$cards.Children.Add($caption)
 }
 $cover.BeginAnimation([Windows.UIElement]::OpacityProperty,[Windows.Media.Animation.DoubleAnimation]::new(0.35,1.0,[TimeSpan]::FromMilliseconds(240)))
 $script:activeArt = $cover
 Set-CoverAccent $cover
}
function Stop-AlbumPlayer {
 Stop-Deck
 if ($script:mini) { Set-MiniMode $false }
 if ($script:player) {
  $playerDock.Visibility = 'Collapsed'
  [void]$playerDock.Children.Remove($script:player)
  $script:player.Dispose()
  $script:player = $null
  if ($script:playButton) { $script:playButton.Content = (Get-UiText '▶ Слушать здесь' '▶ Play here') }
 }
}
function Start-AlbumPlayer($sender) {
 if ($script:player) {
  $same = $script:player.Tag -eq $sender.Tag
  Stop-AlbumPlayer
  if ($same) { return }
 }
 try {
  foreach ($part in 'Core','Wpf') {
   [void][Reflection.Assembly]::LoadFrom((Join-Path $PSScriptRoot "Microsoft.Web.WebView2.$part.dll"))
  }
  $script:player = New-Object Microsoft.Web.WebView2.Wpf.WebView2
  $browser = $script:player
  $script:playButton = $sender
  $nowPlaying.Text = $script:currentAlbum.title
  $miniArt.Source = (New-Cover $script:currentAlbum.cover 36).Source
  $nowPlaying.ToolTip = Get-AlbumKey $script:currentAlbum
  $playerDock.Visibility = 'Visible'
  $script:deckMode = $script:epic
  $browser.Height = 205
  $browser.Tag = $sender.Tag
  $browser.CreationProperties = New-Object Microsoft.Web.WebView2.Wpf.CoreWebView2CreationProperties
  $browser.CreationProperties.UserDataFolder = Join-Path $env:LOCALAPPDATA 'FridayRecords\Player'
  $browser.Add_CoreWebView2InitializationCompleted({
   param($view,$eventArgs)
   if (-not $eventArgs.IsSuccess) { Stop-AlbumPlayer; $script:playButton.Content = (Get-UiText 'Откройте на YouTube' 'Open on YouTube'); return }
   $view.Add_WebMessageReceived({
    param($source,$message)
    if ($message.Source -like 'https://sok.example/*' -and $source -eq $script:player -and $message.TryGetWebMessageAsString() -eq 'deck') { Start-Deck; return }
    if ($message.Source -like 'https://sok.example/*' -and $message.TryGetWebMessageAsString() -eq 'unavailable') {
     $nowPlaying.Text = (Get-UiText 'Недоступно · Открыть на YouTube ↗' 'Unavailable · Open on YouTube ↗')
    }
   })
   $view.CoreWebView2.SetVirtualHostNameToFolderMapping('sok.example',(Join-Path $PSScriptRoot 'player'),'DenyCors')
   $query=if($script:deckMode){"?crypt&lang=$($script:preferences.language)"}else{''}
   $view.CoreWebView2.Navigate("https://sok.example/index.html$query#$($view.Tag)")
  })
  [void]$playerDock.Children.Add($browser)
  [void]$browser.EnsureCoreWebView2Async($null)
  if($script:deckMode){Set-MiniMode $true}
  $sender.Content = (Get-UiText '■ Закрыть плеер' '■ Close player')
 } catch {
  Stop-AlbumPlayer
  $sender.Content = (Get-UiText 'Плеер недоступен' 'Player unavailable')
  $sender.IsEnabled = $false
 }
}
function Add-ListeningControls($album) {
 foreach ($link in $album.links) {
  if (-not $link.freeFullRelease -or $link.url -notmatch '^https://www\.youtube\.com/watch\?v=([\w-]{11})$') { continue }
  $video = $Matches[1]
  try {
   $meta = Invoke-RestMethod ('https://www.youtube.com/oembed?format=json&url='+[uri]::EscapeDataString($link.url)) -TimeoutSec 4 -ErrorAction Stop
   if (-not $meta.title) { continue }
  } catch { continue }
  $play = New-ActionButton (Get-UiText '▶ Слушать здесь' '▶ Play here') { param($sender,$eventArgs) Start-AlbumPlayer $sender }
  $play.Tag = $video
  if ($script:player -and $script:player.Tag -eq $video) {
   $script:playButton = $play
   $play.Content = (Get-UiText '■ Закрыть плеер' '■ Close player')
  }
  [void]$cards.Children.Add($play)
  $external = New-ActionButton (Get-UiText 'Открыть на YouTube ↗' 'Open on YouTube ↗') { param($sender,$eventArgs) Start-Process $sender.Tag }
  $external.Tag = $link.url
  [void]$cards.Children.Add($external)
  return
 }
 Add-Note (Get-UiText 'Сейчас ссылка недоступна' 'Link currently unavailable')
}
