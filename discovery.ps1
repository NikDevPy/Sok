$script:historyQuery = ''
$script:mini = $false
function Save-Preferences {
 $script:preferences | ConvertTo-Json -Depth 6 | Set-Content $settingsPath -Encoding UTF8
}
function Get-UiText($ru,$en) {
 if ($script:preferences.language -eq 'en') { return $en }
 return $ru
}
function Set-HeaderLanguage {
 $title.Text = Get-UiText 'Сок' 'Sok'
 $window.Title = $title.Text
 $gear.ToolTip = Get-UiText 'Настройки' 'Settings'
 $historyButton.ToolTip = Get-UiText 'История оценок' 'Rating history'
 $add.ToolTip = Get-UiText 'Найти до пяти альбомов' 'Find up to five albums'
 $title.ToolTip = Get-UiText 'Перетащите для перемещения' 'Drag to move'
 $closePlayer.ToolTip = Get-UiText 'Остановить и закрыть' 'Stop and close'
 Update-MiniButton
 foreach ($control in @($gear,$historyButton,$add)) {
  [Windows.Automation.AutomationProperties]::SetName($control,$control.ToolTip)
 }
}
function Add-LanguagePicker {
 Add-Note (Get-UiText 'Язык' 'Language')
 $picker = New-Object Windows.Controls.ComboBox
 $picker.Style = $window.FindResource('ModelPicker')
 $picker.ItemsSource = @('Русский','English')
 $picker.SelectedIndex = if ($script:preferences.language -eq 'en') { 1 } else { 0 }
 $picker.Margin = '0,0,0,14'
 $picker.Add_SelectionChanged({
  param($sender,$eventArgs)
  if ($sender.SelectedIndex -lt 0) { return }
  $script:preferences.language = @('ru','en')[$sender.SelectedIndex]
  if ($script:preferences.genres -in @('даб, джангл, рутс-регги, джаз, фанк','dub, jungle, roots reggae, jazz, funk')) {
   $script:preferences.genres = Get-UiText 'даб, джангл, рутс-регги, джаз, фанк' 'dub, jungle, roots reggae, jazz, funk'
  }
  Save-Preferences
  Set-HeaderLanguage
  Show-Settings
 })
 [void]$cards.Children.Add($picker)
}
function New-SearchField($value) {
 $box = New-Object Windows.Controls.TextBox
 $box.Text = $value
 $box.Background = '#292720'
 $box.Foreground = '#F6EFDC'
 $box.BorderBrush = '#685940'
 $box.Padding = '8'
 $box.Margin = '0,0,0,9'
 return $box
}
function Start-Discovery($kind) {
 if (-not $add.IsEnabled) { return }
 if ($kind -eq 'similar') {
  $script:currentAlbum | Select-Object artist,title,genre | ConvertTo-Json | Set-Content (Join-Path $PSScriptRoot 'reference.json') -Encoding UTF8
 }
 Show-Collection $false
 $script:launchUntil = [DateTime]::UtcNow.AddSeconds(5)
 $add.IsEnabled = $false
 $launcher = Join-Path $PSScriptRoot 'launch-search.vbs'
 Start-Process -FilePath "$env:SystemRoot\System32\wscript.exe" -ArgumentList ('"' + $launcher + '" ' + $kind) -WindowStyle Hidden
 $searchStatus.Text = (Get-UiText 'Запускаю поиск…' 'Starting search…')
 $searchStatus.Visibility = 'Visible'
 $searchProgress.Visibility = 'Visible'
}
function Get-TasteProfile {
 $records = (Get-Content $path -Raw -Encoding UTF8 | ConvertFrom-Json).albums
 $tags = foreach ($group in (Read-Ratings | Group-Object artist,title)) {
  $vote = $group.Group[-1]
  if ($vote.rating -lt 7) { continue }
  $record = $records | Where-Object { $_.artist -eq $vote.artist -and $_.title -eq $vote.title } | Select-Object -First 1
  Get-StyleNames $record
  foreach ($trait in $record.traits) { if ($trait) { [string]$trait } }
  foreach ($word in 'атмосфер','эхо','бас','духов','гитар','брейк','синтезатор') {
   if ($record.story -match $word) { @{'атмосфер'='атмосферность';'эхо'='эхо';'бас'='бас';'духов'='духовые';'гитар'='гитара';'брейк'='брейки';'синтезатор'='синтезаторы'}[$word] }
  }
 }
 return (($tags | Group-Object | Sort-Object Count -Descending | Select-Object -First 10 -ExpandProperty Name) -join ' · ')
}
function Add-SearchOptions {
 Add-Note (Get-UiText 'Жанры через запятую' 'Genres, separated by commas')
 $box = New-SearchField $script:preferences.genres
 $box.TextWrapping = 'Wrap'
 $box.MaxLength = 300
 $box.Add_LostFocus({
  param($sender,$eventArgs)
  if ($sender.Text.Trim()) { $script:preferences.genres = $sender.Text.Trim(); Save-Preferences }
  $sender.Text = $script:preferences.genres
 })
 [void]$cards.Children.Add($box)
 Add-Note (Get-UiText 'Глубина поиска' 'Release period')
 $depth = New-Object Windows.Controls.ComboBox
 $depth.Style = $window.FindResource('ModelPicker')
 $depth.ItemsSource = @((Get-UiText 'Свежие · до года' 'Past year'),(Get-UiText 'Последние пять лет' 'Past five years'),(Get-UiText 'Архив · старше пяти лет' 'Archive · over five years old'))
 $depth.SelectedIndex = $script:preferences.depth
 $depth.Margin = '0,0,0,12'
 $depth.Add_SelectionChanged({param($sender,$eventArgs) $script:preferences.depth = $sender.SelectedIndex; Save-Preferences})
 [void]$cards.Children.Add($depth)
 [void]$cards.Children.Add((New-ActionButton (Get-UiText 'Удиви меня' 'Surprise me') { Start-Discovery 'surprise' }))
 Add-Note (Get-UiText 'Музыкальная ДНК' 'Musical DNA')
 $script:preferences.dna = Get-TasteProfile
 if ($script:preferences.dna) { Add-Note $script:preferences.dna } else { Add-Note (Get-UiText 'Появится после первых высоких оценок' 'Rate some albums to see your profile') }
 Save-Preferences
}
function Add-HistoryFilter {
 $script:filterRows = @()
 $field = New-SearchField $script:historyQuery
 $field.Tag = Get-UiText 'Поиск' 'Search'
 [Windows.Automation.AutomationProperties]::SetName($field,$field.Tag)
 $field.ToolTip = (Get-UiText 'Например: даб 2026 8/10' 'Try dub 2026 8/10')
 $field.Add_TextChanged({
  param($sender,$eventArgs)
  $script:historyQuery = $sender.Text
  Update-HistoryMatches
 })
 [void]$cards.Children.Add($field)
 $script:noMatches = New-Object Windows.Controls.TextBlock
 $script:noMatches.Text = Get-UiText 'Совпадений нет.' 'No matches.'
 $script:noMatches.Visibility = 'Collapsed'
 [void]$cards.Children.Add($script:noMatches)
}
function Update-HistoryMatches {
 $count = 0
 foreach ($row in $script:filterRows) {
  $missing = $script:historyQuery.Trim() -split '\s+' | Where-Object { $row.text -notmatch [regex]::Escape($_) }
  $row.control.Visibility = if ($missing) { 'Collapsed' } else { 'Visible' }
  if (-not $missing) { $count++ }
 }
 $script:noMatches.Visibility = if ($count -or -not $script:filterRows.Count) { 'Collapsed' } else { 'Visible' }
}
function Update-MiniButton {
 if ($script:mini) {
  $arrow = New-Object Windows.Shapes.Path
  $arrow.Data = [Windows.Media.Geometry]::Parse('M16,9 H2 M8,3 L2,9 L8,15')
  $arrow.Stroke = '#F1BE74'
  $arrow.StrokeThickness = 1.6
  $arrow.StrokeLineJoin = 'Round'
  $arrow.Width = $arrow.Height = 18
  $miniButton.Content = $arrow
  $miniButton.Width = 32
  $miniButton.Padding = '0'
  $label = Get-UiText 'Назад к виджету' 'Back to widget'
 } else {
  $label = Get-UiText 'Мини' 'Mini'
  $miniButton.Content = $label
  $miniButton.Width = [double]::NaN
  $miniButton.Padding = '6,2'
 }
 if($script:epic){Set-StoneKey $miniButton $(if($script:mini){6}else{17}); $miniButton.Width=32}
 $miniButton.ToolTip = $label
 [Windows.Automation.AutomationProperties]::SetName($miniButton,$label)
}
function Set-MiniMode($enabled) {
 $script:mini = $enabled
 $scroll.Visibility = if ($enabled) { 'Collapsed' } else { 'Visible' }
 $panel.Visibility = $scroll.Visibility
 Update-MiniButton
 $miniArt.Visibility = if ($enabled) { 'Visible' } else { 'Collapsed' }
 $script:dragOrigin = $null
 $layout.Margin = if ($enabled) { '12,8,12,12' } else { '22' }
 if($script:epic){$layout.Margin = "31,37,31,37"}
 $transport.Margin = if ($enabled) { '0,0,0,6' } else { '0,7,0,5' }
 $transport.Cursor = if ($enabled) { 'SizeAll' } else { 'Arrow' }
 $nowPlaying.Cursor = if ($enabled) { 'SizeAll' } else { 'Hand' }
 $miniButton.Cursor = $closePlayer.Cursor = 'Hand'
 if($script:deckMode -and $script:player){
  $script:player.Height=if($enabled){406}else{205}
  if($script:player.CoreWebView2){
   $script:player.CoreWebView2.PostWebMessageAsJson((@{kind='fold';folded=(!$enabled)}|ConvertTo-Json -Compress))
  }
 }
 $height = 510
 if ($enabled) {
  $playerDock.Measure([Windows.Size]::new((360-$layout.Margin.Left-$layout.Margin.Right),[double]::PositiveInfinity))
  $height = [Math]::Ceiling($playerDock.DesiredSize.Height + $layout.Margin.Top + $layout.Margin.Bottom)
 }
 $window.Height = $height * ($script:preferences.scale / 100.0)
}
function Set-CoverAccent($image) {
 $bitmap = $image.Source
 if (-not $bitmap) { return }
 if ($bitmap.IsDownloading) {
  $bitmap.Add_DownloadCompleted({param($sender,$eventArgs) if ($script:activeArt.Source -eq $sender) {Set-CoverAccent $script:activeArt}})
  return
 }
 try {
  $sample = [Windows.Media.Imaging.FormatConvertedBitmap]::new($bitmap,[Windows.Media.PixelFormats]::Bgra32,$null,0)
  $pixel = New-Object byte[] 4
  $best = 0
  foreach ($x in 1..7) {
   foreach ($y in 1..7) {
    $rect = [Windows.Int32Rect]::new([int]($sample.PixelWidth*$x/8),[int]($sample.PixelHeight*$y/8),1,1)
    $sample.CopyPixels($rect,$pixel,4,0)
    $range = $pixel[0..2] | Measure-Object -Maximum -Minimum
    $score = $range.Maximum - $range.Minimum
    if ($score -gt $best) {
     $best = $score
     $hint.Foreground = [Windows.Media.SolidColorBrush]::new([Windows.Media.Color]::FromRgb((105+$pixel[2]*0.55),(105+$pixel[1]*0.55),(105+$pixel[0]*0.55)))
    }
   }
  }
 } catch { $hint.Foreground = '#BDB5A6' }
}

