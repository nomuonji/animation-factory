# Free-composition broadcast compiler v2. Each visual cue is a native item
# (text, effect, image or video); the script never pre-renders the episode.
$state.profile='stage'
$planPath=if($env:YMM4_PLAN_PATH){Join-Path $PWD $env:YMM4_PLAN_PATH}else{Join-Path $PSScriptRoot 'plans/percent-stage-v2.json'}
$planRoot=(Resolve-Path (Join-Path $PSScriptRoot 'plans')).Path+[IO.Path]::DirectorySeparatorChar
$planPath=(Resolve-Path $planPath).Path
if(!$planPath.StartsWith($planRoot,[StringComparison]::OrdinalIgnoreCase) -or [IO.Path]::GetExtension($planPath) -ne '.json'){throw 'Plan outside plans directory'}
$plan=Get-Content $planPath -Raw | ConvertFrom-Json -AsHashtable -Depth 50
if($plan.version -ne 2 -or $plan.width -ne 1920 -or $plan.height -ne 1080 -or $plan.fps -ne 30 -or $plan.scenes.Count -lt 2 -or $plan.scenes.Count -gt 30){throw 'Invalid stage plan format'}
if(!$plan.title -or !$plan.series -or !$plan.episode -or !$plan.hosts.A -or !$plan.hosts.B){throw 'Missing show metadata'}
foreach($h in @($plan.hosts.A,$plan.hosts.B)){if(!$h.name -or !$h.speaker -or $h.color -notmatch '^#FF[0-9a-fA-F]{6}$'){throw 'Invalid host'}}
$styles=@{
  ink=@{color='#FF192E45';fx=@()}
  paper=@{color='#FFF8FAF4';fx=@()}
  muted=@{color='#FF8299AC';fx=@()}
  teal=@{color='#FF117D74';fx=@()}
  hero=@{color='#FFF9FFF7';fx=@('ShadowEffect')}
  gold=@{color='#FFFFC04B';fx=@('OutlineEffect','ShadowEffect')}
  impact=@{color='#FFFFD84D';fx=@('OutlineEffect','HalfToneShadowEffect')}
  urgent=@{color='#FFFFE7D8';fx=@('OutlineEffect','ShadowEffect')}
  subtitle=@{color='#FFFFFFFF';fx=@('OutlineEffect')}
}
$themes=@{
  midnight=@{bg='#101C31';accent='#42D9C8';ink='#F4F8F1'}
  paper=@{bg='#F4F2EA';accent='#12897F';ink='#172C41'}
  urgent=@{bg='#511E2B';accent='#FFB642';ink='#FFF4E3'}
}
$motionIds=@('none','pop','slide','fade','rise','punch')
$lines=@()
for($i=0;$i -lt $plan.scenes.Count;$i++){
  $sc=$plan.scenes[$i]
  if(!$themes.ContainsKey($sc.theme) -or $sc.hosts -notin @('none','corners','duet') -or $sc.transition -notin @('cut','wipe','flash') -or !$sc.chapter -or !$sc.lines.Count -or !$sc.cues.Count -or $sc.cues.Count -gt 100){throw "Invalid scene $i"}
  foreach($l in $sc.lines){
    if($l.who -notin @('A','B') -or !$l.text -or !$l.caption -or $l.text.Length -gt 160 -or $l.caption.Length -gt 64 -or ($l.caption -split '\|').Count -gt 2 -or $l.emotion -notin @('neutral','confident','confused','excited')){throw "Invalid dialogue in scene $i"}
    $gap=if($null -ne $l.gap){[double]$l.gap}else{.22}
    if($gap -lt .08 -or $gap -gt 3){throw 'Invalid gap'}
    $lines+=@{who=$l.who;speech=$l.text;caption=$l.caption.Replace('|',[string][char]10);gap=$gap;scene=$i;emotion=$l.emotion}
  }
  if(@($sc.cues | Where-Object type -ne 'sound').Count -gt 22){throw 'Scene exceeds 22 independent visual lanes; split into editorial beats'}
  foreach($c in $sc.cues){
    if($c.type -notin @('text','shape','grid','asset','sound')){throw "Unknown cue type: $($c.type)"}
    if($null -ne $c.line -and ($c.line -lt 0 -or $c.line -ge $sc.lines.Count -or $c.line -ne [int]$c.line)){throw 'Invalid cue anchor'}
    if($null -ne $c.endLine -and ($c.endLine -lt 0 -or $c.endLine -ge $sc.lines.Count -or $c.endLine -lt $c.line)){throw 'Invalid cue end anchor'}
    if($null -ne $c.delay -and ($c.delay -lt 0 -or $c.delay -gt 10)){throw 'Invalid cue delay'}
    if($null -ne $c.duration -and ($c.duration -le 0 -or $c.duration -gt 120)){throw 'Invalid cue duration'}
    if($c.motion -and $c.motion -notin $motionIds){throw 'Unknown motion'}
    if($null -ne $c.layer -and ($c.layer -lt 3 -or $c.layer -gt 19 -or $c.layer -ne [int]$c.layer)){throw 'Layer outside visual cue lanes 3–19'}
    if($c.type -eq 'sound'){if($c.name -notin @('hit','answer','tick','whoosh')){throw 'Unknown SFX'};continue}
    if($null -eq $c.x -or $null -eq $c.y -or $c.x -lt 0 -or $c.x -ge 1920 -or $c.y -lt 105 -or $c.y -ge 915){throw 'Cue origin outside stage safe area'}
    if($c.type -eq 'text'){
      if(!$c.text -or $c.text.Length -gt 90 -or !$styles.ContainsKey($c.style) -or $c.size -lt 20 -or $c.size -gt 230){throw 'Invalid text cue'}
    }else{
      if($c.w -lt 2 -or $c.h -lt 2 -or $c.x+$c.w -gt 1920 -or $c.y+$c.h -gt 915){throw 'Graphic bounds outside stage safe area'}
      if($c.type -in @('shape','grid') -and $c.fill -notmatch '^#[0-9a-fA-F]{6}$'){throw 'Invalid fill'}
      if($c.type -eq 'shape' -and $c.shape -notin @('rect','ellipse','arrow','rays')){throw 'Invalid shape'}
      if($c.type -eq 'grid' -and ($c.columns -lt 1 -or $c.rows -lt 1 -or $c.columns*$c.rows -gt 400 -or $c.filled -lt 0 -or $c.filled -gt $c.columns*$c.rows -or $c.empty -notmatch '^#[0-9a-fA-F]{6}$' -or ($c.last -and $c.last -notmatch '^#[0-9a-fA-F]{6}$'))){throw 'Invalid grid'}
      if($c.type -eq 'asset' -and (!$c.asset -or !$plan.assets.Contains($c.asset))){throw 'Undeclared asset'}
    }
  }
}
if($lines.Count -lt 4 -or $lines.Count -gt 120){throw 'Episode needs 4–120 dialogue lines'}
Copy-Item $planPath (Join-Path $evidence 'stage-plan.json')
$assetDir=Join-Path $evidence 'assets'
New-Item -ItemType Directory -Path $assetDir -Force | Out-Null
# Explicit local asset manifest: no downloads or implicit reuse of media.
$assetMap=@{}
foreach($key in $plan.assets.Keys){
  $a=$plan.assets[$key]
  if($key -notmatch '^[a-zA-Z0-9_-]{1,60}$' -or !$a.rights -or $a.kind -notin @('image','video')){throw 'Asset needs kind and rights'}
  if($a.source -eq 'original-motion-grid'){
    if($a.kind -ne 'video' -or $a.width -ne 1280 -or $a.height -ne 352 -or $a.seconds -ne 6){throw 'Original motion plate format mismatch'}
    $target=Join-Path $assetDir ("media-"+$key+".mp4")
    $ff=Join-Path $env:YMM4_PATH 'user/resource/ffmpeg/ffmpeg.exe'
    & $ff -v error -y -f lavfi -i 'color=c=0x172D48:s=1280x352:r=30:d=0.04' -vf "drawgrid=w=80:h=80:t=2:c=0x294765,zoompan=z='1.0+0.0012*on':x='iw/2-iw/zoom/2':y='ih/2-ih/zoom/2':d=180:s=1280x352:fps=30,format=yuv420p" -frames:v 180 -c:v libopenh264 -an $target
    if($LASTEXITCODE -ne 0 -or !(Test-Path $target)){throw 'Original motion plate creation failed'}
    $assetMap[$key]=@{path=$target;kind='video';width=1280;height=352;seconds=6;rights=$a.rights}
    continue
  }
  if(!$a.path){throw 'File asset path required'}
  $p=(Resolve-Path (Join-Path $PSScriptRoot $a.path)).Path
  $safe=(Resolve-Path (Join-Path $PSScriptRoot 'media')).Path+[IO.Path]::DirectorySeparatorChar
  if(!$p.StartsWith($safe,[StringComparison]::OrdinalIgnoreCase)){throw 'Asset outside media folder'}
  $ext=[IO.Path]::GetExtension($p).ToLowerInvariant()
  if(($a.kind -eq 'image' -and $ext -notin @('.png','.jpg','.jpeg')) -or ($a.kind -eq 'video' -and $ext -notin @('.mp4','.mov'))){throw 'Asset extension mismatch'}
  if($a.width -lt 1 -or $a.height -lt 1){throw 'Asset dimensions required'}
  $target=Join-Path $assetDir ("media-"+$key+$ext);Copy-Item $p $target
  $assetMap[$key]=@{path=$target;kind=$a.kind;width=$a.width;height=$a.height;rights=$a.rights;seconds=$a.seconds}
}
Mark 'prepare Japanese voice synthesis'
$release=Invoke-RestMethod 'https://api.github.com/repos/VOICEVOX/voicevox/releases/tags/0.24.1' -Headers @{'User-Agent'='YMM4-creative-probe'} -TimeoutSec 30
$zipAssets=@($release.assets | Where-Object {$_.name -eq 'voicevox-windows-cpu-0.24.1.zip'})
if($zipAssets.Count -ne 1){throw 'Pinned VOICEVOX CPU ZIP not uniquely listed'}
$voiceZip=Join-Path $root 'voicevox.zip'
Invoke-WebRequest $zipAssets[0].browser_download_url -OutFile $voiceZip -TimeoutSec 240
$voiceDir=Join-Path $root 'voicevox'
& $sevenPath x $voiceZip "-o$voiceDir" -y | Out-Null
$engines=@(Get-ChildItem $voiceDir -Recurse -File -Filter run.exe | Where-Object {$_.DirectoryName -match 'vv-engine'})
if($engines.Count -ne 1){throw 'VOICEVOX engine executable missing'}
$engine=Start-Process -FilePath $engines[0].FullName -ArgumentList '--host','127.0.0.1','--port','50021','--cpu_num_threads','4' -WorkingDirectory $engines[0].DirectoryName -RedirectStandardOutput (Join-Path $evidence 'voice-engine.stdout.log') -RedirectStandardError (Join-Path $evidence 'voice-engine.stderr.log') -PassThru
try{
  $speakerList=$null;$until=(Get-Date).AddSeconds(120)
  do {try{$speakerList=Invoke-RestMethod 'http://127.0.0.1:50021/speakers' -TimeoutSec 3;break}catch{Start-Sleep -Seconds 2}}while((Get-Date) -lt $until -and !$engine.HasExited)
  if(!$speakerList){throw 'VOICEVOX engine did not start'}
  $a=@($speakerList | Where-Object name -eq $plan.hosts.A.speaker);$b=@($speakerList | Where-Object name -eq $plan.hosts.B.speaker)
  if($a.Count -ne 1 -or $b.Count -ne 1){throw 'Expected Japanese speakers unavailable'}
  $speakerList | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $evidence 'voice-speakers.json')
  function ChooseStyle($speaker){
    $styles=@($speaker.styles | Where-Object {$null -ne $_.id -and (!$_.type -or $_.type -eq 'talk')})
    if(!$styles.Count){throw "No talk style for $($speaker.name)"}
    $normal=@($styles | Where-Object {$_.name -match '^(ノーマル|普通|ふつう|通常|normal|Normal)$'})
    $chosen=if($normal.Count){$normal[0]}else{$styles[0]}
    Write-Host "Voice: $($speaker.name) / $($chosen.name) / $($chosen.id)"
    return [int]$chosen.id
  }
  $aid=ChooseStyle $a[0];$bid=ChooseStyle $b[0]
  if($aid -eq $bid){throw 'Speaker IDs unexpectedly identical'}
  $state.speakers=@("VOICEVOX:$($plan.hosts.A.speaker)","VOICEVOX:$($plan.hosts.B.speaker)")
  $ff=Join-Path $env:YMM4_PATH 'user/resource/ffmpeg/ffmpeg.exe'
  $t=0.75
  for($i=0;$i -lt $lines.Count;$i++){
    $l=$lines[$i];$id=if($l.who -eq 'A'){$aid}else{$bid}
    $uri="http://127.0.0.1:50021/audio_query?speaker=$id&text=$([uri]::EscapeDataString($l.speech))"
    $q=Invoke-RestMethod -Method Post -Uri $uri -TimeoutSec 45
    $q.speedScale=if($l.who -eq 'A'){1.12}else{1.08};$q.pitchScale=if($l.who -eq 'A'){-0.025}else{0.025}
    $q.intonationScale=if($l.who -eq 'A'){0.87}else{1.22}
    $q.prePhonemeLength=0.05;$q.postPhonemeLength=0.10;$q.outputSamplingRate=48000;$q.outputStereo=$false
    $wav=Join-Path $assetDir ("line-{0:D2}.wav" -f $i)
    Invoke-WebRequest -Method Post -Uri "http://127.0.0.1:50021/synthesis?speaker=$id" -ContentType 'application/json' -Body ($q | ConvertTo-Json -Depth 40 -Compress) -OutFile $wav -TimeoutSec 60
    # Clean narration on both voices, consistent per-line level; no phone EQ.
    $clean=Join-Path $assetDir ("voice-{0:D2}.wav" -f $i)
    & $ff -v error -y -i $wav -af 'highpass=f=75,loudnorm=I=-19:TP=-3:LRA=7' -ac 1 -ar 48000 -c:a pcm_s16le $clean
    if($LASTEXITCODE -ne 0){throw 'Voice mastering failed'}
    $wav=$clean
    $raw=Join-Path $root 'duration.pcm'
    & $ff -v error -y -i $wav -ac 1 -ar 48000 -f s16le $raw
    $dur=(Get-Item $raw).Length/96000.0
    if($dur -lt .15 -or $dur -gt 20){throw 'Unreasonable synthesized line duration'}
    $l.path=$wav;$l.duration=$dur;$l.frame=[int][math]::Round($t*30);$l.length=[int][math]::Ceiling($dur*30);$l.hold=[int][math]::Ceiling(($dur+$l.gap)*30)
    # Mouth poses are driven by the synthesized speech envelope, not a clock.
    $pcm=[IO.File]::ReadAllBytes($raw)
    $segments=[System.Collections.Generic.List[object]]::new()
    for($k=0;$k -lt $l.hold;$k+=5){
      $num=[math]::Min(5,$l.hold-$k)
      $sum=0.0;$n=0
      for($j=$k*1600;$j -lt ($k+$num)*1600 -and 2*$j+1 -lt $pcm.Length;$j+=8){$v=[int][BitConverter]::ToInt16($pcm,2*$j);$sum+=[double]$v*$v;$n++}
      $talk=$n -gt 0 -and [math]::Sqrt($sum/[math]::Max(1,$n)) -gt 450
      if($segments.Count -gt 0 -and $segments[$segments.Count-1].talk -eq $talk){$segments[$segments.Count-1].length+=$num}else{$segments.Add(@{at=$k;length=$num;talk=$talk})}
    }
    $l.segments=@($segments.ToArray())
    $t=($l.frame+$l.hold)/30.0
  }
}finally{if($engine -and !$engine.HasExited){Stop-Process -Id $engine.Id -Force -ErrorAction SilentlyContinue}}
$durationFrames=[int][math]::Ceiling($t*30)
if($durationFrames -lt 300 -or $durationFrames -gt 9000){throw "Unexpected dialogue runtime: $durationFrames"}
$state.expected_duration_seconds=$durationFrames/30.0;$state.expected_frames=$durationFrames;$state.expected_width=1920;$state.expected_height=1080;$state.expected_fps=30
$lines | ConvertTo-Json -Depth 10 | Set-Content (Join-Path $evidence 'dialogue-plan.json') -Encoding utf8

