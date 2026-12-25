# Builds the MkDocs pages in docs/ from the regulation Markdown in ../wiki.
# Usage: powershell -File tools/build-docs.ps1 [-Wiki <folder>]
param([string]$Wiki)
$ErrorActionPreference = 'Stop'
$site = Split-Path -Parent $PSScriptRoot
if (-not $Wiki) { $Wiki = Join-Path (Split-Path -Parent $site) 'wiki' }
$docs = Join-Path $site 'docs'
$enc = New-Object Text.UTF8Encoding($false)
foreach ($d in 'reg', 'part') { New-Item -ItemType Directory -Force (Join-Path $docs $d) | Out-Null }
function Write-Text($path, $text) { [IO.File]::WriteAllText((Join-Path $site $path), $text, $enc) }
function ConvertTo-Attr($s) { [Net.WebUtility]::HtmlEncode([Net.WebUtility]::HtmlDecode($s)) }

# ---- index: groups, titles, dates ----
$groups = @(); $doc = [ordered]@{}
foreach ($l in [IO.File]::ReadAllText((Join-Path $Wiki 'README.md')) -split "`n") {
  if ($l -match '^## (.+)$') { $g = @{ name = $matches[1].Trim(); ids = @() }; $groups += $g }
  elseif ($l -match '^\| (\d\d-\d\d) \| \[(.+?)\]\((.+?)\) \| (.*) \|$') {
    $id = $matches[1]; $title = $matches[2]; $file = $matches[3]; $hist = $matches[4]
    $ds = [regex]::Matches($hist, '(\d{4})\. (\d+)\. (\d+)\.')
    $date = ''; if ($ds.Count) { $m = $ds[$ds.Count - 1]; $date = '{0}.{1:00}.{2:00}' -f $m.Groups[1].Value, [int]$m.Groups[2].Value, [int]$m.Groups[3].Value }
    $g.ids += $id
    $doc[$id] = @{ id = $id; title = $title; file = $file; date = $date; hist = $hist; group = $groups.Count - 1; anc = @{}; out = @{} }
  }
}
$groups = @($groups | Where-Object { $_.ids.Count })
$roman = 'Ⅰ', 'Ⅱ', 'Ⅲ', 'Ⅳ', 'Ⅴ', 'Ⅵ', 'Ⅶ', 'Ⅷ', 'Ⅸ'
$sub = '01-06', '01-08', '02-04'
$byFile = @{}; foreach ($d in $doc.Values) { $byFile[$d.file] = $d.id }

# ---- pass 1: split into blocks and give every heading an id ----
foreach ($d in $doc.Values) {
  $t = [IO.File]::ReadAllText((Join-Path $Wiki $d.file)) -replace "`r", ''
  # Mask the name of the person who filled in the sample seal register.
  $t = [regex]::Replace($t, '(시설사무관(?:[\s,]|<[^>]+>)*성\s*명(?:[\s:]|<[^>]+>)*)[가-힣]{2,4}', '$1○○○')
  $d.source = [regex]::Match($t, '(?m)^> 원본 파일: (.+)$').Groups[1].Value
  # Articles whose number is mistyped in the source ('21조(', '제46('): keep the text, treat as an article.
  $t = [regex]::Replace($t, '(?m)^((?:\d+조|제\d+)\((?:[^()]|\([^()]*\))*\))\s*', "#### `$1`n`n")
  $used = @{}; $d.blocks = @(); $first = $true
  foreach ($b in [regex]::Split($t, '\n\s*\n')) {
    $b = $b.TrimEnd().TrimStart("`n"); if ($b.Trim() -eq '') { continue }
    if ($first) { $first = $false; continue }
    if ($b -match '^(> 원본 파일|\[목차\]\(README\.md\)|---$)') { continue }
    $o = @{ raw = $b; kind = 'p' }
    if ($b -match '^(#{2,6}) (.+)$') {
      $h = $matches[2].Trim(); $o.text = $h; $key = $null
      if ($matches[1].Length -eq 4) { $o.kind = 'art'; $a = [regex]::Match($h, '^제?\s*(\d+)\s*조?(?:의\s*(\d+))?'); $key = 'a' + $a.Groups[1].Value; if ($a.Groups[2].Success) { $key += '-' + $a.Groups[2].Value } }
      elseif ($h -match '별\s*표') { $o.kind = 'annex'; $a = [regex]::Match($h, '별\s*표\s*제?\s*(\d+)?(?:의(\d+))?'); $key = 'x' + $a.Groups[1].Value; if ($a.Groups[2].Success) { $key += '-' + $a.Groups[2].Value } }
      elseif ($h -match '별\s*지') { $o.kind = 'annex'; $a = [regex]::Match($h, '별\s*지\s*제?\s*(\d+)?\s*(?:호)?(?:의(\d+))?'); $key = 's' + $a.Groups[1].Value; if ($a.Groups[2].Success) { $key += '-' + $a.Groups[2].Value } }
      elseif ($h -match '^부\s*칙') { $o.kind = 'head'; $key = 'addenda' }
      elseif ($h -match '절') { $o.kind = 'jeol'; $key = 'section' }
      else { $o.kind = 'head'; $key = 'chapter' + [regex]::Match($h, '\d+').Value }
      if ($used.ContainsKey($key)) { $used[$key]++; $o.hid = "$key.$($used[$key])" -replace '\.', '_' } else { $used[$key] = 1; $o.hid = $key; $d.anc[$key] = $true }
    }
    elseif ($b.StartsWith('<table>')) { $o.kind = 'html' }
    elseif ($b.StartsWith('|')) { $o.kind = 'pipe' }
    $d.blocks += $o
  }
}

