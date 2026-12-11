# Native YMM4 production fixture. Assets are generated locally and are original.
$plan=@{
  version=1; duration_seconds=6; fps=60; width=1920; height=1080
  scenes=@(
    @{start=0;duration=2;heading='01 / CUT';title='余計なものを切る。';subtitle='CUT THE NOISE';background='#15243A';accent='#49DCE8';frequency=330}
    @{start=2;duration=2;heading='02 / ORDER';title='伝える順番を変える。';subtitle='MAKE IT CLEAR';background='#27304B';accent='#FFC768';frequency=440}
    @{start=4;duration=2;heading='03 / RHYTHM';title='間に、意味をつくる。';subtitle='GIVE IT RHYTHM';background='#123D38';accent='#8CF2BA';frequency=550}
  )
}
if($fps -ne $plan.fps){throw 'Production fixture requires verified 60fps project'}
$plan | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $evidence 'edit-plan.json') -Encoding utf8
$assetDir=Join-Path $evidence 'assets'
New-Item -ItemType Directory -Path $assetDir -Force | Out-Null
Mark 'generate original production assets'
Add-Type -AssemblyName System.Drawing
function ColorFromHex([string]$hex){[System.Drawing.ColorTranslator]::FromHtml($hex)}
function MakeBackground($scene,[string]$path){
  $bmp=[System.Drawing.Bitmap]::new(1920,1080)
  $g=[System.Drawing.Graphics]::FromImage($bmp)
  try{
    $g.Clear((ColorFromHex $scene.background))
    $accent=[System.Drawing.SolidBrush]::new((ColorFromHex $scene.accent))
    $muted=[System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(28,255,255,255))
    try{
      $g.FillRectangle($accent,104,155,9,770)
      $g.FillRectangle($accent,148,825,150,8)
      $g.FillRectangle($muted,1400,0,520,1080)
      $g.FillRectangle($accent,1490,270,240,16)
      $g.FillRectangle($accent,1490,330,155,10)
      $g.FillRectangle($accent,1490,390,200,10)
    }finally{$accent.Dispose();$muted.Dispose()}
    $bmp.Save($path,[System.Drawing.Imaging.ImageFormat]::Png)
  }finally{$g.Dispose();$bmp.Dispose()}
}
# Original short tonal accents with a gentle envelope, no external music or TTS.
$audioPath=Join-Path $assetDir 'rhythm.wav'
$sampleRate=48000
$count=$sampleRate*6
$stream=[IO.File]::Create($audioPath)
$writer=[IO.BinaryWriter]::new($stream)
try{
  $writer.Write([Text.Encoding]::ASCII.GetBytes('RIFF'))
  $writer.Write([int](36+2*$count))
  $writer.Write([Text.Encoding]::ASCII.GetBytes('WAVEfmt '))
  $writer.Write([int]16);$writer.Write([int16]1);$writer.Write([int16]1)
  $writer.Write([int]$sampleRate);$writer.Write([int](2*$sampleRate))
  $writer.Write([int16]2);$writer.Write([int16]16)
  $writer.Write([Text.Encoding]::ASCII.GetBytes('data'));$writer.Write([int](2*$count))
  for($i=0;$i -lt $count;$i++){
    $t=$i/$sampleRate
    $scene=$plan.scenes[[int][math]::Floor($t/2)]
    $local=$t-$scene.start
    $v=0.0
    if($local -lt 0.33){
      $envelope=[math]::Min(1,$local/0.025)*[math]::Pow([math]::Max(0,1-$local/0.33),2)
      $v=0.19*$envelope*([math]::Sin(2*[math]::PI*$scene.frequency*$local)+0.2*[math]::Sin(4*[math]::PI*$scene.frequency*$local))
    }
    $writer.Write([int16][math]::Round(32767*$v))
  }
}finally{$writer.Dispose()}
Mark 'create native production timeline'
$expectedItems=@()
function AddTextPlan($text,$frame,$length,$layer,$x,$y,$size,$color,$bold,$motion=$null){
  $null=Api POST 'items/text' @{frame=$frame;layer=$layer;length=$length;text=$text}
  return @{kind='text';text=$text;frame=$frame;length=$length;layer=$layer;x=$x;y=$y;size=$size;color=$color;bold=$bold;motion=$motion}
}
foreach($scene in $plan.scenes){
  $frame=[int]($scene.start*$fps);$length=[int]($scene.duration*$fps)
  $imagePath=Join-Path $assetDir ("scene-"+$scene.start+".png")
  MakeBackground $scene $imagePath
  $null=Api POST 'items/image' @{frame=$frame;layer=0;length=$length;path=$imagePath}
  $expectedItems+=@{kind='image';frame=$frame;length=$length;layer=0;path=$imagePath}
  $expectedItems+=AddTextPlan $scene.heading $frame $length 1 -810 -330 38 ('#FF'+$scene.accent.Substring(1)) $true
  $expectedItems+=AddTextPlan $scene.title $frame $length 2 -810 -125 88 '#FFFFFFFF' $true @{from=-810;to=-750}
  $expectedItems+=AddTextPlan $scene.subtitle $frame $length 3 -810 110 42 '#FFCFDAE5' $false
}
$null=Api POST 'items/audio' @{frame=0;layer=4;length=360;path=$audioPath}
$expectedItems+=@{kind='audio';frame=0;length=360;layer=4;path=$audioPath}
$live=Api GET 'items'
$live | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $evidence 'production-items.json')
if($live.items.Count -ne $expectedItems.Count){throw 'Native item count mismatch'}
foreach($item in $expectedItems){
  $found=@($live.items | Where-Object {$_.frame -eq $item.frame -and $_.layer -eq $item.layer -and $_.length -eq $item.length})
  if($found.Count -ne 1){throw "Native fixture item mismatch: $($item.kind) $($item.frame)/$($item.layer)"}
  if($item.kind -eq 'text' -and $found[0].text -cne $item.text){throw 'Native text readback mismatch'}
}
Mark 'compile editable production project'
$base=Join-Path $evidence 'production-base.ymmp'
$null=Api POST 'project/save-as' @{path=$base;overwrite=$false}
if(!(Test-Path $base)){throw 'Native production seed missing'}
$doc=Get-Content $base -Raw | ConvertFrom-Json -AsHashtable -Depth 100
if($doc.Timelines.Count -ne 1){throw 'Expected single native timeline'}
function SetNativeAnimation($node,[string]$prop,[double]$value,$end=$null){
  if(!$node.Contains($prop) -or !$node[$prop].Contains('Values')){throw "Unknown native animation: $prop"}
  $node[$prop]['Values']=@(@{Value=$value})
  $node[$prop]['AnimationType']='なし'
  if($null -ne $end){
    $node[$prop]['Values']=@(@{Value=$value},@{Value=[double]$end})
    $node[$prop]['AnimationType']='直線移動'
  }
}
foreach($item in $expectedItems){
  $native=@($doc.Timelines[0].Items | Where-Object {$_.Frame -eq $item.frame -and $_.Layer -eq $item.layer})
  if($native.Count -ne 1){throw 'Native saved item not unique'}
  $n=$native[0]
  if($n.Length -ne $item.length){throw 'Native saved duration mismatch'}
  if($item.kind -eq 'text'){
    if($n.Text -cne $item.text){throw 'Native saved text mismatch'}
    $n.Bold=$item.bold
    $n.FontColor=$item.color
    SetNativeAnimation $n 'FontSize' $item.size
    SetNativeAnimation $n 'X' $item.x $(if($item.motion){$item.motion.to}else{$null})
    SetNativeAnimation $n 'Y' $item.y
    # Native fade and modest motion; visual tests require actual rendered text.
    $n.FadeIn=0.12
    $n.FadeOut=0.12
  }
}
$projectPath=Join-Path $evidence 'production.ymmp'
$doc | ConvertTo-Json -Depth 100 | Set-Content $projectPath -Encoding utf8
Mark 'open and roundtrip native production project'
$null=Api POST 'project/open' @{path=$projectPath;force=$false}
$roundtrip=Join-Path $evidence 'production-roundtrip.ymmp'
$null=Api POST 'project/save-as' @{path=$roundtrip;overwrite=$false}
$actual=Get-Content $roundtrip -Raw | ConvertFrom-Json -AsHashtable -Depth 100
if($actual.Timelines[0].Items.Count -ne $expectedItems.Count){throw 'Roundtrip item count mismatch'}
foreach($item in $expectedItems){
  $matches=@($actual.Timelines[0].Items | Where-Object {$_.Frame -eq $item.frame -and $_.Layer -eq $item.layer -and $_.Length -eq $item.length})
  if($matches.Count -ne 1){throw 'Roundtrip item coordinates mismatch'}
  $n=$matches[0]
  if($item.kind -eq 'text'){
    if($n.Text -cne $item.text -or $n.FontColor -cne $item.color -or $n.Bold -ne $item.bold -or $n.FontSize.Values[0].Value -ne $item.size -or $n.X.Values[0].Value -ne $item.x -or $n.Y.Values[0].Value -ne $item.y){throw 'Roundtrip styling mismatch'}
    if($item.motion -and ($n.X.Values.Count -ne 2 -or $n.X.Values[1].Value -ne $item.motion.to -or $n.X.AnimationType -ne '直線移動')){throw 'Roundtrip motion mismatch'}
  }
}
$state.expected_duration_seconds=6
$state.production_item_count=$expectedItems.Count
function Test-ProductionRender {
  Mark 'verify production composition and audio'
  $results=@()
  foreach($scene in $plan.scenes){
    $sample=$scene.start+1
    $png=Join-Path $evidence ("scene-"+$scene.start+"-render.png")
    & $qaFfmpeg -v error -xerror -ss $sample -i $mp4 -map 0:v:0 -frames:v 1 -y $png
    $b=[System.Drawing.Bitmap]::new($png)
    try{
      $p=$b.GetPixel(50,50)
      $c=ColorFromHex $scene.background
      if(([math]::Abs($p.R-$c.R)+[math]::Abs($p.G-$c.G)+[math]::Abs($p.B-$c.B)) -gt 40){throw "Background render mismatch at $sample"}
      $white=0
      for($y=250;$y -lt 720;$y+=4){
        for($x=120;$x -lt 1360;$x+=4){
          $p=$b.GetPixel($x,$y)
          if($p.R -gt 215 -and $p.G -gt 215 -and $p.B -gt 215){$white++}
        }
      }
      if($white -lt 80){throw "Expected foreground text not visible in scene $sample"}
      $results+=@{time=$sample;white_pixels_sampled=$white}
    }finally{$b.Dispose()}
  }
  # Decode actual AAC to signed PCM, test tone windows AND quiet windows.
  $pcm=Join-Path $evidence 'decoded-audio.pcm'
  & $qaFfmpeg -v error -xerror -i $mp4 -map 0:a:0 -ac 1 -ar 48000 -f s16le -y $pcm
  $bytes=[IO.File]::ReadAllBytes($pcm)
  function Peak([double]$a,[double]$b){
    $peak=0
    for($j=[int]($a*48000);$j -lt [int]($b*48000);$j+=1){
      if(2*$j+1 -ge $bytes.Length){throw 'Audio decode too short'}
      $peak=[math]::Max($peak,[math]::Abs([int][BitConverter]::ToInt16($bytes,2*$j)))
    }
    return $peak
  }
  $audio=@()
  foreach($scene in $plan.scenes){
    $tone=Peak ($scene.start+0.04) ($scene.start+0.18)
    $quiet=Peak ($scene.start+0.7) ($scene.start+1.5)
    if($tone -lt 1000 -or $quiet -gt 500){throw "Rendered audio timing mismatch at $($scene.start)"}
    $audio+=@{start=$scene.start;cue_peak=$tone;quiet_peak=$quiet}
  }
  Remove-Item $pcm
  $state.qa.production=@{scenes=$results;audio=$audio;item_count=$state.production_item_count}
}
