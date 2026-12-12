import {mkdir,writeFile} from "node:fs/promises";
import {join} from "node:path";
import {renderIrodori} from "./irodori-cpu.mjs";
import {buildAudio} from "./audio-pipeline.mjs";
const dir=process.argv[2]??"outputs/irodori-smoke";
await mkdir(dir,{recursive:true});
const samples=[
  {name:"calm",text:"明日の予定を確認しましょう。まず、今日できることから始めます。",profile:{seed:17,instructions:"落ち着いて、自然な会話のように話す"}},
  {name:"surprise",text:"えっ、そんなことあるんですか？ [笑い] それは予想外でした。",profile:{seed:42,instructions:"驚いた後、楽しそうに笑う"}}
];
const results=[];
for(const s of samples){const result=await renderIrodori({...s,output:join(dir,s.name+".wav")});results.push({name:s.name,...result,realtimeFactor:result.duration/result.elapsedSeconds});}
const mix=await buildAudio({cacheDir:dir,production:{meta:{duration:40},events:[{kind:"dialogue.say",actor:"a",text:samples[0].text,at:0},{kind:"dialogue.say",actor:"b",text:samples[1].text,at:18}],audio:{tts:{provider:"irodori-cpu",actors:{a:samples[0].profile,b:samples[1].profile}}}}});
await writeFile(join(dir,"report.json"),JSON.stringify({samples:results,mix,quality:"not listened to",baseline:"not measured"},null,2));
console.log(JSON.stringify(results));