Add-Type -AssemblyName System.Drawing
function C([string]$hex){[System.Drawing.ColorTranslator]::FromHtml($hex)}
function Rect($g,$c,$x,$y,$w,$h){$b=[System.Drawing.SolidBrush]::new((C $c));try{$g.FillRectangle($b,[float]$x,[float]$y,[float]$w,[float]$h)}finally{$b.Dispose()}}
function Oval($g,$c,$x,$y,$w,$h){$b=[System.Drawing.SolidBrush]::new((C $c));try{$g.FillEllipse($b,[float]$x,[float]$y,[float]$w,[float]$h)}finally{$b.Dispose()}}
function Stroke($g,$c,$width,$x1,$y1,$x2,$y2){$p=[System.Drawing.Pen]::new((C $c),[float]$width);$p.StartCap=[System.Drawing.Drawing2D.LineCap]::Round;$p.EndCap=[System.Drawing.Drawing2D.LineCap]::Round;try{$g.DrawLine($p,[float]$x1,[float]$y1,[float]$x2,[float]$y2)}finally{$p.Dispose()}}
function Poly($g,$c,$coords){$b=[System.Drawing.SolidBrush]::new((C $c));$points=@();for($j=0;$j -lt $coords.Count;$j+=2){$points+=[System.Drawing.PointF]::new([float]$coords[$j],[float]$coords[$j+1])};try{$g.FillPolygon($b,[System.Drawing.PointF[]]$points)}finally{$b.Dispose()}}


