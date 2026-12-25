$created = $false
$widgetMutex = [Threading.Mutex]::new($true, 'Local\FridayRecords.Widget', [ref]$created)
if (-not $created) { $widgetMutex.Dispose(); return }
Add-Type -AssemblyName PresentationFramework
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class DesktopWidgetNative {
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out Rect bounds);
    [StructLayout(LayoutKind.Sequential)] struct Rect { public int left,top,right,bottom; }
    [DllImport("user32.dll")] static extern int SetWindowRgn(IntPtr h, IntPtr region, bool redraw);
    [DllImport("gdi32.dll")] static extern IntPtr CreatePolygonRgn(int[] points,int count,int mode);
    [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr obj);
    public static void Shape(IntPtr h,bool enabled,bool mini) {
        if(h==IntPtr.Zero)return;
        if(!enabled){SetWindowRgn(h,IntPtr.Zero,true);return;}
        Rect r;
        if(!GetWindowRect(h,out r))return;
        int w=r.right-r.left, height=r.bottom-r.top, design=mini?796:1024;
        if(w<=0||height<=0)return;
        double scale=Math.Min(w/500.0,height/(design-44.0));
        // Outline of the 512px stone chassis. Negative offsets follow the movable footer.
        int[] half={256,37,206,37,189,25,57,25,32,40,30,29,10,49,10,128,20,145,10,178,10,221,14,235,10,251,
            11,-263,10,-227,12,-207,10,-191,10,-71,47,-36,53,-28,95,-28,102,-39,154,-40,170,-50,256,-50};
        int[] poly=new int[half.Length*2];
        for(int i=0;i<half.Length;i+=2){
            int x=(int)Math.Round(w/2.0+(half[i]-256)*scale);
            int y=(int)Math.Round(height/2.0+(half[i+1]+(half[i+1]<0?design:0)-design/2.0)*scale);
            poly[i]=x;poly[i+1]=y;
            poly[poly.Length-2-i]=w-x;poly[poly.Length-1-i]=y;
        }
        IntPtr region=CreatePolygonRgn(poly,poly.Length/2,1);
        if(region!=IntPtr.Zero && SetWindowRgn(h,region,true)==0)DeleteObject(region);
    }
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr hWnd, IntPtr hWndInsertAfter, int x, int y, int cx, int cy, uint flags);
}
'@
$path = Join-Path $PSScriptRoot 'albums.json'
$positionPath = Join-Path $PSScriptRoot 'position.json'
$ratingsPath = Join-Path $PSScriptRoot 'ratings.json'
function Expand-Rating($entry) {
 if ($entry -is [array]) {
  foreach ($item in $entry) { Expand-Rating $item }
 } elseif ($entry -is [string] -and $entry -match '^@\{artist=(.+?); title=(.+?); rating=(\d+); date=(.+)\}$') {
  [pscustomobject]@{artist=$Matches[1];title=$Matches[2];rating=[int]$Matches[3];date=$Matches[4]}
 } elseif ($entry.artist -and $entry.title) {
  $entry
 } elseif ($null -ne $entry.value) {
  Expand-Rating $entry.value
 }
}
function Read-Ratings {
 if (-not (Test-Path -LiteralPath $ratingsPath)) { return @() }
 try { Expand-Rating (Get-Content -LiteralPath $ratingsPath -Raw -Encoding UTF8 | ConvertFrom-Json) } catch { throw 'Не удалось прочитать историю оценок.' }
}
function New-Cover($url, $size) {
 $image = New-Object Windows.Controls.Image; $image.Width = $size; $image.Height = $size; $image.Stretch = 'UniformToFill'; $image.Margin = '0,0,12,0'
 if ($url -match '^https://') { try { $image.Source = [Windows.Media.Imaging.BitmapImage]::new([Uri]$url) } catch {} }
 return $image
}
$window = New-Object Windows.Window
$window.Title = 'Пятничные пластинки'; $window.Width = 360; $window.Height = 510; $window.Background = '#181713'; $window.Foreground = '#F6EFDC'; $window.WindowStartupLocation = 'Manual'; $window.WindowStyle = 'None'; $window.ResizeMode = 'NoResize'; $window.ShowInTaskbar = $false
$window.Left = [System.Windows.SystemParameters]::WorkArea.Right - 380; $window.Top = [System.Windows.SystemParameters]::WorkArea.Top + 35
try { $pos = Get-Content -LiteralPath $positionPath -ErrorAction Stop -Raw -Encoding UTF8 | ConvertFrom-Json; if ($pos.left -ge [System.Windows.SystemParameters]::VirtualScreenLeft -and $pos.left -lt ([System.Windows.SystemParameters]::VirtualScreenLeft + [System.Windows.SystemParameters]::VirtualScreenWidth - 80) -and $pos.top -ge [System.Windows.SystemParameters]::VirtualScreenTop -and $pos.top -lt ([System.Windows.SystemParameters]::VirtualScreenTop + [System.Windows.SystemParameters]::VirtualScreenHeight - 80)) { $window.Left = $pos.left; $window.Top = $pos.top } } catch {}
$script:dragging = $false
$script:detailOpen = $false
function Send-Behind {
 if ($script:dragging) { return }
 $handle = (New-Object Windows.Interop.WindowInteropHelper($window)).Handle
 if ($handle -ne [IntPtr]::Zero) { [DesktopWidgetNative]::SetWindowPos($handle, [IntPtr]::new(1), 0, 0, 0, 0, 0x13) | Out-Null }
}
$panel = New-Object Windows.Controls.StackPanel; $panel.Margin = '22'
$window.Title = 'Сок'
$window.Icon = [Windows.Media.Imaging.BitmapFrame]::Create([uri](Join-Path $PSScriptRoot 'Sok.ico'))
$header = New-Object Windows.Controls.DockPanel
$header.Margin = '0,0,0,8'
$gear = New-Object Windows.Controls.Button
$gear.Content = '⚙'
$gear.FontSize = 17
$gear.Padding = '8,3'
$gear.ToolTip = 'Настройки'
[Windows.Automation.AutomationProperties]::SetName($gear, 'Настройки')
[Windows.Controls.DockPanel]::SetDock($gear, 'Right')
$header.Children.Add($gear) | Out-Null
$add = New-Object Windows.Controls.Button
$add.Content = '+'
$add.ToolTip = 'Найти до пяти альбомов'
$add.Margin = '0,0,6,0'
[Windows.Controls.DockPanel]::SetDock($add, 'Right')
$header.Children.Add($add) | Out-Null
$historyButton = New-Object Windows.Controls.Button
$historyButton.Content = '☆'
$historyButton.ToolTip = 'История оценок'
$historyButton.Margin = '0,0,6,0'
[Windows.Automation.AutomationProperties]::SetName($historyButton, 'История оценок')
[Windows.Controls.DockPanel]::SetDock($historyButton, 'Right')
$header.Children.Add($historyButton) | Out-Null
$historyButton.Add_Click({ Show-Collection $true })
$header.Children.Remove($add)
$header.Children.Add($add) | Out-Null
$icons = @(
 @{ Button = $add; Data = 'M 2,8 L 14,8 M 8,2 L 8,14' }
 @{ Button = $historyButton; Data = 'M 8,1 L 10,5.5 L 15,6 L 11.4,9.3 L 12.5,14 L 8,11.5 L 3.5,14 L 4.6,9.3 L 1,6 L 6,5.5 Z' }
 @{ Button = $gear; Data = 'M 6,1 L 10,1 L 10.5,3.2 L 12.5,3 L 15,6 L 13.5,8 L 15,10 L 12.5,13 L 10.5,12.8 L 10,15 L 6,15 L 5.5,12.8 L 3.5,13 L 1,10 L 2.5,8 L 1,6 L 3.5,3 L 5.5,3.2 Z M 11,8 A 3,3 0 1 1 5,8 A 3,3 0 1 1 11,8' }
)
foreach ($icon in $icons) {
 $shape = New-Object Windows.Shapes.Path
 $shape.Data = [Windows.Media.Geometry]::Parse($icon.Data)
 $shape.Stroke = '#F6EFDC'
 $shape.StrokeThickness = 1.4
 $shape.StrokeLineJoin = 'Round'
 $shape.Width = 16
 $shape.Height = 16
 $icon.Button.Content = $shape
 $icon.Button.Width = 34
 $icon.Button.Height = 32
 $icon.Button.Padding = '0'
 $icon.Button.HorizontalContentAlignment = 'Center'
}
$add.Add_Click({ Start-Discovery 'regular' })
$title = New-Object Windows.Controls.TextBlock; $title.Text = 'Сок'; $title.FontFamily = 'Georgia'; $title.FontSize = 25; $title.Cursor = 'SizeAll'; $title.ToolTip = 'Перетащите заголовок, чтобы переместить виджет'
$logo = New-Object Windows.Controls.Image
$iconFrames = [Windows.Media.Imaging.IconBitmapDecoder]::new([uri]"$PSScriptRoot\Sok.ico",'PreservePixelFormat','OnLoad').Frames
$logo.Source = $iconFrames | Sort-Object PixelWidth -Descending | Select-Object -First 1
[Windows.Media.RenderOptions]::SetBitmapScalingMode($logo,'HighQuality')
$logo.Width = $logo.Height = 27
$logo.Margin = '0,0,7,0'
$logo.VerticalAlignment = 'Center'
[Windows.Controls.DockPanel]::SetDock($logo,'Left')
$header.Children.Add($logo) | Out-Null
$header.Children.Add($title) | Out-Null
$panel.Children.Add($header) | Out-Null
function Move-Widget {
 $script:dragging = $true
 try { $window.DragMove() } catch {} finally {
  $script:dragging = $false
  @{ left = $window.Left; top = $window.Top } | ConvertTo-Json | Set-Content -LiteralPath $positionPath -Encoding UTF8
  Send-Behind
 }
}
$title.Add_MouseLeftButtonDown({ Move-Widget })
$hint = New-Object Windows.Controls.TextBlock; $hint.Text = 'Даб · джангл · регги · джаз · фанк'; $hint.Margin = '0,0,0,18'; $panel.Children.Add($hint) | Out-Null
$cards = New-Object Windows.Controls.StackPanel
$cards.Margin = '0,0,12,0'
$scroll = New-Object Windows.Controls.ScrollViewer
$scroll.Margin = '0,0,-12,0'
$scroll.VerticalScrollBarVisibility = 'Auto'
$scroll.Content = $cards
$layout = New-Object Windows.Controls.DockPanel
$layout.Margin = $panel.Margin
$panel.Margin = '0'
[Windows.Controls.DockPanel]::SetDock($panel,'Top')
$layout.Children.Add($panel) | Out-Null
$playerDock = New-Object Windows.Controls.StackPanel
$playerDock.Visibility = 'Collapsed'
[Windows.Controls.DockPanel]::SetDock($playerDock,'Bottom')
$transport = New-Object Windows.Controls.DockPanel
$transport.Margin = '0,7,0,5'
$closePlayer = New-Object Windows.Controls.Button
$closePlayer.Content = '×'
$closePlayer.ToolTip = 'Остановить и закрыть'
$closePlayer.Padding = '8,2'
$closePlayer.Add_Click({ Stop-AlbumPlayer })
[Windows.Controls.DockPanel]::SetDock($closePlayer,'Right')
[void]$transport.Children.Add($closePlayer)
$miniButton = New-Object Windows.Controls.Button
$miniButton.Content = 'Мини'
$miniButton.Padding = '6,2'
$miniButton.Margin = '4,0,4,0'
$miniButton.Add_Click({ Set-MiniMode (-not $script:mini) })
[Windows.Controls.DockPanel]::SetDock($miniButton,'Right')
[void]$transport.Children.Add($miniButton)
$miniArt = New-Cover '' 36
$miniArt.Visibility = 'Collapsed'
$miniArt.Cursor = 'SizeAll'
$transport.Background = 'Transparent'
$transport.Add_PreviewMouseLeftButtonDown({
 param($sender,$e)
 $script:dragOrigin = $null
 if ($script:mini -and !$miniButton.IsMouseOver -and !$closePlayer.IsMouseOver) {
  $script:dragOrigin = $e.GetPosition($transport)
 }
})
$transport.Add_PreviewMouseMove({
 param($sender,$e)
 if (!$script:dragOrigin -or $e.LeftButton -ne 'Pressed') { return }
 $point = $e.GetPosition($transport)
 if ([Math]::Abs($point.X - $script:dragOrigin.X) -lt [Windows.SystemParameters]::MinimumHorizontalDragDistance -and
     [Math]::Abs($point.Y - $script:dragOrigin.Y) -lt [Windows.SystemParameters]::MinimumVerticalDragDistance) { return }
 $script:dragOrigin = $null
 $e.Handled = $true
 Move-Widget
})
[void]$transport.Children.Add($miniArt)
$nowPlaying = New-Object Windows.Controls.TextBlock
$nowPlaying.TextTrimming = 'CharacterEllipsis'
$nowPlaying.Foreground = '#DCAD69'
$nowPlaying.VerticalAlignment = 'Center'
$nowPlaying.Cursor = 'Hand'
$nowPlaying.Add_MouseLeftButtonUp({ if ($script:player -and (!$script:mini -or $script:dragOrigin)) { Start-Process ("https://www.youtube.com/watch?v=" + $script:player.Tag) } })
[void]$transport.Children.Add($nowPlaying)
[void]$playerDock.Children.Add($transport)
[void]$layout.Children.Add($playerDock)
$layout.Children.Add($scroll) | Out-Null
$window.Content = $layout
$window.FontFamily = 'Segoe UI'
$window.UseLayoutRounding = $true
$hint.Foreground = '#BDB5A6'
$hint.FontSize = 11
$hint.TextTrimming = 'CharacterEllipsis'
$hint.Margin = '0,1,0,13'
$header.Margin = '0,0,0,5'
foreach ($control in @($add,$gear,$historyButton)) {
 $control.Background = 'Transparent'
 $control.BorderThickness = '0'
}
[xml]$styleXml = @'
<ResourceDictionary xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">
 <Style TargetType="TextBox">
  <Setter Property="CaretBrush" Value="#F1BE74"/>
  <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="TextBox">
   <Border Name="Shell" Background="{TemplateBinding Background}" CornerRadius="7" BorderThickness="1" BorderBrush="{TemplateBinding BorderBrush}" Padding="{TemplateBinding Padding}">
    <Grid>
     <TextBlock Name="Placeholder" Text="{Binding Tag, RelativeSource={RelativeSource TemplatedParent}}" Foreground="#B9AE9A" Visibility="Collapsed" IsHitTestVisible="False" VerticalAlignment="Center"/>
     <ScrollViewer Name="PART_ContentHost" Focusable="False"/>
    </Grid>
   </Border>
   <ControlTemplate.Triggers>
    <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Shell" Property="BorderBrush" Value="#AA9065"/></Trigger>
    <Trigger Property="Text" Value=""><Setter TargetName="Placeholder" Property="Visibility" Value="Visible"/></Trigger>
    <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="Shell" Property="BorderBrush" Value="#F1BE74"/></Trigger>
   </ControlTemplate.Triggers>
  </ControlTemplate></Setter.Value></Setter>
 </Style>
 <ControlTemplate x:Key="LibraryTab" TargetType="Button">
  <Border Background="Transparent" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="0,0,0,2" Padding="{TemplateBinding Padding}">
   <ContentPresenter VerticalAlignment="Center"/>
  </Border>
  <ControlTemplate.Triggers>
   <Trigger Property="IsMouseOver" Value="True"><Setter Property="Foreground" Value="#FFE1AC"/></Trigger>
  </ControlTemplate.Triggers>
 </ControlTemplate>
 <Style x:Key="SettingSlider" TargetType="Slider">
  <Setter Property="Height" Value="24"/>
  <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Slider">
   <Grid Background="Transparent">
    <Border Height="5" Background="#40382D" CornerRadius="2" VerticalAlignment="Center"/>
    <Track x:Name="PART_Track" VerticalAlignment="Center">
     <Track.DecreaseRepeatButton><RepeatButton Command="Slider.DecreaseLarge">
      <RepeatButton.Template><ControlTemplate TargetType="RepeatButton"><Border Height="5" Background="#B9935D" CornerRadius="2"/></ControlTemplate></RepeatButton.Template>
     </RepeatButton></Track.DecreaseRepeatButton>
     <Track.IncreaseRepeatButton><RepeatButton Command="Slider.IncreaseLarge">
      <RepeatButton.Template><ControlTemplate TargetType="RepeatButton"><Border Height="24" Background="Transparent"/></ControlTemplate></RepeatButton.Template>
     </RepeatButton></Track.IncreaseRepeatButton>
     <Track.Thumb><Thumb Width="15" Height="15" Cursor="Hand">
      <Thumb.Template><ControlTemplate TargetType="Thumb">
       <Ellipse x:Name="Knob" Fill="#DCAD69" Stroke="#181713" StrokeThickness="2"/>
       <ControlTemplate.Triggers>
        <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Knob" Property="Fill" Value="#F3C57B"/></Trigger>
        <Trigger Property="IsDragging" Value="True"><Setter TargetName="Knob" Property="Fill" Value="#F6EFDC"/></Trigger>
       </ControlTemplate.Triggers>
      </ControlTemplate></Thumb.Template>
     </Thumb></Track.Thumb>
    </Track>
   </Grid>
  </ControlTemplate></Setter.Value></Setter>
 </Style>
 <Style x:Key="ModelPicker" TargetType="ComboBox">
  <Setter Property="Foreground" Value="#F6EFDC"/>
  <Setter Property="MinHeight" Value="38"/>
  <Setter Property="ItemContainerStyle"><Setter.Value>
   <Style TargetType="ComboBoxItem">
    <Setter Property="Foreground" Value="#F6EFDC"/>
    <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ComboBoxItem">
     <Border x:Name="Row" Background="Transparent" CornerRadius="5" Padding="10,7"><ContentPresenter/></Border>
     <ControlTemplate.Triggers>
      <Trigger Property="IsSelected" Value="True"><Setter TargetName="Row" Property="Background" Value="#373025"/><Setter Property="Foreground" Value="#F3C57B"/></Trigger>
      <Trigger Property="IsHighlighted" Value="True"><Setter TargetName="Row" Property="Background" Value="#483D2E"/></Trigger>
     </ControlTemplate.Triggers>
    </ControlTemplate></Setter.Value></Setter>
   </Style>
  </Setter.Value></Setter>
  <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ComboBox">
   <Grid>
    <ToggleButton Focusable="False" ClickMode="Press" IsChecked="{Binding IsDropDownOpen, RelativeSource={RelativeSource TemplatedParent}, Mode=TwoWay}">
     <ToggleButton.Template><ControlTemplate TargetType="ToggleButton">
      <Border x:Name="Field" Background="#292720" BorderBrush="#564D3D" BorderThickness="1" CornerRadius="7">
       <Path HorizontalAlignment="Right" VerticalAlignment="Center" Margin="0,0,13,0" Data="M 0,0 L 4,4 L 8,0" Stroke="#DCAD69" StrokeThickness="1.5" StrokeLineJoin="Round"/>
      </Border>
      <ControlTemplate.Triggers>
       <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Field" Property="BorderBrush" Value="#DCAD69"/></Trigger>
       <Trigger Property="IsChecked" Value="True"><Setter TargetName="Field" Property="BorderBrush" Value="#DCAD69"/></Trigger>
      </ControlTemplate.Triggers>
     </ControlTemplate></ToggleButton.Template>
    </ToggleButton>
    <ContentPresenter Margin="12,0,30,0" VerticalAlignment="Center" IsHitTestVisible="False"
      Content="{TemplateBinding SelectionBoxItem}" ContentTemplate="{TemplateBinding SelectionBoxItemTemplate}"/>
    <Popup Name="PART_Popup" Placement="Bottom" AllowsTransparency="True" Focusable="False" IsOpen="{TemplateBinding IsDropDownOpen}">
     <Border MinWidth="{Binding ActualWidth, RelativeSource={RelativeSource TemplatedParent}}" Margin="0,4,0,0"
      Padding="4" Background="#24211C" BorderBrush="#685940" BorderThickness="1" CornerRadius="7">
      <ScrollViewer MaxHeight="{TemplateBinding MaxDropDownHeight}" VerticalScrollBarVisibility="Auto"><ItemsPresenter/></ScrollViewer>
     </Border>
    </Popup>
   </Grid>
  </ControlTemplate></Setter.Value></Setter>
 </Style>
 <Style x:Key="SearchProgress" TargetType="ProgressBar">
  <Setter Property="Height" Value="3"/>
  <Setter Property="Width" Value="190"/>
  <Setter Property="HorizontalAlignment" Value="Left"/>
  <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ProgressBar">
   <Border Background="#373025" CornerRadius="2" ClipToBounds="True">
    <Border x:Name="Pulse" HorizontalAlignment="Left" Width="54" Background="#DCAD69" CornerRadius="2">
     <Border.RenderTransform><TranslateTransform X="-54"/></Border.RenderTransform>
    </Border>
   </Border>
   <ControlTemplate.Triggers>
    <Trigger Property="IsVisible" Value="True">
     <Trigger.EnterActions><BeginStoryboard Name="Loop"><Storyboard RepeatBehavior="Forever">
      <DoubleAnimation Storyboard.TargetName="Pulse" Storyboard.TargetProperty="(UIElement.RenderTransform).(TranslateTransform.X)" From="-54" To="190" Duration="0:0:1.35"/>
     </Storyboard></BeginStoryboard></Trigger.EnterActions>
     <Trigger.ExitActions><StopStoryboard BeginStoryboardName="Loop"/></Trigger.ExitActions>
    </Trigger>
   </ControlTemplate.Triggers>
  </ControlTemplate></Setter.Value></Setter>
 </Style>
 <Style TargetType="{x:Type Button}">
  <Setter Property="Background" Value="#292720"/>
  <Setter Property="Foreground" Value="#F6EFDC"/>
  <Setter Property="BorderBrush" Value="#564D3D"/>
  <Setter Property="BorderThickness" Value="1"/>
  <Setter Property="Padding" Value="12,7"/>
  <Setter Property="Cursor" Value="Hand"/>
  <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="{x:Type Button}">
   <Border x:Name="Surface" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="7" Padding="{TemplateBinding Padding}">
    <ContentPresenter HorizontalAlignment="{TemplateBinding HorizontalContentAlignment}" VerticalAlignment="Center" RecognizesAccessKey="True"/>
   </Border>
   <ControlTemplate.Triggers>
    <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Surface" Property="Background" Value="#3D372B"/><Setter TargetName="Surface" Property="BorderBrush" Value="#A58A5C"/></Trigger>
    <Trigger Property="BorderThickness" Value="0,0,0,2"><Setter TargetName="Surface" Property="CornerRadius" Value="0"/></Trigger>
    <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="Surface" Property="BorderBrush" Value="#DCAD69"/></Trigger>
    <Trigger Property="IsPressed" Value="True"><Setter TargetName="Surface" Property="Background" Value="#211E18"/></Trigger>
   </ControlTemplate.Triggers>
  </ControlTemplate></Setter.Value></Setter>
 </Style>
 <Style x:Key="StarButton" TargetType="{x:Type Button}">
  <Setter Property="Cursor" Value="Hand"/>
  <Setter Property="Foreground" Value="#A99470"/>
  <Setter Property="Padding" Value="3"/>
  <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="{x:Type Button}">
   <Border Background="Transparent" Padding="{TemplateBinding Padding}"><ContentPresenter/></Border>
  </ControlTemplate></Setter.Value></Setter>
 </Style>
 <Style TargetType="{x:Type ScrollBar}">
  <Setter Property="Width" Value="5"/><Setter Property="Background" Value="Transparent"/>
  <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="{x:Type ScrollBar}">
   <Grid Background="Transparent" Width="3"><Track Name="PART_Track" IsDirectionReversed="True">
    <Track.DecreaseRepeatButton><RepeatButton Command="ScrollBar.PageUpCommand" Opacity="0"/></Track.DecreaseRepeatButton>
    <Track.IncreaseRepeatButton><RepeatButton Command="ScrollBar.PageDownCommand" Opacity="0"/></Track.IncreaseRepeatButton>
    <Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType="{x:Type Thumb}"><Border Background="#7D715A" CornerRadius="3"/></ControlTemplate></Thumb.Template></Thumb></Track.Thumb>
   </Track></Grid></ControlTemplate></Setter.Value></Setter>
 </Style>
