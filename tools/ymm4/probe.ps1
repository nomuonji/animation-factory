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
        # Exact observed informational About window. Close only; never accept terms.
        if($title -ceq 'YukkuriMovieMaker.ViewModels.AboutViewModel' -and $names -contains 'YukkuriMovieMaker4 Lite'){
          $close=@($buttons | Where-Object {$_.Current.Name -ceq 'Close'})
          if($close.Count -eq 1){
            $invoke=$null
            if($close[0].TryGetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern,[ref]$invoke)){
              $invoke.Invoke()
              Write-Host 'Closed informational YMM4 About window'
            }
          }
          continue
        }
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
    # Plugin can become ready while the splash/About dialog still blocks the main UI.
    Mark 'wait for main editor'
    $until=(Get-Date).AddSeconds(60)
    do {
      InspectStartup $process.Id
      $cond=[System.Windows.Automation.PropertyCondition]::new(
        [System.Windows.Automation.AutomationElement]::ProcessIdProperty,$process.Id)
      $windows=@($desktop.FindAll([System.Windows.Automation.TreeScope]::Children,$cond))
      $blockers=@($windows | Where-Object {$_.Current.Name -match 'AboutViewModel|UpdateNotiferViewModel|Starting YukkuriMovieMaker'})
      if($blockers.Count -eq 0 -and $windows.Count -gt 0){break}
      Start-Sleep -Milliseconds 800
    }while((Get-Date) -lt $until)
    if($blockers.Count -gt 0 -or $windows.Count -eq 0){throw 'Main editor still blocked or not visible'}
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
    # The fresh YMM4 project displays a six-second minimum timeline.
    # Align the fixture with that observed native duration rather than test
    # a two-second fixture against a six-second native export.
    $second=Api POST 'items/text' @{frame=$fps;layer=0;length=(5*$fps);text='クラウド編集'}
    $items=Api GET 'items'
    $items | ConvertTo-Json -Depth 15 | Set-Content (Join-Path $evidence 'items.json')
    $expected=@($items.items | Sort-Object frame)
    if($expected.Count -ne 2 -or $expected[0].text -ne 'YMM4' -or $expected[0].frame -ne 0 -or $expected[0].length -ne $fps -or $expected[1].text -ne 'クラウド編集' -or $expected[1].frame -ne $fps -or $expected[1].length -ne 5*$fps){throw 'Native timeline readback differs from fixture'}
    $state.expected_duration_seconds=6
    Mark 'native MP4 export'
    $mp4=Join-Path $evidence 'native.mp4'
    $state.export_mode='native-api'
    $job=Api POST 'project/export' @{path=$mp4;format='mp4';overwrite=$false;timeout_seconds=120;idempotency_key='cloud-probe-v1'}
    if(!$job.job_id){throw 'No native export job ID'}
    $jobId=$job.job_id
    $deadline=(Get-Date).AddSeconds(145)
    do {
      Start-Sleep -Seconds 2
      # Read terminal failure envelopes without throwing before saving diagnostics.
      $job=Invoke-RestMethod -Uri "$($c.api_base)/jobs/$jobId" -Headers $headers -TimeoutSec 15
      $job | ConvertTo-Json -Depth 30 | Set-Content (Join-Path $evidence 'export-job.json')
      if($job.status -in @('failed','cancelled','interrupted')){break}
    }until($job.status -eq 'completed' -or (Get-Date) -ge $deadline)
    if($job.status -eq 'failed' -and $job.error_code -eq 'EXPORT_DIALOG_REQUIRED'){
      # The API explicitly did not invoke an exporter. Use the normal YMM4
      # File > Video output command, not a replacement FFmpeg renderer.
      if(Test-Path $mp4){throw 'Unexpected file before UI fallback'}
      $state.export_mode='native-ui'
      Mark 'native UI export fallback'
      Add-Type -AssemblyName System.Windows.Forms
      Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class YmmProbeMouse {
 [DllImport("user32.dll")] public static extern bool SetCursorPos(int x,int y);
 [DllImport("user32.dll")] public static extern void mouse_event(uint flags,uint x,uint y,uint data,UIntPtr extra);
}
'@
      $exportLog=Join-Path $evidence 'export-ui.jsonl'
      function Elements([string]$type,[string]$name) {
        $cond=[System.Windows.Automation.PropertyCondition]::new(
          [System.Windows.Automation.AutomationElement]::ProcessIdProperty,$process.Id)
        $windows=$desktop.FindAll([System.Windows.Automation.TreeScope]::Children,$cond)
        $results=@()
        foreach($w in $windows){
          $nodes=$w.FindAll([System.Windows.Automation.TreeScope]::Descendants,
            [System.Windows.Automation.Condition]::TrueCondition)
          foreach($n in $nodes){
            try{
              if(!$n.Current.IsOffscreen -and $n.Current.IsEnabled -and $n.Current.ControlType.ProgrammaticName -eq "ControlType.$type" -and $n.Current.Name -match $name){$results+=,$n}
            }catch{}
          }
        }
        # WPF exposes a popup both under the main window and as a desktop child.
        # Deduplicate by native UIA identity, not merely the control's name.
        $seen=@{}
        foreach($n in $results){
          try{
            $key=$n.GetRuntimeId() -join ':'
            if($key -and !$seen.ContainsKey($key)){
              $seen[$key]=$true
              $n
            }
          }catch{}
        }
      }
      function LogExportUi {
        $cond=[System.Windows.Automation.PropertyCondition]::new(
          [System.Windows.Automation.AutomationElement]::ProcessIdProperty,$process.Id)
        foreach($w in $desktop.FindAll([System.Windows.Automation.TreeScope]::Children,$cond)){
          $nodes=$w.FindAll([System.Windows.Automation.TreeScope]::Descendants,[System.Windows.Automation.Condition]::TrueCondition)
          $info=@()
          foreach($n in $nodes){
            try{
              if(!$n.Current.IsOffscreen -and $n.Current.ControlType.ProgrammaticName -match 'Button|MenuItem|Edit|Text|CheckBox|ComboBox'){
                $info+=@{name=$n.Current.Name;id=$n.Current.AutomationId;type=$n.Current.ControlType.ProgrammaticName}
              }
            }catch{}
          }
          @{at=(Get-Date).ToString('o');title=$w.Current.Name;class=$w.Current.ClassName;elements=$info} | ConvertTo-Json -Depth 5 -Compress | Add-Content $exportLog -Encoding utf8
        }
      }
      function ClickElement($element) {
        $point=$element.GetClickablePoint()
        if(![YmmProbeMouse]::SetCursorPos([int]$point.X,[int]$point.Y)){throw 'Cannot position UI cursor'}
        [YmmProbeMouse]::mouse_event(2,0,0,0,[UIntPtr]::Zero)
        [YmmProbeMouse]::mouse_event(4,0,0,0,[UIntPtr]::Zero)
      }
      function WaitUnique([string]$type,[string]$name,[int]$seconds=20){
        $until=(Get-Date).AddSeconds($seconds)
        do {
          $found=@(Elements $type $name)
          if($found.Count -eq 1){return $found[0]}
          if($found.Count -gt 1){
            # Some WPF providers return distinct runtime IDs for the same
            # visible menu item. Require a common physical hit target and
            # ensure it belongs to this process and the expected command.
            $hits=@{}
            foreach($n in $found){
              try{
                $pt=$n.GetClickablePoint()
                $hit=[System.Windows.Automation.AutomationElement]::FromPoint($pt)
                for($depth=0;$hit -and $depth -lt 6;$depth++){
                  if($hit.Current.ProcessId -eq $process.Id -and $hit.Current.ControlType.ProgrammaticName -eq "ControlType.$type" -and $hit.Current.Name -match $name){
                    $id=$hit.GetRuntimeId() -join ':'
                    if($id){$hits[$id]=$hit}
                    break
                  }
                  $hit=[System.Windows.Automation.TreeWalker]::ControlViewWalker.GetParent($hit)
                }
              }catch{}
            }
            if($hits.Count -eq 1){
              Write-Host "Resolved duplicated UI representation: $type / $name"
              return @($hits.Values)[0]
            }
          }
          Start-Sleep -Milliseconds 500
        }while((Get-Date) -lt $until)
        LogExportUi
        Get-Content $exportLog -Tail 4 | Write-Host
        throw "Expected unique enabled UI element: $type / $name; found $($found.Count)"
      }
      LogExportUi
      $file=WaitUnique 'MenuItem' '^(File|ファイル)(\s*\([Ff]\))?$'
      $expand=$null
      if($file.TryGetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern,[ref]$expand)){
        $expand.Expand()
      }else{ClickElement $file}
      $videoOutput=WaitUnique 'MenuItem' '^Video output$'
      ClickElement $videoOutput
      Start-Sleep -Seconds 1
      LogExportUi
      # Use the normal export-settings button, not a license/download prompt.
      $outButton=WaitUnique 'Button' '^(Output|Export|出力)$'
      $hardware=@(Elements 'CheckBox' '^(Hardware encoding|ハードウェアエンコード)$')
      if($hardware.Count -eq 1){
        $toggle=$null
        if($hardware[0].TryGetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern,[ref]$toggle) -and $toggle.Current.ToggleState -eq [System.Windows.Automation.ToggleState]::On){$toggle.Toggle()}
      }
      ClickElement $outButton
      Mark 'native UI save dialog'
      # The recorded Save dialog is nested in the YMM4 UIA tree rather than
      # exposed as a desktop child titled "Save". Enumerate owned Win32 windows
      # and descendants, and identify a file dialog by its actual controls.
      Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
