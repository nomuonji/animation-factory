# Audio pipeline

Audio is deliberately separate from Phaser rendering.

```text
production.json
├─ visual timeline -> deterministic PNG stream -> H.264 video
└─ audio config
   ├─ TTS
   ├─ procedural BGM
   └─ procedural SFX
          ↓
       mix.wav
          ↓
video + mix.wav -> FFmpeg -> final MP4
```

This separation keeps the animation runtime deterministic and lets TTS providers change without rewriting visual productions.

## Production audio block

```json
{
  "audio": {
    "masterVolume": 0.9,
    "tts": {
      "provider": "espeak-ng",
      "events": ["ui.speech"],
      "defaultVoice": {
        "voice": "ja",
        "rate": 175,
        "pitch": 50,
        "volume": 1
      },
      "actors": {
        "worker": { "rate": 185, "pitch": 55 },
        "boss": { "rate": 145, "pitch": 35 }
      }
    },
    "bgm": [
      {
        "id": "office",
        "preset": "office-night",
        "at": 0,
        "duration": 18,
        "volume": 0.12,
        "fadeIn": 0.7,
        "fadeOut": 1
      }
    ],
    "sfx": [
      { "id": "heal", "preset": "heal", "at": 3.5, "volume": 0.5 },
      { "id": "impact", "preset": "impact", "at": 8.15, "volume": 0.7 }
    ]
  }
}
```

## Automatic TTS alignment

TTS can be generated directly from existing `dialogue.say` and/or `ui.speech` events. The audio starts at the same absolute `at` timestamp, so agents do not need to duplicate dialogue text in a separate audio track.

Actor-specific voice settings override `defaultVoice`.

`audio.outputGainDb` optionally adjusts the mixed output by -12 to +12 dB before the existing limiter. Leave it unset to preserve the default mix. Measure the rendered output and check peak headroom when using positive gain.

## Built-in TTS provider

The baseline provider is `espeak-ng`.

It is intentionally simple:

- no API key,
- available on Linux,
- deterministic enough for CI,
- supports Japanese voice selection through `voice: "ja"`.

It is a factory fallback, not the intended ceiling for voice quality. A later provider adapter can use VOICEVOX, Kokoro, OpenAI audio or another engine while preserving the production schema.

## Procedural audio

BGM and SFX presets are synthesized by FFmpeg itself, so the repository does not need binary sound files to prove the full pipeline.

Current BGM:

- `office-night`
- `retro-drone`

Current SFX:

- `heal`
- `impact`
- `coin`
- `alert`

The machine-readable inventory is `catalog/audio.json`.

## Render requirements

In addition to the visual renderer requirements:

- FFmpeg must be on `PATH`.
- `espeak-ng` is required only when a production uses the built-in TTS provider.

The manual GitHub Actions renderer installs both.

## Experimental irodori-cpu provider

Opt-in for the Phaser production audio pipeline only. Existing providers and defaults remain unchanged. Separate Style/3D and footage Shorts/long-form pipelines are not switched.

Install [upstream v0.1.1](https://github.com/nyosegawa/irodori-cpu/releases/tag/v0.1.1) (Linux x86-64); the smoke workflow verifies its SHA-256. The first model use downloads about 1.7 GB. Set IRODORI_CPU_BIN if not on PATH, IRODORI_CPU_THREADS (default 2), IRODORI_CPU_PRECISION (default f32; int8 requires AVX512_VNNI).

Example audio.tts: {"provider":"irodori-cpu","defaultVoice":{"voice":"none","seed":17,"speedScale":1.0,"instructions":"落ち着いて話す"},"actors":{"worker":{"seed":42,"instructions":"少し困った声"}}}

For consistent character identity, use an authorized local .voice.gguf file as voice; a seed alone does not guarantee identity. To design a voice with words, set irodoriModel to irodori-tts-v5 and voiceCaption with voice none. Use only synthetic or consented voices and review model terms before publication. Each utterance uses a separate CLI process; persistent workers and other renderers are follow-ups. Fail rather than substitute a different voice or truncate the video. Listen and check timing before publishing.

Tests: node --test tools/irodori-cpu.test.mjs. The Irodori CPU smoke workflow generates real original Japanese samples and a mixed WAV; no deployment/publication.
