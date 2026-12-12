import { execFile } from "node:child_process";
import { promisify } from "node:util";
import { readFile, rename, rm, mkdtemp } from "node:fs/promises";
import { dirname, join } from "node:path";
import { performance } from "node:perf_hooks";
const exec=promisify(execFile);

export function irodoriArgs(text, profile={}, output, env=process.env) {
  if(typeof text!=="string" || !text.trim()) throw Error("Empty Irodori text");
  const model=profile.irodoriModel??"irodori-tts-v5-mf", voice=profile.voice??"none";
  const precision=env.IRODORI_CPU_PRECISION??"f32", threads=Number(env.IRODORI_CPU_THREADS??2);
  const seed=profile.seed??1, speed=profile.speedScale??1;
  if(!["irodori-tts-v5-mf","irodori-tts-v5"].includes(model)) throw Error("Invalid Irodori model");
  if(typeof voice!=="string" || (voice!=="none"&&!voice.endsWith(".voice.gguf"))) throw Error("Invalid Irodori voice");
  if(!["f32","bf16","int8"].includes(precision)) throw Error("Invalid Irodori precision");
  if(!Number.isInteger(threads)||threads<1||threads>64) throw Error("Invalid Irodori threads");
  if(!Number.isInteger(seed)||seed<0||seed>2147483647) throw Error("Invalid Irodori seed");
  if(!Number.isFinite(speed)||speed<0.5||speed>2) throw Error("Invalid Irodori speed");
  if(profile.instructions!==undefined&&(typeof profile.instructions!=="string"||!profile.instructions.trim())) throw Error("Invalid Irodori instructions");
  if(profile.voiceCaption!==undefined&&(model!=="irodori-tts-v5"||voice!=="none"||typeof profile.voiceCaption!=="string"||!profile.voiceCaption.trim())) throw Error("Irodori voiceCaption requires v5 and voice none");
  return ["say",model,"--threads",String(threads),"--precision",precision,"--voice",voice,"--seed",String(seed),"--speed",String(speed),...(profile.instructions?["--instructions",profile.instructions]:[]),...(profile.voiceCaption?["--voice-caption",profile.voiceCaption]:[]),"--text",text,"-o",output];
}
export function inspectWav(buf) {
  if(buf.length<44||buf.toString("ascii",0,4)!=="RIFF"||buf.toString("ascii",8,12)!=="WAVE") throw Error("Invalid Irodori WAV");
  let fmt,pcm;
  for(let o=12;o+8<=buf.length;){
    const tag=buf.toString("ascii",o,o+4), n=buf.readUInt32LE(o+4),start=o+8;
    if(start+n>buf.length) throw Error("Truncated Irodori WAV");
    if(tag==="fmt "&&n>=16) fmt=[buf.readUInt16LE(start),buf.readUInt16LE(start+2),buf.readUInt32LE(start+4),buf.readUInt16LE(start+14)];
    if(tag==="data") pcm=buf.subarray(start,start+n);
    o=start+n+(n%2);
  }
  if(!fmt||fmt.join(",")!=="1,1,48000,16"||!pcm||!pcm.length||pcm.length%2) throw Error("Expected 48kHz mono PCM16");
  let peak=0;for(let i=0;i<pcm.length;i+=2)peak=Math.max(peak,Math.abs(pcm.readInt16LE(i)));
  if(!peak)throw Error("Silent Irodori WAV");
  const duration=pcm.length/96000;
  if(duration>60.1)throw Error("Irodori WAV exceeds 60 seconds");
  return {duration,peak,sampleRate:48000};
}
export async function renderIrodori({text,profile={},output,env=process.env}){
  const dir=await mkdtemp(join(dirname(output),".irodori-")),temp=join(dir,"voice.wav"),started=performance.now();
  try{
    await exec(env.IRODORI_CPU_BIN||"irodori-cpu",irodoriArgs(text,profile,temp,env),{env,timeout:300000,maxBuffer:1024*1024,killSignal:"SIGKILL"});
    const info=inspectWav(await readFile(temp));await rename(temp,output);
    return {...info,elapsedSeconds:(performance.now()-started)/1000};
  }finally{await rm(dir,{recursive:true,force:true});}
}
