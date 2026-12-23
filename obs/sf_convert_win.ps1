# SlideFit — https://github.com/studiodandance/slidefit
# Copyright (c) 2026 studio dandance (studiodandance@gmail.com). All rights reserved.
# License: SlideFit License (LICENSE) — 무료 사용만 허락, 수정·재배포·판매 금지. 이 표기를 지우지 말 것.
# sf_convert_win.ps1 — 윈도우 변환기. OBS 스크립트가 창 없이 따로 띄운다(OBS 를 막지 않음). 윈도우 PowerShell 5.1 기본 기능만 쓴다.
# 사용: powershell -NoProfile -ExecutionPolicy Bypass -File sf_convert_win.ps1 <작업 파일(JSON, UTF-8)>
# 사진 읽기 = GDI+(System.Drawing, 색 프로필 적용), 못 읽으면 WIC(WEBP·HEIC 코덱이 깔려 있을 때). EXIF 방향 적용,
# 크기 조절 = HighQualityBicubic. 작업 파일·결과 줄 형식은 맥 변환기(sf_convert_mac.js)와 같다 — sf_job.lua 머리 주석 참고.
# 이 파일은 UTF-8 BOM 으로 저장한다(없으면 PowerShell 5.1 이 한글 주석을 깨뜨림).
param([Parameter(Mandatory = $true)][string]$JobFile)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
try { (Get-Process -Id $PID).PriorityClass = 'BelowNormal' } catch { }   # 방송 중에도 OBS 보다 뒤로

$EXTS = @('jpg', 'jpeg', 'png', 'bmp', 'gif', 'tif', 'tiff', 'webp', 'heic', 'heif')
$STAMP_NAME = '.slidefit'
$PART_SUFFIX = '.part'
$ORIENT_TAG = 0x0112
$UTF8 = New-Object System.Text.UTF8Encoding $false
# EXIF 방향 → 돌리기(1 = 그대로)
$ROTATE = @{ 2 = 'RotateNoneFlipX'; 3 = 'Rotate180FlipNone'; 4 = 'Rotate180FlipX'; 5 = 'Rotate90FlipX'
             6 = 'Rotate90FlipNone'; 7 = 'Rotate270FlipX'; 8 = 'Rotate270FlipNone' }

