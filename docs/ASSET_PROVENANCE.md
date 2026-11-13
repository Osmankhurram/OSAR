# Combo Flow art and animation provenance

Generated on November 12, 2026 for this project. The original reference was used as a palette/character-direction cue only. Its slogan, watermark, lettering, and source illustration were not copied, traced, or uploaded to the provider. No customer video, face, identity, or other personal information was submitted.

## Models and source files

The user's requested provider is **KIE** and the requested image model is **Nano Banana 2**. Image tasks use the exact model ID `nano-banana-2`. Animation tasks used `kling/v2-5-turbo-image-to-video-pro` with each corresponding generated poster as the first frame, plus one `kling-3.0/video` motion revision. **All seven generated videos failed motion QA**: representative frames showed nearly static poses, not the requested punch sequences. They are quarantined and excluded from instructional playback.

The app's actual movement illustrations use the deterministic, articulated SceneKit rig in `TechniqueSimulationView.swift`. Card poses and playback share that exact rig. The stills in `assets/rigged` are rendered from the same Swift source by `scripts/assets_render_rig.py`. This is code-generated 3D animation, not KIE output. Runtime playback does not contact KIE and the app never contains the KIE key.

| Asset | Model | Location |
| --- | --- | --- |
| Six concept/brand posters | Nano Banana 2, 1K, 16:9 | `ios/ComboFlow/Resources/Media/{id}.jpg` |
| Six rejected five-second video attempts | Kling 2.5 Turbo image-to-video | `assets/generation/rejected/{id}.mp4` — excluded from app |
| Rejected three-second motion revision | Kling 3.0 standard | `assets/generation/rejected/jab-motion-v2.mp4` — excluded from app |
| Six actual technique simulations and matching static poses | Deterministic SceneKit rig | `ios/ComboFlow/Views/TechniqueSimulationView.swift`; `assets/rigged/{id}.png` and `{id}.mp4` |
| Store campaign background | Nano Banana 2, 2K, 9:16 | `assets/store/nano-banana-2-background.png` |
| Training-sequence app icon | Nano Banana 2, 1K, 1:1 | `assets/store/app-icon-generated.png`; final iOS icon in `AppIcon.appiconset` |

Technique IDs: `jab`, `cross`, `hook`, `one-two`, `one-two-hook`, `slip-cross`.

`assets/generation/tasks.json` is the authoritative manifest: exact prompts, task IDs, input parameters, model IDs, state, result URLs, and SHA-256 download digests. It contains no credential. KIE output URLs expire; the downloaded app assets are retained locally and in the repository. Review images in `assets/generation` are inspection aids, not app UI or App Store screenshots.

## Generation and review

All posters use the same visual direction: one original athletic faceless matte-yellow mannequin, black boxing gloves, shorts and shoes, a dark studio, a subtle floor ring, full-body framing and soft studio light. App Store marketing compositions must use actual simulator/device screenshots over the generated background. Do not use AI-invented UI as evidence of shipped functionality.

The native simulations are **stylized movement illustrations**, not motion-capture recordings or certified biomechanical reference data. Before release, a qualified boxing instructor must check stance, limb identity, guard, punch order, elbow position, rotation, and recovery at normal and slow speed for every technique. Correct the rig or replace inaccurate motion. Do not train the feedback model on rejected generated videos or use them to claim medically valid joint/hip activation percentages.

The app must retain its short written technique steps, controlled-speed guidance, and safety cues; the illustration alone is insufficient instruction. Coach review is a release requirement, not represented as already completed.

## Reproduce or resume

The script reads `KIE_API_KEY` from the environment, or `KeiAPI` / `KIE_API_KEY` from the root `.env`. Never commit `.env` or put this credential into Xcode configuration. No shell command contains the credential.

```sh
python3 scripts/assets_generate.py credit
python3 scripts/assets_generate.py images  # paid: only missing task IDs
python3 scripts/assets_generate.py poll    # read-only status; saves completed files
python3 scripts/assets_generate.py videos # paid: only missing task IDs
python3 scripts/assets_generate.py poll
swift scripts/assets_inspect.swift assets/generation/rejected/jab.mp4 assets/generation/jab-review
python3 scripts/assets_render_rig.py        # no paid API; renders the exact native rig
python3 scripts/assets_render_rig.py --videos # also exports six 30fps H.264 previews
python3 scripts/assets_store.py --size 1206x2622 --screen home=output/screenshots/01-home.png --screen library=output/screenshots/02-library.png --screen history=output/screenshots/04-log.png --screen preview=output/screenshots/03-technique.png
```

Poll at sensible intervals (30–60 seconds for this one-off batch); do not resubmit a slow task. Failed jobs are recorded, not silently retried. To create a deliberate revision, preserve the old manifest entry and artifact and use a new task name/version. Video submission currently uses the generated poster's provider URL, so complete the poster-to-video stage while that URL remains valid. For a later revision after expiration, upload the local poster through KIE's documented file upload endpoint and use its returned URL.

Standalone native previews are 1376×768 H.264 MP4 files, 30 frames/second, 3.6–5.6 seconds, with no audio. They start and finish in guard. `assets/rigged/manifest.json` records the source-rig hash and artifact hashes. The in-app view renders the same rig live rather than decoding these preview videos. Pause keeps the current animation time, and resume continues from it; new nonanimated card views initialize their technique-specific poster pose.

The four App Store composites in `assets/store/app-store/` are opaque 1206×2622 PNGs using actual simulator screenshots plus the Nano Banana 2 campaign background: home, technique library, training log, and the 3D movement preview. The empty log is shown honestly with zero sessions; no demonstration scores or fabricated training history were added. The paywall is not used as marketing evidence while production products are unconfigured. Regenerate these from a final release-candidate build after product, billing, and copy changes.

## Actual generation spend

Initial balance: 544.6 credits. Final balance: 53.3 credits. This batch consumed **491.3 credits**, approximately **US$2.46** at the provider's published US$0.005 per credit. This includes failed-quality (but technically completed) video outputs. No top-up or subscription was purchased. Additional video generation was stopped after QA rejected the revision.

## Provider references

- [Nano Banana 2 model and pricing](https://kie.ai/nano-banana-2)
- [Nano Banana 2 API](https://docs.kie.ai/market/google/nanobanana2)
- [Kling 2.5 model and pricing](https://kie.ai/kling-2-5)
- [Kling image-to-video API](https://docs.kie.ai/market/kling/v25-turbo-image-to-video-pro)
- [Task status and result retrieval](https://docs.kie.ai/market/common/get-task-detail)

Provider pages listed commercial use at generation time. The developer must retain applicable provider terms and confirm third-party output rights before publication; this document does not claim legal clearance or instructor approval.
