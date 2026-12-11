# Original telephone misunderstanding short. Native YMM4 composition.
$state.profile='skit'
$assetDir=Join-Path $evidence 'assets'
New-Item -ItemType Directory -Path $assetDir -Force | Out-Null
$rows=@(
 @('A','清水建設です。明日の件で、お電話しました。','清水建設です。|明日の件で、お電話しました。','清水建設',0.22,0),
 @('B','ひ、秘密警察……？','秘密警察……？','秘密警察',0.48,1),
 @('A','港湾の担当にも、話を通してありますので。','港湾の担当にも、|話を通してありますので。','港湾',0.18,0),
 @('B','公安も動いてるんですか？','公安も動いてるんですか？','公安',0.25,1),
 @('A','はい、錦糸町の方にも連絡済みです。','はい、錦糸町の方にも|連絡済みです。','錦糸町',0.18,0),
 @('B','警視庁まで！？','警視庁まで！？','警視庁',0.40,2),
 @('A','あかつき印刷さんも、もう来てますよ。','あかつき印刷さんも、|もう来てますよ。','あかつき印刷',0.18,0),
 @('B','明石警察……全国規模じゃないですか。','明石警察……|全国規模じゃないですか。','明石警察',0.32,2),
 @('A','それで、東京ゲームショー。明日からなんですが。','それで、東京ゲームショー。|明日からなんですが。','東京ゲームショー',0.20,0),
 @('B','東京刑務所！？ え、僕も入るんですか？','東京刑務所！？|え、僕も入るんですか？','東京刑務所',0.65,3),
 @('A','ええ。小学生以下は無料ですよ。','ええ。|小学生以下は無料ですよ。','',1.12,0),
 @('B','小学生から入れるんですか！？','小学生から入れるんですか！？','小学生から',0.65,3),
 @('A','ご家族でどうぞ。','ご家族でどうぞ。','',0.24,0),
 @('B','一家で！？','一家で！？','',1.0,3)
)
$lines=@(foreach($r in $rows){@{who=$r[0];speech=$r[1];caption=$r[2].Replace('|',[string][char]10);keyword=$r[3];gap=$r[4];face=$r[5]}})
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
  $a=@($speakerList | Where-Object name -eq '玄野武宏');$b=@($speakerList | Where-Object name -eq '白上虎太郎')
  if($a.Count -ne 1 -or $b.Count -ne 1){throw 'Expected Japanese speakers unavailable'}
  $speakerList | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $evidence 'voice-speakers.json')
  function ChooseStyle($speaker){
    $styles=@($speaker.styles | Where-Object {$null -ne $_.id -and (!$_.type -or $_.type -eq 'talk')})
    if(!$styles.Count){throw "No talk style for $($speaker.name)"}
    $normal=@($styles | Where-Object {$_.name -match '^(ノーマル|普通|通常|normal|Normal)$'})
    $chosen=if($normal.Count){$normal[0]}else{$styles[0]}
    Write-Host "Voice: $($speaker.name) / $($chosen.name) / $($chosen.id)"
    return [int]$chosen.id
  }
  $aid=ChooseStyle $a[0];$bid=ChooseStyle $b[0]
  if($aid -eq $bid){throw 'Speaker IDs unexpectedly identical'}
  $state.speakers=@('VOICEVOX:玄野武宏','VOICEVOX:白上虎太郎')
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
    if($l.who -eq 'A'){
      $filtered=Join-Path $assetDir ("phone-{0:D2}.wav" -f $i)
      & $ff -v error -y -i $wav -af 'highpass=f=240,lowpass=f=3500,volume=1.15' -ac 1 -ar 48000 -c:a pcm_s16le $filtered
      $wav=$filtered
    }
    $raw=Join-Path $root 'duration.pcm'
    & $ff -v error -y -i $wav -ac 1 -ar 48000 -f s16le $raw
    $dur=(Get-Item $raw).Length/96000.0
    if($dur -lt .15 -or $dur -gt 10){throw 'Unreasonable synthesized line duration'}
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
if($durationFrames -lt 720 -or $durationFrames -gt 1800){throw "Unexpected dialogue runtime: $durationFrames"}
$state.expected_duration_seconds=$durationFrames/30.0;$state.expected_frames=$durationFrames;$state.expected_width=1080;$state.expected_height=1920;$state.expected_fps=30
$lines | ConvertTo-Json -Depth 10 | Set-Content (Join-Path $evidence 'dialogue-plan.json') -Encoding utf8

