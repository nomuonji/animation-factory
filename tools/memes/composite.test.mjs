import test from 'node:test';
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdtemp,rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { composite } from './composite.mjs';

function run(command,args) {
  const result=spawnSync(command,args,{maxBuffer:16*1024*1024,timeout:30000});
  assert.equal(result.status,0,result.stderr?.toString()); return result.stdout;
}
test('chroma key produces visible foreground and removes green on a real vertical video', async () => {
  const dir=await mkdtemp(join(tmpdir(),'gsm-composite-'));
  try {
    const bg=join(dir,'bg.mp4'),fg=join(dir,'fg.mp4'),output=join(dir,'out.mp4');
    for(const [input,path] of [
      ['color=c=blue:s=180x320:d=0.5:r=12',bg],
      ['color=c=0x00ff00:s=160x120:d=0.5:r=12,drawbox=x=40:y=30:w=80:h=60:color=red:t=fill',fg]
    ]) run('ffmpeg',['-v','error','-f','lavfi','-i',input,'-c:v','libx264','-pix_fmt','yuv420p',path]);
    composite({background:bg,foreground:fg,output});
    const probe=JSON.parse(run('ffprobe',['-v','error','-show_entries','stream=width,height:format=duration','-of','json',output]));
    assert.equal(probe.streams[0].width,1080);assert.equal(probe.streams[0].height,1920);
    assert.ok(Number(probe.format.duration)>=0.4 && Number(probe.format.duration)<=0.6);
    const frame=run('ffmpeg',['-v','error','-i',output,'-frames:v','1','-f','rawvideo','-pix_fmt','rgb24','-']);
    const rgb=(x,y)=>[...frame.subarray((y*1080+x)*3,(y*1080+x)*3+3)];
    const [r,g,b]=rgb(540,960);assert.ok(r>200&&g<40&&b<40,'foreground missing');
    const [r2,g2,b2]=rgb(200,800);assert.ok(r2<40&&g2<40&&b2>200,'chroma not removed');
    assert.throws(()=>composite({background:bg,foreground:fg,output:bg}),/overwrite/);
  } finally {await rm(dir,{recursive:true,force:true});}
});