function Slash([string]$p) { return $p.Replace('\', '/') }
function Add-Line([string]$path, [string]$line) { [System.IO.File]::AppendAllText($path, $line + "`n", $UTF8) }
function One-Line([string]$s) { return ($s -replace "[\t\r\n]+", ' ') }
function Sort-Key([string]$rel) { return [regex]::Replace($rel.ToLowerInvariant(), '\d+', { param($m) $m.Value.PadLeft(20, '0') }) }
function Ext-Of([string]$name) { return [System.IO.Path]::GetExtension($name).TrimStart('.').ToLowerInvariant() }

# 사진 목록: 숨김·결과 폴더(.slidefit 있는 폴더)·out 폴더는 건너뛴다. 반환 = 자연 정렬된 @{abs; rel}
function List-Images([string]$src, [bool]$recursive, [string]$out) {
  $found = New-Object System.Collections.ArrayList
  $outFull = [System.IO.Path]::GetFullPath($out).TrimEnd('\')
  $walk = {
    param([string]$dir, [string]$relDir)
    foreach ($entry in [System.IO.Directory]::GetFileSystemEntries($dir)) {
      $name = [System.IO.Path]::GetFileName($entry)
      if ($name.StartsWith('.')) { continue }
      $rel = if ($relDir) { "$relDir/$name" } else { $name }
      if ([System.IO.Directory]::Exists($entry)) {
        $full = [System.IO.Path]::GetFullPath($entry).TrimEnd('\')
        if ($recursive -and $full -ne $outFull -and -not [System.IO.File]::Exists((Join-Path $entry $STAMP_NAME))) { & $walk $entry $rel }
      } elseif ($EXTS -contains (Ext-Of $name)) {
        $attrs = [System.IO.File]::GetAttributes($entry)
        if (($attrs -band [System.IO.FileAttributes]::Hidden) -eq 0) { [void]$found.Add(@{ abs = $entry; rel = $rel }) }
      }
    }
  }
  & $walk $src ''
  $items = $found.ToArray()
  $keys = [string[]]($items | ForEach-Object { Sort-Key $_.rel })
  if ($items.Count -gt 1) { [Array]::Sort($keys, $items, [StringComparer]::Ordinal) }
  return ,$items
}

# 결과 경로: out/<하위 폴더>/<앞 글자><이름>.<형식>. 이름이 겹치면(a.jpg·a.png) 뒤엣것에 _<원래 확장자>
function Plan-Tasks($items, $job) {
  $used = @{}
  $tasks = New-Object System.Collections.ArrayList
  foreach ($it in $items) {
    $slash = $it.rel.LastIndexOf('/')
    $sub = if ($slash -lt 0) { '' } else { $it.rel.Substring(0, $slash) }
    $base = $it.rel.Substring($slash + 1)
    $name = $job.prefix + [System.IO.Path]::GetFileNameWithoutExtension($base)
    if ($used.ContainsKey(("$sub/$name").ToLowerInvariant())) { $name = $name + '_' + (Ext-Of $base) }
    $used[("$sub/$name").ToLowerInvariant()] = $true
    $dir = if ($sub) { (Slash $job.out).TrimEnd('/') + '/' + $sub } else { (Slash $job.out).TrimEnd('/') }
    [void]$tasks.Add(@{ src = $it.abs; dir = $dir; dst = "$dir/$name.$($job.format)" })
  }
  return ,$tasks.ToArray()
}

# WIC 로 읽어 PNG 로 바꾼 뒤 GDI+ 로 연다(WEBP·HEIC). 반환 = @{img; orient}
function Load-Wic([string]$path) {
  Add-Type -AssemblyName PresentationCore, WindowsBase
  $fs = [System.IO.File]::OpenRead($path)
  try {
    $dec = [System.Windows.Media.Imaging.BitmapDecoder]::Create($fs, [System.Windows.Media.Imaging.BitmapCreateOptions]::None,
      [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad)
    $frame = $dec.Frames[0]
    $orient = 1
    foreach ($q in @('/app1/ifd/{ushort=274}', '/ifd/{ushort=274}')) {
      try { $v = $frame.Metadata.GetQuery($q); if ($v) { $orient = [int]$v; break } } catch { }
    }
    $enc = New-Object System.Windows.Media.Imaging.PngBitmapEncoder
    $enc.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($frame))
    $ms = New-Object System.IO.MemoryStream
    $enc.Save($ms)
    $ms.Position = 0
    return @{ img = [System.Drawing.Image]::FromStream($ms, $true, $true); orient = $orient; stream = $ms }
  } finally { $fs.Dispose() }
}

# EXIF 방향을 적용한 사진. 반환 = @{img; stream} (다 쓰면 둘 다 Dispose)
function Load-Oriented([string]$path) {
  $loaded = $null
  $fs = $null
  try {
    $fs = New-Object System.IO.FileStream($path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::Read)
    $img = [System.Drawing.Image]::FromStream($fs, $true, $true)   # 색 프로필 적용(sRGB 로)
    $orient = 1
    if ($img.PropertyIdList -contains $ORIENT_TAG) { $orient = [int]$img.GetPropertyItem($ORIENT_TAG).Value[0] }
    $loaded = @{ img = $img; orient = $orient; stream = $fs }
  } catch {
    if ($fs) { $fs.Dispose() }
    $loaded = Load-Wic $path
  }
  if ($ROTATE.ContainsKey($loaded.orient)) { $loaded.img.RotateFlip([System.Drawing.RotateFlipType]$ROTATE[$loaded.orient]) }
  return $loaded
}

function Convert-One([string]$src, [string]$dst, $job) {
  $loaded = Load-Oriented $src
  $bmp = $null; $g = $null; $ia = $null
  try {
    $img = $loaded.img
    $iw = [double]$img.Width; $ih = [double]$img.Height
    $W = [double]$job.width; $H = [double]$job.height
    $s = if ($job.mode -eq 'fit') { [Math]::Min($W / $iw, $H / $ih) } else { [Math]::Max($W / $iw, $H / $ih) }
    $k = 1.0
    if (-not $job.upscale -and $s -gt 1) { $k = 1.0 / $s; $s = 1.0 }   # 작은 사진 안 키움 → 결과도 같은 비율로 작게
    $ow = [Math]::Max(1, [int][Math]::Round($W * $k)); $oh = [Math]::Max(1, [int][Math]::Round($H * $k))
    $dw = $iw * $s; $dh = $ih * $s
    $x = ($ow - $dw) / 2; $y = ($oh - $dh) / 2
    $fmt = if ($job.format -eq 'jpg') { [System.Drawing.Imaging.PixelFormat]::Format24bppRgb } else { [System.Drawing.Imaging.PixelFormat]::Format32bppArgb }
    $bmp = New-Object System.Drawing.Bitmap($ow, $oh, $fmt)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
    if ($job.format -eq 'jpg' -or $job.background -ne 'transparent') { $g.Clear([System.Drawing.Color]::Black) } else { $g.Clear([System.Drawing.Color]::Transparent) }
    $ia = New-Object System.Drawing.Imaging.ImageAttributes
    $ia.SetWrapMode([System.Drawing.Drawing2D.WrapMode]::TileFlipXY)   # 가장자리 번짐 막기
    $pts = [System.Drawing.PointF[]]@((New-Object System.Drawing.PointF($x, $y)), (New-Object System.Drawing.PointF(($x + $dw), $y)),
      (New-Object System.Drawing.PointF($x, ($y + $dh))))
    $g.DrawImage($img, $pts, (New-Object System.Drawing.RectangleF(0, 0, $iw, $ih)), [System.Drawing.GraphicsUnit]::Pixel, $ia)
    $part = $dst + $PART_SUFFIX
    if ([System.IO.File]::Exists($part)) { [System.IO.File]::Delete($part) }
    if ($job.format -eq 'jpg') {
      $codec = [System.Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' }
      $ep = New-Object System.Drawing.Imaging.EncoderParameters(1)
      $ep.Param[0] = New-Object System.Drawing.Imaging.EncoderParameter([System.Drawing.Imaging.Encoder]::Quality, [long]$job.quality)
      $bmp.Save($part, $codec, $ep)
    } else {
      $bmp.Save($part, [System.Drawing.Imaging.ImageFormat]::Png)
    }
    if ([System.IO.File]::Exists($dst)) { [System.IO.File]::Delete($dst) }
    [System.IO.File]::Move($part, $dst)
  } finally {
    foreach ($o in @($ia, $g, $bmp, $loaded.img, $loaded.stream)) { if ($o) { $o.Dispose() } }
  }
}

# 정해 준 사진만 변환(job.tasks). 결과 이름에 설정·원본이 들어 있어 결과가 있고 원본보다 새것이면 건너뛴다
function Run-Tasks($job) {
  $list = @($job.tasks)
  Add-Line $job.result "TOTAL`t$($list.Count)"
  foreach ($t in $list) {
    $srcOut = Slash $t.src
    if ([System.IO.File]::Exists($t.dst) -and
        [System.IO.File]::GetLastWriteTimeUtc($t.dst) -ge [System.IO.File]::GetLastWriteTimeUtc($t.src)) {
      Add-Line $job.result "SKIP`t$srcOut`t$($t.dst)"; continue
    }
    try {
      $dir = $t.dst.Substring(0, $t.dst.LastIndexOf('/'))
      [void][System.IO.Directory]::CreateDirectory($dir)
      $marker = "$dir/$STAMP_NAME"   # 결과 폴더 표시(폴더 변환이 사진으로 다시 읽지 않게)
      if (-not [System.IO.File]::Exists($marker)) { [System.IO.File]::WriteAllText($marker, 'slides', $UTF8) }
      Convert-One $t.src $t.dst $job
      Add-Line $job.result "OK`t$srcOut`t$($t.dst)"
    } catch {
      $why = if ($_.Exception.InnerException) { $_.Exception.InnerException.Message } else { $_.Exception.Message }
      Add-Line $job.result "FAIL`t$srcOut`t$(One-Line $why)"
    }
  }
  Add-Line $job.result 'END'
}

$job = [System.IO.File]::ReadAllText($JobFile, $UTF8) | ConvertFrom-Json
[System.IO.File]::WriteAllText($job.result, '', $UTF8)
if ($job.tasks) { Run-Tasks $job; exit 0 }
if (-not [System.IO.Directory]::Exists($job.src)) { Add-Line $job.result "ERROR`tsource folder not found"; Add-Line $job.result 'END'; exit 0 }
[void][System.IO.Directory]::CreateDirectory($job.out)
$stampPath = Join-Path $job.out $STAMP_NAME
$sameSettings = [System.IO.File]::Exists($stampPath) -and ([System.IO.File]::ReadAllText($stampPath, $UTF8) -eq $job.stamp)
if (-not $sameSettings -and [System.IO.File]::Exists($stampPath)) { [System.IO.File]::Delete($stampPath) }   # 끝까지 마친 뒤에만 다시 적는다
$tasks = Plan-Tasks (List-Images $job.src ([bool]$job.recursive) $job.out) $job
Add-Line $job.result "TOTAL`t$($tasks.Count)"
foreach ($t in $tasks) {
  $srcOut = Slash $t.src
  if ($sameSettings -and [System.IO.File]::Exists($t.dst) -and
      [System.IO.File]::GetLastWriteTimeUtc($t.dst) -ge [System.IO.File]::GetLastWriteTimeUtc($t.src)) {
    Add-Line $job.result "SKIP`t$srcOut`t$($t.dst)"; continue
  }
  try {
    [void][System.IO.Directory]::CreateDirectory($t.dir)
    Convert-One $t.src $t.dst $job
    Add-Line $job.result "OK`t$srcOut`t$($t.dst)"
  } catch {
    $why = if ($_.Exception.InnerException) { $_.Exception.InnerException.Message } else { $_.Exception.Message }
    Add-Line $job.result "FAIL`t$srcOut`t$(One-Line $why)"
  }
}
[System.IO.File]::WriteAllText($stampPath, $job.stamp, $UTF8)
Add-Line $job.result 'END'