function Add-UpdateSettings {
 $divider = New-Object Windows.Controls.Border
 $divider.Height = 1
 $divider.Background = '#443D30'
 $divider.Margin = '0,10,0,16'
 [void]$cards.Children.Add($divider)
 $script:installedVersion = (Get-Content "$PSScriptRoot\VERSION" -Raw).Trim()
 Add-Note ((Get-UiText 'Сок · версия ' 'Sok · version ') + $script:installedVersion)
 $script:checkButton = New-ActionButton '' {
  if ($script:updateState -eq 'ready') {
   $script:restartRequested = $true
   $script:checkButton.IsEnabled = $false
   return
  }
  $script:nextCheck = [DateTime]::MinValue
  $script:updateState = 'checking'
  Sync-UpdateSettings
 }
 $script:checkButton.Margin = '0,0,0,10'
 [void]$cards.Children.Add($script:checkButton)
 foreach ($name in 'checkStatus','notesTitle','notesBody') {
  $line = New-Object Windows.Controls.TextBlock
  $line.TextWrapping = 'Wrap'
  $line.Margin = '0,0,0,10'
  $line.Foreground = if ($name -eq 'notesTitle') { '#DCAD69' } else { '#D4CDBC' }
  Set-Variable -Name $name -Value $line -Scope Script
  [void]$cards.Children.Add($line)
 }
 Sync-UpdateSettings
}