public static class YmmProbeWindows {
  delegate bool EnumProc(IntPtr hwnd, IntPtr lparam);
  [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc cb,IntPtr l);
  [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr h,EnumProc cb,IntPtr l);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h,out uint pid);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern int GetClassName(IntPtr h,StringBuilder s,int n);
  [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern int GetWindowText(IntPtr h,StringBuilder s,int n);
  public static IntPtr[] Dialogs(uint pid) {
    var result=new HashSet<IntPtr>();
    EnumProc check=(h,l)=>{uint p; GetWindowThreadProcessId(h,out p);
      if(p==pid && IsWindowVisible(h)) {var c=new StringBuilder(256);GetClassName(h,c,256);if(c.ToString()=="#32770")result.Add(h);}return true;};
    EnumWindows((h,l)=>{check(h,l);uint p;GetWindowThreadProcessId(h,out p);if(p==pid)EnumChildWindows(h,check,IntPtr.Zero);return true;},IntPtr.Zero);
    return new List<IntPtr>(result).ToArray();
  }
  public static string Title(IntPtr h){var s=new StringBuilder(512);GetWindowText(h,s,512);return s.ToString();}
}
'@
      $until=(Get-Date).AddSeconds(30)
      $save=$null
      $edit=$null
      $saveButton=$null
      $value=$null
      $dialogLog=Join-Path $evidence 'save-dialog.jsonl'
      do {
        $candidates=@()
        foreach($hwnd in [YmmProbeWindows]::Dialogs([uint32]$process.Id)){
          try {
            $dialog=[System.Windows.Automation.AutomationElement]::FromHandle($hwnd)
            $nodes=$dialog.FindAll([System.Windows.Automation.TreeScope]::Descendants,[System.Windows.Automation.Condition]::TrueCondition)
            $info=@()
            $edits=@()
            $buttons=@()
            $labels=@()
            foreach($n in $nodes){
              try {
                $type=$n.Current.ControlType.ProgrammaticName
                $id=$n.Current.AutomationId
                $name=$n.Current.Name
                if($type -match 'Edit|Button|Text|ComboBox'){$info+=@{type=$type;id=$id;name=$name;enabled=$n.Current.IsEnabled;offscreen=$n.Current.IsOffscreen}}
                if($type -eq 'ControlType.Text'){$labels+=,$name}
                if($type -eq 'ControlType.Edit' -and $n.Current.IsEnabled -and $id -eq '1001'){$edits+=,$n}
                if($type -eq 'ControlType.Button' -and $n.Current.IsEnabled -and $id -eq '1'){$buttons+=,$n}
              }catch{}
            }
            @{title=[YmmProbeWindows]::Title($hwnd);hwnd=$hwnd.ToInt64();elements=$info} | ConvertTo-Json -Depth 6 -Compress | Add-Content $dialogLog -Encoding utf8
            if(($labels -match '^(File name:|ファイル名[:：]?)$').Count -gt 0 -and ($labels -match '^(Save as type:|ファイルの種類[:：]?)$').Count -gt 0 -and $edits.Count -eq 1 -and $buttons.Count -eq 1){
              $v=$null
              if($edits[0].TryGetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern,[ref]$v)){
                $candidates+=@{dialog=$dialog;edit=$edits[0];button=$buttons[0];value=$v}
              }
            }
          }catch{}
        }
        if($candidates.Count -eq 1){
          $save=$candidates[0].dialog
          $edit=$candidates[0].edit
          $saveButton=$candidates[0].button
          $value=$candidates[0].value
          break
        }
        Start-Sleep -Milliseconds 700
      }while((Get-Date) -lt $until)
      LogExportUi
      if(!$save){
        if(Test-Path $dialogLog){Get-Content $dialogLog -Tail 2 | Write-Host}
        throw 'Native save dialog or unique filename controls not found'
      }
      $value.SetValue($mp4)
      if($value.Current.Value -ne $mp4){throw 'Save path readback mismatch'}
      Write-Host 'Native save filename readback verified'
      ClickElement $saveButton
      Mark 'native UI encoding'
      $until=(Get-Date).AddSeconds(150)
      $previous=-1
      $stable=0
      $unlocked=$false
      do {
        Start-Sleep -Seconds 2
        if(Test-Path $mp4){
          $len=(Get-Item $mp4).Length
          if($len -gt 0 -and $len -eq $previous){$stable++}else{$stable=0}
          $previous=$len
          if($stable -ge 3){
            try{
              $handle=[IO.File]::Open($mp4,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::None)
              $handle.Dispose()
              $unlocked=$true
              break
            }catch{}
          }
        }
      }while((Get-Date) -lt $until)
      LogExportUi
      if(!$unlocked -or $stable -lt 3 -or !(Test-Path $mp4)){throw 'Native UI export did not produce a stable file'}
    }elseif($job.status -ne 'completed' -or !(Test-Path $mp4)){
      throw "Native MP4 export failed: $($job.status) $($job.error_code)"
    }
    Mark 'decode and verify visual change'
    if(!(Get-Command ffmpeg -ErrorAction SilentlyContinue)){throw 'ffmpeg missing on runner'}
    if(!(Get-Command ffprobe -ErrorAction SilentlyContinue)){throw 'ffprobe missing on runner'}
    $probe=ffprobe -v error -show_streams -show_format -of json $mp4 | Out-String
    $probe | Set-Content (Join-Path $evidence 'ffprobe.json')
    $metadata=$probe | ConvertFrom-Json
    $video=@($metadata.streams | Where-Object codec_type -eq 'video')
    if($video.Count -ne 1 -or [double]$metadata.format.duration -lt 5.95 -or [double]$metadata.format.duration -gt 6.05){throw 'Unexpected native video duration or stream count'}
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
    if(Get-Command LogExportUi -ErrorAction SilentlyContinue){try{LogExportUi}catch{}}
    throw
} finally {
    if($process -and !$process.HasExited){Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue}
}
