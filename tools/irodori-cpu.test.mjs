import {test} from "node:test";
import assert from "node:assert/strict";
import {mkdtemp,writeFile,readFile,rm} from "node:fs/promises";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {irodoriArgs,inspectWav,renderIrodori} from "./irodori-cpu.mjs";
import {validateAudio} from "./validate-audio.mjs";
const wav=Buffer.alloc(48);
wav.write("RIFF");wav.writeUInt32LE(40,4);wav.write("WAVEfmt ",8);wav.writeUInt32LE(16,16);wav.writeUInt16LE(1,20);wav.writeUInt16LE(1,22);wav.writeUInt32LE(48000,24);wav.writeUInt32LE(96000,28);wav.writeUInt16LE(2,32);wav.writeUInt16LE(16,34);wav.write("data",36);wav.writeUInt32LE(4,40);wav.writeInt16LE(1200,44);
test("literal text, safe default precision and options",()=>{
  const text="「テスト」; $(echo unsafe)",args=irodoriArgs(text,{seed:9,instructions:"ゆっくり",speedScale:1.2},"out.wav",{});
  assert.equal(args[args.indexOf("--text")+1],text);assert.equal(args[args.indexOf("--precision")+1],"f32");assert.equal(args[args.indexOf("--seed")+1],"9");
  assert.throws(()=>irodoriArgs("あ",{voiceCaption:"低い声"},"x",{}),/voiceCaption/);
  assert.throws(()=>irodoriArgs("あ",{seed:-1},"x",{}),/seed/);
  assert.throws(()=>irodoriArgs("あ",{},"x",{IRODORI_CPU_THREADS:"0"}),/threads/);
});
test("corrupt and silent WAV rejected",()=>{
  assert.equal(inspectWav(wav).peak,1200);assert.throws(()=>inspectWav(wav.subarray(0,46)),/Truncated/);
  const silent=Buffer.from(wav);silent.fill(0,44);assert.throws(()=>inspectWav(silent),/Silent/);
});
test("new and existing providers accepted",()=>{
  for(const provider of ["irodori-cpu","voicevox","voicevox-nemo","espeak-ng","piper-plus","none"]){const errors=[];validateAudio({tts:{provider}},new Set(),10,errors);assert.deepEqual(errors,[]);}
  const errors=[];validateAudio({tts:{provider:"typo"}},new Set(),10,errors);assert.equal(errors.length,1);
});
test("subprocess failure preserves prior file; success writes valid WAV",async()=>{
  const dir=await mkdtemp(join(tmpdir(),"irodori-test-"));
  try{
    const output=join(dir,"result.wav"),bin=join(dir,"fake.cjs");
    await writeFile(output,"keep");await assert.rejects(renderIrodori({text:"あ",output,env:{...process.env,IRODORI_CPU_BIN:join(dir,"missing")}}));assert.equal(await readFile(output,"utf8"),"keep");
    await writeFile(bin,"#!"+process.execPath+"\nrequire('fs').writeFileSync(process.argv.at(-1),Buffer.from('"+wav.toString("base64")+"','base64'));\n",{mode:0o755});
    assert.equal((await renderIrodori({text:"あ",output,env:{...process.env,IRODORI_CPU_BIN:bin}})).peak,1200);assert.deepEqual(await readFile(output),wav);
  }finally{await rm(dir,{recursive:true,force:true});}
});
