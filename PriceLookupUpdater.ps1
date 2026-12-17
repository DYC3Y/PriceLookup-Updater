<#
  PriceLookup Updater - made by DYC3
  Downloads hourly WoW Forever auction house prices for the PriceLookup addon.
  Data by Umbral Market - https://umbralmarket.com/forever

  Why this exists: WoW addons can't use the internet and only read their files at login or /reload.
  This runs on your PC once an hour, downloads your auction house's prices from Umbral Market's free
  API and saves them as PriceLookup\UmbralData.lua. In game, /reload (or PriceLookup's Reload button)
  loads them.

  PriceLookupUpdater.ps1 -Setup       choose your auction house, install and run every hour
  PriceLookupUpdater.ps1              download now (this is what the hourly task runs)
  PriceLookupUpdater.ps1 -Status      show settings, last download and the hourly task
  PriceLookupUpdater.ps1 -Uninstall   remove the hourly task and the updater's files

  Requests: one per hour for one auction house, with a User-Agent naming this tool, as Umbral Market
  asks. Prices are saved only for your own use in PriceLookup - never shared or republished.
#>
param([switch]$Setup, [switch]$Uninstall, [switch]$Status, [switch]$Quiet)

$ErrorActionPreference = 'Stop'
$Version    = '1.0.2'
$Api        = 'https://umbralmarket.com/api/forever/v1'
$SiteUrl    = 'https://umbralmarket.com/forever'
$UserAgent  = "PriceLookup-Updater/$Version (WoW Forever addon PriceLookup by DYC3)"
$TaskName   = 'PriceLookup Updater'
$AppDir     = Join-Path $env:LOCALAPPDATA 'PriceLookup Updater'
$ConfigPath = Join-Path $AppDir 'config.json'
$LogPath    = Join-Path $AppDir 'updater.log'
$DataFile   = 'UmbralData.lua'

[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.Web.Extensions
$Inv = [Globalization.CultureInfo]::InvariantCulture

# ---------------------------------------------------------------- helpers

function Say($text, $color = 'Gray') { if (-not $Quiet) { Write-Host $text -ForegroundColor $color } }

function Write-Log($text) {
  if (-not (Test-Path $AppDir)) { New-Item -ItemType Directory -Path $AppDir -Force | Out-Null }
  $line = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss') + '  ' + $text
  Add-Content -Path $LogPath -Value $line -Encoding UTF8
  $all = @(Get-Content -Path $LogPath -Encoding UTF8)
  if ($all.Count -gt 400) { $all[-300..-1] | Set-Content -Path $LogPath -Encoding UTF8 }
}

function Find-WebException($err) {
  $e = $err.Exception
  while ($e) { if ($e -is [Net.WebException]) { return $e }; $e = $e.InnerException }
  return $null
}

function Get-Json([string]$path) {
  $req = [Net.HttpWebRequest]::Create($Api + $path)
  $req.UserAgent = $UserAgent
  $req.Accept = 'application/json'
  # sends Accept-Encoding: gzip, deflate and unpacks the reply (about 0.5 MB instead of several MB)
  $req.AutomaticDecompression = [Net.DecompressionMethods]::GZip -bor [Net.DecompressionMethods]::Deflate
  $req.Timeout = 60000
  $req.ReadWriteTimeout = 120000
  try {
    $resp = $req.GetResponse()
  } catch {
    $we = Find-WebException $_
    if ($we -and $we.Response) {
      $code = [int]$we.Response.StatusCode
      if ($code -eq 429) {
        $retry = $we.Response.Headers['Retry-After']
        throw "Umbral Market says too many requests (HTTP 429, retry after $retry s). Trying again next hour."
      }
      throw "Umbral Market answered HTTP $code for $path"
    }
    throw "Couldn't reach Umbral Market ($($_.Exception.Message)). Check your internet connection."
  }
  try {
    $reader = New-Object IO.StreamReader($resp.GetResponseStream(), [Text.Encoding]::UTF8)
    $text = $reader.ReadToEnd()
  } finally { $resp.Close() }
  $ser = New-Object Web.Script.Serialization.JavaScriptSerializer
  $ser.MaxJsonLength = [int]::MaxValue   # the full price list is far over the 2 MB default
  $ser.RecursionLimit = 100
  return $ser.DeserializeObject($text)
}

function Get-Field($dict, [string[]]$names) {
  if (-not ($dict -is [Collections.IDictionary])) { return $null }
  # Dictionary<string,object> (what the JSON reader returns) only has ContainsKey in PowerShell
  foreach ($n in $names) { if ($dict.ContainsKey($n)) { return $dict[$n] } }
  return $null
}

function Load-Config {
  if (Test-Path $ConfigPath) { return (Get-Content $ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json) }
  return $null
}

function Save-Config($cfg) {
  if (-not (Test-Path $AppDir)) { New-Item -ItemType Directory -Path $AppDir -Force | Out-Null }
  $cfg | ConvertTo-Json | Set-Content -Path $ConfigPath -Encoding UTF8
}

function Clean([string]$s) { return ($s -replace '[^A-Za-z0-9 _\-]', '') }

function Write-TextAtomic([string]$path, [string]$text) {
  $tmp = $path + '.tmp'
  $utf8 = New-Object Text.UTF8Encoding($false)   # no BOM
  [IO.File]::WriteAllText($tmp, $text, $utf8)
  if (-not (Test-Path $path)) { [IO.File]::Move($tmp, $path); return }
  try {
    # [NullString]::Value = a real "no backup file" (plain $null arrives as "" and Windows rejects it)
    [IO.File]::Replace($tmp, $path, [NullString]::Value)
  } catch {
    [IO.File]::Copy($tmp, $path, $true)
    Remove-Item -Path $tmp -Force -ErrorAction SilentlyContinue
  }
}

function Placeholder-Lua {
  return "-- PriceLookup: Umbral Market prices (Data by Umbral Market - $SiteUrl)`r`n" +
         "-- The PriceLookup Updater replaces this file about once an hour. Keep this file here.`r`n" +
         "PriceLookupUmbral = nil`r`n"
}

# ---------------------------------------------------------------- the auction houses

# Reads /houses?region= into a list of { Code, Label, Houses = @{ alliance; horde; neutral } }.
function Get-RealmSets([string]$region) {
  $h = Get-Json "/houses?region=$region"
  $raw = Get-Field $h @('sets', 'realm_sets', 'data')
  if ($null -eq $raw) { $raw = $h }
  $out = New-Object Collections.ArrayList
  $add = {
    param($code, $v)
    $houses = Get-Field $v @('houses')
    $ids = @{}
    if ($null -ne $houses -and -not ($houses -is [Collections.IDictionary])) {
      # a list such as [ { faction = "alliance"; id = 111 }, ... ]
      foreach ($e in $houses) {
        $f = "$(Get-Field $e @('faction', 'side'))".ToLower()
        $x = Get-Field $e @('id', 'house')
        if ($f -eq 'blackwater') { $f = 'neutral' }
        if ($f -ne '' -and $null -ne $x) { $ids[$f] = [int]$x }
      }
      $houses = @{}
    }
    if ($null -eq $houses) { $houses = $v }   # faction ids right on the set
    foreach ($fac in @('alliance', 'horde', 'neutral')) {
      $x = Get-Field $houses @($fac)
      if ($x -is [Collections.IDictionary]) { $x = Get-Field $x @('id', 'house') }
      if (-not $ids.ContainsKey($fac) -and $null -ne $x -and "$x" -ne '' -and "$x" -match '^\d+$') { $ids[$fac] = [int]$x }
    }
    if ($ids.Count -gt 0) {
      $label = Get-Field $v @('label', 'name')
      [void]$out.Add([pscustomobject]@{ Code = "$code"; Label = "$label"; Houses = $ids })
    }
  }
  if ($raw -is [Collections.IDictionary]) {
    foreach ($k in $raw.Keys) { $v = $raw[$k]; if ($v -is [Collections.IDictionary]) { & $add $k $v } }
  } else {
    foreach ($v in $raw) { & $add (Get-Field $v @('set', 'code', 'id', 'key')) $v }
  }
  return @($out | Sort-Object Code)
}

# ---------------------------------------------------------------- download

function Update-Prices($cfg) {
  $target = Join-Path $cfg.addonPath $DataFile
  $q = "/items?region=$($cfg.region)&set=$($cfg.set)&faction=$($cfg.faction)"
  Say "Downloading $($cfg.region.ToUpper()) $($cfg.label) $($cfg.faction) prices from Umbral Market..." 'Cyan'
  $d = Get-Json $q

  $ts = [int64](Get-Field $d @('ts'))
  $fields = @(Get-Field $d @('fields'))
  $rows = Get-Field $d @('rows')
  if ($ts -le 0 -or $fields.Count -eq 0 -or $null -eq $rows) { throw "Umbral Market's reply wasn't in the expected format." }
  $ix = @{}
  for ($i = 0; $i -lt $fields.Count; $i++) { $ix["$($fields[$i])"] = $i }
  foreach ($need in @('id', 'minp', 'qty')) {
    if (-not $ix.ContainsKey($need)) { throw "Umbral Market's reply has no '$need' column - the updater needs an update." }
  }
  $iId = $ix['id']; $iMin = $ix['minp']; $iQty = $ix['qty']
  $iMkt = if ($ix.ContainsKey('mkt')) { $ix['mkt'] } else { -1 }

  # One entry per item id. Variants of an item (e.g. "of the Bear") are merged the same way an
  # in-game scan sees them: lowest price, total quantity.
  $best = New-Object 'Collections.Generic.Dictionary[int,int64[]]'
  foreach ($r in $rows) {
    if ($null -eq $r[$iId] -or $null -eq $r[$iMin]) { continue }
    $id = [int]$r[$iId]
    $min = [int64][math]::Round([double]$r[$iMin])
    $qty = if ($null -ne $r[$iQty]) { [int64][math]::Round([double]$r[$iQty]) } else { 0 }
    if ($min -le 0 -or $qty -le 0) { continue }
    $mkt = 0
    if ($iMkt -ge 0 -and $null -ne $r[$iMkt]) { $mkt = [int64][math]::Round([double]$r[$iMkt]) }
    $e = $null
    if ($best.TryGetValue($id, [ref]$e)) {
      if ($min -lt $e[0]) { $e[0] = $min }
      $e[1] += $qty
      if ($mkt -gt 0 -and ($e[2] -le 0 -or $mkt -lt $e[2])) { $e[2] = $mkt }
    } else {
      $best[$id] = [int64[]]@($min, $qty, $mkt)
    }
  }
  if ($best.Count -eq 0) { throw "Umbral Market returned no listed items for this auction house." }

  $sb = New-Object Text.StringBuilder ($best.Count * 24)
  foreach ($kv in $best.GetEnumerator()) {
    $e = $kv.Value
    [void]$sb.Append($kv.Key.ToString($Inv)).Append(':').Append($e[0].ToString($Inv)).Append(':').Append($e[1].ToString($Inv)).Append(':')
    if ($e[2] -gt 0) { [void]$sb.Append($e[2].ToString($Inv)) }
    [void]$sb.Append(';')
  }
  $label = Clean "$(Get-Field $d @('label'))"
  if ($label -eq '') { $label = Clean $cfg.label }
  $house = [int](Get-Field $d @('house'))
  $fetched = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
  $nl = "`r`n"
  $lua = "-- PriceLookup: Umbral Market prices. Data by Umbral Market - $SiteUrl$nl" +
         "-- Written by PriceLookup Updater $Version on $((Get-Date).ToString('yyyy-MM-dd HH:mm')). Replaced every hour - don't edit.$nl" +
         "PriceLookupUmbral = {$nl" +
         "  v = 1, ts = $ts, fetched = $fetched, region = `"$(Clean $cfg.region)`", set = `"$(Clean $cfg.set)`",$nl" +
         "  label = `"$label`", faction = `"$(Clean $cfg.faction)`", house = $house, count = $($best.Count),$nl" +
         "  items = `"$($sb.ToString())`",$nl" +
         "}$nl"
  Write-TextAtomic $target $lua

  $when = [DateTimeOffset]::FromUnixTimeSeconds($ts).LocalDateTime.ToString('ddd HH:mm')
  $msg = "Saved $($best.Count) prices (snapshot $when) to $target"
  Write-Log $msg
  Say $msg 'Green'
  $cfg | Add-Member -NotePropertyName lastTs -NotePropertyValue $ts -Force
  $cfg | Add-Member -NotePropertyName lastRun -NotePropertyValue $fetched -Force
  Save-Config $cfg
}

# ---------------------------------------------------------------- setup

function Find-AddonFolder {
  $tails = @('World of Warcraft\_forever_\Interface\AddOns\PriceLookup')
  $roots = @()
  foreach ($drive in (Get-PSDrive -PSProvider FileSystem -ErrorAction SilentlyContinue)) {
    $r = $drive.Root
    $roots += (Join-Path $r 'Program Files (x86)'), (Join-Path $r 'Program Files'), $r, (Join-Path $r 'Games'), (Join-Path $r 'Battle.net')
  }
  foreach ($root in $roots) {
    foreach ($t in $tails) {
      $p = Join-Path $root $t
      if (Test-Path (Join-Path $p 'PriceLookup.toc')) { return $p }
    }
  }
  return $null
}

function Resolve-AddonPath([string]$p) {
  $p = $p.Trim().Trim('"')
  if ($p -eq '') { return $null }
  foreach ($c in @($p, (Join-Path $p 'PriceLookup'), (Join-Path $p 'Interface\AddOns\PriceLookup'), (Join-Path $p '_forever_\Interface\AddOns\PriceLookup'))) {
    if (Test-Path (Join-Path $c 'PriceLookup.toc')) { return (Resolve-Path $c).Path }
  }
  return $null
}

# Accepts the number, or the start of the option's name (e.g. "EU", "pve", "horde").
function Ask-Choice([string]$prompt, [int]$count, [string[]]$names = @()) {
  while ($true) {
    $a = (Read-Host $prompt).Trim()
    $n = 0
    if ([int]::TryParse($a, [ref]$n) -and $n -ge 1 -and $n -le $count) { return $n }
    if ($a -ne '' -and $names.Count -eq $count) {
      for ($i = 0; $i -lt $count; $i++) {
        if ($names[$i] -and $names[$i].ToLower() -eq $a.ToLower()) { return $i + 1 }
      }
      $hits = @(for ($i = 0; $i -lt $count; $i++) { if ($names[$i] -and $names[$i].ToLower().StartsWith($a.ToLower())) { $i + 1 } })
      if ($hits.Count -eq 1) { return $hits[0] }
    }
    Say "  Type a number from 1 to $count." 'Yellow'
  }
}

function Register-HourlyTask {
  $self = Join-Path $AppDir 'PriceLookupUpdater.ps1'
  # Umbral Market publishes a new snapshot on the hour: download it 10-20 minutes later, so prices are
  # at most ~20 minutes behind it. The random minute still spreads users out, gentle on Umbral Market.
  $minute = Get-Random -Minimum 10 -Maximum 21
  $now = Get-Date
  $start = $now.Date.AddHours($now.Hour).AddMinutes($minute)
  if ($start -lt $now) { $start = $start.AddHours(1) }

  # Runs hidden: no window popping up over the game once an hour. conhost --headless starts
  # PowerShell with no console window at all (Windows 10 1809+ / 11). No VBScript: Windows is
  # phasing it out, and when it's turned off Windows shows a "script error" box every hour.
  $psArgs = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$self`" -Quiet"
  $ps = Join-Path $PSHOME 'powershell.exe'
  $conhost = Join-Path $env:SystemRoot 'System32\conhost.exe'
  if (Test-Path $conhost) {
    $action = New-ScheduledTaskAction -Execute $conhost -Argument "--headless `"$ps`" $psArgs"
  } else {
    $action = New-ScheduledTaskAction -Execute $ps -Argument $psArgs
  }
  $oldVbs = Join-Path $AppDir 'RunHidden.vbs'   # left over from the first version
  if (Test-Path $oldVbs) { Remove-Item $oldVbs -Force -ErrorAction SilentlyContinue }
  $user = "$env:USERDOMAIN\$env:USERNAME"
  $hourly = New-ScheduledTaskTrigger -Once -At $start -RepetitionInterval (New-TimeSpan -Hours 1) -RepetitionDuration (New-TimeSpan -Days 3650)
  $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable `
    -ExecutionTimeLimit (New-TimeSpan -Minutes 10) -MultipleInstances IgnoreNew
  $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
  $desc = "Downloads WoW Forever auction house prices for the PriceLookup addon once an hour. Data by Umbral Market ($SiteUrl). Made by DYC3."
  $at = ":$($minute.ToString('00'))"
  try {
    $logon = New-ScheduledTaskTrigger -AtLogOn -User $user
    Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger @($hourly, $logon) -Settings $settings `
      -Principal $principal -Description $desc -Force | Out-Null
    return "every hour at $at and when you sign in to Windows"
  } catch { Write-Log "Task with sign-in trigger not allowed ($($_.Exception.Message)), trying hourly only" }
  try {
    Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $hourly -Settings $settings `
      -Principal $principal -Description $desc -Force | Out-Null
    return "every hour at $at"
  } catch { Write-Log "Register-ScheduledTask failed ($($_.Exception.Message)), using schtasks" }
  # last resort: the classic command-line scheduler
  $tr = "`"$($action.Execute)`" $($action.Arguments)"
  & schtasks.exe /Create /F /TN $TaskName /SC HOURLY /MO 1 /ST $start.ToString('HH:mm') /TR $tr | Out-Null
  if ($LASTEXITCODE -ne 0) { throw "Windows wouldn't create the hourly task. Try running Setup.bat as administrator." }
  return "every hour at $at (only while plugged in, on laptops)"
}

function Run-Setup {
  Say ''
  Say '  PriceLookup Updater - setup' 'Yellow'
  Say '  Hourly auction house prices for PriceLookup. Data by Umbral Market - umbralmarket.com/forever' 'DarkGray'
  Say ''

  # 1. PriceLookup's folder
  $addon = Find-AddonFolder
  if ($addon) {
    Say "Found PriceLookup: $addon" 'Green'
    $a = Read-Host 'Use this folder? (Y/N)'
    if ($a -notmatch '^[Yy]') { $addon = $null }
  }
  while (-not $addon) {
    Say 'Paste the path of your PriceLookup folder (or your World of Warcraft folder), e.g.' 'Gray'
    Say '  C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\PriceLookup' 'DarkGray'
    $addon = Resolve-AddonPath (Read-Host 'Folder')
    if (-not $addon) { Say "  Couldn't find PriceLookup.toc there. Install PriceLookup 1.11.0 or newer first." 'Yellow' }
  }
  try {
    $probe = Join-Path $addon '.write-test'
    [IO.File]::WriteAllText($probe, 'ok'); Remove-Item $probe -Force
  } catch {
    throw "Can't save files in $addon. Run Setup.bat by right-clicking it > Run as administrator, or check the folder's permissions."
  }

  # 2. Region
  $regions = @('eu', 'us', 'kr', 'tw')
  Say ''
  for ($i = 0; $i -lt $regions.Count; $i++) { Say "  $($i + 1)  $($regions[$i].ToUpper())" }
  $region = $regions[(Ask-Choice 'Your region' $regions.Count $regions) - 1]

  # 3. Realm type
  Say ''
  Say 'Fetching the auction houses for your region...' 'Cyan'
  $sets = @(Get-RealmSets $region)
  if ($sets.Count -eq 0) { throw "Umbral Market has no auction houses listed for $($region.ToUpper())." }
  for ($i = 0; $i -lt $sets.Count; $i++) {
    $s = $sets[$i]
    $name = if ($s.Label) { $s.Label } else { "Realm set $($s.Code)" }
    Say ("  {0}  {1}  (set {2})" -f ($i + 1), $name, $s.Code)
  }
  Say '  Pick the realm type your character plays on (PvE, PvP, RP...).' 'DarkGray'
  $setNames = @($sets | ForEach-Object { if ($_.Label) { $_.Label } else { "set $($_.Code)" } })
  $set = $sets[(Ask-Choice 'Realm type' $sets.Count $setNames) - 1]

  # 4. Faction / auction house
  Say ''
  $facs = @()
  foreach ($f in @('alliance', 'horde', 'neutral')) { if ($set.Houses.ContainsKey($f)) { $facs += $f } }
  for ($i = 0; $i -lt $facs.Count; $i++) {
    $n = switch ($facs[$i]) { 'alliance' { 'Alliance auction house' } 'horde' { 'Horde auction house' } default { 'Blackwater (neutral) auction house' } }
    Say "  $($i + 1)  $n"
  }
  Say '  PriceLookup only uses prices that match the faction of the character you log in with.' 'DarkGray'
  $facNames = @($facs | ForEach-Object { if ($_ -eq 'neutral') { 'blackwater' } else { $_ } })
  $faction = $facs[(Ask-Choice 'Auction house' $facs.Count $facNames) - 1]

  $cfg = [pscustomobject]@{
    addonPath = $addon; region = $region; set = $set.Code; label = $set.Label; faction = $faction
    house = $set.Houses[$faction]; lastTs = 0; lastRun = 0
  }
  Save-Config $cfg

  # 5. Install a copy where it won't be touched by addon updates, then schedule it
  if (-not (Test-Path $AppDir)) { New-Item -ItemType Directory -Path $AppDir -Force | Out-Null }
  $src = $PSCommandPath
  $dst = Join-Path $AppDir 'PriceLookupUpdater.ps1'
  if ((Resolve-Path $src).Path -ne $dst) { Copy-Item -Path $src -Destination $dst -Force }
  Unblock-File -Path $dst -ErrorAction SilentlyContinue
  Say ''
  Say 'Scheduling the hourly download...' 'Cyan'
  $when = Register-HourlyTask

  # 6. First download now
  Say ''
  Update-Prices $cfg

  Say ''
  Say "All set. Prices download $when (Task Scheduler > $TaskName)." 'Green'
  Say 'In game: type /reload to load the prices. From now on, /reload (or the Reload button) loads newer ones.' 'Gray'
  Say "Files: $AppDir" 'DarkGray'
  Write-Log "Setup: $($region.ToUpper()) set $($set.Code) $faction -> $addon ($when)"
}

function Show-Status {
  $cfg = Load-Config
  if (-not $cfg) { Say 'Not set up yet - run Setup.bat.' 'Yellow'; return }
  Say "Auction house: $($cfg.region.ToUpper()) $($cfg.label) (set $($cfg.set)) $($cfg.faction), house $($cfg.house)"
  Say "PriceLookup folder: $($cfg.addonPath)"
  if ($cfg.lastTs -gt 0) {
    Say ("Last snapshot: " + [DateTimeOffset]::FromUnixTimeSeconds([int64]$cfg.lastTs).LocalDateTime.ToString('ddd dd MMM HH:mm'))
  }
  $t = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
  if ($t) {
    $i = $t | Get-ScheduledTaskInfo
    Say "Hourly task: $($t.State), last run $($i.LastRunTime), next run $($i.NextRunTime)"
  } else { Say 'Hourly task: not found - run Setup.bat again.' 'Yellow' }
  if (Test-Path $LogPath) { Say ''; Say 'Recent log:'; Get-Content $LogPath -Tail 8 | ForEach-Object { Say "  $_" 'DarkGray' } }
}

function Run-Uninstall {
  $a = Read-Host 'Are you sure? This removes the hourly download and the updater''s settings. (Y/N)'
  if ($a -notmatch '^[Yy]') { Say 'Nothing changed.'; return }
  $cfg = Load-Config
  Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue
  if ($cfg -and $cfg.addonPath -and (Test-Path (Join-Path $cfg.addonPath $DataFile))) {
    Write-TextAtomic (Join-Path $cfg.addonPath $DataFile) (Placeholder-Lua)   # PriceLookup stops using old prices
  }
  if (Test-Path $AppDir) { Remove-Item -Path $AppDir -Recurse -Force }
  Say 'Removed. PriceLookup keeps working with your own scans.' 'Green'
}

# ---------------------------------------------------------------- main

try {
  if ($Setup) { Run-Setup }
  elseif ($Uninstall) { Run-Uninstall }
  elseif ($Status) { Show-Status }
  else {
    $cfg = Load-Config
    if (-not $cfg) { throw 'Not set up yet - run Setup.bat first.' }
    if (-not (Test-Path (Join-Path $cfg.addonPath 'PriceLookup.toc'))) {
      throw "PriceLookup isn't in $($cfg.addonPath) any more - run Setup.bat again."
    }
    Update-Prices $cfg
  }
} catch {
  $msg = "$($_.Exception.Message)"
  try { Write-Log "ERROR: $msg" } catch {}
  if (-not $Quiet) { Write-Host "Error: $msg" -ForegroundColor Red }
  exit 1
}