# ---- inline conversion ----
$rxLink = [regex]'\[((?:[^\[\]\n])+)\]\(([^\s)#]+\.md)(#[^\s)]*)?\)'
$rxAnnex = [regex]'\[?별표\s*(\d+)\]?|\[?별지\s*제\s*(\d+)\s*호(?:\s*서식)?\]?'
function Remove-Escapes($s) { [regex]::Replace($s, '\\([\\`*_~|\-+#=.)])', '$1') }
function ConvertTo-Inline($s, $d, [bool]$annex) {
  $s = $rxLink.Replace($s, [Text.RegularExpressions.MatchEvaluator] {
      param($m) $to = $byFile[$m.Groups[2].Value]; if (-not $to) { return $m.Groups[1].Value }
      $d.out[$to] = 1 + [int]$d.out[$to]; $url = "../$to/"
      $a = [regex]::Match($m.Groups[1].Value, '제\s*(\d+)\s*조(?:의\s*(\d+))?$')
      if ($a.Success) { $k = 'a' + $a.Groups[1].Value; if ($a.Groups[2].Success) { $k += '-' + $a.Groups[2].Value }; if ($doc[$to].anc[$k]) { $url += "#$k" } }
      "<a href=`"$url`">$($m.Groups[1].Value)</a>" })
  $s = Remove-Escapes $s
  if ($annex) {
    $parts = [regex]::Split($s, '(<a .*?</a>)'); $prev = ''
    $s = ($parts | ForEach-Object { $p = $_
        if ($p.StartsWith('<a ')) { $prev = $p; $p } else {
          $rxAnnex.Replace($p, [Text.RegularExpressions.MatchEvaluator] {
              param($m) $k = if ($m.Groups[1].Success) { 'x' + $m.Groups[1].Value } else { 's' + $m.Groups[2].Value }
              $before = $p.Substring(0, $m.Index)
              # A number that follows a quoted law name belongs to that law, not to this regulation.
              if (-not $d.anc[$k] -or $before -match '[\uFF63\u300D][^,.]{0,14}$' -or ($before.Length -lt 10 -and $prev)) { return $m.Value }
              "<a href=`"#$k`">$($m.Value)</a>" }) } }) -join ''
  }
  $s -replace "`n\s*", ' '
}
function ConvertTo-Para($raw, $d) {
  $cls = ''; $s = $raw
  if ($raw -match '^( *)- (.*)') { $cls = 'n' + (1 + [int]($matches[1].Length / 2)); $s = $raw.Substring($matches[1].Length + 2) }
  elseif ($raw -match '^[\u2460-\u2473]') { $cls = 'n0' }
  $c = if ($cls) { " class=`"$cls`"" } else { '' }
  "<p$c>$(ConvertTo-Inline $s $d $true)</p>"
}
function ConvertTo-PipeTable($raw, $d) {
  $rows = $raw -split "`n"; $o = '<div class="tw"><table class="rt">'; $i = 0
  foreach ($r in $rows) {
    if ($i++ -eq 1) { continue }
    $tag = if ($i -eq 1) { 'th' } else { 'td' }
    $cells = [regex]::Split($r.Trim().Trim('|'), '(?<!\\)\|')
    $o += '<tr>' + (($cells | ForEach-Object { "<$tag>$((ConvertTo-Inline $_ $d $false).Trim())</$tag>" }) -join '') + '</tr>'
  }
  $o + '</table></div>'
}

# ---- pass 2: regulation pages ----
$options = foreach ($g in 0..($groups.Count - 1)) { "<optgroup label=`"$(ConvertTo-Attr $groups[$g].name)`">" + (($groups[$g].ids | ForEach-Object { "<option value=`"../$_/`">$(ConvertTo-Attr $doc[$_].title)</option>" }) -join '') + '</optgroup>' }
foreach ($d in $doc.Values) {
  $sb = New-Object Text.StringBuilder; $open = $false; $chart = $false
  for ($i = 0; $i -lt $d.blocks.Count; $i++) {
    $b = $d.blocks[$i]
    if ($b.hid) {
      $annexArt = $open -eq 'annex' -and $b.kind -eq 'art'
      if ($open -and -not $annexArt) { [void]$sb.Append("</section>`n`n"); $open = $false }
      $label = ''
      if ($b.kind -eq 'annex' -and $b.text -match '^.{0,20}[\]>】〕)]$' -and $i + 1 -lt $d.blocks.Count) {
        $n = $d.blocks[$i + 1]; if ($n.kind -eq 'p') { $nt = (Remove-Escapes ($n.raw -replace '<br>', ' ' -replace "`n", ' ')).Trim(); if ($nt.Length -le 34 -and $nt -notmatch '^[(\-<※]') { $label = " data-toc-label=`"$(($b.text + ' ' + $nt) -replace '["{}]', '')`"" } }
      }
      if ($b.kind -in 'art', 'annex' -and -not $annexArt) { [void]$sb.Append("<section class=`"$($b.kind)`" markdown=`"1`">`n`n"); $open = $b.kind }
      $lv = if ($b.kind -in 'art', 'jeol') { '###' } else { '##' }
      $cl = if ($b.kind -eq 'jeol') { ' .jeol' } else { '' }
      [void]$sb.Append("$lv $($b.text) { #$($b.hid)$cl$label }`n`n")
    }
    elseif ($b.kind -eq 'html') {
      $x = $b.raw -replace "`n", ''
      $cn = if ($chart) { 'rt chart' } else { 'rt' }; $chart = $false
      [void]$sb.Append("<div class=`"tw`">" + ($x -replace '<table>', "<table class=`"$cn`">") + "</div>`n`n")
    }
    elseif ($b.kind -eq 'pipe') { [void]$sb.Append((ConvertTo-PipeTable $b.raw $d) + "`n`n") }
    else { if (($b.raw -replace '\s', '') -match '^조직도$') { $chart = $true }; [void]$sb.Append((ConvertTo-Para $b.raw $d) + "`n`n") }
  }
  if ($open) { [void]$sb.Append("</section>`n`n") }
  $d.body = $sb.ToString()
}
foreach ($d in $doc.Values) {
  $g = $groups[$d.group]; $hist = if ($d.hist) { ' · ' + ($d.hist -replace '<br>', ' · ') } else { '' }
  $x = "---`ntitle: `"$($d.title)`"`nhide:`n  - navigation`n---`n`n<div id=`"reader`" data-search-exclude><select aria-label=`"규정 선택`">$($options -join '')</select><span class=`"btns`"></span></div>`n`n# $($d.title)`n`n<p class=`"meta`">$($g.name) · $($d.id)$hist</p>`n`n" + $d.body
  $to = @($d.out.Keys | Sort-Object); $from = @($doc.Values | Where-Object { $_.out.ContainsKey($d.id) } | ForEach-Object { $_.id })
  if ($to.Count -or $from.Count) {
    $x += "## 연결된 규정 { #related }`n`n"
    if ($to.Count) { $x += '<p><b>이 규정이 인용하는 규정</b></p>' + "`n`n<p class=`"rel`">" + (($to | ForEach-Object { "<a href=`"../$_/`">$($doc[$_].title)</a>" }) -join ' ') + "</p>`n`n" }
    if ($from.Count) { $x += '<p><b>이 규정을 인용하는 규정</b></p>' + "`n`n<p class=`"rel`">" + (($from | ForEach-Object { "<a href=`"../$_/`">$($doc[$_].title)</a>" }) -join ' ') + "</p>`n`n" }
  }
  $x += "<p class=`"src`">원본 파일: $($d.source)</p>`n"
  Write-Text "docs/reg/$($d.id).md" $x
}

# ---- home, group lists, graph ----
function Get-Rows($g, $base) { ($g.ids | ForEach-Object { $c = if ($_ -in $sub) { 'row sub' } else { 'row' }; "<a class=`"$c`" href=`"${base}reg/$_/`">$($doc[$_].title) <span>$($doc[$_].date)</span></a>" }) -join "`n" }
$latest = ($doc.Values | ForEach-Object { $_.date } | Sort-Object | Select-Object -Last 1)
$h = "---`ntitle: 홈`nhide:`n  - navigation`n  - toc`n---`n`n# 국립박물관단지 통합운영지원센터 규정집`n`n<p>최근 반영 개정: $latest · 참고용으로 정리한 비공식 사본이며, 공식 효력은 원본 규정이 우선합니다.</p>`n`n<div class=`"parts`">`n"
$nav = "nav:`n  - 홈: index.md`n  - 연결 그래프: graph.md`n"
for ($i = 0; $i -lt $groups.Count; $i++) {
  $g = $groups[$i]; $n = "$($roman[$i]). $($g.name)"
  $h += "<div class=`"part`"><h2>$n</h2>`n$(Get-Rows $g '')`n</div>`n"
  Write-Text "docs/part/$($i+1).md" "---`ntitle: `"$n`"`nhide:`n  - navigation`n  - toc`n---`n`n# $n`n`n<div class=`"parts one`">`n$(Get-Rows $g '../../')`n</div>`n"
  $nav += "  - `"$n`":`n      - 전체 목록: part/$($i+1).md`n" + (($g.ids | ForEach-Object { "      - `"$($doc[$_].title)`": reg/$_.md`n" }) -join '')
}
Write-Text 'docs/index.md' ($h + "</div>`n")
$nodes = @($doc.Values | ForEach-Object { @{ id = $_.id; name = $_.title; group = $_.group } })
$links = @(foreach ($d in $doc.Values) { foreach ($t in $d.out.Keys) { @{ s = $d.id; t = $t } } })
$json = @{ nodes = $nodes; links = $links; groups = @($groups | ForEach-Object { $_.name }) } | ConvertTo-Json -Depth 5 -Compress
Write-Text 'docs/graph.md' "---`ntitle: 연결 그래프`nhide:`n  - navigation`n  - toc`n---`n`n# 규정 연결 그래프`n`n<p>점을 누르면 해당 규정으로 이동합니다. 마우스를 올리면 연결된 규정만 강조됩니다. 선은 본문에서 서로 인용한 관계입니다.</p>`n`n<div id=`"reg-graph`" data-graph=`"$(ConvertTo-Attr $json)`"></div>`n"
$base = [IO.File]::ReadAllText((Join-Path $site 'tools/mkdocs.base.yml')) -replace "`r", ''
Write-Text 'mkdocs.yml' ("# Generated by tools/build-docs.ps1. Edit tools/mkdocs.base.yml instead.`n" + $base.TrimEnd() + "`n`n" + $nav)
"regulations=$($doc.Count) groups=$($groups.Count) links=$($links.Count) cites=$(($doc.Values | ForEach-Object { $_.out.Values } | Measure-Object -Sum).Sum)"