function Sync-UpdateSettings {
 if (!$script:checkButton) { return }
 $script:checkButton.IsEnabled = $script:updateState -ne 'checking'
 $script:checkButton.Content = Get-UiText 'Проверить обновления' 'Check for updates'
 $version = $script:installedVersion
 $notes = "$PSScriptRoot\RELEASE.md"
 $script:checkStatus.Text = switch ($script:updateState) {
  'checking' { Get-UiText 'Проверяю GitHub…' 'Checking GitHub…' }
  'current' { Get-UiText 'Установлена последняя версия' 'You''re up to date' }
  'error' { Get-UiText 'Не удалось проверить или скачать обновление. Попробуйте ещё раз.' 'Couldn''t check or download the update. Try again.' }
  'ready' {
   $script:checkButton.Content = Get-UiText 'Установить и перезапустить' 'Install and restart'
   if ((Test-Path "$PSScriptRoot\pending.txt") -and (Test-Path "$PSScriptRoot\pending.md")) {
    $pending = (Get-Content "$PSScriptRoot\pending.txt" -Raw).Trim()
    if ($pending -match '^\d+\.\d+\.\d+$' -and [version]$pending -gt [version]$version) {
     $version = $pending
     $notes = "$PSScriptRoot\pending.md"
    }
   }
   Get-UiText 'Обновление готово. Дождитесь окончания поиска и закройте плеер.' 'Update ready. Finish searching and close the player first.'
  }
  default { '' }
 }
 $script:checkStatus.Visibility = if ($script:checkStatus.Text) { 'Visible' } else { 'Collapsed' }
 $script:notesTitle.Text = (Get-UiText 'Что нового в ' 'What''s new in ') + $version
 $parts = (Get-Content $notes -Raw -Encoding UTF8) -split '(?m)^## [^\r\n]+'
 if ($parts.Count -eq 3) {
  $script:notesBody.Text = (Get-UiText $parts[1] $parts[2]).Trim() -replace '(?m)^- ','•  '
 }
}
