param([switch]$Seed, [switch]$Recover, [ValidateSet('regular','similar','surprise')][string]$ModeName='regular')
$ErrorActionPreference = 'Stop'
$created = $false
$mutex = [Threading.Mutex]::new($true, 'Local\FridayRecords.Search', [ref]$created)
if (-not $created) { $mutex.Dispose(); return }
$path = Join-Path $PSScriptRoot 'albums.json'
$status = Join-Path $PSScriptRoot 'search-status.txt'
$result = Join-Path $PSScriptRoot 'search-result.tmp'
$model = 'gpt-6.2-sol'
$genres = 'даб, джангл, рутс-регги, джаз, фанк'
$period = 'Начни с последних 30 дней и при необходимости расширь поиск до 12 месяцев.'
$limit = 5
$direction = 'Сбалансируй знакомые направления и неожиданные открытия.'
$settings = Join-Path $PSScriptRoot 'settings.json'
if (Test-Path -LiteralPath $settings) {
 try {
  $prefs = Get-Content -LiteralPath $settings -Raw -Encoding UTF8 | ConvertFrom-Json
  if ($prefs.genres) { $genres = $prefs.genres }
  if ($prefs.depth -eq 1) { $period = 'Ищи интересные записи последних пяти лет.' }
  if ($prefs.depth -eq 2) { $period = 'Ищи забытые альбомы старше пяти лет, в том числе редкие переиздания.' }
  $chosen = (Get-Content -LiteralPath $settings -Raw -Encoding UTF8 | ConvertFrom-Json).model
  $mode = (Get-Content -LiteralPath $settings -Raw -Encoding UTF8 | ConvertFrom-Json).discovery
  if ($mode -eq 0) { $direction = 'Ставь в приоритет близкое звучание к записям с высокой оценкой.' }
  if ($mode -eq 2) { $direction = 'Ищи экспериментальные записи на стыках жанров и малоизвестные проекты вне привычного круга.' }
  if ($chosen -match '^gpt-[a-z0-9.-]+$') { $model = $chosen }
 } catch {}
}
$stdout = Join-Path $PSScriptRoot 'search-events.log'
$stderr = Join-Path $PSScriptRoot 'search-errors.log'
$inputPath = Join-Path $PSScriptRoot 'search-input.tmp'
function Write-SearchStatus($message) {
 Set-Content -LiteralPath $status -Value "$model · $message" -Encoding UTF8
}
function Get-ReleaseKey($artist, $title) {
 $normalized = "$artist|$title".Normalize([Text.NormalizationForm]::FormKD).ToLowerInvariant()
 return ($normalized -replace '[^\p{L}\p{Nd}|]', '')
}
function Get-YouTubeId([string]$url) {
 if ($url -match '^https://(?:www\.|music\.)?youtube\.com/watch\?(?:[^#]*&)?v=([\w-]{11})(?:[&#]|$)' -or
     $url -match '^https://youtu\.be/([\w-]{11})(?:[?&#]|$)') { return $Matches[1] }
}
try {
 Write-SearchStatus 'Запускаю Codex CLI'
 $catalog = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
 $ratingsPath = Join-Path $PSScriptRoot 'ratings.json'
 $ratings = @()
 if (Test-Path -LiteralPath $ratingsPath) {
  $ratings = @((Get-Content -LiteralPath $ratingsPath -Raw -Encoding UTF8 | ConvertFrom-Json) | Where-Object { $_.artist -and $_.title })
 }
 $knownReleases = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 $knownVideos = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 foreach ($entry in (@($catalog.albums) + $ratings)) {
  [void]$knownReleases.Add((Get-ReleaseKey $entry.artist $entry.title))
  foreach ($link in $entry.links) {
   $id = Get-YouTubeId $link.url
   if ($id) { [void]$knownVideos.Add($id) }
  }
 }
 if ($Seed) {
  $candidates = @([pscustomobject]@{
   artist = 'Accelio'; title = 'Tales from the East Coast'; genre = 'JUNGLE / 2026'
   url = 'https://www.youtube.com/watch?v=D-ihjTR5y5E'
   story = 'На своём первом полном альбоме Accelio собрал семь треков, от атмосферного драм-н-бейса до рубленого джангла. В Blue Note с RooxG слышна джазовая сторона проекта, а Kick the Bass! уходит в более жёсткий ритм. На своём канале музыкант выложил все семь треков одним миксом с главами.'
  })
 } elseif (-not $Recover) {
  $known = (@($catalog.albums) + $ratings | ForEach-Object { "$($_.artist) / $($_.title)" } | Select-Object -Unique) -join "`n"
  $taste = ($ratings | Group-Object artist,title | ForEach-Object {
   $last = $_.Group[-1]
   "$($last.artist) / $($last.title): $($last.rating)/10 $($last.dislike)"
  }) -join "`n"
  if ($ModeName -eq 'similar') {
   $reference = Get-Content (Join-Path $PSScriptRoot 'reference.json') -Raw -Encoding UTF8 | ConvertFrom-Json
   $direction = "Подбери близкое к $($reference.artist) — $($reference.title) по ритму, инструментам, атмосфере и продакшену. Укажи сходство."
   $genres = $reference.genre
  }
  if ($ModeName -eq 'surprise') {
   $limit = 1
   $direction = "Удиви одной неожиданной находкой за пределами жанров $genres, опираясь на особенности любимых записей."
   $genres = 'без жанровых ограничений'
  }
  $prompt = @"
Ты музыкальный редактор виджета «Сок». Сегодня $(Get-Date -Format yyyy-MM-dd). Используй веб-поиск. Максимум релизов: $limit. Жанры: $genres.
$period
$direction
От альбомов с оценками 7–10 проследи по открытым источникам связи через продюсеров, лейблы, приглашённых музыкантов и местные сцены. Проверь новые проекты этих людей. Для каждого результата добавь поле reason: конкретно по-русски объясни, почему запись может понравиться, упомяни музыкальную связь или неожиданный контраст. Не выдумывай связи и оценки.
Учитывай причины низких оценок. Не приписывай артистам использование ИИ без подтверждения. Сверяй год первого выпуска. Добавь year (число), reason, production (совет для продюсера: как разобрать конкретный ритм, сведение, бас или эффект в Ableton, без догадок о технике записи), source (HTTPS первоисточник), traits (массив из четырёх коротких русских характеристик ритма, тембра, атмосферы и продакшена). Учитывай профиль вкуса: $($prefs.dna)
Выбирай пластинки с характерным звуком, необычной записью, интересной сценой или сотрудничеством. Оценки ниже используй как подсказку о вкусе, оставляй место для открытий.
Для каждого релиза найди бесплатное общедоступное видео на официальном канале музыканта или лейбла. Сверь исполнителя, название, дату и полный треклист по источникам. Отдельные треки, превью и неподтверждённые ссылки пропускай. Уже встречавшиеся альбомы исключай даже при другом написании, переиздании или новом видео.
Ответ только JSON-массив. Поля: artist, title, genre, story (2–3 предложения по-русски о том, чем запись интересна и на что обратить внимание), cover (прямой HTTPS URL обложки или null), url (https://www.youtube.com/watch?v=VIDEO_ID). Если находок меньше пяти, верни столько, сколько подтверждено.

Каталог уже найденных релизов:
$known

Последние оценки по альбомам:
$taste
"@
  if ($prefs.language -eq 'en') {
   $prompt = $prompt.Replace('по-русски','на английском') + "`nWrite genre, traits, production, reason and story in English."
  }
  $exe = $null
  # Explorer does not inherit the Codex desktop process PATH.
  if (Get-Command Get-AppxPackage -ErrorAction SilentlyContinue) {
   $package = Get-AppxPackage -Name OpenAI.Codex -ErrorAction SilentlyContinue |
    Sort-Object Version -Descending | Select-Object -First 1
   if ($package.InstallLocation) {
    $bundled = Join-Path $package.InstallLocation 'app\resources\codex.exe'
    if (Test-Path -LiteralPath $bundled -PathType Leaf) { $exe = $bundled }
   }
  }
  if (-not $exe) {
   $exe = (Get-Command codex.exe -CommandType Application -ErrorAction SilentlyContinue).Source
  }
  if (-not $exe) { throw 'Codex CLI не найден.' }
  [IO.File]::WriteAllText($inputPath, $prompt, [Text.UTF8Encoding]::new($false))
  $arguments = '--search --ask-for-approval never exec --json --ephemeral --sandbox read-only --skip-git-repo-check -m {0} -C "{1}" -o "{2}" -' -f $model,$PSScriptRoot,$result
  $process = Start-Process -FilePath $exe -ArgumentList $arguments -RedirectStandardInput $inputPath -RedirectStandardOutput $stdout -RedirectStandardError $stderr -WindowStyle Hidden -PassThru
  $elapsed = [Diagnostics.Stopwatch]::StartNew()
  while (-not $process.WaitForExit(2000)) {
   if ($elapsed.Elapsed.TotalMinutes -ge 5) {
    $process.Kill()
    throw 'поиск остановлен по тайм-ауту (5 мин).'
   }
   $events = Get-Content -LiteralPath $stdout -Encoding UTF8 -Tail 30
   $stage = if ($events -match 'item.completed.*"type":"web_search"') { 'Сверяю релизы' } elseif ($events -match 'turn\.started') { 'Ищу альбомы' } else { 'Подключаюсь' }
   Write-SearchStatus ("{0} · {1:mm\:ss}" -f $stage,$elapsed.Elapsed)
  }
 }
 if (-not $Seed) {
  $answer = if (-not $Recover -and (Test-Path -LiteralPath $result)) { Get-Content -LiteralPath $result -Raw -Encoding UTF8 }
  if (-not $answer) {
   $answer = Get-Content -LiteralPath $stdout -Encoding UTF8 | ForEach-Object {
    try { $event = $_ | ConvertFrom-Json } catch { return }
    if ($event.type -eq 'item.completed' -and $event.item.type -eq 'agent_message' -and $event.item.text.TrimStart().StartsWith('[')) { $event.item.text }
   } | Select-Object -Last 1
  }
  if (-not $answer) { throw 'Codex не вернул список альбомов.' }
  $candidates = ConvertFrom-Json -InputObject $answer
 }
 $added = 0
 $failedChecks = 0
 $checked = 0
 Write-SearchStatus 'Проверяю ссылки на YouTube'
 foreach ($album in $candidates) {
  if ($added -ge $limit) { break }
  if (-not $album.artist -or -not $album.title -or -not $album.genre -or -not $album.story) { continue }
  if ($album.url -notmatch '^https://www\.youtube\.com/watch\?v=[A-Za-z0-9_-]{11}$') { continue }
  $releaseKey = Get-ReleaseKey $album.artist $album.title
  $videoId = Get-YouTubeId $album.url
  if ($knownReleases.Contains($releaseKey) -or $knownVideos.Contains($videoId)) { continue }
  $checked++
  Write-SearchStatus "Проверяю ссылку $checked · Найдено: $added"
  try {
   $info = Invoke-RestMethod ('https://www.youtube.com/oembed?format=json&url=' + [uri]::EscapeDataString($album.url)) -TimeoutSec 10
   if (-not $info.title) { $failedChecks++; continue }
  } catch { $failedChecks++; continue }
  $cover = if ($album.cover -match '^https://') { $album.cover } else { $info.thumbnail_url }
  $catalog.albums = @([pscustomobject]@{
   artist = $album.artist; title = $album.title; genre = $album.genre; story = $album.story; cover = $cover
   reason = [string]$album.reason
   year = $album.year
   production = [string]$album.production
   source = [string]$album.source
   traits = @($album.traits)
   links = @(@{label = 'Альбом целиком на YouTube'; url = $album.url; freeFullRelease = $true})
  }) + @($catalog.albums)
  $added++
  [void]$knownReleases.Add($releaseKey)
  [void]$knownVideos.Add($videoId)
 }
 if ($added) {
  $temporaryPath = $path + '.tmp'
  $catalog | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $temporaryPath -Encoding UTF8
  [IO.File]::Replace($temporaryPath, $path, ($path + '.bak'))
 }
 if ($added) { Write-SearchStatus "Добавлено: $added из $limit" }
 elseif ($failedChecks) { Write-SearchStatus "Не удалось проверить ссылки YouTube ($failedChecks)" }
 elseif ($candidates) { Write-SearchStatus 'Нет новых подходящих ссылок' }
 else { Write-SearchStatus 'Поиск не нашёл новых альбомов' }
} catch {
 Write-SearchStatus ('Ошибка поиска: ' + $_.Exception.Message)
 throw
} finally {
 if (Test-Path -LiteralPath $result) { Remove-Item -LiteralPath $result }
 if (Test-Path -LiteralPath $inputPath) { Remove-Item -LiteralPath $inputPath }
 $mutex.ReleaseMutex()
 $mutex.Dispose()
}
