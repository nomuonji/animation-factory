# Green Screen Memes — optional draft material provider

Official API: https://api.greenscreenmemes.app/docs
Terms: https://api.greenscreenmemes.app/terms

Use the provider only when the editorial concept needs a specific reaction or action.
Search in English using short concrete terms. Compare name, tags, description and duration; do not automatically download the first result.

```sh
node tools/memes/gsm.mjs check
node tools/memes/gsm.mjs search "shocked cat" 8
node tools/memes/gsm.mjs download CLIP_ID /tmp/gsm-draft/clip.mp4
node --test tools/memes/gsm.test.mjs
```

Set GSM_API_KEY in the process environment for local use. In GitHub Actions, keep the existing repository variable GSM_API_KEY. The caller forwards it as a named secret to the local reusable workflow gsm-connection.yml, rather than interpolating it into a step or attempting the Variables API with the default GITHUB_TOKEN. GitHub's workflow syntax permits the vars context in jobs.<job_id>.secrets.<secret_id>. A synthetic canary run verified that the reusable workflow received the value and its log showed only a mask (run 48676037531). Variables at rest are still not equivalent to encrypted repository secrets. Never print the variable, dump the environment, or enable diagnostic logging on credential jobs.

Run GSM provider checks via workflow_dispatch for real authentication. For an explicit maintenance-triggered live check only, a push affecting the provider paths with [gsm-live-check] in its commit message also runs the zero-download check. Ordinary pushes use the synthetic canary and offline tests only.

Search and check do not download clips. Download requires explicit selected ID and destination; no automatic retry on quota errors. Signed URLs and keys are not printed or stored in metadata. Use a temporary directory for media. No raw media in public git, Pages, or Actions artifacts. The client returns keyColor and rightsStatus for downstream review. Use the existing Shorts local source or a draft FFmpeg compositing pass (official guide: https://api.greenscreenmemes.app/guides/ffmpeg-green-screen-meme); no automatic public publishing or changes to the existing renderer. Sandbox is testing only; verify source rights and plan before publication. The provider's paid plan does not clear underlying footage rights. Do not use identifiable people in sponsored/paid ads or endorsements. Do not build a competing clip library. Re-check clip availability for new work.

Known verification: mocked protocol tests; live connection and visual QA are separate. The workflow is manually dispatched for real authentication and downloads zero clips.

## Draft video composite

After selecting and explicitly downloading a clip, use a local background video (looped as needed):

```sh
node tools/memes/composite.mjs background.mp4 /tmp/gsm-draft/clip.mp4 /tmp/gsm-draft/out.mp4 green
```

Supply the returned chromaKeyColor (green, blue, red, none). Produces 1080×1920 MP4, centered foreground, retains foreground audio if present. Background audio is intentionally omitted. Does not overwrite inputs or existing output, publish, or add subtitles; inspect edges, framing, sound and editorial fit before use. FFmpeg and FFprobe must be installed. The synthetic integration test verifies actual chroma removal, foreground visibility, frame dimensions and duration with no provider quota usage.
