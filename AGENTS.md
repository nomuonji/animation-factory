# Animation Factory — Agent Instructions

## Chat での動画制作は GitHub Actions が既定

動画制作の依頼を受けたら nomuonji/animation-factory の main の editor/README.md と editor/job.json を GitHub で読み、案件専用の editor-jobs/ ブランチで job.json を更新しドラフトPRを開く。Editor render の成功まで追い、artifact から final.mp4 と検査記録を回収する。作業手順は editor/README.md にもある。通常の Chat で外部ダウンロード、ソフト導入、シェル実行ができなくても、先にこの経路を使う。Chat に素材導入を依頼しない。素材帳を紹介するだけで終了しない。ローカルの制限と GitHub の権限不足を区別する。公開は別工程。


For all video work start with .claude/skills/youtube-duo-edit/references/retention.md and docs/agent-video-craft.md. Use the BaconSound example, cut plan and post-render review.

This repository is a reusable animation factory, not a collection of one-off video scripts.

**Any agent (Claude, Codex, ChatGPT, a person) making or judging a video reads `docs/agent-video-craft.md` first.** It writes down the judgement an experienced maker applies without saying it: the work loop (small → look → fix), the order in which to look at a frame, phone-UI safe zones, script and number craft, real pacing numbers, audio rules, and the failures already met. The playbooks (`docs/style-shorts-playbook.md`, `docs/three-shorts-playbook.md`) are the step-by-step gates. Files under `.claude/skills/` are plain Markdown runbooks; agents other than Claude read them like any other doc.

## Freeform motion productions

For React/Remotion productions use [docs/motionmaker-handoff.md](docs/motionmaker-handoff.md). This is a separate, manually executed production backend; do not route completed videos into the existing auto-publisher without explicit approval.

## Before creating a production

1. Read `catalog/components.json` and `catalog/audio.json`.
   Check `catalog/asset-library.json` before creating or sourcing new art or sound.
   When the library is not enough, `docs/asset-sources.md` lists two optional tools: **Openverse** (keyless search of CC/public-domain images and audio — Freesound SFX, Jamendo music, Flickr/Wikimedia) and **earshot** (lets an agent measure and compare audio it cannot hear, plus a bank of code-made SFX). Install earshot from GitHub, not PyPI.
2. Read `schemas/production.schema.json`.
3. Compose existing components and event kinds before changing engine/runtime code.
4. Keep production-specific decisions inside `productions/<production-id>/production.json`.

## Reuse rules

- A visual asset belongs in `assets/`.
- A reusable visual object belongs in `src/components/`.
- A reusable timeline command belongs in `src/runtime/Director.ts` and must be registered in the component catalog.
- A reusable multi-action pattern should become a template later instead of being copied between productions.
- Do not add arbitrary Phaser calls inside a production.
- Do not add production-specific conditionals to the runtime.

## Pixel conventions

- Author at a low logical resolution. Use 270x480 for vertical shorts and 480x270 for 16:9 landscape work when 1080p output is needed at 4× scale.
- Keep UI, actor placement, camera moves and review layout inside the chosen canvas. Long-form productions use the same absolute timeline; plan sections before adding events.
- Keep positions and sizes on integer coordinates when practical.
- Prefer hard edges and discrete poses over smooth vector-looking motion.
- Final output can be upscaled with nearest-neighbor filtering.

## Production lifecycle

`idea -> production definition -> preview -> validate -> visual render + audio build -> FFmpeg mux -> reusable component promotion`

If a production needs a new effect, implement it generically, document it in the catalog, then use it from the production definition.


## Human review

Rendered productions are reviewable from GitHub Pages. Treat the final MP4 review page, not only the live Phaser preview, as the human-facing QA artifact.

Expected stable URL:

`https://nomuonji.github.io/animation-factory/review/<production-folder>/`

When changing a reviewed production, re-render it so the Review Pages workflow can replace that production's gallery entry with the latest successful artifact.

## Long-form films

Read `docs/longform.md` before making a chapter-based landscape film. Use `productions/<id>/longform.json` and `tools/longform/longform.py`; keep narration, chapter purpose and shot choices in data. The Shorts source/voice engine is shared, but long-form output and workflow are separate. Technical pass is not editorial approval. Review the full MP4 and sound; do not send long-form artifacts into Shorts auto-publication.

## 3D Shorts

For acted 3D skits (characters, props, a set) follow `docs/three-shorts-playbook.md` end to end (ideation → scene → lint/stills → voices → render → `tools/three/qa.mjs` → merge → publish with `tools/three/publish-pack.mjs` → `productions/<id>/published.json`). Tools are described in `docs/three-shorts.md`. Productions are `productions/<id>/scene3d.json`; reusable props/sets/poses live in `src/three/` and are listed under `three` in `catalog/components.json`. The pixel conventions above do not apply to this line.

## Style Shorts (topic → one of 21 looks)

To turn a topic into a narrated vertical short in a chosen look (stick figures, living charts, diagrams, paper, comic, risograph, retro anime, pixel art, minimal line, and 3D cartoon / what-if / low-poly / route map / exploded view / block world / toy bricks / retro console / block horror / clay / game avatar), use the `style-shorts` skill (`.claude/skills/style-shorts/SKILL.md`) and the per-look skills `.claude/skills/style-<id>/`. Productions are `productions/<id>/styled.json`; the reference is `docs/style-shorts.md`; looks are listed in `catalog/styles.json` (regenerate the skills with `node tools/styles/gen-skills.mjs` after editing it). Reusable drawing code lives in `src/styles/`, never in a production. `meta.kind: "style-demo"` productions are never published. Follow `docs/style-shorts-playbook.md`; run `node tools/styles/render-style.mjs <id> --inspect` (layout checks: overflow, overlaps, tiny text, contrast, phone-UI zones) before any full render, and fix every error it reports.

## Reference replication

To match a reference short's look and pacing, read `docs/reference-replication.md` and use `.claude/skills/reference-replication/SKILL.md` with `tools/reference/reference.py` (`measure` / `track` / `compare`). The reference is only a ruler: never copy its frames or audio into outputs or commits, and keep measured numbers in `productions/<id>/` data, not in runtime code. A close technical match is not editorial approval.


## YouTube dialogue edits (MY-58 / MY-50)

Choose from human editing references in .claude/skills/youtube-duo-edit/references/editors.md. Prefer editor demonstrations, real cuts, reaction timing and native YMM4, Premiere Pro or Resolve resources. Do not recommend, import or fall back to code-oriented effects packs. Keep old generated examples archived. Read .claude/skills/youtube-duo-edit/SKILL.md for context and keep the short and long audience evaluations separate.

## Ganbaru approved reference

For evidence-led dialogue with stable original Irodori voices, consult `editor/ganbaru-approved.md`. Use archived voice references, visible foreground effects, active-speaker motion, and short probes before full render. Keep prototype jobs out of the default job.json.

## 長編・ショート共通の採用済み知見（2026-12-13）
制作前に [共通動画制作契約](docs/video-cross-format-method.md) を参照する。Ganbaruとドパ英語で得た音声単独理解、固定話者の品質管理、キャラ関係、画面重心、実素材・BGM、短い代表場面検証を形式に合わせて適用する。個別エンジンの未実装部分・全尺未検収は契約に明記。
