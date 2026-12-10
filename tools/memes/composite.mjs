import { spawnSync } from 'node:child_process';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const colors = { green:'0x00ff00', blue:'0x0000ff', red:'0xff0000', none:null };

export function composite({ background, foreground, output, color = 'green' }) {
  if (![background,foreground,output].every(x => typeof x === 'string' && x.length))
    throw new Error('Background, foreground and output paths are required');
  if (!Object.hasOwn(colors,color)) throw new Error('Unsupported chroma color');
  if (!output.endsWith('.mp4')) throw new Error('Output must be MP4');
  const [bg,fg,out] = [background,foreground,output].map(x => resolve(x));
  if (out === bg || out === fg) throw new Error('Output must not overwrite inputs');
  const key = colors[color] ? 'format=yuva420p,chromakey=' + colors[color] + ':0.3:0.08,' : '';
  const filter = '[0:v]scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,setsar=1[bg];' +
    '[1:v]' + key + 'scale=864:1536:force_original_aspect_ratio=decrease:force_divisible_by=2,setsar=1[fg];' +
    '[bg][fg]overlay=(W-w)/2:(H-h)/2:shortest=1:format=auto,format=yuv420p[v]';
  const result = spawnSync('ffmpeg',['-hide_banner','-loglevel','error','-nostdin','-n',
    '-filter_complex_threads','1','-stream_loop','-1','-i',bg,'-i',fg,
    '-filter_complex',filter,'-map','[v]','-map','1:a?',
    '-c:v','libx264','-preset','fast','-crf','20','-c:a','aac','-movflags','+faststart',out],
    { stdio:'ignore',timeout:300000 });
  if (result.error || result.status !== 0) throw new Error('FFmpeg composite failed');
  return out;
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  const [background,foreground,output,color] = process.argv.slice(2);
  try { composite({background,foreground,output,color}); console.log('Draft composite: OK'); }
  catch (err) { console.error(err.message); process.exitCode=1; }
}
