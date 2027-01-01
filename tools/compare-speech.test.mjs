import test from "node:test";
import assert from "node:assert/strict";
import { inspectPcmWave, selectStyle } from "./compare-speech.mjs";

function wave(samples, rate = 24000) {
  const b = Buffer.alloc(44 + samples.length * 2);
  b.write("RIFF", 0); b.writeUInt32LE(b.length - 8, 4); b.write("WAVEfmt ", 8);
  b.writeUInt32LE(16, 16); b.writeUInt16LE(1, 20); b.writeUInt16LE(1, 22);
  b.writeUInt32LE(rate, 24); b.writeUInt32LE(rate * 2, 28);
  b.writeUInt16LE(2, 32); b.writeUInt16LE(16, 34);
  b.write("data", 36); b.writeUInt32LE(samples.length * 2, 40);
  samples.forEach((n, i) => b.writeInt16LE(n, 44 + i * 2));
  return b;
}
test("duration and peak use PCM data, reject silence and truncation", () => {
  assert.deepEqual(inspectPcmWave(wave([0, -1234], 2)), { sampleRate: 2, channels: 1, duration: 1, peak: 1234 });
  assert.throws(() => inspectPcmWave(wave([0, 0])), /Silent/);
  assert.throws(() => inspectPcmWave(wave([100]).subarray(0, 44)), /Truncated/);
});
test("selects the named speaker and normal style, fails on missing voice", () => {
  const speakers = [{ name: "女声1", styles: [{ id: 3, name: "別" }, { id: 4, name: "ノーマル" }] }];
  assert.equal(selectStyle(speakers, "女声1").id, 4);
  assert.throws(() => selectStyle(speakers, "ずんだもん"), /Missing speaker/);
});
