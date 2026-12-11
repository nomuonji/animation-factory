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
    # Official YMM4 FAQ: download the two resources from the original vendors
    # into the FFmpeg folder displayed by this pinned version. Do not publish
    # or repackage these binaries; use only in the disposable runner.
    Mark 'install official export resources'
    $ffdir=Join-Path $env:YMM4_PATH 'user/resource/ffmpeg'
    New-Item -ItemType Directory -Path $ffdir -Force | Out-Null
    $ffzip=Join-Path $root 'FFmpeg_exe_7_0_0_win64.zip'
    $ffstage=Join-Path $root 'ffmpeg-official'
    Invoke-WebRequest -Uri 'https://files.manjubox.net/FFmpeg_exe_7_0_0_win64.zip' -OutFile $ffzip -TimeoutSec 90
    $state.ffmpeg_archive_sha256=(Get-FileHash $ffzip -Algorithm SHA256).Hash
    Expand-Archive -LiteralPath $ffzip -DestinationPath $ffstage -Force
    $ffexe=@(Get-ChildItem $ffstage -Recurse -File -Filter ffmpeg.exe)
    if($ffexe.Count -ne 1){throw 'Expected a unique official FFmpeg executable'}
    Copy-Item (Join-Path $ffexe[0].DirectoryName '*') $ffdir -Recurse -Force
    $h264=Join-Path $root 'openh264-2.4.1-win64.dll.bz2'
    Invoke-WebRequest -Uri 'https://ciscobinary.openh264.org/openh264-2.4.1-win64.dll.bz2' -OutFile $h264 -TimeoutSec 90
    $state.openh264_archive_sha256=(Get-FileHash $h264 -Algorithm SHA256).Hash
    $seven=(Get-Command 7z -ErrorAction SilentlyContinue)
    $sevenPath=if($seven){$seven.Source}else{'C:\Program Files\7-Zip\7z.exe'}
    if(!(Test-Path $sevenPath)){throw '7-Zip not installed'}
    & $sevenPath e $h264 "-o$ffdir" -y
    $dll=Join-Path $ffdir 'openh264-2.4.1-win64.dll'
    if(!(Test-Path $dll)){throw 'Cisco OpenH264 DLL missing after extraction'}
    Move-Item $dll (Join-Path $ffdir 'libopenh264.dll') -Force
    Push-Location $ffdir
    try {
      & (Join-Path $ffdir 'ffmpeg.exe') -version | Set-Content (Join-Path $evidence 'official-ffmpeg-version.txt')
      & (Join-Path $ffdir 'ffmpeg.exe') -encoders | Set-Content (Join-Path $evidence 'official-ffmpeg-encoders.txt')
    }finally{Pop-Location}
    $state.ffmpeg_resources=@(Get-ChildItem $ffdir -File | Select-Object Name,Length)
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
    # Native dialogs may be absent from UI Automation. Use only YMM4-owned HWNDs.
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
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] public static extern bool IsWindowEnabled(IntPtr h);
  [DllImport("user32.dll")] public static extern int GetDlgCtrlID(IntPtr h);
  [DllImport("user32.dll")] public static extern IntPtr GetParent(IntPtr h);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [StructLayout(LayoutKind.Sequential)] public struct Point {public int X,Y;}
  [StructLayout(LayoutKind.Sequential)] public struct GuiThreadInfo {
    public uint cbSize,flags;public IntPtr hwndActive,hwndFocus,hwndCapture,hwndMenuOwner,hwndMoveSize,hwndCaret;public Rect rcCaret;
  }
  [DllImport("user32.dll")] static extern bool GetGUIThreadInfo(uint thread,ref GuiThreadInfo info);
  [DllImport("user32.dll")] public static extern IntPtr WindowFromPoint(Point p);
  public static IntPtr FocusedWindow(){
    var info=new GuiThreadInfo();info.cbSize=(uint)Marshal.SizeOf<GuiThreadInfo>();
    return GetGUIThreadInfo(0,ref info)?info.hwndFocus:IntPtr.Zero;
  }
  [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern int GetClassName(IntPtr h,StringBuilder s,int n);
  [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern int GetWindowText(IntPtr h,StringBuilder s,int n);
  [DllImport("user32.dll",EntryPoint="SendMessageTimeoutW",CharSet=CharSet.Unicode)] static extern IntPtr SendText(IntPtr h,uint msg,IntPtr wp,string lp,uint flags,uint ms,out IntPtr result);
  [DllImport("user32.dll",EntryPoint="SendMessageTimeoutW",CharSet=CharSet.Unicode)] static extern IntPtr ReadText(IntPtr h,uint msg,IntPtr wp,StringBuilder lp,uint flags,uint ms,out IntPtr result);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h,uint msg,IntPtr w,IntPtr l);
  [StructLayout(LayoutKind.Sequential)] public struct Rect {public int Left,Top,Right,Bottom;}
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h,out Rect r);
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h,IntPtr dc,uint flags);
  public static uint Pid(IntPtr h){uint p;GetWindowThreadProcessId(h,out p);return p;}
  public static string Class(IntPtr h){var s=new StringBuilder(256);GetClassName(h,s,256);return s.ToString();}
  public static string Title(IntPtr h){var s=new StringBuilder(512);GetWindowText(h,s,512);return s.ToString();}
  public static IntPtr[] Children(IntPtr h){var list=new List<IntPtr>();EnumChildWindows(h,(c,l)=>{list.Add(c);return true;},IntPtr.Zero);return list.ToArray();}
  public static IntPtr[] Dialogs(uint pid) {
    var result=new HashSet<IntPtr>();
    EnumProc check=(h,l)=>{if(Pid(h)==pid && IsWindowVisible(h) && Class(h)=="#32770")result.Add(h);return true;};
    EnumWindows((h,l)=>{check(h,l);if(Pid(h)==pid)EnumChildWindows(h,check,IntPtr.Zero);return true;},IntPtr.Zero);
    return new List<IntPtr>(result).ToArray();
  }
  public static bool IsFilename(IntPtr h,IntPtr root){
    if(Class(h)!="Edit")return false;
    int id=GetDlgCtrlID(h);
    if(id==1152)return true; // classic edt1
    for(IntPtr p=GetParent(h);p!=IntPtr.Zero && p!=root;p=GetParent(p)){
      if(GetDlgCtrlID(p)==1148 && (Class(p)=="ComboBoxEx32" || Class(p)=="ComboBox"))return true; // cmb13
    }
    return id==1001;
  }
  public static string SetAndRead(IntPtr h,string text){
    IntPtr r;
    if(SendText(h,0x000C,IntPtr.Zero,text,2,3000,out r)==IntPtr.Zero || r==IntPtr.Zero)throw new InvalidOperationException("WM_SETTEXT failed");
    return Read(h);
  }
  public static string Read(IntPtr h){
    IntPtr r;
    var buf=new StringBuilder(4096);
    if(ReadText(h,0x000D,(IntPtr)buf.Capacity,buf,2,3000,out r)==IntPtr.Zero)throw new InvalidOperationException("WM_GETTEXT failed");
    return buf.ToString();
  }
}
'@
    $nativeLog=Join-Path $evidence 'native-dialogs.jsonl'
    function ReadNativeDialogs([int]$pidToInspect,[string]$phase){
      foreach($hwnd in [YmmProbeWindows]::Dialogs([uint32]$pidToInspect)){
        $children=@(foreach($h in [YmmProbeWindows]::Children($hwnd)){
          if([YmmProbeWindows]::Pid($h) -eq $pidToInspect){
            @{hwnd=$h.ToInt64();id=[YmmProbeWindows]::GetDlgCtrlID($h);class=[YmmProbeWindows]::Class($h);text=[YmmProbeWindows]::Title($h);visible=[YmmProbeWindows]::IsWindowVisible($h);enabled=[YmmProbeWindows]::IsWindowEnabled($h)}
          }
        })
        $entry=@{phase=$phase;at=(Get-Date).ToString('o');title=[YmmProbeWindows]::Title($hwnd);hwnd=$hwnd.ToInt64();foreground=([YmmProbeWindows]::GetForegroundWindow() -eq $hwnd);enabled=[YmmProbeWindows]::IsWindowEnabled($hwnd);children=$children}
        $entry | ConvertTo-Json -Depth 6 -Compress | Add-Content $nativeLog -Encoding utf8
        $entry
      }
    }
    function DeclineAssociation([int]$pidToInspect,[string]$phase='startup'){
      $dialogs=@(ReadNativeDialogs $pidToInspect $phase)
      foreach($dialog in $dialogs){
        $messages=@($dialog.children | Where-Object {$_.class -eq 'Static' -and $_.visible -and $_.text -match '^The extension for YMM4 is not associated with YUUKURI MovieMaker4\.' -and $_.text -match 'Do you want to associate the following extensions' -and $_.text -match '\.ymmp: Project file' -and $_.text -match '\.ymmt: Template file' -and $_.text -match '\.ymme: Plugin file'})
        $no=@($dialog.children | Where-Object {$_.class -eq 'Button' -and $_.id -eq 7 -and $_.text -ceq '&No' -and $_.visible -and $_.enabled})
        if($dialog.title -ceq 'Confirm' -and $messages.Count -eq 1 -and $no.Count -eq 1){
          if(![YmmProbeWindows]::PostMessage([IntPtr][long]$no[0].hwnd,0x00F5,[IntPtr]::Zero,[IntPtr]::Zero)){throw 'Could not decline file association'}
          Write-Host 'Declined observed English file-association prompt'
        }elseif($dialog.title -ceq 'Notification'){
          $notices=@($dialog.children | Where-Object {$_.class -eq 'Static' -and $_.visible -and $_.text -match '^If you want to associate in the future, please click' -and $_.text -match 'Help \(H\).*Associate extension for YMM4.*Register' -and $_.text -match 'to register the file\.'})
          $ok=@($dialog.children | Where-Object {$_.class -eq 'Button' -and $_.id -eq 2 -and $_.text -ceq 'OK' -and $_.visible -and $_.enabled})
          if($notices.Count -eq 1 -and $ok.Count -eq 1){
            if(![YmmProbeWindows]::PostMessage([IntPtr][long]$ok[0].hwnd,0x00F5,[IntPtr]::Zero,[IntPtr]::Zero)){throw 'Could not close file-association information'}
            Write-Host 'Closed observed informational file-association notification'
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
          $nativeConnection=Get-Content $connectionPath -Raw | ConvertFrom-Json
          $base=[uri]$nativeConnection.api_base
          if(!$base.IsLoopback -or $base.Scheme -ne 'http' -or !$nativeConnection.token){throw 'Invalid local connection'}
          $nativeHeaders=@{'X-Ymm4-Token'=$nativeConnection.token}
          $status=Invoke-RestMethod -Uri "$($nativeConnection.api_base)/status" -Headers $nativeHeaders -TimeoutSec 5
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
        try{InspectStartup $process.Id;DeclineAssociation $process.Id}catch{$state.ui_error_type=$_.Exception.GetType().Name}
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
    $until=(Get-Date).AddSeconds(80)
    $quietSince=$null
    $editorReady=$false
    do {
      InspectStartup $process.Id
      DeclineAssociation $process.Id
      $nativeBlockers=@([YmmProbeWindows]::Dialogs([uint32]$process.Id))
      $cond=[System.Windows.Automation.PropertyCondition]::new(
        [System.Windows.Automation.AutomationElement]::ProcessIdProperty,$process.Id)
      $windows=@($desktop.FindAll([System.Windows.Automation.TreeScope]::Children,$cond))
      $blockers=@($windows | Where-Object {$_.Current.Name -match 'AboutViewModel|UpdateNotiferViewModel|Starting YukkuriMovieMaker'})
      if($blockers.Count -eq 0 -and $nativeBlockers.Count -eq 0 -and @($windows | Where-Object {$_.Current.Name -eq 'YukkuriMovieMaker v4.57.0.1 Lite'}).Count -eq 1){
        if(!$quietSince){$quietSince=Get-Date}
        if(((Get-Date)-$quietSince).TotalSeconds -ge 12){$editorReady=$true;break}
      }else{$quietSince=$null}
      Start-Sleep -Milliseconds 800
    }while((Get-Date) -lt $until)
    if(!$editorReady){throw 'Main editor still blocked or not visible'}
    Mark 'verify authentication'
    $bad=@{'X-Ymm4-Token'=('x' * $nativeConnection.token.Length)}
    $denied=Invoke-WebRequest -Uri "$($nativeConnection.api_base)/status" -Headers $bad -SkipHttpErrorCheck -TimeoutSec 5
    if($denied.StatusCode -ne 401){throw 'Bad token was not rejected'}
    function Api($method,$path,$body=$null){
      $p=@{Method=$method;Uri="$($nativeConnection.api_base)/$path";Headers=$nativeHeaders;TimeoutSec=30}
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
    $state.profile=if($env:YMM4_PROBE_PROFILE -in @('baseline','craft','production','skit','broadcast')){$env:YMM4_PROBE_PROFILE}else{'stage'}
    if($state.profile -eq 'stage'){
      . (Join-Path $PSScriptRoot 'stage.ps1')
    }elseif($state.profile -eq 'broadcast'){
      . (Join-Path $PSScriptRoot 'broadcast.ps1')
    }elseif($state.profile -eq 'skit'){
      . (Join-Path $PSScriptRoot 'skit.ps1')
    }elseif($state.profile -eq 'production'){
      . (Join-Path $PSScriptRoot 'production.ps1')
    }else{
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
    # Keep the original reproducible smoke fixture available explicitly.
    if($state.profile -eq 'craft'){
      Mark 'native text styling and motion'
      function Item([string]$id){
        $matches=@((Api GET 'items').items | Where-Object item_id -eq $id)
        if($matches.Count -ne 1){throw 'Expected exactly one live item ID'}
        return $matches[0]
      }
      function Style([string]$id,[string]$prop,[string]$value){
        $item=Item $id
        $result=Api POST 'items/prop' @{item_id=$id;expected_revision=$item.revision;prop=$prop;value=$value}
        if(!$result.verified){throw "Style not verified: $prop"}
        $result | ConvertTo-Json -Depth 10 -Compress | Add-Content (Join-Path $evidence 'style.jsonl')
      }
      function Key([string]$id,[string]$prop,[int]$at,[double]$value){
        $item=Item $id
        $result=Api POST 'items/keyframe' @{item_id=$id;expected_revision=$item.revision;expected_timeline_id=$items.timeline_id;prop=$prop;at=$at;value=$value;action='set'}
        $result | ConvertTo-Json -Depth 12 -Compress | Add-Content (Join-Path $evidence 'motion-edits.jsonl')
      }
      $hero=$expected[1].item_id
      if(!$hero -or !$items.timeline_id){throw 'Missing item/timeline identity'}
      $inventory=Api GET "items/keyframes?item_id=$hero"
      $inventory | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $evidence 'animation-inventory.json')
      Style $hero 'Bold' 'True'
      Key $hero 'FontSize' 0 112
      Key $hero 'X' 0 -460
      Mark 'native effect inventory'
      $effectList=Api GET 'effects/list'
      $effectList | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $evidence 'effects-list.json')
      # The previous live readback identified the actual native type.
      # Pass its fully qualified name to avoid substring collisions.
      $effectName='YukkuriMovieMaker.Project.Effects.HalfToneShadowEffect'
      if(@($effectList.effects | Where-Object {$_.fullName -ceq 'HalfToneShadowEffect'}).Count -ne 1){throw 'Observed built-in effect not discoverable'}
      $effectResult=Api POST 'items/effect/video' @{frame=$fps;layer=0;effect=$effectName}
      $effectRead=Api GET "items/effects?frame=$fps&layer=0"
      $effectRead | ConvertTo-Json -Depth 30 | Set-Content (Join-Path $evidence 'effect-readback.json')
      $attached=@($effectRead.effects.VideoEffects | Where-Object {$_.fullType -ceq $effectName})
      if($attached.Count -ne 1){throw 'Exact native effect attachment not verified'}
      $state.native_effect_attached=$effectName
      Mark 'save native editable project'
      $baseProject=Join-Path $evidence 'base.ymmp'
      $saveResult=Api POST 'project/save-as' @{path=$baseProject;overwrite=$false}
      $saveResult | ConvertTo-Json -Depth 10 | Set-Content (Join-Path $evidence 'save-project-result.json')
      if(!(Test-Path $baseProject)){throw 'Native Save As did not create editable project'}
      $rawProject=Get-Content $baseProject -Raw | ConvertFrom-Json -AsHashtable -Depth 100
      # Find the text item in the host's own serialization instead of
      # constructing a guessed project or redistributing host code.
      function FindTextItem($node){
        if($node -is [System.Collections.IDictionary]){
          if($node['Text'] -ceq 'クラウド編集' -and $node['$type'] -match 'Project.Items.TextItem' -and $node['Frame'] -eq $fps){,$node;return}
          foreach($k in @($node.Keys)){FindTextItem $node[$k]}
        }elseif($node -is [array]){
          foreach($child in $node){FindTextItem $child}
        }
      }
      $nativeItems=@(FindTextItem $rawProject)
      if($nativeItems.Count -ne 1){throw 'Could not uniquely identify saved native text item'}
      $textItem=$nativeItems[0]
      if(!$textItem['X'] -or $textItem['X']['Values'].Count -ne 1 -or $textItem['X']['Values'][0]['Value'] -ne -460){throw 'Unexpected saved native animation schema'}
      # YMM4's standard linear movement uses two native endpoint values.
      # No inserted shared midpoint is required for this test.
      $x=$textItem['X']
      $x['Values']=@(@{Value=-460.0},@{Value=180.0})
      $x['AnimationType']='直線移動'
      $fx=@($textItem['VideoEffects'] | Where-Object {$_['$type'] -match '^YukkuriMovieMaker\.Project\.Effects\.HalfToneShadowEffect,'})
      if($fx.Count -ne 1){throw 'Exact saved native effect not found'}
      $fx[0]['X']['Values'][0]['Value']=32.0
      $fx[0]['Y']['Values'][0]['Value']=28.0
      $fx[0]['Color']='#FF00D8FF'
      $fx[0]['Distance']['Values'][0]['Value']=8.0
      $state.motion_mode='native-project-linear'
      $newProject=Join-Path $evidence 'craft.ymmp'
      $rawProject | ConvertTo-Json -Depth 100 | Set-Content $newProject -Encoding utf8
      Mark 'open native animated project'
      $openResult=Api POST 'project/open' @{path=$newProject;force=$false}
      $openResult | ConvertTo-Json -Depth 10 | Set-Content (Join-Path $evidence 'open-project-result.json')
      $after=Api GET 'items'
      $after | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $evidence 'animated-items.json')
      $moved=@($after.items | Where-Object {$_.text -ceq 'クラウド編集' -and $_.frame -eq $fps})
      if($moved.Count -ne 1 -or $moved[0].length -ne 5*$fps){throw 'Animated project did not open with expected caption'}
      # This MCP's inventory reader rejects the legitimate two-endpoint
      # layout (no intermediate points). Record its response, but verify
      # the actual host serialization and the decoded movement instead.
      $curve=Invoke-RestMethod -Uri "$($nativeConnection.api_base)/items/keyframes?item_id=$($moved[0].item_id)&prop=X" -Headers $nativeHeaders -TimeoutSec 15
      $curve | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $evidence 'motion-readback.json')
      if($curve.success -eq $false -and $curve.error_code -ne 'ANIMATION_INVENTORY_INCOMPLETE'){throw "Unexpected animation inspection failure: $($curve.error_code)"}
      # A linear two-value animation can have no explicit intermediate frames.
      # Re-save and verify both endpoints and interpolation survived import.
      $roundtrip=Join-Path $evidence 'craft-roundtrip.ymmp'
      $null=Api POST 'project/save-as' @{path=$roundtrip;overwrite=$false}
      if(!(Test-Path $roundtrip)){throw 'Animated project roundtrip missing'}
      $roundtripDoc=Get-Content $roundtrip -Raw | ConvertFrom-Json -AsHashtable -Depth 100
      $saved=@(FindTextItem $roundtripDoc)
      if($saved.Count -ne 1 -or $saved[0]['X']['AnimationType'] -ne '直線移動' -or $saved[0]['X']['Values'].Count -ne 2 -or $saved[0]['X']['Values'][0]['Value'] -ne -460 -or $saved[0]['X']['Values'][1]['Value'] -ne 180){throw 'Native animated project roundtrip mismatch'}
      $savedFx=@($saved[0]['VideoEffects'] | Where-Object {$_['$type'] -match '^YukkuriMovieMaker\.Project\.Effects\.HalfToneShadowEffect,'})
      if($savedFx.Count -ne 1 -or $savedFx[0]['Color'] -ne '#FF00D8FF' -or $savedFx[0]['X']['Values'][0]['Value'] -ne 32 -or $savedFx[0]['Y']['Values'][0]['Value'] -ne 28 -or !$saved[0]['Bold'] -or $saved[0]['FontSize']['Values'][0]['Value'] -ne 112){throw 'Native style/effect roundtrip mismatch'}
      $state.native_motion_verified=$true
    }
    }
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
      $job=Invoke-RestMethod -Uri "$($nativeConnection.api_base)/jobs/$jobId" -Headers $nativeHeaders -TimeoutSec 15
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
          DeclineAssociation $process.Id 'export-menu'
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
      $until=(Get-Date).AddSeconds(30)
      $save=[IntPtr]::Zero
      $edit=[IntPtr]::Zero
      $saveButton=[IntPtr]::Zero
      $dialogLog=Join-Path $evidence 'save-dialog-native.jsonl'
      function SaveWindowEvidence($hwnd,$filename){
        try {
          $rect=[YmmProbeWindows+Rect]::new()
          if(![YmmProbeWindows]::GetWindowRect($hwnd,[ref]$rect)){return}
          $w=$rect.Right-$rect.Left;$h=$rect.Bottom-$rect.Top
          if($w -lt 1 -or $h -lt 1 -or $w -gt 4096 -or $h -gt 4096){return}
          $bmp=[System.Drawing.Bitmap]::new($w,$h)
          $g=[System.Drawing.Graphics]::FromImage($bmp)
          try {
            $dc=$g.GetHdc()
            try {$ok=[YmmProbeWindows]::PrintWindow($hwnd,$dc,2)}finally{$g.ReleaseHdc($dc)}
            if($ok){$bmp.Save((Join-Path $evidence $filename),[System.Drawing.Imaging.ImageFormat]::Png)}
          }finally{$g.Dispose();$bmp.Dispose()}
        }catch{Write-Host "Window capture failed: $($_.Exception.GetType().Name)"}
      }
      do {
        DeclineAssociation $process.Id 'save-dialog'
        $candidates=@()
        foreach($hwnd in [YmmProbeWindows]::Dialogs([uint32]$process.Id)){
          $title=[YmmProbeWindows]::Title($hwnd)
          $children=@([YmmProbeWindows]::Children($hwnd) | Where-Object {[YmmProbeWindows]::Pid($_) -eq $process.Id})
          $info=@(foreach($h in $children){
            @{hwnd=$h.ToInt64();id=[YmmProbeWindows]::GetDlgCtrlID($h);class=[YmmProbeWindows]::Class($h);text=[YmmProbeWindows]::Title($h);visible=[YmmProbeWindows]::IsWindowVisible($h);enabled=[YmmProbeWindows]::IsWindowEnabled($h)}
          })
          @{title=$title;hwnd=$hwnd.ToInt64();enabled=[YmmProbeWindows]::IsWindowEnabled($hwnd);foreground=([YmmProbeWindows]::GetForegroundWindow() -eq $hwnd);children=$info} | ConvertTo-Json -Depth 5 -Compress | Add-Content $dialogLog -Encoding utf8
          if($title -notmatch '^(Save As|名前を付けて保存)$' -or ![YmmProbeWindows]::IsWindowEnabled($hwnd)){continue}
          $available=@($children | Where-Object {[YmmProbeWindows]::IsWindowVisible($_) -and [YmmProbeWindows]::IsWindowEnabled($_)})
          $edits=@($available | Where-Object {[YmmProbeWindows]::IsFilename($_,$hwnd)})
          $buttons=@($available | Where-Object {[YmmProbeWindows]::Class($_) -eq 'Button' -and [YmmProbeWindows]::GetDlgCtrlID($_) -eq 1 -and [YmmProbeWindows]::Title($_) -match '^(&?Save|保存(\(&S\))?)$'})
          if($edits.Count -eq 1 -and $buttons.Count -eq 1){$candidates+=@{dialog=$hwnd;edit=$edits[0];button=$buttons[0]}}
        }
        if($candidates.Count -eq 1){
          $save=$candidates[0].dialog
          $edit=$candidates[0].edit
          $saveButton=$candidates[0].button
          break
        }
        Start-Sleep -Milliseconds 700
      }while((Get-Date) -lt $until)
      if($save -eq [IntPtr]::Zero){
        foreach($hwnd in [YmmProbeWindows]::Dialogs([uint32]$process.Id)){SaveWindowEvidence $hwnd ("dialog-"+$hwnd.ToInt64()+".png")}
        if(Test-Path $dialogLog){Get-Content $dialogLog -Tail 2 | Write-Host}
        throw 'Native Win32 Save As controls unavailable or blocked by another dialog'
      }
      function ClickNative($hwnd){
        if([YmmProbeWindows]::Pid($hwnd) -ne $process.Id -or ![YmmProbeWindows]::IsWindowEnabled($hwnd) -or ![YmmProbeWindows]::IsWindowVisible($hwnd)){throw 'Unsafe native control target'}
        $rect=[YmmProbeWindows+Rect]::new()
        if(![YmmProbeWindows]::GetWindowRect($hwnd,[ref]$rect)){throw 'Cannot read native control bounds'}
        $point=[YmmProbeWindows+Point]::new()
        $point.X=[int](($rect.Left+$rect.Right)/2)
        $point.Y=[int](($rect.Top+$rect.Bottom)/2)
        if([YmmProbeWindows]::WindowFromPoint($point) -ne $hwnd){throw 'Native control is occluded'}
        if(![YmmProbeMouse]::SetCursorPos($point.X,$point.Y)){throw 'Cannot focus native control'}
        [YmmProbeMouse]::mouse_event(2,0,0,0,[UIntPtr]::Zero)
        [YmmProbeMouse]::mouse_event(4,0,0,0,[UIntPtr]::Zero)
        Start-Sleep -Milliseconds 150
      }
      if($mp4 -notmatch '^[A-Za-z]:\\[A-Za-z0-9_.\\-]+\.mp4$'){throw 'Probe output path not safe for keyboard entry'}
      ClickNative $edit
      if([YmmProbeWindows]::GetForegroundWindow() -ne $save -or [YmmProbeWindows]::FocusedWindow() -ne $edit){throw 'Filename input does not have focus'}
      [System.Windows.Forms.SendKeys]::SendWait('^a')
      [System.Windows.Forms.SendKeys]::SendWait($mp4)
      Start-Sleep -Milliseconds 300
      if([YmmProbeWindows]::Read($edit) -cne $mp4){throw 'Keyboard save path readback mismatch'}
      Write-Host 'Native keyboard save filename readback verified'
      SaveWindowEvidence $save 'save-path-verified.png'
      ClickNative $saveButton
      Mark 'native UI encoding'
      $until=(Get-Date).AddSeconds($(if($state.profile -in @('skit','broadcast','stage')){360}else{150}))
      $previous=-1
      $stable=0
      $unlocked=$false
      $lastEncodingScan=(Get-Date).AddSeconds(-10)
      do {
        Start-Sleep -Seconds 2
        if(((Get-Date)-$lastEncodingScan).TotalSeconds -ge 5){
          $lastEncodingScan=Get-Date
          DeclineAssociation $process.Id 'encoding'
          $dialogs=@(ReadNativeDialogs $process.Id 'encoding-after-known-prompts')
          if($dialogs.Count -gt 0){Write-Host ('Encoding dialogs: '+(($dialogs | ForEach-Object {$_.title}) -join ', '))}
        }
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
      if(!$unlocked -or $stable -lt 3 -or !(Test-Path $mp4)){
        foreach($hwnd in [YmmProbeWindows]::Dialogs([uint32]$process.Id)){SaveWindowEvidence $hwnd ("encoding-dialog-"+$hwnd.ToInt64()+".png")}
        $state.output_exists=Test-Path $mp4
        $state.output_files=@(Get-ChildItem -Path $evidence -File | Select-Object Name,Length)
        $ffdir=Join-Path $env:YMM4_PATH 'user/resource/ffmpeg'
        $state.ffmpeg_resources=@(Get-ChildItem -Path $ffdir -File -ErrorAction SilentlyContinue | Select-Object Name,Length)
        if(Test-Path $nativeLog){Get-Content $nativeLog -Tail 3 | Write-Host}
        throw 'Native UI export did not produce a stable file'
      }
    }elseif($job.status -ne 'completed' -or !(Test-Path $mp4)){
      throw "Native MP4 export failed: $($job.status) $($job.error_code)"
    }
    Mark 'decode and verify visual change'
    # The official encoder installed above is not in PATH, and its archive
    # does not include ffprobe. Use the known binary for full decoding,
    # inspect input stream metadata and count the actual decoded frames.
    $qaFfmpeg=Join-Path $env:YMM4_PATH 'user/resource/ffmpeg/ffmpeg.exe'
    if(!(Test-Path $qaFfmpeg)){throw 'Official FFmpeg executable unavailable for QA'}
    $decodeLog=Join-Path $evidence 'decode.log'
    $progressLog=Join-Path $evidence 'decode-progress.txt'
    & $qaFfmpeg -hide_banner -v info -xerror -nostats -progress pipe:1 -i $mp4 -map 0:v:0 -map 0:a:0 -f null NUL 2> $decodeLog | Set-Content $progressLog
    if($LASTEXITCODE -ne 0){throw 'Full media decode failed'}
    $meta=Get-Content $decodeLog -Raw
    $progress=Get-Content $progressLog -Raw
    if($meta -notmatch 'Duration:\s*(\d{2}):(\d{2}):(\d{2}\.\d+)'){throw 'No decoded input duration'}
    $seconds=3600*[int]$Matches[1]+60*[int]$Matches[2]+[double]::Parse($Matches[3],[Globalization.CultureInfo]::InvariantCulture)
    $targetSeconds=if($state.profile -in @('skit','broadcast','stage')){$state.expected_duration_seconds}else{6}
    $targetFrames=if($state.profile -in @('skit','broadcast','stage')){$state.expected_frames}else{360}
    $targetWidth=if($state.profile -in @('skit','broadcast','stage')){$state.expected_width}else{1920}
    $targetHeight=if($state.profile -in @('skit','broadcast','stage')){$state.expected_height}else{1080}
    $targetFps=if($state.profile -in @('skit','broadcast','stage')){$state.expected_fps}else{60}
    if([math]::Abs($seconds-$targetSeconds) -gt 0.10){throw "Decoded duration $seconds differs from $targetSeconds"}
    # Input and output use the same stream numbers; only inspect the input header.
    $inputMeta=($meta -split 'Stream mapping:',2)[0]
    $videoLines=@($inputMeta -split '\r?\n' | Where-Object {$_ -match '^\s*Stream #0:\d+.*Video:'})
    if($videoLines.Count -ne 1 -or $videoLines[0] -notmatch "Video: h264.*${targetWidth}x${targetHeight}.*$targetFps fps"){throw 'Unexpected decoded input video format'}
    if($inputMeta -notmatch 'Stream #0:\d+.*Audio: aac'){throw 'Expected AAC stream not found'}
    $frameMatches=[regex]::Matches($progress,'(?m)^frame=\s*(\d+)\s*$')
    if($frameMatches.Count -eq 0 -or [int]$frameMatches[$frameMatches.Count-1].Groups[1].Value -ne $targetFrames -or $progress -notmatch '(?m)^progress=end\s*$'){throw "Full decoder did not report $targetFrames frames and completion"}
    & $qaFfmpeg -v error -xerror -ss 0.5 -i $mp4 -map 0:v:0 -frames:v 1 -y (Join-Path $evidence 'first.png')
    & $qaFfmpeg -v error -xerror -ss 1.5 -i $mp4 -map 0:v:0 -frames:v 1 -y (Join-Path $evidence 'second.png')
    $firstHash=(Get-FileHash (Join-Path $evidence 'first.png')).Hash
    $secondHash=(Get-FileHash (Join-Path $evidence 'second.png')).Hash
    if($firstHash -eq $secondHash){throw 'Native text change not visible in decoded frames'}
    $state.qa=@{width=$targetWidth;height=$targetHeight;fps=$targetFps;duration_seconds=$seconds;decoded_frames=$targetFrames;video_codec='h264';audio_codec='aac';first_frame_sha256=$firstHash;second_frame_sha256=$secondHash;full_decode=$true}
    if($state.profile -eq 'craft'){
      Mark 'verify same-caption motion in rendered frames'
      & $qaFfmpeg -v error -xerror -ss 1.25 -i $mp4 -map 0:v:0 -frames:v 1 -y (Join-Path $evidence 'motion-start.png')
      & $qaFfmpeg -v error -xerror -ss 2.75 -i $mp4 -map 0:v:0 -frames:v 1 -y (Join-Path $evidence 'motion-middle.png')
      # Read foreground bounds from rendered pixels, rather than merely
      # comparing encoded file hashes or trusting successful API responses.
      Add-Type -AssemblyName System.Drawing
      function ForegroundBounds([string]$p){
        $bmp=[System.Drawing.Bitmap]::new($p)
        try{
          $min=$bmp.Width;$max=-1;$n=0;$cyan=0
          for($y=0;$y -lt $bmp.Height;$y+=3){
            for($x=0;$x -lt $bmp.Width;$x+=3){
              $pixel=$bmp.GetPixel($x,$y)
              if($pixel.R -lt 80 -and $pixel.G -gt 100 -and $pixel.B -gt 150){$cyan++}
              if($pixel.R -gt 180 -and $pixel.G -gt 180 -and $pixel.B -gt 180){
                $min=[math]::Min($min,$x);$max=[math]::Max($max,$x);$n++
              }
            }
          }
          if($n -lt 20){throw 'No visible text foreground in motion sample'}
          return @{left=$min;right=$max;center=($min+$max)/2;pixels=$n;cyan_pixels=$cyan}
        }finally{$bmp.Dispose()}
      }
      $start=ForegroundBounds (Join-Path $evidence 'motion-start.png')
      $middle=ForegroundBounds (Join-Path $evidence 'motion-middle.png')
      $state.qa.motion=@{start=$start;middle=$middle;shift_px=($middle.center-$start.center)}
      if($state.qa.motion.shift_px -lt 120){throw 'Rendered caption did not move sufficiently to the right'}
      if($start.cyan_pixels -lt 10 -or $middle.cyan_pixels -lt 10){throw 'Configured cyan native shadow is not visible in output pixels'}
    }
    if($state.profile -eq 'production'){
      Test-ProductionRender
    }elseif($state.profile -eq 'skit'){
      Test-SkitRender
    }elseif($state.profile -eq 'broadcast'){
      Test-BroadcastRender
    }elseif($state.profile -eq 'stage'){
      Test-StageRender
    }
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
