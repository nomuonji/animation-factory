import { mkdir, writeFile } from "node:fs/promises";
import { join } from "node:path";
import { pathToFileURL } from "node:url";
import { performance } from "node:perf_hooks";
import { renderIrodori } from "./irodori-cpu.mjs";

export const samples = [
  { name: "calm", text: "明日の予定を確認しましょう。まず、今日できることから始めます。" },
  { name: "surprise", text: "えっ、そんなことあるんですか？ それは予想外でした。" }
];

export function inspectPcmWave(buf) {
  if (buf.length < 44 || buf.toString("ascii", 0, 4) !== "RIFF" || buf.toString("ascii", 8, 12) !== "WAVE")
    throw Error("Invalid WAV");
  let fmt, data;
  for (let pos = 12; pos + 8 <= buf.length;) {
    const tag = buf.toString("ascii", pos, pos + 4), size = buf.readUInt32LE(pos + 4), start = pos + 8;
    if (start + size > buf.length) throw Error("Truncated WAV");
    if (tag === "fmt " && size >= 16)
      fmt = { encoding: buf.readUInt16LE(start), channels: buf.readUInt16LE(start + 2), sampleRate: buf.readUInt32LE(start + 4), bits: buf.readUInt16LE(start + 14) };
    if (tag === "data") data = buf.subarray(start, start + size);
    pos = start + size + (size % 2);
  }
  if (!fmt || fmt.encoding !== 1 || fmt.bits !== 16 || !fmt.channels || !fmt.sampleRate ||
      !data?.length || data.length % (2 * fmt.channels)) throw Error("Expected PCM16 WAV");
  let peak = 0;
  for (let i = 0; i < data.length; i += 2) peak = Math.max(peak, Math.abs(data.readInt16LE(i)));
  if (!peak) throw Error("Silent WAV");
  return { sampleRate: fmt.sampleRate, channels: fmt.channels, duration: data.length / (2 * fmt.channels * fmt.sampleRate), peak };
}

async function request(url, options = {}) {
  const response = await fetch(url, { ...options, signal: AbortSignal.timeout(180000) });
  if (!response.ok) throw Error(`${url}: HTTP ${response.status}`);
  return response;
}

export function selectStyle(speakers, name) {
  const speaker = speakers.find(s => s.name === name);
  const style = speaker?.styles?.find(s => s.name === "ノーマル") ?? speaker?.styles?.[0];
  if (!style || !Number.isInteger(style.id)) throw Error(`Missing speaker: ${name}`);
  return { speaker: speaker.name, style: style.name, id: style.id };
}

export async function renderEngineSample({ baseUrl, styleId, text, output }) {
  const started = performance.now();
  const queryUrl = new URL("/audio_query", baseUrl);
  queryUrl.searchParams.set("speaker", String(styleId));
  queryUrl.searchParams.set("text", text);
  const query = await (await request(queryUrl, { method: "POST" })).json();
  const synthesisUrl = new URL("/synthesis", baseUrl);
  synthesisUrl.searchParams.set("speaker", String(styleId));
  const response = await request(synthesisUrl, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(query) });
  const wav = Buffer.from(await response.arrayBuffer());
  const info = inspectPcmWave(wav);
  await writeFile(output, wav);
  return { ...info, elapsedSeconds: (performance.now() - started) / 1000 };
}

async function main(provider, root) {
  if (!["irodori", "voicevox", "nemo"].includes(provider)) throw Error("Use irodori, voicevox or nemo");
  const dir = join(root, provider);
  await mkdir(dir, { recursive: true });
  const baseUrl = process.env.VOICEVOX_URL ?? "http://127.0.0.1:50021";
  let version, style;
  if (provider !== "irodori") {
    version = await (await request(new URL("/version", baseUrl))).json();
    const speakers = await (await request(new URL("/speakers", baseUrl))).json();
    style = selectStyle(speakers, provider === "voicevox" ? "ずんだもん" : "女性1");
  }
  const results = [];
  for (const [index, sample] of samples.entries()) {
    const output = join(dir, sample.name + ".wav");
    const result = provider === "irodori"
      ? await renderIrodori({ text: sample.text, profile: { seed: index + 17 }, output })
      : await renderEngineSample({ baseUrl, styleId: style.id, text: sample.text, output });
    results.push({ ...sample, ...result, realtimeFactor: result.duration / result.elapsedSeconds });
  }
  const credit = provider === "voicevox" ? "VOICEVOX:ずんだもん" : provider === "nemo" ? "VOICEVOX Nemo:女性1 (CV:ぬっぴぃ)" : "Irodori-TTS via irodori-cpu";
  const report = { provider, version: version ?? "irodori-cpu 0.1.1", style, credit, samples: results,
    method: "Same plain text. Query and synthesis time for VOICEVOX; process startup included for Irodori. Different voices and sample rates. No subjective quality rating." };
  await writeFile(join(dir, "report.json"), JSON.stringify(report, null, 2));
  await writeFile(join(dir, "CREDITS.txt"), credit + "\n");
  console.log(JSON.stringify(report));
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href)
  await main(process.argv[2], process.argv[3] ?? "outputs/speech-compare");
