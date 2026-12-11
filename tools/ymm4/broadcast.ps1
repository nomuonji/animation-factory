# Broadcast compiler: external JSON -> native YMM4 items.
# The fixed acceptance episode is data, not part of the compiler.
$state.profile='broadcast'
$planPath=if($env:YMM4_PLAN_PATH){Join-Path $PWD $env:YMM4_PLAN_PATH}else{Join-Path $PSScriptRoot 'plans/percent-vs-point.json'}
$planRoot=(Resolve-Path (Join-Path $PSScriptRoot 'plans')).Path+[IO.Path]::DirectorySeparatorChar
$planPath=(Resolve-Path $planPath).Path
if(!$planPath.StartsWith($planRoot,[StringComparison]::OrdinalIgnoreCase) -or [IO.Path]::GetExtension($planPath) -ne '.json'){throw 'Plan must be a JSON file under tools/ymm4/plans'}
$plan=Get-Content $planPath -Raw | ConvertFrom-Json -AsHashtable -Depth 40
if($plan.version -ne 1 -or $plan.width -ne 1920 -or $plan.height -ne 1080 -or $plan.fps -ne 30 -or $plan.scenes.Count -lt 2 -or $plan.scenes.Count -gt 12){throw 'Unsupported broadcast plan version, format or scene count'}
if(!$plan.title -or !$plan.series -or !$plan.episode -or !$plan.hosts.A -or !$plan.hosts.B){throw 'Required program metadata missing'}
foreach($h in @($plan.hosts.A,$plan.hosts.B)){
  if(!$h.name -or !$h.speaker -or $h.color -notmatch '^#FF[0-9a-fA-F]{6}$'){throw 'Invalid host declaration'}
}
$lines=@()
for($i=0;$i -lt $plan.scenes.Count;$i++){
  $sc=$plan.scenes[$i]
  if($i -eq 0 -and $sc.layout -ne 'opening'){throw 'The first scene must use opening layout'}
  if($sc.layout -notin @('opening','quiz','compare','chart','takeaway') -or !$sc.headline -or !$sc.chapter -or $sc.headline.Length -gt 32 -or $sc.chapter.Length -gt 15 -or !$sc.lines.Count){throw "Invalid scene $i"}
  if($sc.layout -in @('opening','takeaway') -and (!$sc.subhead -or $sc.subhead.Length -gt 38)){throw "Missing/long subhead $i"}
  if($sc.layout -eq 'quiz' -and ($sc.options.Count -ne 2 -or $sc.answer -notin @(0,1) -or @($sc.lines|Where-Object reveal).Count -ne 1 -or $sc.lines[0].reveal)){throw "Invalid quiz $i"}
  if($sc.layout -eq 'compare' -and ($sc.cards.Count -ne 2 -or @($sc.cards|Where-Object {!$_.label -or !$_.value -or !$_.detail}).Count)){throw "Invalid comparison $i"}
  if($sc.layout -eq 'chart'){
    if($sc.bars.Count -ne 2 -or $sc.bars[0].max -ne $sc.bars[1].max){throw 'Chart needs common positive scale'}
    foreach($bar in $sc.bars){if(!$bar.label -or $bar.max -le 0 -or $bar.value -lt 0 -or $bar.value -gt $bar.max){throw 'Chart value outside axis'}}
  }
  foreach($l in $sc.lines){
    if($l.who -notin @('A','B') -or !$l.text -or !$l.caption -or $l.text.Length -gt 120 -or $l.caption.Length -gt 56 -or ($l.caption -split '\|').Count -gt 2 -or ($l.emphasis -and $l.emphasis.Length -gt 20)){throw "Invalid dialogue in scene $i"}
    $gap=if($null -ne $l.gap){[double]$l.gap}else{0.22}
    if($gap -lt 0.08 -or $gap -gt 2){throw 'Invalid dialogue gap'}
    $lines+=@{who=$l.who;speech=$l.text;caption=$l.caption.Replace('|',[string][char]10);gap=$gap;scene=$i;reveal=[bool]$l.reveal;emphasis=$l.emphasis}
  }
}
if($lines.Count -lt 4 -or $lines.Count -gt 48 -or @($lines|Where-Object who -eq 'A').Count -eq 0 -or @($lines|Where-Object who -eq 'B').Count -eq 0){throw 'Require a two-host episode with 4–48 lines'}
Copy-Item $planPath (Join-Path $evidence 'broadcast-plan.json')
$assetDir=Join-Path $evidence 'assets'
New-Item -ItemType Directory -Path $assetDir -Force | Out-Null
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
    $normal=@($styles | Where-Object {$_.name -match '^(ノーマル|普通|通常|normal|Normal)$'})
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
if($durationFrames -lt 300 -or $durationFrames -gt 3600){throw "Unexpected dialogue runtime: $durationFrames"}
$state.expected_duration_seconds=$durationFrames/30.0;$state.expected_frames=$durationFrames;$state.expected_width=1920;$state.expected_height=1080;$state.expected_fps=30
$lines | ConvertTo-Json -Depth 10 | Set-Content (Join-Path $evidence 'dialogue-plan.json') -Encoding utf8

