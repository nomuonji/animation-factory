$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
$evidence = Join-Path $PWD 'ymm4-evidence'
New-Item -ItemType Directory -Path $evidence -Force | Out-Null
$root = Join-Path $env:RUNNER_TEMP 'ymm4-cloud'
New-Item -ItemType Directory -Path $root -Force | Out-Null
$state = [ordered]@{ stage='setup'; success=$false; upstream='38a2d06cf262ebc3d4195f4912824cf778ea2612'; ymm4='4.57.0.1 Lite'; runner=$env:RUNNER_OS }
$process = $null
function Mark([string]$stage) {
    $state.stage=$stage
    $state | ConvertTo-Json -Depth 10 | Set-Content (Join-Path $evidence 'receipt.json') -Encoding utf8
    Write-Host "YMM4 probe: $stage"
}
try {
    Mark 'runner'
    Get-CimInstance Win32_VideoController | Select-Object Name,DriverVersion,VideoProcessor | ConvertTo-Json | Set-Content (Join-Path $evidence 'graphics.json')
    Mark 'fetch pinned sources'
    $src = Join-Path $root 'mcp'
    git init $src
    git -C $src remote add origin https://github.com/SCPgamerscp/ymm4MCP.git
    git -C $src fetch --depth 1 origin $state.upstream
    git -C $src checkout --detach FETCH_HEAD
    if ((git -C $src rev-parse HEAD).Trim() -ne $state.upstream) { throw 'MCP source pin mismatch' }
    Mark 'download official YMM4 Lite'
    $zip = Join-Path $root 'ymm4.zip'
    Invoke-WebRequest -Uri 'https://github.com/manju-summoner/YukkuriMovieMaker4/releases/download/v4.57.0.1/YukkuriMovieMaker_v4.57.0.1_Lite.zip' -OutFile $zip -TimeoutSec 240
    $state.archive_sha256=(Get-FileHash $zip -Algorithm SHA256).Hash
    Expand-Archive -LiteralPath $zip -DestinationPath (Join-Path $root 'ymm4')
    $executables=@(Get-ChildItem (Join-Path $root 'ymm4') -Recurse -File -Filter YukkuriMovieMaker.exe)
    if($executables.Count -ne 1){throw 'Expected exactly one official executable'}
    $exe=$executables[0]
    $env:YMM4_PATH=$exe.DirectoryName
    Mark 'build and deploy native plugin'
    dotnet build (Join-Path $src 'YMM4McpPlugin/YMM4McpPlugin.csproj') -c Release -p:DeployToYMM4=true
    $plugin=Join-Path $env:YMM4_PATH 'user/plugin/YMM4McpPlugin/YMM4McpPlugin.dll'
    if(!(Test-Path $plugin)){throw 'Native plugin missing after build'}
    Mark 'launch real YMM4'
    # Capture only this fresh YMM4 process's UI. Never approve license, security,
    # or download prompts; only decline optional update/file-association dialogs.
    Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
    $uiLog = Join-Path $evidence 'startup-ui.jsonl'
    $desktop = [System.Windows.Automation.AutomationElement]::RootElement
    function InspectStartup([int]$pidToInspect) {
      $cond=[System.Windows.Automation.PropertyCondition]::new(
        [System.Windows.Automation.AutomationElement]::ProcessIdProperty,$pidToInspect)
      $windows=$desktop.FindAll([System.Windows.Automation.TreeScope]::Children,$cond)
      foreach($w in $windows) {
        $title=$w.Current.Name
        $buttons=$w.FindAll([System.Windows.Automation.TreeScope]::Descendants,
          [System.Windows.Automation.PropertyCondition]::new(
            [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
            [System.Windows.Automation.ControlType]::Button))
        $labels=@($buttons | ForEach-Object {$_.Current.Name})
        $texts=$w.FindAll([System.Windows.Automation.TreeScope]::Descendants,
          [System.Windows.Automation.PropertyCondition]::new(
            [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
            [System.Windows.Automation.ControlType]::Text))
        $names=@($texts | ForEach-Object {$_.Current.Name} | Where-Object {$_} | Select-Object -First 30)
        @{at=(Get-Date).ToString('o');title=$title;buttons=$labels;text=$names} | ConvertTo-Json -Depth 4 -Compress | Add-Content $uiLog -Encoding utf8
        $full="$title $($names -join ' ')"
        # Only act on known optional prompts, and only on an explicit refusal
        # (or close the application's informational release notes).
        if($full -match '利用規約|使用許諾|セキュリティ|ライセンス|同意|エラー|error'){continue}
        $choice=$null
        if($title -eq 'YukkuriMovieMaker.ViewModels.UpdateNotiferViewModel' -and $full -match 'A newer version of YukkuriMovieMaker 4 is available' -and $full -match 'v4\.57\.0\.1\s*->\s*v4\.58\.0\.0'){
          $choice=@($buttons | Where-Object {$_.Current.Name -ceq 'Cancel'})
        }elseif($title -match '更新を確認|アップデート' -and $full -match '更新|アップデート'){
          $choice=@($buttons | Where-Object {$_.Current.Name -match '^(更新しない|後で|キャンセル|いいえ|閉じる)$'})
        }elseif($full -match '関連付け' -and $full -match '拡張子|ymmp|ymme'){
          $choice=@($buttons | Where-Object {$_.Current.Name -match '^(いいえ|キャンセル|関連付けない)$'})
        }elseif($title -match '^ゆっくりMovieMakerについて$'){
          $choice=@($buttons | Where-Object {$_.Current.Name -eq '閉じる'})
        }
        if(@($choice | Where-Object {$_}).Count -eq 1){
          $invoke=$null
          if($choice[0].TryGetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern,[ref]$invoke)){
            $label=$choice[0].Current.Name
            $invoke.Invoke()
            Write-Host "Declined optional startup prompt: $title / $label"
          }
        }
      }
    }
    $process=Start-Process -FilePath $exe.FullName -WorkingDirectory $exe.DirectoryName -PassThru
    $connectionPath=Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'YMM4MCP/connection.json'
    $deadline=(Get-Date).AddSeconds(120)
    $ready=$false
    $lastUi=(Get-Date).AddMinutes(-1)
    $state.connection_file_seen=$false
    $state.launch_session=$process.SessionId
    $state.runner_session=(Get-Process -Id $PID).SessionId
    while((Get-Date) -lt $deadline){
      $process.Refresh()
      if($process.HasExited){throw "YMM4 exited before handshake: $($process.ExitCode)"}
      if(Test-Path $connectionPath){
        $state.connection_file_seen=$true
        try{
          $c=Get-Content $connectionPath -Raw | ConvertFrom-Json
          $base=[uri]$c.api_base
          if(!$base.IsLoopback -or $base.Scheme -ne 'http' -or !$c.token){throw 'Invalid local connection'}
          $headers=@{'X-Ymm4-Token'=$c.token}
          $status=Invoke-RestMethod -Uri "$($c.api_base)/status" -Headers $headers -TimeoutSec 5
          if($status.status -ne 'running'){throw 'Unexpected status'}
          $ready=$true
          break
        }catch {
          # Do not log the request or headers: they contain the bearer token.
          $state.handshake_error_type=$_.Exception.GetType().Name
        }
      }
      if(((Get-Date)-$lastUi).TotalSeconds -ge 10){
        $lastUi=Get-Date
        try{InspectStartup $process.Id}catch{$state.ui_error_type=$_.Exception.GetType().Name}
      }
      Start-Sleep -Seconds 2
    }
    if(!$ready){
      $state.main_window_title=$process.MainWindowTitle
      $state.responding=$process.Responding
      $state.mcp_directory_exists=Test-Path (Split-Path $connectionPath)
      if(Test-Path $uiLog){Get-Content $uiLog -Tail 5 | Write-Host}
      throw 'Authenticated native plugin handshake not available; startup UI and connection diagnostics recorded'
    }
    Mark 'verify authentication'
    $bad=@{'X-Ymm4-Token'=('x' * $c.token.Length)}
    $denied=Invoke-WebRequest -Uri "$($c.api_base)/status" -Headers $bad -SkipHttpErrorCheck -TimeoutSec 5
    if($denied.StatusCode -ne 401){throw 'Bad token was not rejected'}
    function Api($method,$path,$body=$null){
      $p=@{Method=$method;Uri="$($c.api_base)/$path";Headers=$headers;TimeoutSec=30}
      if($null -ne $body){$p.ContentType='application/json';$p.Body=ConvertTo-Json -InputObject $body -Depth 10 -Compress}
      $r=Invoke-RestMethod @p
      if($r.success -eq $false){throw "Native API failed: $path ($($r.error_code) $($r.error))"}
      return $r
    }
    Mark 'read native project'
    $project=Api GET 'project'
    $project | ConvertTo-Json -Depth 10 | Set-Content (Join-Path $evidence 'project-info.json')
    $fps=[int]$project.fps
    if($fps -lt 1 -or $fps -gt 120){throw 'Native FPS was not detected'}
    Mark 'add native timeline text'
    $first=Api POST 'items/text' @{frame=0;layer=0;length=$fps;text='YMM4'}
    $second=Api POST 'items/text' @{frame=$fps;layer=0;length=$fps;text='クラウド編集'}
    $items=Api GET 'items'
    $items | ConvertTo-Json -Depth 15 | Set-Content (Join-Path $evidence 'items.json')
    if(($items | ConvertTo-Json -Depth 15) -notmatch 'クラウド編集'){throw 'Native timeline readback did not contain second text'}
    Mark 'native MP4 export'
    $mp4=Join-Path $evidence 'native.mp4'
    $job=Api POST 'project/export' @{path=$mp4;format='mp4';overwrite=$false;timeout_seconds=120;idempotency_key='cloud-probe-v1'}
    if(!$job.job_id){throw 'No native export job ID'}
    $deadline=(Get-Date).AddSeconds(145)
    do {
      Start-Sleep -Seconds 2
      $job=Api GET "jobs/$($job.job_id)"
      $job | ConvertTo-Json -Depth 15 | Set-Content (Join-Path $evidence 'export-job.json')
      if($job.status -in @('failed','cancelled','interrupted')){throw "Native export ended: $($job.status)"}
    }until($job.status -eq 'completed' -or (Get-Date) -ge $deadline)
    if($job.status -ne 'completed' -or !(Test-Path $mp4)){throw 'Native MP4 export did not finish'}
    Mark 'decode and verify visual change'
    if(!(Get-Command ffmpeg -ErrorAction SilentlyContinue)){throw 'ffmpeg missing on runner'}
    if(!(Get-Command ffprobe -ErrorAction SilentlyContinue)){throw 'ffprobe missing on runner'}
    $probe=ffprobe -v error -show_streams -show_format -of json $mp4 | Out-String
    $probe | Set-Content (Join-Path $evidence 'ffprobe.json')
    $metadata=$probe | ConvertFrom-Json
    $video=@($metadata.streams | Where-Object codec_type -eq 'video')
    if($video.Count -ne 1 -or [double]$metadata.format.duration -lt 1.8 -or [double]$metadata.format.duration -gt 3){throw 'Unexpected native video duration or stream count'}
    ffmpeg -v error -xerror -i $mp4 -map 0:v:0 -f null NUL
    ffmpeg -v error -ss 0.5 -i $mp4 -frames:v 1 (Join-Path $evidence 'first.png')
    ffmpeg -v error -ss 1.5 -i $mp4 -frames:v 1 (Join-Path $evidence 'second.png')
    if((Get-FileHash (Join-Path $evidence 'first.png')).Hash -eq (Get-FileHash (Join-Path $evidence 'second.png')).Hash){throw 'Native text change not visible in decoded frames'}
    $state.mp4_sha256=(Get-FileHash $mp4).Hash
    $state.success=$true
    Mark 'passed'
} catch {
    # Avoid writing exception objects containing connection credentials.
    $state.failure_stage=$state.stage
    $state.error=($_.Exception.Message -replace '(?i)(X-Ymm4-Token|token)\s*[:=]\s*\S+', '$1=[redacted]')
    Mark 'failed'
    throw
} finally {
    if($process -and !$process.HasExited){Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue}
}