Mark 'create stage graphics and pose library'
function SaveGraphic([string]$path,[int]$w,[int]$h,[scriptblock]$draw,[bool]$transparent=$true){
  $bmp=[System.Drawing.Bitmap]::new($w,$h,[System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
  $g=[System.Drawing.Graphics]::FromImage($bmp)
  $g.SmoothingMode=[System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
  try{if($transparent){$g.Clear([System.Drawing.Color]::Transparent)};& $draw $g;$bmp.Save($path,[System.Drawing.Imaging.ImageFormat]::Png)}finally{$g.Dispose();$bmp.Dispose()}
}
function RoundRect($g,$color,[float]$x,[float]$y,[float]$w,[float]$h,[float]$radius){
  if($radius -lt 1){Rect $g $color $x $y $w $h;return}
  $d=[math]::Min(2*$radius,[math]::Min($w,$h))
  $p=[System.Drawing.Drawing2D.GraphicsPath]::new();$b=[System.Drawing.SolidBrush]::new((C $color))
  try{$p.AddArc($x,$y,$d,$d,180,90);$p.AddArc(($x+$w-$d),$y,$d,$d,270,90);$p.AddArc(($x+$w-$d),($y+$h-$d),$d,$d,0,90);$p.AddArc($x,($y+$h-$d),$d,$d,90,90);$p.CloseFigure();$g.FillPath($b,$p)}finally{$p.Dispose();$b.Dispose()}
}
$backgrounds=@{}
foreach($themeName in $themes.Keys){
  $theme=$themes[$themeName];$p=Join-Path $assetDir ("bg-"+$themeName+".png")
  SaveGraphic $p 1920 1080 {
    param($g)
    $g.Clear((C $theme.bg))
    # Editorial framing and subtle line pattern, not an infographic template.
    $line=if($themeName -eq 'paper'){'#E7E4DC'}else{'#1D2C43'}
    for($j=0;$j -lt 15;$j++){Stroke $g $line 2 (1250+$j*65) 108 (1920+$j*65) 778}
    Rect $g '#12253B' 0 0 1920 90
    Rect $g $theme.accent 0 86 1920 4
    Rect $g $theme.accent 60 20 10 48
    Rect $g '#0E192B' 0 920 1920 160
    Rect $g $theme.accent 0 920 1920 5
  } $false
  $backgrounds[$themeName]=$p
}
# Reusable transparent portraits. Facial poses are independently selected by
# speech envelope, editorial emotion and shot scale.
function Portrait([string]$who,[string]$emotion,[bool]$talk,[string]$path){
  SaveGraphic $path 440 440 {
    param($g)
    $isA=$who -eq 'A'
    $hair=if($isA){'#28394D'}else{'#6A3C33'}
    $hairHi=if($isA){'#465C72'}else{'#996147'}
    $shirt=if($isA){'#169C96'}else{'#DF942F'}
    $skin='#F4CFAB';$ink='#182B3A'
    # Thick silhouettes and soft layered cheek/skin detail.
    Oval $g '#223348' 8 8 424 424
    Oval $g $(if($isA){'#C7EDE5'}else{'#FFE9C6'}) 18 18 404 404
    Poly $g $ink @(54,425,70,360,136,306,304,306,370,360,386,425)
    Poly $g $shirt @(65,425,83,369,151,318,289,318,357,369,375,425)
    Rect $g $skin 193 291 54 54
    Poly $g '#FFF4DD' @(152,315,220,357,288,315,264,382,220,363,176,382)
    Oval $g $ink 68 46 304 290
    Oval $g $skin 79 57 282 270
    Oval $g '#E8B08E' 83 178 36 54;Oval $g '#E8B08E' 320 178 36 54
    Oval $g $skin 90 63 260 251
    if($isA){
      Poly $g $hair @(73,146,87,85,119,52,180,32,239,33,304,55,342,94,365,171,319,141,281,100,232,137,178,95,135,140,89,184)
      Poly $g $hairHi @(116,91,172,48,245,47,287,63,231,65,177,80,142,105)
    }else{
      Poly $g $hair @(70,170,77,110,109,60,168,33,220,41,271,29,329,62,357,115,371,193,327,148,305,121,265,141,222,93,179,137,130,121,101,183)
      Poly $g $hairHi @(118,94,175,47,218,54,259,44,301,62,243,72,186,70,147,105)
      # Original small triangular hair ornament.
      Poly $g '#F4B946' @(298,100,341,79,331,129)
    }
    Oval $g '#E9A596' 111 241 43 15;Oval $g '#E9A596' 286 241 43 15
    if($emotion -eq 'excited'){
      Stroke $g $ink 8 128 183 153 161;Stroke $g $ink 8 153 161 177 183
      Stroke $g $ink 8 263 183 287 161;Stroke $g $ink 8 287 161 312 183
      Stroke $g $ink 6 124 143 179 137;Stroke $g $ink 6 261 137 316 143
    }else{
      Oval $g '#FFFDF5' 117 155 70 68;Oval $g '#FFFDF5' 253 155 70 68
      $pupil=if($emotion -eq 'confused'){25}else{37}
      Oval $g $(if($isA){'#297F87'}else{'#A96136'}) (152-$pupil/2) 171 $pupil 42
      Oval $g $(if($isA){'#297F87'}else{'#A96136'}) (288-$pupil/2) 171 $pupil 42
      Oval $g $ink 143 177 18 29;Oval $g $ink 279 177 18 29
      Oval $g '#FFFFFF' 140 173 10 11;Oval $g '#FFFFFF' 276 173 10 11
      if($emotion -eq 'confused'){
        Stroke $g $ink 7 117 144 185 131;Stroke $g $ink 7 251 132 322 152
        Poly $g '#64BFD5' @(350,131,365,163,350,179,339,164)
      }elseif($emotion -eq 'confident'){
        Stroke $g $ink 7 117 137 186 151;Stroke $g $ink 7 252 151 323 137
      }else{Stroke $g $ink 6 118 137 184 137;Stroke $g $ink 6 253 137 322 137}
    }
    if($isA){
      # Thin spectacles, distinctive silhouette.
      Stroke $g $ink 4 107 150 192 150;Stroke $g $ink 4 247 150 332 150
      Stroke $g $ink 4 192 174 247 174
    }
    if($talk){
      Oval $g $ink 185 244 70 47;Oval $g '#DC7D7B' 199 267 42 16
      Rect $g '#FFF5E7' 195 248 50 8
    }elseif($emotion -eq 'excited' -or $emotion -eq 'confident'){
      Stroke $g $ink 6 188 258 220 268;Stroke $g $ink 6 220 268 252 257
    }elseif($emotion -eq 'confused'){Oval $g $ink 209 251 22 19}
    else{Stroke $g $ink 6 193 260 247 260}
  }
}
$poses=@{}
foreach($who in @('A','B')){foreach($emotion in @('neutral','confident','confused','excited')){foreach($talk in @($false,$true)){
  $key="$who-$emotion-$talk";$p=Join-Path $assetDir ("pose-"+$key+".png");Portrait $who $emotion $talk $p;$poses[$key]=$p
}}}
$wipe=Join-Path $assetDir 'stage-wipe.png'
SaveGraphic $wipe 1920 1080 {param($g) Rect $g '#12334A' 0 0 1920 1080;Rect $g '#46D9C8' 0 0 48 1080;Rect $g '#F8BF4C' 48 0 12 1080}
$flash=Join-Path $assetDir 'stage-flash.png'
SaveGraphic $flash 1920 1080 {param($g) $g.Clear((C '#FCF7DF'))}
$graphicCounter=0
function GraphicCue($cue,[string]$path){
  $w=[int]$cue.w;$h=[int]$cue.h
  SaveGraphic $path $w $h {
    param($g)
    if($cue.type -eq 'grid'){
      $cw=$w/[double]$cue.columns;$ch=$h/[double]$cue.rows
      $pad=[math]::Min($cw,$ch)*.09
      for($row=0;$row -lt $cue.rows;$row++){for($col=0;$col -lt $cue.columns;$col++){
        $idx=$row*$cue.columns+$col
        $color=if($idx -lt $cue.filled){$cue.fill}else{$cue.empty}
        if($cue.last -and $idx -eq ($cue.filled-1)){$color=$cue.last}
        RoundRect $g $color ($col*$cw+$pad) ($row*$ch+$pad) ($cw-2*$pad) ($ch-2*$pad) ([math]::Min(16,$pad*1.6))
      }}
    }elseif($cue.shape -eq 'ellipse'){Oval $g $cue.fill 0 0 $w $h}
    elseif($cue.shape -eq 'arrow'){Poly $g $cue.fill @(0,($h*.3),($w*.65),($h*.3),($w*.65),0,$w,($h*.5),($w*.65),$h,($w*.65),($h*.7),0,($h*.7))}
    elseif($cue.shape -eq 'rays'){
      for($j=0;$j -lt 18;$j++){$a=2*[math]::PI*$j/18;Stroke $g $cue.fill 5 ($w/2+$w*.26*[math]::Cos($a)) ($h/2+$h*.26*[math]::Sin($a)) ($w/2+$w*.56*[math]::Cos($a)) ($h/2+$h*.56*[math]::Sin($a))}
    }else{RoundRect $g $cue.fill 0 0 $w $h ([double]$cue.radius)}
  }
}
function MakeSfx([string]$name,[double]$seconds,[double]$frequency,[bool]$ring){
  $path=Join-Path $assetDir ($name+'.wav');$n=[int](48000*$seconds);$w=[IO.BinaryWriter]::new([IO.File]::Create($path))
  try{
    $w.Write([Text.Encoding]::ASCII.GetBytes('RIFF'));$w.Write([int](36+2*$n));$w.Write([Text.Encoding]::ASCII.GetBytes('WAVEfmt '));$w.Write([int]16);$w.Write([int16]1);$w.Write([int16]1);$w.Write([int]48000);$w.Write([int]96000);$w.Write([int16]2);$w.Write([int16]16);$w.Write([Text.Encoding]::ASCII.GetBytes('data'));$w.Write([int](2*$n))
    for($j=0;$j -lt $n;$j++){$p=$j/48000.0;$e=[math]::Min(1,$p/.01)*[math]::Pow([math]::Max(0,1-$p/$seconds),2);if($ring){$e=$e*(.5+.5*[math]::Sin(2*[math]::PI*13*$p))};$v=.23*$e*([math]::Sin(2*[math]::PI*$frequency*$p)+.2*[math]::Sin(2*[math]::PI*1.5*$frequency*$p));$w.Write([int16][math]::Round(32767*$v))}
  }finally{$w.Dispose()}
  return $path
}

$chime=MakeSfx 'chapter-chime' .22 650 $false
$revealSfx=MakeSfx 'answer-chime' .34 1040 $false
$sfx=@{tick=$chime;answer=$revealSfx;hit=(MakeSfx 'impact' .25 96 $false);whoosh=(MakeSfx 'whoosh' .21 320 $false)}
$bed=Join-Path $assetDir 'background-bed.wav'
# Original restrained pluck music, not an externally sourced track.
# Render only the BGM asset, with smoothly ducked amplitude during speech.
Add-Type -TypeDefinition @'
using System;
using System.IO;
public static class BroadcastMusicV1 {
  public static void Write(string path,int frames,int[] starts,int[] ends) {
    const int sr=48000; int n=frames*1600;
    double[] root={130.8128,110.0,87.3071,98.0};
    double[][] notes={new double[]{261.6256,329.6276,391.9954,523.2511},new double[]{220,261.6256,329.6276,440},new double[]{261.6256,349.2282,440,523.2511},new double[]{195.9977,246.9417,293.6648,391.9954}};
    using(var w=new BinaryWriter(File.Create(path))){
      w.Write(System.Text.Encoding.ASCII.GetBytes("RIFF"));w.Write(36+n*2);
      w.Write(System.Text.Encoding.ASCII.GetBytes("WAVEfmt "));w.Write(16);w.Write((short)1);w.Write((short)1);w.Write(sr);w.Write(sr*2);w.Write((short)2);w.Write((short)16);w.Write(System.Text.Encoding.ASCII.GetBytes("data"));w.Write(n*2);
      double duck=0.35,beat=60.0/108.0;int line=0;
      for(int i=0;i<n;i++){
        double t=i/(double)sr;
        while(line<ends.Length && i>ends[line]+4800)line++;
        bool speaking=line<starts.Length && i>=starts[line]-2400 && i<ends[line]+2400;
        duck+=( (speaking?0.19:0.54)-duck)*0.00045;
        int k=(int)(t/beat),bar=(k/4)%4,sub=(int)(t/(beat*0.5));
        double p=t-k*beat, q=t-sub*beat*.5;
        double f=notes[bar][(sub+(sub/4))%4];
        double env=Math.Min(1,q/.012)*Math.Exp(-q*13);
        double bassEnv=Math.Min(1,p/.018)*Math.Exp(-p*7);
        double v=0.09*env*(Math.Sin(2*Math.PI*f*q)+.22*Math.Sin(4*Math.PI*f*q))+0.065*bassEnv*Math.Sin(2*Math.PI*root[bar]*p);
        double fade=Math.Min(1,t/.35)*Math.Min(1,(n-i)/(sr*.65));
        w.Write((short)Math.Round(32767*v*duck*fade));
      }
    }
  }
}
'@
[BroadcastMusicV1]::Write($bed,$durationFrames,[int[]]@($lines|ForEach-Object {$_.frame*1600}),[int[]]@($lines|ForEach-Object {($_.frame+$_.length)*1600}))

Mark 'capture live native item and effect schemas'
$seedImage=$backgrounds.midnight
$null=Api POST 'items/image' @{frame=0;layer=0;length=60;path=$seedImage}
$null=Api POST 'items/text' @{frame=0;layer=1;length=60;text='seed'}
$null=Api POST 'items/audio' @{frame=0;layer=2;length=20;path=$chime}
$catalog=Api GET 'effects/list'
$catalog | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $evidence 'runtime-effects.json')
# Capture the actual serialized types, not handwritten effect schemas.
$required=@('OutlineEffect','ShadowEffect','HalfToneShadowEffect')
foreach($name in $required){
  if(@($catalog.effects|Where-Object fullName -ceq $name).Count -ne 1){throw "Missing/ambiguous effect $name"}
  $full='YukkuriMovieMaker.Project.Effects.'+$name
  $r=Api POST 'items/effect/video' @{frame=0;layer=1;effect=$full}
  if($r.effect -cne $full){throw "Incorrect native effect identity: $($r.effect)"}
}
$hasVideo=@($assetMap.Values|Where-Object kind -eq 'video').Count -gt 0
if($hasVideo){$videoAsset=@($assetMap.Values|Where-Object kind -eq 'video')[0];$null=Api POST 'items/video' @{frame=0;layer=3;length=30;path=$videoAsset.path}}
$base=Join-Path $root 'stage-seed.ymmp'
$null=Api POST 'project/save-as' @{path=$base;overwrite=$false}
$doc=Get-Content $base -Raw | ConvertFrom-Json -AsHashtable -Depth 100;$tl=$doc.Timelines[0]
$imgSeed=@($tl.Items|Where-Object {$_['$type'] -match 'Project.Items.ImageItem,'})[0]
$txtSeed=@($tl.Items|Where-Object {$_['$type'] -match 'Project.Items.TextItem,'})[0]
$audSeed=@($tl.Items|Where-Object {$_['$type'] -match 'Project.Items.AudioItem,'})[0]
$vidSeed=@($tl.Items|Where-Object {$_['$type'] -match 'Project.Items.VideoItem,'})[0]
if(!$imgSeed -or !$txtSeed -or !$audSeed -or ($hasVideo -and !$vidSeed)){throw 'Native seed missing'}
$fxSeeds=@{}
foreach($name in $required){
  $found=@($txtSeed.VideoEffects|Where-Object {$_['$type'] -match ('\.'+[regex]::Escape($name)+',')})
  if($found.Count -ne 1){throw "Missing native effect schema: $name"}
  $fxSeeds[$name]=$found[0]
}
$fxSeeds|ConvertTo-Json -Depth 50|Set-Content (Join-Path $evidence 'native-effect-seeds.json')
function Clone($o){ConvertFrom-Json -InputObject ($o|ConvertTo-Json -Depth 80 -Compress) -AsHashtable -Depth 100}
function Anim($o,[string]$prop,[double]$a,$b=$null){
  if(!$o.Contains($prop) -or !$o[$prop].Contains('Values')){throw "Missing native animated property $prop"}
  $o[$prop].Values=@(@{Value=$a});$o[$prop].AnimationType='なし'
  if($null -ne $b){$o[$prop].Values=@(@{Value=$a},@{Value=[double]$b});$o[$prop].AnimationType='直線移動'}
}
function SetFxNumber($fx,[string[]]$names,[double]$value){
  foreach($k in $names){
    if($fx.Contains($k)){
      if($fx[$k] -is [System.Collections.IDictionary] -and $fx[$k].Contains('Values')){Anim $fx $k $value;return}
      if($fx[$k] -is [ValueType] -and $fx[$k] -isnot [bool]){$fx[$k]=$value;return}
    }
  }
  # Version-specific optional settings are left at their actual native default.
}
function Effects([string]$style){
  foreach($name in $styles[$style].fx){
    $fx=Clone $fxSeeds[$name]
    if($name -eq 'OutlineEffect'){
      if(!$fx.StrokeBrush.Parameter.Contains('Color')){throw 'Native solid stroke brush schema changed'}
      $fx.StrokeBrush.Parameter.Color='#FF142137'
      Anim $fx 'StrokeThickness' $(if($style -eq 'subtitle'){2.2}elseif($style -eq 'impact'){7}else{5})
    }elseif($name -eq 'ShadowEffect'){
      if(!$fx.Brush.Parameter.Contains('Color')){throw 'Native shadow brush schema changed'}
      $fx.Brush.Parameter.Color='#FF081322'
      Anim $fx 'X' 6;Anim $fx 'Y' 7;Anim $fx 'Blur' 4;Anim $fx 'Opacity' 82
    }else{
      $fx.Color='#FFB94331'
      SetFxNumber $fx @('X') 7;SetFxNumber $fx @('Y') 7
      SetFxNumber $fx @('Blur') 3;SetFxNumber $fx @('Distance') 5
      SetFxNumber $fx @('Opacity') 95
    }
    ,$fx
  }
}
$timeline=[System.Collections.Generic.List[object]]::new()
$cueRecords=[System.Collections.Generic.List[object]]::new()
function AddNode($n,[int]$f,[int]$len,[int]$layer){
  if($len -le 0 -or $f -lt 0 -or $f+$len -gt $durationFrames){throw "Node outside timeline ($f,$len,$layer)"}
  $n.Frame=$f;$n.Length=$len;$n.Layer=$layer;$timeline.Add($n)
}
function Img($p,[double]$x,[double]$y,[double]$zoom){
  $n=Clone $imgSeed;$n.FilePath=$p
  Anim $n 'X' ($x-960);Anim $n 'Y' ($y-540);Anim $n 'Zoom' $zoom
  return $n
}
function TextNode([string]$text,[double]$x,[double]$y,[double]$size,[string]$style,[string]$color=''){
  $n=Clone $txtSeed
  $n.Text=$text;$n.Bold=$true;$n.Font='Meiryo';$n.BasePoint='LeftTop'
  $n.FontColor=if($color){$color}else{$styles[$style].color}
  $n.VideoEffects=@(Effects $style)
  Anim $n 'FontSize' $size;Anim $n 'X' ($x-960);Anim $n 'Y' ($y-540);Anim $n 'MaxWidth' 1850
  return $n
}
function AudioNode($p,[int]$f,[int]$len,[int]$layer,[double]$volume){
  $n=Clone $audSeed;$n.FilePath=$p;Anim $n 'Volume' $volume;AddNode $n $f $len $layer
}
function EmitMotion($node,[int]$f,[int]$len,[int]$layer,[string]$motion){
  $n=Clone $node
  if(!$motion -or $motion -eq 'none' -or $len -lt 12){AddNode $n $f $len $layer;return}
  $x=[double]$n.X.Values[0].Value;$y=[double]$n.Y.Values[0].Value;$z=[double]$n.Zoom.Values[0].Value
  switch($motion){
    'pop'{
      $a=Clone $node;Anim $a 'Zoom' ($z*.70) ($z*1.06);AddNode $a $f 5 $layer
      $b=Clone $node;Anim $b 'Zoom' ($z*1.06) $z;AddNode $b ($f+5) 5 $layer
      AddNode $n ($f+10) ($len-10) $layer
    }
    'punch'{
      $a=Clone $node;Anim $a 'Zoom' ($z*1.15) $z;AddNode $a $f 7 $layer;AddNode $n ($f+7) ($len-7) $layer
    }
    'slide'{
      $a=Clone $node;Anim $a 'X' ($x-100) $x;Anim $a 'Opacity' 20 100;AddNode $a $f 9 $layer;AddNode $n ($f+9) ($len-9) $layer
    }
    'rise'{
      $a=Clone $node;Anim $a 'Y' ($y+70) $y;Anim $a 'Opacity' 0 100;AddNode $a $f 9 $layer;AddNode $n ($f+9) ($len-9) $layer
    }
    'fade'{$n.FadeIn=.24;AddNode $n $f $len $layer}
    default{throw "Invalid motion $motion"}
  }
}
function FitText([string]$s,[int]$width,[int]$max){
  $longest=($s -split [char]10|ForEach-Object {$_.Length}|Measure-Object -Maximum).Maximum
  return [math]::Min($max,[math]::Floor($width/[math]::Max(1,$longest)))
}
$tl.VideoInfo.Width=1920;$tl.VideoInfo.Height=1080;$tl.VideoInfo.FPS=30;$tl.Length=$durationFrames;$tl.MaxLayer=46;$tl.CurrentFrame=0
AudioNode $bed 0 $durationFrames 40 78
AddNode (TextNode $plan.title 88 20 (FitText $plan.title 1300 46) 'paper') 0 $durationFrames 35
AddNode (TextNode ($plan.series+' #'+$plan.episode) 1510 30 28 'paper') 0 $durationFrames 36
$first=$lines[0].frame
AddNode (Img $backgrounds[$plan.scenes[0].theme] 960 540 100) 0 $first 0
AddNode (TextNode '今日のテーマ' 95 145 46 'paper') 0 $first 4
AddNode (TextNode $plan.title 95 350 (FitText $plan.title 1730 102) 'hero') 0 $first 5
AudioNode $chime 0 6 41 40
$sceneChecks=@()
for($i=0;$i -lt $plan.scenes.Count;$i++){
  $sc=$plan.scenes[$i];$sl=@($lines|Where-Object scene -eq $i)
  $start=$sl[0].frame;$end=$sl[-1].frame+$sl[-1].hold;$len=$end-$start
  AddNode (Img $backgrounds[$sc.theme] 960 540 100) $start $len 0
  $chapterStyle=if($sc.theme -eq 'paper'){'teal'}else{'paper'}
  AddNode (TextNode ("{0:D2}  {1}" -f ($i+1),$sc.chapter) 65 99 26 $chapterStyle) $start $len 2
  if($i -gt 0){
    if($sc.transition -eq 'wipe'){$n=Img $wipe 960 540 100;Anim $n 'X' -1920 1920;AddNode $n $start 8 38;AudioNode $sfx.whoosh $start 6 42 30}
    elseif($sc.transition -eq 'flash'){$n=Img $flash 960 540 100;Anim $n 'Opacity' 70 0;AddNode $n $start 5 38;AudioNode $sfx.tick $start 6 42 25}
  }
  # Stable Z ordering with a separate native lane for each visual cue.
  # Never rely on same-layer overlapping-item semantics.
  $visualOrder=@(for($k=0;$k -lt $sc.cues.Count;$k++){
    $v=$sc.cues[$k]
    if($v.type -ne 'sound'){@{index=$k;z=if($null -ne $v.layer){[int]$v.layer}elseif($v.type -eq 'text'){9}else{4}}}
  })
  $visualOrder=@($visualOrder|Sort-Object @{Expression={$_.z}},@{Expression={$_.index}})
  $laneMap=@{}
  for($k=0;$k -lt $visualOrder.Count;$k++){$laneMap[[int]$visualOrder[$k].index]=3+$k}
  for($j=0;$j -lt $sc.cues.Count;$j++){
    $c=$sc.cues[$j];$anchor=if($null -ne $c.line){$sl[[int]$c.line].frame}else{$start}
    $f=$anchor+[int][math]::Round(30*[double]$c.delay)
    $last=if($null -ne $c.endLine){$sl[[int]$c.endLine].frame+$sl[[int]$c.endLine].hold}else{$end}
    $nframes=if($null -ne $c.duration){[math]::Min($last-$f,[int][math]::Round(30*[double]$c.duration))}else{$last-$f}
    if($nframes -le 0){throw "Cue has no duration at scene $i cue $j"}
    $layer=if($c.type -eq 'sound'){43}else{[int]$laneMap[$j]}
    if($c.type -eq 'sound'){
      $sfxLen=if($c.name -eq 'answer'){10}elseif($c.name -eq 'hit'){7}else{6}
      AudioNode $sfx[$c.name] $f ([math]::Min($nframes,$sfxLen)) 43 38
    }else{
      if($c.type -eq 'text'){
        $node=TextNode $c.text $c.x $c.y $c.size $c.style
      }elseif($c.type -in @('grid','shape')){
        $graphicCounter++;$p=Join-Path $assetDir ("graphic-{0:D3}.png" -f $graphicCounter)
        GraphicCue $c $p
        $node=Img $p ($c.x+$c.w/2) ($c.y+$c.h/2) 100
      }else{
        $a=$assetMap[$c.asset]
        $zoom=[math]::Min($c.w/[double]$a.width,$c.h/[double]$a.height)*100
        if($a.kind -eq 'image'){$node=Img $a.path ($c.x+$c.w/2) ($c.y+$c.h/2) $zoom}
        else{
          if(!$a.seconds -or $nframes/30 -gt $a.seconds+.001 -or ($c.motion -and $c.motion -ne 'none')){throw 'Video cue exceeds asset length or has split motion'}
          $node=Clone $vidSeed;$node.FilePath=$a.path
          Anim $node 'X' ($c.x+$c.w/2-960);Anim $node 'Y' ($c.y+$c.h/2-540);Anim $node 'Zoom' $zoom
          if($node.Contains('Volume')){Anim $node 'Volume' 0}
        }
      }
      EmitMotion $node $f $nframes $layer $c.motion
      $cueRecords.Add(@{scene=$i;cue=$j;kind=$c.type;frame=$f;length=$nframes;layer=$layer;motion=$c.motion;style=$c.style;effects=@($node.VideoEffects|ForEach-Object {$_['$type']})})
    }
  }
  foreach($l in $sl){
    $f=$l.frame;$hold=$l.hold
    if($sc.hosts -ne 'none'){
      $size=if($sc.hosts -eq 'duet'){.51}else{.43}
      # Hosts use corner picture-in-picture overlays, not permanent boxed rows.
      foreach($who in @('A','B')){
        $active=$l.who -eq $who
        $x=if($who -eq 'A'){142}else{1778};$y=797
        $layer=if($who -eq 'A'){26}else{27}
        $emotion=if($active){$l.emotion}else{'neutral'}
        if($active){
          foreach($seg in $l.segments){
            $p=$poses["$who-$emotion-$($seg.talk)"]
            AddNode (Img $p $x $y ($size*100)) ($f+$seg.at) $seg.length $layer
          }
          AddNode (TextNode $plan.hosts[$who].name ($x-54) 883 27 'hero' $plan.hosts[$who].color) $f $hold 29
        }else{AddNode (Img $poses["$who-neutral-False"] $x $y ($size*90)) $f $hold $layer}
      }
    }
    $captionSize=FitText $l.caption 1650 $(if($l.caption.Contains([char]10)){51}else{62})
    AddNode (TextNode $l.caption 102 933 $captionSize 'subtitle') $f $hold 32
    AddNode (TextNode '●' 49 950 30 'paper' $plan.hosts[$l.who].color) $f $hold 33
    AudioNode $l.path $f $l.length 39 110
  }
  $sceneChecks+=@{scene=$i;start=$start;end=$end;sample=($sl[0].frame+[math]::Min($sl[0].length-1,[math]::Max(14,$sl[0].length*.6)))/30}
}
# Native credit item; credits also bundled as a text file.
$creditFrame=[math]::Max(0,$durationFrames-75)
AddNode (TextNode ($state.speakers -join ' / ') 1160 1050 20 'paper') $creditFrame ($durationFrames-$creditFrame) 37
$tl.Items=@($timeline.ToArray());$doc.FilePath=''
$projectPath=Join-Path $evidence 'stage.ymmp'
$doc | ConvertTo-Json -Depth 100|Set-Content $projectPath -Encoding utf8
$cueRecords|ConvertTo-Json -Depth 20|Set-Content (Join-Path $evidence 'compiled-cues.json')
$styles|ConvertTo-Json -Depth 15|Set-Content (Join-Path $evidence 'style-catalog.json')
Mark 'load and verify stage project'
$null=Api POST 'project/open' @{path=$projectPath;force=$false}
$roundtrip=Join-Path $evidence 'stage-roundtrip.ymmp'
$null=Api POST 'project/save-as' @{path=$roundtrip;overwrite=$false}
$actual=Get-Content $roundtrip -Raw|ConvertFrom-Json -AsHashtable -Depth 100
$at=$actual.Timelines[0]
if($at.VideoInfo.Width -ne 1920 -or $at.VideoInfo.Height -ne 1080 -or $at.VideoInfo.FPS -ne 30 -or $at.Items.Count -ne $timeline.Count){throw 'Stage project roundtrip mismatch'}
foreach($l in $lines){
  $cap=@($at.Items|Where-Object {$_.Layer -eq 32 -and $_.Frame -eq $l.frame -and $_.Length -eq $l.hold -and $_.Text -ceq $l.caption})
  $aud=@($at.Items|Where-Object {$_.Layer -eq 39 -and $_.Frame -eq $l.frame -and $_.Length -eq $l.length -and $_.FilePath -eq $l.path})
  if($cap.Count -ne 1 -or $aud.Count -ne 1){throw 'Dialogue roundtrip mismatch'}
}
# For every styled/moving cue, check the actual serialized native items.
foreach($cue in $cueRecords){
  $items=@($at.Items|Where-Object {$_.Frame -eq $cue.frame -and $_.Layer -eq $cue.layer})
  if(!$items.Count){throw 'Cue lost during roundtrip'}
  if($cue.effects.Count){
    $found=@($items|Where-Object {(@($_.VideoEffects|ForEach-Object {$_['$type']}) -join '|') -ceq ($cue.effects -join '|')})
    if(!$found.Count){throw 'Native effect stack lost during roundtrip'}
    foreach($fx in $found[0].VideoEffects){
      if($fx['$type'] -match '\.OutlineEffect,' -and ($fx.StrokeBrush.Parameter.Color -cne '#FF142137' -or $fx.StrokeThickness.Values[0].Value -lt 2)){throw 'Native stroke brush roundtrip mismatch'}
      if($fx['$type'] -match '\.ShadowEffect,' -and $fx.Brush.Parameter.Color -cne '#FF081322'){throw 'Native shadow brush roundtrip mismatch'}
    }
  }
}
$state.native_item_count=$timeline.Count
$state.stage_cues=$cueRecords.Count;$state.stage_scenes=$plan.scenes.Count
$state.stage_native_effects=@($required)
$state.native_video_items=@($at.Items|Where-Object {$_['$type'] -match 'Project.Items.VideoItem,'}).Count
if($hasVideo -and $state.native_video_items -lt 1){throw 'Requested media video missing after native roundtrip'}
$state.voice_lines=$lines.Count
$state.mouth_segments=(@($lines|ForEach-Object {$_.segments.Count})|Measure-Object -Sum).Sum
($state.speakers -join [Environment]::NewLine)|Set-Content (Join-Path $evidence 'voice-credits.txt') -Encoding utf8
function Test-StageRender {
  Mark 'verify stage pixels and all voice lines'
  $reports=@()
  foreach($s in $sceneChecks){
    $p=Join-Path $evidence ("stage-scene-"+$s.scene+".png")
    & $qaFfmpeg -v error -xerror -ss $s.sample -i $mp4 -map 0:v:0 -frames:v 1 -y $p
    if($LASTEXITCODE -ne 0){throw 'Scene sample extraction failed'}
    $b=[System.Drawing.Bitmap]::new($p)
    try{
      $bright=0;$body=[System.Collections.Generic.HashSet[string]]::new()
      for($y=944;$y -lt 1050;$y+=4){for($x=100;$x -lt 1750;$x+=4){$px=$b.GetPixel($x,$y);if($px.R -gt 210 -and $px.G -gt 210 -and $px.B -gt 210){$bright++}}}
      for($y=140;$y -lt 890;$y+=30){for($x=100;$x -lt 1820;$x+=30){$px=$b.GetPixel($x,$y);$null=$body.Add(("{0}-{1}-{2}" -f ($px.R -shr 4),($px.G -shr 4),($px.B -shr 4)))}}
      if($bright -lt 55 -or $body.Count -lt 5){throw "Missing caption or composition in scene $($s.scene)"}
      $reports+=@{scene=$s.scene;time=$s.sample;caption_pixels=$bright;body_colors=$body.Count}
    }finally{$b.Dispose()}
  }
  $pcm=Join-Path $root 'stage-decoded.pcm'
  & $qaFfmpeg -v error -xerror -i $mp4 -map 0:a:0 -ac 1 -ar 48000 -f s16le -y $pcm
  $bytes=[IO.File]::ReadAllBytes($pcm);$audio=@()
  foreach($l in $lines){
    $sum=0.0;$peak=0;$n=0
    for($j=$l.frame*1600;$j -lt ($l.frame+$l.length)*1600 -and 2*$j+1 -lt $bytes.Length;$j+=8){$v=[int][BitConverter]::ToInt16($bytes,2*$j);$peak=[math]::Max($peak,[math]::Abs($v));$sum+=[double]$v*$v;$n++}
    $rms=[math]::Sqrt($sum/[math]::Max(1,$n))
    if($peak -lt 700 -or $rms -lt 100){throw "Missing voice at frame $($l.frame)"}
    $audio+=@{frame=$l.frame;peak=$peak;rms=$rms}
  }
  $pixelReports=@()
  foreach($test in @($plan.pixelChecks)){
    if(!$test){continue}
    $sl=@($lines|Where-Object scene -eq $test.scene)
    if($test.line -lt 0 -or $test.line -ge $sl.Count -or $test.x -lt 0 -or $test.x -ge 1920 -or $test.y -lt 0 -or $test.y -ge 1080 -or $test.rgb -notmatch '^#[0-9a-fA-F]{6}$'){throw 'Invalid pixel assertion'}
    $line=$sl[[int]$test.line]
    $f=$line.frame+[int][math]::Min($line.hold-1, [math]::Max(12,$line.length*.55))
    $p=Join-Path $evidence ("pixel-check-"+$pixelReports.Count+".png")
    & $qaFfmpeg -v error -xerror -ss ($f/30.0) -i $mp4 -map 0:v:0 -frames:v 1 -y $p
    $b=[System.Drawing.Bitmap]::new($p)
    try{
      $px=$b.GetPixel($test.x,$test.y);$wanted=C $test.rgb
      $diff=[math]::Abs($px.R-$wanted.R)+[math]::Abs($px.G-$wanted.G)+[math]::Abs($px.B-$wanted.B)
      if($diff -gt 45){throw "Rendered editorial state mismatch: $($test.name) ($diff)"}
      $pixelReports+=@{name=$test.name;frame=$f;actual=@($px.R,$px.G,$px.B);expected=$test.rgb;difference=$diff}
    }finally{$b.Dispose()}
  }
  $state.qa.stage=@{scenes=$reports;voices=$audio;native_effects=$required;cue_count=$cueRecords.Count;native_items=$timeline.Count;pixel_checks=$pixelReports;video_items=$state.native_video_items}
  # Export a separate audio-mastered deliverable, retaining YMM4's encoded video.
  Mark 'master broadcast loudness without video re-encoding'
  $master=Join-Path $evidence 'stage-master.mp4'
  & $qaFfmpeg -v error -xerror -y -i $mp4 -map 0:v:0 -map 0:a:0 -c:v copy -af 'loudnorm=I=-16:TP=-1.5:LRA=11' -ar 48000 -c:a aac -b:a 192k -movflags +faststart $master
  if($LASTEXITCODE -ne 0){throw 'Final mastering failed'}
  & $qaFfmpeg -v error -xerror -i $master -map 0:v:0 -map 0:a:0 -f null NUL
  if($LASTEXITCODE -ne 0){throw 'Master decode failed'}
  $state.master_sha256=(Get-FileHash $master).Hash
}