Add-Type -AssemblyName System.Drawing
function C([string]$hex){[System.Drawing.ColorTranslator]::FromHtml($hex)}
function Rect($g,$c,$x,$y,$w,$h){$b=[System.Drawing.SolidBrush]::new((C $c));try{$g.FillRectangle($b,[float]$x,[float]$y,[float]$w,[float]$h)}finally{$b.Dispose()}}
function Oval($g,$c,$x,$y,$w,$h){$b=[System.Drawing.SolidBrush]::new((C $c));try{$g.FillEllipse($b,[float]$x,[float]$y,[float]$w,[float]$h)}finally{$b.Dispose()}}
function Stroke($g,$c,$width,$x1,$y1,$x2,$y2){$p=[System.Drawing.Pen]::new((C $c),[float]$width);$p.StartCap=[System.Drawing.Drawing2D.LineCap]::Round;$p.EndCap=[System.Drawing.Drawing2D.LineCap]::Round;try{$g.DrawLine($p,[float]$x1,[float]$y1,[float]$x2,[float]$y2)}finally{$p.Dispose()}}
function Poly($g,$c,$coords){$b=[System.Drawing.SolidBrush]::new((C $c));$points=@();for($j=0;$j -lt $coords.Count;$j+=2){$points+=[System.Drawing.PointF]::new([float]$coords[$j],[float]$coords[$j+1])};try{$g.FillPolygon($b,[System.Drawing.PointF[]]$points)}finally{$b.Dispose()}}