Mark 'draw original comic panels'
Add-Type -AssemblyName System.Drawing
function C([string]$hex){[System.Drawing.ColorTranslator]::FromHtml($hex)}
function Rect($g,$c,$x,$y,$w,$h){$b=[System.Drawing.SolidBrush]::new((C $c));try{$g.FillRectangle($b,[float]$x,[float]$y,[float]$w,[float]$h)}finally{$b.Dispose()}}
function Oval($g,$c,$x,$y,$w,$h){$b=[System.Drawing.SolidBrush]::new((C $c));try{$g.FillEllipse($b,[float]$x,[float]$y,[float]$w,[float]$h)}finally{$b.Dispose()}}
function Stroke($g,$c,$width,$x1,$y1,$x2,$y2){$p=[System.Drawing.Pen]::new((C $c),[float]$width);$p.StartCap=[System.Drawing.Drawing2D.LineCap]::Round;$p.EndCap=[System.Drawing.Drawing2D.LineCap]::Round;try{$g.DrawLine($p,[float]$x1,[float]$y1,[float]$x2,[float]$y2)}finally{$p.Dispose()}}
function Poly($g,$c,$coords){$b=[System.Drawing.SolidBrush]::new((C $c));$points=@();for($j=0;$j -lt $coords.Count;$j+=2){$points+=[System.Drawing.PointF]::new([float]$coords[$j],[float]$coords[$j+1])};try{$g.FillPolygon($b,[System.Drawing.PointF[]]$points)}finally{$b.Dispose()}}
function DrawMan($g,$who,[int]$face,[bool]$talk){
  $ink='#18252F';$skin=if($who -eq 'A'){'#E8C5A0'}else{'#F1CEAE'};$shirt=if($who -eq 'A'){'#447F88'}else{'#D79A46'};$hair=if($who -eq 'A'){'#263A45'}else{'#49342D'}
  Poly $g $ink @(115,535,170,391,257,351,360,348,470,393,530,535)
  Poly $g $shirt @(135,535,189,405,260,373,360,368,449,408,510,535)
  Rect $g $skin 260 314 87 83
  Poly $g '#F5E8D8' @(240,371,304,419,370,369,348,460,305,436,262,460)
  if($who -eq 'A'){Poly $g '#223742' @(291,414,319,414,333,491,304,516,279,491)}
  Oval $g $ink 151 62 310 306;Oval $g $skin 168 79 277 275
  if($who -eq 'A'){Poly $g $hair @(153,160,164,103,194,59,281,34,371,44,430,92,451,175,411,134,350,117,269,142,212,116,178,191)}
  else{Poly $g $hair @(157,157,177,74,219,46,247,66,286,28,326,60,379,43,427,99,450,190,411,143,382,111,344,137,296,107,252,145,203,130,176,197)}
  if($face -ge 2){
    Oval $g '#FFF9EC' 203 169 63 64;Oval $g '#FFF9EC' 339 169 63 64;Oval $g $ink 229 186 19 25;Oval $g $ink 361 186 19 25
    Stroke $g $ink 8 203 150 263 137;Stroke $g $ink 8 343 137 405 150
  }else{
    Stroke $g $ink 11 210 193 257 193;Stroke $g $ink 11 350 193 397 193
    if($face -eq 1){Stroke $g $ink 7 207 151 259 164;Stroke $g $ink 7 350 164 402 151}
    else{Stroke $g $ink 7 207 157 259 157;Stroke $g $ink 7 350 157 402 157}
  }
  Stroke $g '#B17E61' 6 305 200 292 243
  if($face -ge 3 -and $talk){Oval $g $ink 268 259 78 78;Oval $g '#B94A45' 286 292 42 27}
  elseif($face -ge 3){Oval $g $ink 287 269 35 28}
  elseif($talk){Oval $g $ink 273 266 63 38;Oval $g '#D56D61' 288 284 32 12}
  else{Stroke $g $ink 7 273 280 333 280}
  $side=if($who -eq 'A'){427}else{136}
  Stroke $g '#18252F' 35 $side 160 $side 303
  Oval $g '#18252F' ($side-31) 136 63 71;Oval $g '#18252F' ($side-31) 278 63 64;Oval $g $skin ($side-17) 317 65 75
  if($face -ge 1 -and $who -eq 'B'){Poly $g '#83D8DF' @(435,105,454,150,439,168,420,150)}
}
function MakePanel([string]$who,[int]$face,[bool]$talk,[string]$shot,[string]$path){
  $bmp=[System.Drawing.Bitmap]::new(1080,1920);$g=[System.Drawing.Graphics]::FromImage($bmp);$g.SmoothingMode=[System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
  try{
    $g.Clear((C '#111C28'));Rect $g '#1F3443' 48 150 984 100
    $isA=$who -eq 'A';$top=if($isA){'#BDE0D9'}else{'#719D9C'};$bot=if($isA){'#9C7862'}elseif($face -ge 3){'#F0A08E'}else{'#F1D2A6'}
    $accent=if($isA){'#53D7CF'}else{'#FFC25E'}
    if($shot -eq 'split'){
      Rect $g '#314858' 48 269 984 1080;Rect $g $top 57 278 966 505;Rect $g $bot 57 802 966 538
      for($j=0;$j -lt 7;$j++){Rect $g '#91BAB6' (90+$j*131) 291 2 455}
      Rect $g '#496D72' 57 742 966 41
      for($j=0;$j -lt 5;$j++){Rect $g '#B79B82' (110+$j*165) 815 2 485}
      Rect $g '#6A5348' 57 1301 966 39
      $saved=$g.Save();$g.TranslateTransform(250,283);$g.ScaleTransform(.87,.87);DrawMan $g 'A' 0 ($isA -and $talk);$g.Restore($saved)
      $saved=$g.Save();$g.TranslateTransform(250,812);$g.ScaleTransform(.89,.89);DrawMan $g 'B' $face (!$isA -and $talk);$g.Restore($saved)
      $y=if($isA){278}else{802};Rect $g $accent 57 $y 10 505
    }else{
      # Intentional hard cut to an oversized portrait at the escalation.
      # The caller's closeup stays composed; the receiver's becomes angular.
      $bg=if($isA){'#BDE0D9'}elseif($face -ge 3){'#D98C80'}else{'#F1D2A6'}
      Rect $g '#314858' 48 269 984 1080;Rect $g $bg 57 278 966 1062
      if($isA){
        for($j=0;$j -lt 7;$j++){Rect $g '#91BAB6' (90+$j*131) 300 3 980}
        Rect $g '#496D72' 57 1280 966 60
      }else{
        $ray=if($face -ge 3){'#A85C58'}else{'#C5A37A'}
        for($j=0;$j -lt 12;$j++){
          $ang=2*[math]::PI*$j/12
          $x1=540+320*[math]::Cos($ang);$y1=810+320*[math]::Sin($ang)
          $x2=540+710*[math]::Cos($ang);$y2=810+710*[math]::Sin($ang)
          # Clip lines to the large panel to preserve the header and captions.
          $clip=$g.Save();$g.SetClip([System.Drawing.Rectangle]::new(57,278,966,1062))
          Stroke $g $ray 7 $x1 $y1 $x2 $y2;$g.Restore($clip)
        }
      }
      $saved=$g.Save();$g.TranslateTransform(50,385);$g.ScaleTransform(1.60,1.60);DrawMan $g $who $face $talk;$g.Restore($saved)
      Rect $g $accent 57 278 10 1062
      # A strong quiet strip gives native impact typography its own space.
      Rect $g '#243746' 85 1204 910 105
    }
    Rect $g '#0B1520' 48 1380 984 245;Rect $g $accent 48 1380 984 6;Rect $g '#243746' 48 1650 984 3
    for($y=1710;$y -lt 1890;$y+=23){for($x=65;$x -lt 1020;$x+=23){Oval $g '#223440' $x $y 3 3}}
    $bmp.Save($path,[System.Drawing.Imaging.ImageFormat]::Png)
  }finally{$g.Dispose();$bmp.Dispose()}
}
$panelMap=@{};$previousFace=0
for($i=0;$i -lt $lines.Count;$i++){
  $l=$lines[$i]
  if($l.who -eq 'B'){$previousFace=$l.face}else{$l.face=$previousFace}
  $l.shot=if($i -in @(5,9,10,11,12,13)){'close'}else{'split'}
  # The calm caller stays expressionless even after the receiver panics.
  if($l.shot -eq 'close' -and $l.who -eq 'A'){$l.face=0}
  foreach($talk in @($true,$false)){
    $key="$($l.who)-$($l.face)-$($l.shot)-$talk"
    if(!$panelMap.ContainsKey($key)){
      $p=Join-Path $assetDir ("panel-"+$key+".png")
      MakePanel $l.who $l.face $talk $l.shot $p;$panelMap[$key]=$p
    }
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
$ring=MakeSfx 'ring' .68 720 $true;$sting=MakeSfx 'sting' .36 115 $false;$click=MakeSfx 'click' .11 1100 $false

Mark 'capture native YMM4 item schemas'
$seedImage=$panelMap['A-0-split-False']
$null=Api POST 'items/image' @{frame=0;layer=0;length=60;path=$seedImage}
$null=Api POST 'items/text' @{frame=0;layer=1;length=60;text='seed'}
$null=Api POST 'items/audio' @{frame=0;layer=2;length=20;path=$ring}
$null=Api POST 'items/effect/video' @{frame=0;layer=1;effect='YukkuriMovieMaker.Project.Effects.HalfToneShadowEffect'}
$base=Join-Path $root 'skit-seed.ymmp';$null=Api POST 'project/save-as' @{path=$base;overwrite=$false}
$doc=Get-Content $base -Raw | ConvertFrom-Json -AsHashtable -Depth 100;$tl=$doc.Timelines[0]
$imgSeed=@($tl.Items | Where-Object {$_['$type'] -match 'Project.Items.ImageItem,'})[0]
$txtSeed=@($tl.Items | Where-Object {$_['$type'] -match 'Project.Items.TextItem,'})[0]
$audSeed=@($tl.Items | Where-Object {$_['$type'] -match 'Project.Items.AudioItem,'})[0]
if(!$imgSeed -or !$txtSeed -or !$audSeed){throw 'Native seed templates missing'}
$fxSeed=@($txtSeed.VideoEffects | Where-Object {$_['$type'] -match 'HalfToneShadowEffect'})[0]
if(!$fxSeed){throw 'Native effect seed missing'}
function Clone($o){ConvertFrom-Json -InputObject ($o|ConvertTo-Json -Depth 80 -Compress) -AsHashtable -Depth 100}
function Anim($o,[string]$prop,[double]$a,$b=$null){$o[$prop].Values=@(@{Value=$a});$o[$prop].AnimationType='なし';if($null -ne $b){$o[$prop].Values=@(@{Value=$a},@{Value=[double]$b});$o[$prop].AnimationType='直線移動'}}
$timeline=[System.Collections.Generic.List[object]]::new()
function AddImage([string]$path,[int]$frame,[int]$length,[int]$layer,[double]$zoom=100,$endZoom=$null){$n=Clone $imgSeed;$n.Frame=$frame;$n.Length=$length;$n.Layer=$layer;$n.FilePath=$path;Anim $n 'Zoom' $zoom $endZoom;$timeline.Add($n)}
function AddCaption([string]$text,[int]$frame,[int]$length,[int]$layer,[double]$x,[double]$y,[double]$size,[string]$color,[bool]$effect=$false,[double]$fade=0){
  $n=Clone $txtSeed;$n.Text=$text;$n.Frame=$frame;$n.Length=$length;$n.Layer=$layer;$n.Bold=$true;$n.Font='Meiryo';$n.BasePoint='LeftTop';$n.FontColor=$color;$n.VideoEffects=@()
  Anim $n 'FontSize' $size;Anim $n 'X' $x;Anim $n 'Y' $y;Anim $n 'MaxWidth' 990;$n.FadeIn=$fade
  if($effect){$fx=Clone $fxSeed;Anim $fx 'X' 7;Anim $fx 'Y' 7;Anim $fx 'Distance' 5;$fx.Color='#FF69413D';$n.VideoEffects=@($fx)}
  $timeline.Add($n)
}
function AddAudio([string]$path,[int]$frame,[int]$length,[int]$layer,[double]$vol){$n=Clone $audSeed;$n.FilePath=$path;$n.Frame=$frame;$n.Length=$length;$n.Layer=$layer;Anim $n 'Volume' $vol;$timeline.Add($n)}
$tl.VideoInfo.Width=1080;$tl.VideoInfo.Height=1920;$tl.VideoInfo.FPS=30;$tl.Length=$durationFrames;$tl.MaxLayer=12;$tl.CurrentFrame=0
AddImage $seedImage 0 $lines[0].frame 0
AddAudio $ring 0 21 10 70
AddCaption '一本の電話' 0 $durationFrames 4 -454 -790 52 '#FFE8F1F2'
AddCaption 'すれ違いコント / FICTION' 0 $durationFrames 5 -454 710 29 '#FF7896A4'
AddCaption '着信中…' 0 $lines[0].frame 6 -440 450 68 '#FFBDEFEA'
$index=0
foreach($l in $lines){
  $f=[int]$l.frame;$hold=[int]$l.hold
  foreach($seg in $l.segments){
    $panel=$panelMap["$($l.who)-$($l.face)-$($l.shot)-$($seg.talk)"]
    if(!$panel){throw 'Missing shot/pose asset'}
    AddImage $panel ($f+$seg.at) $seg.length 0
  }
  if($l.shot -eq 'split'){
    AddCaption '発信側' $f $hold 1 -437 -656 35 '#FF284D52'
    AddCaption '受信側' $f $hold 2 -437 -130 35 '#FF553D2C'
  }else{
    $speakerLabel=if($l.who -eq 'A'){'発信側'}else{'受信側'}
    $labelColor=if($l.who -eq 'A'){'#FF284D52'}else{'#FF553D2C'}
    AddCaption $speakerLabel $f $hold 1 -437 -656 38 $labelColor
  }
  $capColor=if($l.who -eq 'A'){'#FFEBF8F6'}else{'#FFFFE1A6'}
  $maxLine=($l.caption -split [char]10 | ForEach-Object {$_.Length} | Measure-Object -Maximum).Maximum
  $size=[math]::Min(64,[math]::Floor(875/[math]::Max(1,$maxLine)))
  if($size -lt 42){$size=42}
  AddCaption $l.caption $f $hold 6 -438 443 $size $capColor ($l.who -eq 'B' -and $l.face -ge 3)
  AddAudio $l.path $f $l.length 9 100
  if($l.shot -eq 'close'){
    $impact=if($l.who -eq 'B' -and $l.keyword){$l.keyword}elseif($index -eq 10){'入場料の話'}elseif($index -eq 12){'イベントの話'}else{''}
    if($impact){
      $kSize=[math]::Min(75,[math]::Floor(790/$impact.Length))
      AddCaption $impact ($f+5) ([math]::Max(1,$hold-5)) 7 -415 260 $kSize '#FFFFD48E' ($l.who -eq 'B') 0.05
      # Native YMM4 zoom curve gives the mistaken word a short visual arrival.
      Anim $timeline[$timeline.Count-1] 'Zoom' 96 100
    }
  }
  if($index -in @(5,9)){AddAudio $sting $f 11 10 42}
  if($index -eq 13){AddAudio $click ($f+$l.length+8) 4 10 55}
  $index++
}
$creditFrame=$lines[-1].frame+$lines[-1].length;$creditLength=$durationFrames-$creditFrame
AddCaption 'VOICEVOX: 玄野武宏 / 白上虎太郎' $creditFrame $creditLength 8 -438 620 25 '#FFB5CBD0'
$tl.Items=@($timeline.ToArray());$doc.FilePath=''
$projectPath=Join-Path $evidence 'one-phone-call.ymmp';$doc | ConvertTo-Json -Depth 100 | Set-Content $projectPath -Encoding utf8
Mark 'load and verify native skit project'
$null=Api POST 'project/open' @{path=$projectPath;force=$false}
$roundtrip=Join-Path $evidence 'one-phone-call-roundtrip.ymmp';$null=Api POST 'project/save-as' @{path=$roundtrip;overwrite=$false}
$actual=Get-Content $roundtrip -Raw | ConvertFrom-Json -AsHashtable -Depth 100;$at=$actual.Timelines[0]
if($at.VideoInfo.Width -ne 1080 -or $at.VideoInfo.Height -ne 1920 -or $at.VideoInfo.FPS -ne 30 -or $at.Items.Count -ne $timeline.Count){throw 'Native skit roundtrip dimensions or item count mismatch'}
foreach($l in $lines){
  $cap=@($at.Items | Where-Object {$_.Layer -eq 6 -and $_.Frame -eq $l.frame -and $_.Length -eq $l.hold -and $_.Text -ceq $l.caption})
  $aud=@($at.Items | Where-Object {$_.Layer -eq 9 -and $_.Frame -eq $l.frame -and $_.Length -eq $l.length -and $_.FilePath -eq $l.path})
  if($cap.Count -ne 1 -or $aud.Count -ne 1){throw 'Native dialogue roundtrip mismatch'}
}
$state.native_item_count=$timeline.Count
@'
一本の電話｜すれ違いコント
聞き間違いデータを着想源としたフィクションです。実在の団体・人物・事件とは関係ありません。
音声：VOICEVOX:玄野武宏、VOICEVOX:白上虎太郎
着想元： https://github.com/kishiyamat/mishearing-corpus
イラスト・効果音：オリジナル制作
'@ | Set-Content (Join-Path $evidence 'upload-description.txt') -Encoding utf8

function Test-SkitRender {
  Mark 'verify skit voice, visual cuts and native captions'
  $pcm=Join-Path $root 'skit-decoded.pcm'
  & $qaFfmpeg -v error -xerror -i $mp4 -map 0:a:0 -ac 1 -ar 48000 -f s16le -y $pcm
  $bytes=[IO.File]::ReadAllBytes($pcm);$checks=@()
  for($i=0;$i -lt $lines.Count;$i++){
    $l=$lines[$i];$time=($l.frame+$l.length*.45)/30;$file=Join-Path $evidence ("shot-{0:D2}.png" -f $i)
    & $qaFfmpeg -v error -xerror -ss $time -i $mp4 -map 0:v:0 -frames:v 1 -y $file
    $bmp=[System.Drawing.Bitmap]::new($file)
    try{$bright=0;for($y=1400;$y -lt 1620;$y+=5){for($x=80;$x -lt 1000;$x+=5){$p=$bmp.GetPixel($x,$y);if($p.R -gt 170 -and $p.G -gt 140 -and $p.B -gt 80){$bright++}}};if($bright -lt 35){throw "Missing rendered subtitle line $i"}}finally{$bmp.Dispose()}
    $start=[int]($l.frame/30*48000);$end=[int](($l.frame+$l.length)/30*48000);$peak=0;$sum=0.0;$n=0
    for($j=$start;$j -lt $end -and 2*$j+1 -lt $bytes.Length;$j+=4){$v=[int][BitConverter]::ToInt16($bytes,2*$j);$peak=[math]::Max($peak,[math]::Abs($v));$sum+=[double]$v*$v;$n++}
    if($n -lt 100 -or $peak -lt 700 -or [math]::Sqrt($sum/$n) -lt 80){throw "Missing voice audio line $i"}
    $checks+=@{line=$i;time=$time;caption_pixels=$bright;peak=$peak;rms=[math]::Sqrt($sum/$n)}
  }
  $state.qa.skit=@{lines=$checks;native_items=$state.native_item_count;voices=$state.speakers;closeups=@($lines|Where-Object shot -eq 'close').Count;mouth_segments=(@($lines|ForEach-Object {$_.segments.Count})|Measure-Object -Sum).Sum}
}