</ResourceDictionary>
'@
$window.Resources.MergedDictionaries.Add([Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $styleXml)))
$searchStatus = New-Object Windows.Controls.TextBlock
$searchStatus.TextWrapping = 'NoWrap'
$searchStatus.TextTrimming = 'CharacterEllipsis'
$searchStatus.FontSize = 11
$searchStatus.Foreground = '#DCAD69'
$searchStatus.Margin = '0,0,0,10'
$searchStatus.Visibility = 'Collapsed'
$panel.Children.Insert(2, $searchStatus)
$searchProgress = New-Object Windows.Controls.ProgressBar
$searchProgress.Style = $window.FindResource('SearchProgress')
$searchProgress.Visibility = 'Collapsed'
$searchProgress.Margin = '0,5,0,10'
$panel.Children.Insert(3, $searchProgress)
# Keep navigation outside the scrolling viewport so its width stays constant.
$libraryBar = New-Object Windows.Controls.ContentControl
$libraryBar.HorizontalContentAlignment = 'Stretch'
[void]$panel.Children.Add($libraryBar)
$script:currentAlbum = $null
$script:showHistory = $false
$settingsPath = Join-Path $PSScriptRoot 'settings.json'
. (Join-Path $PSScriptRoot 'library.ps1')
. (Join-Path $PSScriptRoot 'discovery.ps1')
$script:preferences = @{ text = 100; scale = 100; model = 'gpt-6.2-sol'; compact = $false; discovery = 1; depth = 0; genres = 'даб, джангл, рутс-регги, джаз, фанк' }
try {
 $script:preferences.language = 'ru'
 if ((Test-Path "$PSScriptRoot\language.txt") -and (Get-Content "$PSScriptRoot\language.txt") -eq 'en') { $script:preferences.language = 'en' }
 if (Test-Path -LiteralPath $settingsPath) {
  $saved = Get-Content -LiteralPath $settingsPath -Raw -Encoding UTF8 | ConvertFrom-Json
  if ($saved.language -in 'ru','en') { $script:preferences.language = $saved.language }
  if ($saved.skin -eq 'epic') { $script:preferences.skin = 'epic' }
  if ($saved.genres) { $script:preferences.genres = $saved.genres }
  if ($saved.depth -in 0,1,2) { $script:preferences.depth = [int]$saved.depth }
  $script:preferences.compact = [bool]$saved.compact
  if ($saved.discovery -in 0,1,2) { $script:preferences.discovery = [int]$saved.discovery }
  if ($saved.model -match '^gpt-[a-z0-9.-]+$') { $script:preferences.model = $saved.model }
  foreach ($key in @('text','scale')) {
   if ($saved.$key -ge 80 -and $saved.$key -le 160) { $script:preferences[$key] = [int]$saved.$key }
  }
 }
} catch {}
. (Join-Path $PSScriptRoot 'skins.ps1')
function Set-TextScale($node) {
 if ($script:epic -and ($node -is [Windows.Controls.TextBlock] -or $node -is [Windows.Controls.Button] -or $node -is [Windows.Controls.TextBox])) {
  foreach($prop in 'Foreground','Background','BorderBrush'){
   if($node.$prop -is [Windows.Media.SolidColorBrush]){
    $key=$node.$prop.ToString() -replace '^#FF','#'
    if($script:emerald.ContainsKey($key)){$node.$prop=$script:emerald[$key]}
   }
  }
 }
 if($script:epic -and $node -is [Windows.Controls.Button] -and $node.Content -is [string] -and $node.BorderThickness.Left -gt 0 -and $node.Content -notin '☆','★'){
  $node.Background=$script:slab
  $node.BorderThickness='0'
  $node.Padding='14,9'
 }
 if ($node -isnot [Windows.DependencyObject]) { return }
 if ($node -is [Windows.Controls.TextBlock] -or $node -is [Windows.Controls.Button]) {
  if ($null -eq $node.Resources['BaseFontSize']) { $node.Resources['BaseFontSize'] = $node.FontSize }
  $node.FontSize = $node.Resources['BaseFontSize'] * $script:preferences.text / 100
 }
 foreach ($child in [Windows.LogicalTreeHelper]::GetChildren($node)) { Set-TextScale $child }
}
function Apply-Preferences {
 $scale = $script:preferences.scale / 100
 $window.Width = 360 * $scale
 $window.Height = 510 * $scale
 $layout.LayoutTransform = [Windows.Media.ScaleTransform]::new($scale, $scale)
 Set-TextScale $layout
}
function Show-Settings {
 $script:activeArt = $null
 $hint.Foreground = '#BDB5A6'
 $script:detailOpen = $true
 $libraryBar.Content = $null; $cards.Children.Clear()
 $hint.Text = (Get-UiText 'Настройки' 'Settings')
 $back = New-Object Windows.Controls.Button
 $back.Content = (Get-UiText '←  К списку' '←  Back to list')
 $back.Foreground = '#DCAD69'
 $back.HorizontalAlignment = 'Left'
 $back.Margin = '0,0,0,16'
 $back.Add_Click({ Show-Collection $false })
 $cards.Children.Add($back) | Out-Null
 Add-SkinPicker
 Add-LanguagePicker
 foreach ($key in @('text','scale')) {
  $label = New-Object Windows.Controls.TextBlock
  $name = if ($key -eq 'text') { (Get-UiText 'Размер текста' 'Text size') } else { (Get-UiText 'Масштаб виджета' 'Widget scale') }
  $label.Text = "$name · $($script:preferences[$key])%"
  $label.Foreground = '#E2D9CB'
  $label.FontWeight = 'SemiBold'
  $cards.Children.Add($label) | Out-Null
  $slider = New-Object Windows.Controls.Slider
  $slider.Style = $window.FindResource('SettingSlider')
  $slider.Minimum = 80
  $slider.Maximum = 160
  $slider.TickFrequency = 5
  $slider.IsSnapToTickEnabled = $true
  $slider.Margin = '0,4,0,12'
  $slider.Value = $script:preferences[$key]
  $slider.Tag = @{ Key = $key; Label = $label; Name = $name }
  [Windows.Automation.AutomationProperties]::SetName($slider, $name)
  $slider.Add_ValueChanged({
   param($sender, $eventArgs)
   $meta = $sender.Tag
   $script:preferences[$meta.Key] = [int]$sender.Value
   $meta.Label.Text = "$($meta.Name) · $([int]$sender.Value)%"
   Apply-Preferences
   $script:preferences | ConvertTo-Json | Set-Content -LiteralPath $settingsPath -Encoding UTF8
  })
  $cards.Children.Add($slider) | Out-Null
 }
 $modelLabel = New-Object Windows.Controls.TextBlock
 $modelLabel.Text = (Get-UiText 'Модель поиска' 'Search model')
 $modelLabel.FontWeight = 'SemiBold'
 $modelLabel.Foreground = '#E2D9CB'
 $cards.Children.Add($modelLabel) | Out-Null
 $selector = New-Object Windows.Controls.ComboBox
 $selector.Style = $window.FindResource('ModelPicker')
 $selector.Margin = '0,8,0,12'
 $models = @('gpt-6.2-sol','gpt-6.3-astra','gpt-6.1-sol', $script:preferences.model) | Select-Object -Unique
 foreach ($option in $models) { $selector.Items.Add($option) | Out-Null }
 $selector.SelectedItem = $script:preferences.model
 $selector.Add_SelectionChanged({
  param($sender,$eventArgs)
  $script:preferences.model = [string]$sender.SelectedItem
  $script:preferences | ConvertTo-Json | Set-Content -LiteralPath $settingsPath -Encoding UTF8
 })
 $cards.Children.Add($selector) | Out-Null
 Add-SearchOptions
 Add-DiscoverySettings
 Add-UpdateSettings
 Set-TextScale $layout
 $scroll.ScrollToTop()
}
$gear.Add_Click({ Show-Settings })
function Show-Collection([bool]$history) {
 $script:laterView = $false
 $script:page = 0
 $script:showHistory = $history
 $script:detailOpen = $false
 $script:currentAlbum = $null
 Update-Cards
 $scroll.ScrollToTop()
}
function Show-Album($a) {
 $key = Get-AlbumKey $a
 if ($script:library.seen -notcontains $key) {
  $script:library.seen = @($script:library.seen) + $key
  Save-Library
 }
 $script:detailOpen = $true; $script:currentAlbum = $a; $libraryBar.Content = $null; $cards.Children.Clear(); $hint.Text = (Get-UiText 'История альбома' 'Album story')
 $back = New-Object Windows.Controls.Button
 $back.Content = if ($script:showHistory) { (Get-UiText '←  К истории оценок' '←  Back to ratings') } else { (Get-UiText '←  К списку' '←  Back to list') }
 $back.Foreground = '#DCAD69'
 $back.HorizontalAlignment = 'Left'
 $back.Margin = '0,0,0,14'
 $back.Add_Click({
  $script:detailOpen = $false
  Update-Cards
  $scroll.ScrollToTop()
 })
 $cards.Children.Add($back) | Out-Null
 $art=New-Cover $a.cover 150; $art.HorizontalAlignment='Left'; $art.Margin='0,0,0,12'; $cards.Children.Add($art) | Out-Null
 $script:activeArt = $art
 Set-CoverAccent $art
 $h=New-Object Windows.Controls.TextBlock; $h.Text="$($a.artist)`n$($a.title)"; $h.FontSize=20; $h.FontFamily='Georgia'; $h.TextWrapping='Wrap'; $h.Margin='0,0,0,12'; $cards.Children.Add($h) | Out-Null
 Add-ListeningControls $a
 [void]$cards.Children.Add((New-ActionButton (Get-UiText 'Ещё такое' 'More like this') {Start-Discovery 'similar'}))
 if (-not $script:showHistory) {
  $laterLabel = if ($script:library.later -contains $key) { (Get-UiText 'Вернуть в новинки' 'Move back to New') } else { (Get-UiText 'Отложить' 'Save for later') }
  $later = New-ActionButton $laterLabel {
   $id = Get-AlbumKey $script:currentAlbum
   if ($script:library.later -contains $id) {
    $script:library.later = @($script:library.later | Where-Object { $_ -ne $id })
   } else { $script:library.later = @($script:library.later) + $id }
   Save-Library
   Show-Collection $false
  }
  [void]$cards.Children.Add($later)
 }
 Show-Reason $a
 $story=New-Object Windows.Controls.TextBlock; $story.Text=$a.story; $story.FontSize=13; $story.LineHeight=20; $story.TextWrapping='Wrap'; $story.Margin='0,0,0,16'; $cards.Children.Add($story) | Out-Null
 $ear = New-Object Windows.Controls.Expander
 $ear.Header = (Get-UiText 'Продюсерский слух' 'Producer notes')
 $ear.Foreground = '#DCAD69'
 $ear.Margin = '0,0,0,14'
 $tip = New-Object Windows.Controls.TextBlock
 $tip.TextWrapping = 'Wrap'
 $tip.Foreground = '#E2D9CB'
 $tip.Text = if ($a.production) { $a.production }
 elseif ($a.genre -match 'dub|даб|регги|reggae') { (Get-UiText 'В Ableton отправьте короткий аккорд на Return с Echo. Автоматизируйте посыл только на последнюю долю и срежьте низ в повторах. Сравните с паузами баса в записи.' 'In Ableton, send a chord to an Echo return on the last beat and filter out the low end. Listen for gaps in the bass line.') }
 elseif ($a.genre -match 'jungle|джангл|брейк') { (Get-UiText 'Сравните, где снейр опережает сетку. Нарежьте свой брейк в Simpler и сместите тихие удары на несколько миллисекунд, сохраняя основные акценты.' 'Slice a break in Simpler. Move the quiet notes a few milliseconds while keeping the main accents in place.') }
 else { (Get-UiText 'Проследите, где бас и бочка расходятся по времени. В Ableton запишите двухтактовую вариацию и сравните исходный грув с жёсткой квантизацией.' 'Listen for the timing of the bass and kick. Compare your two-bar groove with a quantized version in Ableton.') }
 $ear.Content = $tip
 [void]$cards.Children.Add($ear)
 if ($a.source -match '^https://[^\s]+$') {
  $sourceButton = New-ActionButton (Get-UiText 'Источник ↗' 'Source ↗') {param($sender,$eventArgs) Start-Process $sender.Tag}
  $sourceButton.Tag = $a.source
  [void]$cards.Children.Add($sourceButton)
 }
 $script:dislike = New-Object Windows.Controls.ComboBox
 $script:dislike.Style = $window.FindResource('ModelPicker')
 $script:dislike.ItemsSource = @((Get-UiText 'Причина низкой оценки (до 5)' 'Reason for rating 5 or below'),(Get-UiText 'Слишком попсово' 'Too pop'),(Get-UiText 'Однообразно' 'Repetitive'),(Get-UiText 'Похоже на ИИ' 'Sounds AI-generated'),(Get-UiText 'Не мой звук' 'Not my sound'))
 $script:dislike.SelectedIndex = 0
 $script:dislike.Margin = '0,0,0,8'
 [void]$cards.Children.Add($script:dislike)
 $caption=New-Object Windows.Controls.TextBlock; $caption.Text=(Get-UiText 'Ваша оценка: 1–10' 'Your rating: 1–10'); $caption.Margin='0,0,0,6'; $cards.Children.Add($caption) | Out-Null
 $stars=New-Object Windows.Controls.WrapPanel; $stars.Margin='0,0,0,10'
 foreach ($n in 1..10) {
  $s = New-Object Windows.Controls.Button
  $s.Style = $window.FindResource('StarButton')
  $s.Content = '☆'
  if($script:epic){Set-StoneKey $s 1 26; $s.Opacity=.58}
  $s.Tag = $n
  $s.ToolTip = (Get-UiText "$n из 10" "$n of 10")
  $s.FontSize = 20
  [Windows.Automation.AutomationProperties]::SetName($s, (Get-UiText "$n из 10" "$n of 10"))
  $s.Add_MouseEnter({
   param($sender,$eventArgs)
   foreach ($star in $sender.Parent.Children) {
    if($script:epic){$lit=$star.Tag -le $sender.Tag; $star.Content.Source=Get-StoneKey $(if($lit){15}else{1});$star.Opacity=if($lit){1}else{.58};continue}
    $star.Content = if ($star.Tag -le $sender.Tag) { '★' } else { '☆' }
    $star.Foreground = if ($star.Tag -le $sender.Tag) { '#F3C57B' } else { '#A99470' }
   }
  })
  $s.Add_Click({param($sender,$eventArgs) Save-Rating ([int]$sender.Tag)})
  $stars.Children.Add($s) | Out-Null
 }
 $stars.Add_MouseLeave({
  param($sender,$eventArgs)
  foreach ($star in $sender.Children) { if($script:epic){$star.Content.Source=Get-StoneKey 1;$star.Opacity=.58;continue}; $star.Content = '☆'; $star.Foreground = '#A99470' }
 })
 $cards.Children.Add($stars) | Out-Null
 $hist=New-Object Windows.Controls.TextBlock; $hist.TextWrapping='Wrap'; $hist.Margin='0,0,0,16'
 try { $entries=@(Read-Ratings | Where-Object { $_.artist -eq $a.artist -and $_.title -eq $a.title }); $hist.Text=if($entries.Count){ (Get-UiText 'История: ' 'History: ')+(($entries | ForEach-Object { "$($_.date) — $($_.rating)/10" }) -join '; ') } else {(Get-UiText 'Оценок пока нет' 'No ratings yet')} } catch {$hist.Text=$_.Exception.Message}; $cards.Children.Add($hist) | Out-Null
 Set-TextScale $layout
 $scroll.ScrollToTop()
}
function Save-Rating($value) {
 try {
  $entries = @(Read-Ratings)
  $entries += [pscustomobject]@{artist=$script:currentAlbum.artist;title=$script:currentAlbum.title;rating=$value;date=(Get-Date -Format 'yyyy-MM-dd HH:mm')}
  if ($value -le 5 -and $script:dislike.SelectedIndex -gt 0) {
   $entries[-1] | Add-Member -NotePropertyName dislike -NotePropertyValue $script:dislike.SelectedItem
  }
  $tmp = $ratingsPath + '.tmp'
  ConvertTo-Json -InputObject $entries -Depth 5 | Set-Content -LiteralPath $tmp -Encoding UTF8 -ErrorAction Stop
  Move-Item -LiteralPath $tmp -Destination $ratingsPath -Force -ErrorAction Stop
  $script:preferences.dna = Get-TasteProfile
  Save-Preferences
  $id = Get-AlbumKey $script:currentAlbum
  $script:library.later = @($script:library.later | Where-Object { $_ -ne $id })
  Save-Library
  Show-Collection $true
 } catch { [Windows.MessageBox]::Show((Get-UiText 'Не удалось сохранить оценку: ' 'Could not save rating: ')+$_.Exception.Message) | Out-Null }
}
function Update-Cards {
 $script:activeArt = $null
 $hint.Foreground = '#BDB5A6'
 $script:lastRendered = (Get-Item -LiteralPath $path).LastWriteTimeUtc
 try {
 $items = (Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json).albums
 $libraryBar.Content = $null; $cards.Children.Clear()
 $hint.Text = if ($script:showHistory) { (Get-UiText 'История оценок' 'Rating history') } else { $script:preferences.genres -replace ',\s*', ' · ' }
 if ($script:showHistory) {
  $back = New-Object Windows.Controls.Button
  $back.Content = (Get-UiText '←  К списку' '←  Back to list')
  $back.HorizontalAlignment = 'Left'
  $back.Foreground = '#DCAD69'
  $back.Margin = '0,0,0,10'
  $back.Add_Click({ Show-Collection $false })
  $cards.Children.Add($back) | Out-Null
 }
 $ratings = @(Read-Ratings)
 if ($script:showHistory) { Add-HistoryFilter }
 if (-not $script:showHistory) { Add-LibraryControls }
 if ($script:showHistory) {
  $latest = @{}
  for ($i = 0; $i -lt $ratings.Count; $i++) {
   $entry = $ratings[$i]
   $latest["$($entry.artist)`n$($entry.title)"] = [pscustomobject]@{ Date = $entry.date; Sequence = $i }
  }
  $items = $items | Sort-Object -Descending -Property @(
   { $latest["$($_.artist)`n$($_.title)"].Date }
   { $latest["$($_.artist)`n$($_.title)"].Sequence }
  )
 }
 $visibleCount = 0
 foreach ($album in $items) {
 $fullRelease = @($album.links | Where-Object {
  $_.freeFullRelease -eq $true -and $_.url -match '^https://www\.youtube\.com/watch\?v=[A-Za-z0-9_-]{11}$'
 })
 if (-not $script:showHistory -and $fullRelease.Count -eq 0) { continue }
 $last = $ratings | Where-Object { $_.artist -eq $album.artist -and $_.title -eq $album.title } | Select-Object -Last 1
 if ([bool]$last -ne $script:showHistory) { continue }
 $key = Get-AlbumKey $album
 if (-not $script:showHistory -and (($script:library.later -contains $key) -ne $script:laterView)) { continue }
 $visibleCount++
 $button = New-Object Windows.Controls.Button; $button.Content = "$($album.genre)`n$($album.artist)`n$($album.title)"; $button.Tag = $album; $button.Padding = '14'; $button.Margin = '0,0,0,10'; $button.HorizontalContentAlignment = 'Left'; $button.Background = '#333128'; $button.Foreground = '#F6EFDC'; $button.FontSize = 15
 $button.Background = '#24231F'
 $button.BorderThickness = '0'
 $button.Padding = '10'
 $button.Margin = '0,0,0,7'
 $button.HorizontalContentAlignment = 'Stretch'
 $row = New-Object Windows.Controls.DockPanel
 $cover = New-Cover $album.cover 76
 [Windows.Controls.DockPanel]::SetDock($cover,'Left')
 [void]$row.Children.Add($cover)
 $copy = New-Object Windows.Controls.StackPanel
 $copy.VerticalAlignment = 'Center'
 $genre = $album.genre
 if ($album.year -and $genre -notmatch '\b\d{4}\b') { $genre += " · $($album.year)" }
 if ($last) { $genre = "★ $($last.rating)/10   $genre" }
 elseif ($script:library.seen -notcontains $key) { $genre = "●  $genre" }
 foreach ($field in @(
  @{value=$album.title; size=14; ink='#FAF3E4'; weight='SemiBold'}
  @{value=$album.artist; size=12; ink='#D1C9BA'; weight='Normal'}
  @{value=$genre; size=10; ink='#D7AE72'; weight='Normal'}
 )) {
  $lineText = New-Object Windows.Controls.TextBlock
  $lineText.Text = $field.value
  $lineText.FontSize = $field.size
  $lineText.FontWeight = $field.weight
  $lineText.Foreground = $field.ink
  $lineText.Margin = '0,1,0,2'
  $lineText.TextWrapping = 'Wrap'
  [void]$copy.Children.Add($lineText)
 }
 [void]$row.Children.Add($copy)
 $button.Content = $row
 $button.Add_Click({ param($sender,$eventArgs) Show-Album $sender.Tag })
 $cards.Children.Add($button) | Out-Null
 if ($script:showHistory) {
  $script:filterRows += @{ control=$button; text="$($album.artist) $($album.title) $($album.genre) $($album.year) $($album.story) $($last.rating)/10" }
 }
 }
 if ($script:showHistory -and $visibleCount) { Update-HistoryMatches }
 if ($visibleCount -and $script:preferences.compact -and -not $script:showHistory) { Show-SingleCard }
 if ($visibleCount -eq 0) {
  $empty = New-Object Windows.Controls.TextBlock
  $empty.Text = if ($script:showHistory) { (Get-UiText 'Пока нет оценок.' 'No ratings yet.') } else { (Get-UiText 'Пока нет альбомов с подтверждённым бесплатным прослушиванием.' 'No confirmed free albums yet.') }
  $empty.TextWrapping = 'Wrap'
  if ($script:laterView) { $empty.Text = (Get-UiText 'Пока нет отложенных альбомов.' 'No albums saved for later.') }
  $cards.Children.Add($empty) | Out-Null
 }
 } catch { $hint.Text = (Get-UiText 'Не удалось прочитать подборку.' 'Could not load albums.') }
 Set-TextScale $layout
}
Set-HeaderLanguage
Set-Skin
Apply-Preferences
Update-Cards
$timer = New-Object Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromMilliseconds(750)
$script:launchUntil = [DateTime]::MinValue
$statusPath = Join-Path $PSScriptRoot 'search-status.txt'
$updateReady = [Threading.EventWaitHandle]::new($false,'ManualReset',"Local\Sok.Update.$PID")
$script:nextCheck = [DateTime]::UtcNow.AddSeconds(5)
$timer.Add_Tick({
 try {
  $now = [DateTime]::UtcNow
  $handle = $null
  $busy = [Threading.Mutex]::TryOpenExisting('Local\FridayRecords.Search',[ref]$handle)
  if ($handle) { $handle.Dispose() }
  if ($script:checker -and $script:checker.HasExited) {
   $script:updateState = if ($script:checker.ExitCode -eq 0) { 'current' } else { 'error' }
   $script:checker.Dispose()
   $script:checker = $null
   Sync-UpdateSettings
  }
  if ($now -ge $script:nextCheck -and !$script:checker) {
   $script:updateState = 'checking'
   $script:nextCheck = $now.AddHours(6)
   try {
    $script:checker = Start-Process "$PSHOME\powershell.exe" -WindowStyle Hidden -PassThru -ArgumentList "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File ""$PSScriptRoot\update.ps1"" -WidgetId $PID" -ErrorAction Stop
   } catch { $script:updateState = 'error' }
   Sync-UpdateSettings
  }
  if ($script:updateState -eq 'checking' -and $updateReady.WaitOne(0)) {
   $script:updateState = 'ready'
   Sync-UpdateSettings
  }
  if (!$script:player -and !$busy -and $now -gt $script:launchUntil -and $playerDock.Visibility -ne 'Visible' -and ($script:restartRequested -or (!$window.IsMouseOver -and (!$window.IsKeyboardFocusWithin -or !$window.IsActive))) -and $updateReady.WaitOne(0)) {
   $window.Close()
   return
  }
  if ($busy) { $script:launchUntil = [DateTime]::MinValue }
  if (-not $busy -and $now -lt $script:launchUntil) { return }
  $add.IsEnabled = -not $busy
  $searchProgress.Visibility = if ($busy) { 'Visible' } else { 'Collapsed' }
  if (-not $script:detailOpen -and [IO.File]::GetLastWriteTimeUtc($path) -ne $script:lastRendered) {
   Update-Cards
   if (-not $script:showHistory) { $scroll.ScrollToTop() }
  }
  $age = ($now - [IO.File]::GetLastWriteTimeUtc($statusPath)).TotalSeconds
  if (-not $busy -and $age -gt 15) {
   $searchStatus.Visibility = 'Collapsed'
   return
  }
  $line = [IO.File]::ReadAllText($statusPath).Trim() -replace '^gpt-[a-z0-9.-]+\s*·\s*', ''
  if (-not $line) { return }
  if ($line -match '^Добавлено: (\d+)') { $line = "Найдено: $($Matches[1]) · Новинки в начале списка" }
  if ($script:preferences.language -eq 'en') {
   $line = $line -replace '^Найдено: (\d+).*','Added $1 · Newest first' -replace 'Ищу альбомы','Finding albums' -replace 'Сверяю релизы','Checking releases' -replace 'Подключаюсь','Connecting' -replace 'Запускаю Codex CLI','Starting Codex CLI' -replace 'Проверяю ссылки на YouTube','Checking YouTube links' -replace 'Проверяю ссылку','Checking link' -replace 'Найдено:','Found:' -replace 'Поиск не нашёл новых альбомов','No new albums found' -replace 'Нет новых подходящих ссылок','No new links found' -replace 'Ошибка поиска','Search error' -replace 'Не удалось проверить ссылки YouTube','Could not verify YouTube links'
  }
  $searchStatus.Text = $line
  $searchStatus.ToolTip = $line
  $searchStatus.Visibility = 'Visible'
 } catch [System.IO.IOException] { return }
})
. (Join-Path $PSScriptRoot 'epic.ps1')
$window.Add_Loaded({if($script:epic){Open-Epic}})
$timer.Start()
$window.Add_ContentRendered({ Send-Behind })
$window.Add_Deactivated({ Send-Behind })
$window.ShowDialog() | Out-Null