Mark 'build broadcast graphics and original host assets'
# Layout backgrounds contain geometry only. All titles, values, labels and
# dialogue remain independently editable native YMM4 TextItems.
function New-Graphic([string]$path,[scriptblock]$draw,[bool]$transparent=$false){
  $bmp=[System.Drawing.Bitmap]::new(1920,1080,[System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
  $g=[System.Drawing.Graphics]::FromImage($bmp);$g.SmoothingMode=[System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
  try{if($transparent){$g.Clear([System.Drawing.Color]::Transparent)}else{$g.Clear((C '#101D2D'))};& $draw $g;$bmp.Save($path,[System.Drawing.Imaging.ImageFormat]::Png)}finally{$g.Dispose();$bmp.Dispose()}
}
function MakeLayout($scene,[bool]$revealed,[string]$path){
  New-Graphic $path {
    param($g)
    Rect $g '#172A3D' 0 0 1920 105
    Rect $g '#3ED6CC' 48 27 9 52
    Rect $g '#23415B' 1310 22 562 62
    Rect $g '#F1F3EE' 48 128 1320 708
    Rect $g '#E2E9E7' 48 128 1320 15
    Rect $g '#244053' 1394 128 478 345
    Rect $g '#443C36' 1394 491 478 345
    Rect $g '#0C1825' 48 860 1824 164
    Rect $g '#375169' 48 860 1824 3
    Rect $g '#253C51' 48 1043 1824 2
    switch($scene.layout){
      'opening'{
        Rect $g '#DCE8E4' 106 292 1204 296
        Rect $g '#159A98' 106 292 12 296
        Rect $g '#132C3D' 106 617 1204 113
      }
      'quiz'{
        for($j=0;$j -lt 2;$j++){
          $col=if(!$revealed){'#DCE6E5'}elseif($j -eq $scene.answer){'#167F78'}else{'#C6CDCE'}
          Rect $g $col (110+$j*610) 310 570 366
          Rect $g '#253A4D' (110+$j*610) 310 570 10
          if($revealed -and $j -eq $scene.answer){Rect $g '#51E1C1' (110+$j*610) 661 570 15}
        }
      }
      'compare'{
        Rect $g '#DCE8E4' 108 302 584 412
        Rect $g '#E6E0D4' 724 302 584 412
        Rect $g '#158A84' 108 302 584 13
        Rect $g '#B47E38' 724 302 584 13
        Rect $g '#ACBCBC' 707 320 3 376
      }
      'chart'{
        # Axis always starts at zero, both bars share the declared scale.
        Rect $g '#DCE5E4' 380 346 800 92;Rect $g '#DCE5E4' 380 546 800 92
        for($j=0;$j -lt 2;$j++){
          $bar=$scene.bars[$j]
          $col=if($j -eq 0){'#5786A5'}else{'#159A8C'}
          $w=800*$bar.value/$bar.max
          if($w -gt 0){Rect $g $col 380 (346+$j*200) $w 92}
        }
        Rect $g '#8C9C9C' 376 316 3 362
      }
      'takeaway'{
        Rect $g '#183C49' 106 298 1204 265
        Rect $g '#50D8C4' 106 298 12 265
        Rect $g '#DCE8E4' 106 600 1204 132
      }
    }
  }
}
$layoutMap=@{}
for($i=0;$i -lt $plan.scenes.Count;$i++){
  $sc=$plan.scenes[$i]
  foreach($reveal in @( $false,$true )){
    if($reveal -and $sc.layout -ne 'quiz'){continue}
    $p=Join-Path $assetDir "layout-$i-$reveal.png"
    MakeLayout $sc $reveal $p
    $layoutMap["$i-$reveal"]=$p
  }
}
function MakeHost([string]$who,[bool]$talk,[bool]$active,[string]$path){
  New-Graphic $path {
    param($g)
    $isA=$who -eq 'A';$y=if($isA){128}else{491}
    $accent=if($isA){'#69D9D3'}else{'#FFC269'}
    if($active){Rect $g $accent 1394 $y 8 345;Rect $g $accent 1408 ($y+332) 450 4}
    $g.TranslateTransform(1633,($y+169))
    $skin=if($isA){'#E8C7A4'}else{'#F1D3B0'}
    $hair=if($isA){'#2B4149'}else{'#684431'}
    $ink='#152B37'
    Oval $g $ink -136 -116 272 246
    Oval $g $skin -122 -105 244 223
    Poly $g $hair @(-122,-21,-122,-89,-75,-132,-18,-141,59,-128,113,-87,122,-17,71,-61,35,-47,-19,-79,-75,-38)
    Oval $g '#FAF8EE' -78 -15 57 49;Oval $g '#FAF8EE' 21 -15 57 49
    Oval $g $ink -59 -4 18 25;Oval $g $ink 39 -4 18 25
    if($isA){Stroke $g $ink 5 -89 -22 -10 -22;Stroke $g $ink 5 10 -22 89 -22;Stroke $g $ink 5 -9 0 9 0}
    if($talk){Oval $g $ink -30 58 60 34;Oval $g '#D97E78' -15 74 30 11}else{Stroke $g $ink 5 -24 71 24 71}
    Poly $g $accent @(-128,153,-86,110,-39,102,0,133,39,102,86,110,128,153)
    $g.ResetTransform()
  } $true
}
$hostMap=@{}
foreach($who in @('A','B')){
  foreach($active in @($false,$true)){
    foreach($talk in @($false,$true)){
      if($talk -and !$active){continue}
      $key="$who-$active-$talk";$p=Join-Path $assetDir "host-$key.png"
      MakeHost $who $talk $active $p;$hostMap[$key]=$p
    }
  }
}
$wipe=Join-Path $assetDir 'wipe.png'
New-Graphic $wipe {param($g) Rect $g '#183B50' 0 0 1920 1080;Rect $g '#64DAD0' 0 0 32 1080} $true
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
Mark 'capture native YMM4 item schemas'
$seedImage=$layoutMap['0-False']
$null=Api POST 'items/image' @{frame=0;layer=0;length=60;path=$seedImage}
$null=Api POST 'items/text' @{frame=0;layer=1;length=60;text='seed'}
$null=Api POST 'items/audio' @{frame=0;layer=2;length=20;path=$chime}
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
  Anim $n 'FontSize' $size;Anim $n 'X' $x;Anim $n 'Y' $y;Anim $n 'MaxWidth' 1650;$n.FadeIn=$fade
  if($effect){$fx=Clone $fxSeed;Anim $fx 'X' 7;Anim $fx 'Y' 7;Anim $fx 'Distance' 5;$fx.Color='#FF69413D';$n.VideoEffects=@($fx)}
  $timeline.Add($n)
}
function AddAudio([string]$path,[int]$frame,[int]$length,[int]$layer,[double]$vol){$n=Clone $audSeed;$n.FilePath=$path;$n.Frame=$frame;$n.Length=$length;$n.Layer=$layer;Anim $n 'Volume' $vol;$timeline.Add($n)}

$tl.VideoInfo.Width=1920;$tl.VideoInfo.Height=1080;$tl.VideoInfo.FPS=30;$tl.Length=$durationFrames;$tl.MaxLayer=24;$tl.CurrentFrame=0
# Convenience wrapper keeps all author coordinates in pixels.
function T([string]$s,[int]$f,[int]$len,[int]$layer,[int]$x,[int]$y,[double]$size,[string]$col,[bool]$fx=$false,[double]$fade=0){
  if(!$s -or $len -le 0){return}
  AddCaption $s $f $len $layer ($x-960) ($y-540) $size $col $fx $fade
}
function Fit([string]$s,[int]$width,[int]$max){
  $longest=($s -split [char]10|ForEach-Object {$_.Length}|Measure-Object -Maximum).Maximum
  return [math]::Min($max,[math]::Floor($width/[math]::Max(1,$longest)))
}
AddAudio $bed 0 $durationFrames 20 75
T ($plan.series+' #'+$plan.episode) 0 $durationFrames 12 1350 35 30 '#FFDCE9ED'
T $plan.title 0 $durationFrames 13 80 30 (Fit $plan.title 1180 45) '#FFF1F5F3'
T $plan.hosts.A.name 0 $durationFrames 14 1420 142 29 $plan.hosts.A.color
T $plan.hosts.B.name 0 $durationFrames 15 1420 505 29 $plan.hosts.B.color
$first=$lines[0].frame
AddImage $layoutMap['0-False'] 0 $first 0
AddImage $hostMap['A-False-False'] 0 $first 1
AddImage $hostMap['B-False-False'] 0 $first 2
T '今日のテーマ' 0 $first 5 107 192 44 '#FF34566A'
T $plan.scenes[0].headline 0 $first 6 141 341 (Fit $plan.scenes[0].headline 1100 124) '#FF183C49'
if($plan.scenes[0].subhead){T $plan.scenes[0].subhead 0 $first 7 146 643 (Fit $plan.scenes[0].subhead 1100 52) '#FFF5FAF8'}
AddAudio $chime 0 7 21 38
$checks=@()
for($i=0;$i -lt $plan.scenes.Count;$i++){
  $sc=$plan.scenes[$i]
  $sl=@($lines|Where-Object scene -eq $i)
  $start=$sl[0].frame;$end=$sl[-1].frame+$sl[-1].hold;$len=$end-$start
  $revealLine=@($sl|Where-Object reveal)
  $split=if($sc.layout -eq 'quiz'){$revealLine[0].frame}else{$end}
  AddImage $layoutMap["$i-False"] $start ($split-$start) 0
  if($split -lt $end){AddImage $layoutMap["$i-True"] $split ($end-$split) 0}
  T $sc.chapter $start $len 4 108 158 31 '#FF416477'
  $hsize=Fit $sc.headline 1170 63
  if($sc.layout -notin @('opening','takeaway')){T $sc.headline $start $len 5 108 205 $hsize '#FF173748'}
  switch($sc.layout){
    'opening'{
      T $sc.headline $start $len 6 145 344 (Fit $sc.headline 1100 112) '#FF173748'
      T $sc.subhead $start $len 7 146 643 (Fit $sc.subhead 1100 52) '#FFF5FAF8'
    }
    'quiz'{
      for($j=0;$j -lt 2;$j++){
        $x=140+$j*610
        T ("選択肢 "+($j+1)) $start ($split-$start) 6 $x 354 38 '#FF34536A'
        T $sc.options[$j] $start ($split-$start) 7 $x 457 (Fit $sc.options[$j] 500 112) '#FF173748'
        $col=if($j -eq $sc.answer){'#FFFFFFFF'}else{'#FF52626A'}
        T $(if($j -eq $sc.answer){'正解'}else{'不正解'}) $split ($end-$split) 6 $x 354 40 $col
        T $sc.options[$j] $split ($end-$split) 7 $x 457 (Fit $sc.options[$j] 500 112) $col ($j -eq $sc.answer)
      }
      AddAudio $revealSfx $split 10 21 44
    }
    'compare'{
      for($j=0;$j -lt 2;$j++){
        $card=$sc.cards[$j];$x=142+$j*616
        T $card.label $start $len 6 $x 354 (Fit $card.label 505 42) '#FF34566A'
        T $card.value $start $len 7 $x 441 (Fit $card.value 500 112) '#FF173748'
        T $card.detail $start $len 8 $x 595 (Fit $card.detail 508 39) '#FF34566A'
      }
    }
    'chart'{
      for($j=0;$j -lt 2;$j++){
        $bar=$sc.bars[$j];$y=346+$j*200
        T $bar.label $start $len 6 108 ($y+17) (Fit $bar.label 245 45) '#FF34566A'
        T ([string]$bar.value) $start $len 7 1210 ($y+13) 54 '#FF173748'
      }
      T '0' $start $len 8 379 690 32 '#FF416477'
      T ([string]$sc.bars[0].max) $start $len 8 1154 690 32 '#FF416477'
    }
    'takeaway'{
      T $sc.headline $start $len 6 145 370 (Fit $sc.headline 1100 79) '#FFFFFFFF'
      T $sc.subhead $start $len 7 145 638 (Fit $sc.subhead 1100 49) '#FF173748'
    }
  }
  if($i -gt 0){
    # Native short wipe over scene boundaries; no frame-level raster baking.
    AddImage $wipe $start 8 11
    Anim $timeline[$timeline.Count-1] 'X' -1920 1920
    AddAudio $chime $start 7 22 30
  }
  foreach($l in $sl){
    $f=$l.frame;$hold=$l.hold
    $other=if($l.who -eq 'A'){'B'}else{'A'}
    $activeLayer=if($l.who -eq 'A'){1}else{2}
    $inactiveLayer=if($l.who -eq 'A'){2}else{1}
    AddImage $hostMap["$other-False-False"] $f $hold $inactiveLayer
    foreach($seg in $l.segments){AddImage $hostMap["$($l.who)-True-$($seg.talk)"] ($f+$seg.at) $seg.length $activeLayer}
    T $l.caption $f $hold 16 82 882 (Fit $l.caption 1760 50) '#FFF5F8F6'
    # A colored speaker bar and emphasis telop are separate editable items.
    T ('● '+$plan.hosts[$l.who].name) $f $hold 17 82 843 26 $plan.hosts[$l.who].color
    if($l.emphasis){
      T $l.emphasis ($f+5) ($hold-5) 18 110 743 (Fit $l.emphasis 1170 55) '#FF137A71' $true 0.05
      Anim $timeline[$timeline.Count-1] 'Zoom' 92 100
    }
    AddAudio $l.path $f $l.length 19 140
  }
  $checks+=@{index=$i;layout=$sc.layout;frame=$start;sample=([double]($sl[0].frame+[math]::Min($sl[0].length-1,[math]::Max(12,$sl[0].length*.6)))/30);reveal=$split/30}
}
$creditFrame=[math]::Max(0,$durationFrames-90)
T ($state.speakers -join ' / ') $creditFrame ($durationFrames-$creditFrame) 23 1160 1046 20 '#FFB1C0CC'
$tl.Items=@($timeline.ToArray());$doc.FilePath=''
$projectPath=Join-Path $evidence 'broadcast.ymmp';$doc | ConvertTo-Json -Depth 100 | Set-Content $projectPath -Encoding utf8
Mark 'load and verify native broadcast project'
$null=Api POST 'project/open' @{path=$projectPath;force=$false}
$roundtrip=Join-Path $evidence 'broadcast-roundtrip.ymmp';$null=Api POST 'project/save-as' @{path=$roundtrip;overwrite=$false}
$actual=Get-Content $roundtrip -Raw | ConvertFrom-Json -AsHashtable -Depth 100;$at=$actual.Timelines[0]
if($at.VideoInfo.Width -ne 1920 -or $at.VideoInfo.Height -ne 1080 -or $at.VideoInfo.FPS -ne 30 -or $at.Items.Count -ne $timeline.Count){throw 'Broadcast roundtrip mismatch'}
foreach($l in $lines){
  $cap=@($at.Items|Where-Object {$_.Layer -eq 16 -and $_.Frame -eq $l.frame -and $_.Length -eq $l.hold -and $_.Text -ceq $l.caption})
  $aud=@($at.Items|Where-Object {$_.Layer -eq 19 -and $_.Frame -eq $l.frame -and $_.Length -eq $l.length -and $_.FilePath -eq $l.path})
  if($cap.Count -ne 1 -or $aud.Count -ne 1){throw 'Native dialogue roundtrip mismatch'}
}
$state.native_item_count=$timeline.Count
$state.broadcast_layouts=@($plan.scenes|ForEach-Object layout)
$state.voice_lines=$lines.Count
$state.mouth_segments=(@($lines|ForEach-Object {$_.segments.Count})|Measure-Object -Sum).Sum
($state.speakers -join [Environment]::NewLine) | Set-Content (Join-Path $evidence 'voice-credits.txt') -Encoding utf8
function Test-BroadcastRender {
  Mark 'verify broadcast layouts, reveal and voice'
  $sceneResults=@()
  foreach($check in $checks){
    $p=Join-Path $evidence ("broadcast-scene-"+$check.index+".png")
    & $qaFfmpeg -v error -xerror -ss $check.sample -i $mp4 -map 0:v:0 -frames:v 1 -y $p
    $b=[System.Drawing.Bitmap]::new($p)
    try{
      $panel=$b.GetPixel(80,700)
      $white=0
      for($y=882;$y -lt 1015;$y+=4){for($x=82;$x -lt 1840;$x+=4){$px=$b.GetPixel($x,$y);if($px.R -gt 200 -and $px.G -gt 200 -and $px.B -gt 200){$white++}}}
      if($panel.R -lt 180 -or $panel.G -lt 180 -or $white -lt 40){throw "Missing content panel or dialogue at scene $($check.index)"}
      $sceneResults+=@{index=$check.index;layout=$check.layout;caption_pixels=$white;panel_rgb=@($panel.R,$panel.G,$panel.B)}
    }finally{$b.Dispose()}
    if($check.layout -eq 'chart'){
      $b=[System.Drawing.Bitmap]::new($p)
      try{
        $sc=$plan.scenes[$check.index]
        for($j=0;$j -lt 2;$j++){
          $expected=[math]::Round(800*$sc.bars[$j].value/$sc.bars[$j].max)
          $count=0
          for($x=380;$x -lt 1180;$x++){
            $px=$b.GetPixel($x,(385+$j*200))
            if($px.R -lt 140 -and $px.G -gt 95 -and $px.B -gt 85){$count++}
          }
          if([math]::Abs($count-$expected) -gt 12){throw "Chart geometry mismatch: expected $expected pixels, got $count"}
        }
      }finally{$b.Dispose()}
    }
    if($check.layout -eq 'quiz'){
      $reveal=Join-Path $evidence ("broadcast-reveal-"+$check.index+".png")
      & $qaFfmpeg -v error -xerror -ss ($check.reveal+.4) -i $mp4 -map 0:v:0 -frames:v 1 -y $reveal
      $b=[System.Drawing.Bitmap]::new($reveal)
      try{
        $a=$plan.scenes[$check.index].answer;$p=$b.GetPixel((125+$a*610),630)
        if($p.G -lt 85 -or $p.G -lt ($p.R+35) -or $p.G -lt ($p.B+2)){throw 'Quiz correct-option color reveal not visible'}
      }finally{$b.Dispose()}
    }
  }
  $pcm=Join-Path $root 'broadcast-decoded.pcm'
  & $qaFfmpeg -v error -xerror -i $mp4 -map 0:a:0 -ac 1 -ar 48000 -f s16le -y $pcm
  $bytes=[IO.File]::ReadAllBytes($pcm);$audio=@()
  foreach($l in $lines){
    $start=$l.frame*1600;$end=($l.frame+$l.length)*1600
    $peak=0;$sum=0.0;$n=0
    for($j=$start;$j -lt $end -and 2*$j+1 -lt $bytes.Length;$j+=8){$v=[int][BitConverter]::ToInt16($bytes,2*$j);$peak=[math]::Max($peak,[math]::Abs($v));$sum+=[double]$v*$v;$n++}
    $rms=[math]::Sqrt($sum/[math]::Max(1,$n))
    if($n -lt 100 -or $peak -lt 700 -or $rms -lt 100){throw "Missing rendered voice at $($l.frame)"}
    $audio+=@{frame=$l.frame;peak=$peak;rms=$rms}
  }
  $state.qa.broadcast=@{scenes=$sceneResults;voices=$audio;item_count=$state.native_item_count;mouth_segments=$state.mouth_segments}
}
