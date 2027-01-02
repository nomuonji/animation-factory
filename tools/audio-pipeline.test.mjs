import test from "node:test";
import assert from "node:assert/strict";
import { mkdtemp, readFile, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { execFile } from "node:child_process";
import { promisify } from "node:util";
import { buildAudio } from "./audio-pipeline.mjs";
import { validateAudio } from "./validate-audio.mjs";

const execute = promisify(execFile);
async function samples(path) {
  const { stdout } = await execute("ffmpeg", ["-v", "error", "-i", path, "-f", "f32le", "-"], { encoding: "buffer", maxBuffer: 16 * 1024 * 1024 });
  const count = Math.floor(stdout.byteLength / 4);
  let energy = 0, peak = 0;
  for (let index = 0; index < count; index++) {
    const sample = stdout.readFloatLE(index * 4);
    energy += sample * sample;
    peak = Math.max(peak, Math.abs(sample));
  }
  return { rms: Math.sqrt(energy / count), peak };
}
test("output gain is opt-in and bounded", () => {
  for (const value of [-13, 13, Infinity, "6"]) {
    const errors = [];
    validateAudio({ outputGainDb: value }, new Set(), 2, errors);
    assert.ok(errors.some((error) => error.includes("outputGainDb")));
  }
  for (const value of [-12, 0, 12, undefined]) {
    const errors = [];
    validateAudio({ outputGainDb: value }, new Set(), 2, errors);
    assert.deepEqual(errors, []);
  }
});
test("rendered output responds to gain and remains limited", async () => {
  const dir = await mkdtemp(join(tmpdir(), "factory-audio-"));
  try {
    const production = { meta: { duration: 2 }, audio: { bgm: [{ id: "bed", preset: "retro-drone", duration: 2, volume: 1 }] } };
    const original = await samples(await buildAudio({ production, cacheDir: join(dir, "original") }));
    production.audio.outputGainDb = 6;
    const louder = await samples(await buildAudio({ production, cacheDir: join(dir, "louder") }));
    assert.ok(louder.rms / original.rms > 1.9 && louder.rms / original.rms < 2.1);
    assert.ok(louder.peak < 1);
  } finally {
    await rm(dir, { recursive: true, force: true });
  }
});

test("EP003 mix is audible with peak headroom", async () => {
  const dir = await mkdtemp(join(tmpdir(), "factory-ep003-audio-"));
  try {
    const production = JSON.parse(await readFile(new URL("../productions/tweet-pixel-003-happiness-meter/production.json", import.meta.url), "utf8"));
    const mix = await samples(await buildAudio({ production, cacheDir: dir }));
    assert.ok(mix.rms > 10 ** (-30 / 20), `RMS too low: ${mix.rms}`);
    assert.ok(mix.peak < 0.9, `Peak too high: ${mix.peak}`);
  } finally {
    await rm(dir, { recursive: true, force: true });
  }
});
