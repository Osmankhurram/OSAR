# Combo Flow art and animation provenance

## Flo and the 20 native demonstrations — 19 December 2026

The app renders Flo in `ios/ComboFlow/Views/TechniqueSimulationView.swift`. SceneKit builds the face, hair, glasses, clothes, shoes, chair and rail from original geometry. A small procedural knit texture follows the sleeves and trousers as they bend around the elbows and knees. The studio uses a curved backdrop, directional lighting and contact shadows that follow the feet. No camera input, paid generation or remote inference is used to draw the coach.

All 20 demonstrations and the home greeting share one skeleton. The rig times the weight shift, lift, hold and return separately, using two-segment inverse kinematics for planted feet and fixed handholds. Each exercise has a suggested view and a pose for paused playback. Dragging horizontally turns the SceneKit camera 360° around Flo during playback or pause. The View menu offers front, either side, back and the suggested angle. Presets switch immediately when paused or when Reduce Motion is on.

Flo’s facial animation combines shaped cheek, mouth and eyelid meshes with moving brows and gaze. Each expression follows the effort and recovery in the exercise. The camera stays fixed over a repetition. Each suggested close-up keeps the moving joints and relevant handholds visible. Sit-to-stand and mini squats keep the entire figure in frame.

The exporter writes 1024×768 posters to `assets/flo/{id}.png` and `ios/ComboFlow/Resources/Media/{id}-preview.png`. Each matching `{id}-preview.mp4` in Media is a silent 720×540 H.264 loop at 30 fps. It begins at the poster pose and includes one complete cycle at 1×. The manifest includes the hashes of all 20 clips. The original six photos are archived in [card-photos](../assets/generation/senior/card-photos/) outside the app bundle.

`scripts/assets_render_rig.py --overview` creates `assets/flo/overview.mp4` and the associated posters and manifest. Each of the five ten-second pages shows four movements repeating at their in-app 1× pace. Marching takes 0.8 seconds per step, arm raises take three seconds per lift and return, and supported knee lifts include a pause of just over a second on each side. Individual loops can also be exported with `--videos`.

The old media and reviews below describe an earlier release. No earlier review establishes the suitability of the new motions. Review with an exercise professional before distribution.

## Historical senior exercise artwork — 13 November 2026

All six exercises now ship with reviewed **KIE-derived MP4 demonstrations** and retained video-frame posters in `ios/ComboFlow/Resources/Media/`. The demonstrations use the same proportioned faceless adult, sage shirt, teal trousers, and warm ivory studio. Exercise cards use the separate user-supplied photos listed below. Runtime playback is offline: no KIE key, customer recording, or identity is included in the app or sent to the provider. The native SceneKit rig remains a fallback when a bundled video is unavailable.

### User-supplied movement previews — 13 November 2026

The November release used six user-supplied landscape PNGs (1448×1086) in place of earlier portrait previews. The archived files retain their original `{id}-preview.png` names. The table lists the source filenames.

| Movement ID | Supplied source file |
| --- | --- |
| `mini-squat` | `ChatGPT Image Nov 13, 2026 at 02_27_50 AM.png` |
| `arm-raise` | `Elderly Man Performing Side Arm Raise-2.png` |
| `heel-raise` | `Elderly Man Performing Heel Raise Indoors-4.png` |
| `side-step` | `Focused Senior Side-Step Exercise-1.png` |
| `weight-shift` | `Elderly Man Practicing Side Weight Shift.png` |
| `march` | `ChatGPT Image Nov 13, 2026 at 02_28_00 AM.png` |

### Existing movement demonstrations

| Exercise | Accepted source in task manifest | Bundled duration | Processing |
| --- | --- | ---: | --- |
| Arm raises | `senior-arm-raise-video-v3` | 10.042 s | KIE Grok Imagine 1.5; full-body padded reference |
| Gentle marching | `senior-march-video-v2` | 10.042 s | KIE Grok Imagine 1.5 |
| Heel raises | `senior-heel-raise-video-v2` | 10.042 s | KIE Grok Imagine 1.5 |
| Weight shifts | `senior-weight-shift-video-v4` | 10.042 s | KIE Grok Imagine 1.5 with reviewed planted-foot pose keyframes |
| Side steps | `senior-side-step-video-v4` | 10.042 s | KIE Grok Imagine 1.5 with explicit step/together/return keyframes |
| Mini squats | `senior-mini-squat-video-v4` | 4.833 s | Native easing/loop of the shallow portion of KIE Grok source v2 |

All bundled demonstration videos are **1280×720, 24 fps, and audio-free**. Retained video-frame posters use the reviewed 2-second frame, except mini squats, which use 2.17 seconds at the shallow peak. Pause, playback speed controls, and Reduce Motion remain available.

### Generation and corrections

The shared neutral reference was generated using `nano-banana-2`. The provider rejected the documented `4:3` video aspect ratio without creating a task or charging credits. An initial `16:9` arm video conditioned on the `4:3` image showed a complete arm cycle but cropped the head/feet near its endpoints. It has been superseded. `scripts/assets_prepare_reference.swift` creates a native 1600×900 padded reference with additional head/foot room; subsequent accepted clips retain the complete figure throughout.

The first weight-shift video stepped instead of keeping its feet planted; the first side-step video crossed its legs; the first mini-squat video bent too deeply. Those unmodified outputs remain excluded from app playback. Three attempts to transfer the exact native rig motions with `kling-2.6/motion-control` at 1080p failed because the provider could not detect a valid character in the capsule rig videos. All 444.4 reserved credits were refunded.

The accepted weight-shift video uses explicit left/center/right/center poses. `scripts/assets_condition_weight_shift.swift` prepares small ±24-pixel lateral pose offsets from the KIE neutral reference, tapering through the legs while keeping every shoe/ground pixel unchanged. These are visual conditioning poses, not anatomical simulations. Two earlier Nano Banana weight-shift pose edits were retained as rejected conditioning because their shoe positions drifted.

The accepted side-step video uses a Nano Banana wide-stance pose and a translated neutral pose. `scripts/assets_shift_reference.swift` aligns the supporting shoe across the four phases: lead foot steps outward, trailing foot closes into a translated stance, the opposite foot steps back, then the lead foot returns. This replaced the crossing-leg output.

The mini-squat loop preserves only source frames 32–60, or 1.3333–2.5 seconds, from the KIE video. `scripts/assets_make_gentle_loop.swift` applies quintic easing over a two-second shallow descent, a short hold, a reversed two-second rise, and a neutral hold. Adjacent source frames are blended during retiming to avoid visible stepping. The loop is 116 frames/4.833 seconds, ends in the same neutral pose, and never includes the later deep-squat frames. Its recipe records every output-to-source mapping in `assets/generation/senior/senior-mini-squat-video-v4-recipe.json`.

### Review and provenance

Current demonstrations were reviewed using exact timestamps, with independent visual review of the corrected outputs. Side-step acceptance also inspected 40 frames at 0.25-second intervals and found no leg crossing or clipping. Weight-shift shoe-sole centroids varied by less than 0.5 pixels across the 640-pixel review frames, supporting the planted-foot observation. Mini-squat review checked the shallow peak, complete bend/hold/rise cycle, and neutral loop seam. These are development visual checks, not motion-capture validation or professional exercise approval. A qualified professional familiar with older-adult exercise must review the motions, comfortable ranges, support guidance, and written cues before public release.

`assets/generation/tasks.json` retains exact prompts, task IDs, input parameters, model IDs, result URLs, charges, source/bundled hashes, prepared-keyframe metadata, review notes, and superseded/rejected status. Raw outputs, source images, and review sheets are retained in `assets/generation/senior/`. KIE's upload URLs expire after 24 hours; local source files are retained. No credential is stored in these records.

The native posters and motion previews in `assets/rigged/` are fallback/review artifacts, generated from `TechniqueSimulationView.swift`. They are no longer the normal six in-app demonstrations. Their renderer preserves an accepted KIE poster when a matching MP4 is already present in app Media.

### Current generation spend

The starting balance for this refresh was 53.3 credits. After the first reference/video, the user added 1,000 credits. Four completed Nano Banana image jobs used 32 credits; nine completed Grok video jobs used 405 credits, including rejected/superseded outputs. The three failed Kling motion-control jobs were fully refunded. **Net spend: 437 credits. Verified remaining balance: 616.3 credits.** Native preparation, retiming, review, and export used no generation credits. No top-up was purchased by the agent.

### Reproduce or resume

```sh
python3 scripts/assets_generate_senior.py credit
python3 scripts/assets_generate_senior.py poll
python3 scripts/assets_generate_senior.py review --exercise arm-raise --revision 3
python3 scripts/assets_generate_senior.py review --exercise side-step --revision 4
python3 scripts/assets_generate_senior.py review --exercise weight-shift --revision 4
# Refresh temporary reference URLs before a deliberate NEW video revision:
python3 scripts/assets_generate_senior.py prepare-reference
python3 scripts/assets_generate_senior.py prepare-keyframes --exercise all
# Paid example; increment the revision only when deliberately generating a new attempt:
# python3 scripts/assets_generate_senior.py keyframe-videos --exercise side-step --revision 5
# After actual visual review, accept that exact revision with a concrete review note:
# python3 scripts/assets_generate_senior.py accept --exercise side-step --revision 5 --review-note "Actual review findings"
```

No paid task is automatically retried. Existing, failed, or ambiguous submissions remain recorded; reconcile them before creating a new revision. Exact source-generation prompts are retained in the manifest. Use the native helper's recorded recipe when reproducing mini-squat retiming. Never embed the KIE key in app resources or commit `.env`.

The frame reviewer now sets `requestedTimeToleranceBefore/After = .zero`. The old infinite AVAssetImageGenerator tolerance could return the same keyframe repeatedly and falsely suggest static motion. Historical boxing rejection records below predate that fix and have not been revalidated. They remain excluded; fresh exact-time review is required before any possible reuse. Do not infer that those historical videos are valid or invalid from the old sampler results.

The original boxing concept art and pre-change screenshots below are historical. Regenerate final store artwork from the current release candidate.

## Sources for senior exercise cues

The exercise content review consulted these public guidance sources:

- [NHS strength exercises](https://www.nhs.uk/live-well/exercise/strength-exercises/).
- [NHS balance exercises](https://www.nhs.uk/live-well/exercise/balance-exercises/).
- [Mersey Care NHS balance programme](https://www.merseycare.nhs.uk/patient-leaflets/balance-programme?back=2455&file=3168).
- [UCLH home exercises to improve strength and balance following hospital admission](https://www.uclh.nhs.uk/patients-and-visitors/patient-information-pages/home-exercises-improve-strength-and-balance-following-hospital-admission).
- [Sherwood Forest Hospitals home exercise programme, page 4](https://sfh-tr.nhs.uk/media/5osf3ez0/pil202504-02-eh-home-exercise-programme.pdf).

The app adapts general movement cues into short practice sets using original text and native animations. These sets do not reproduce a prescribed rehabilitation programme or its recommended exercise dose. The sources do not endorse Combo Flow or validate its animations, feedback rules, or suitability for an individual. Professional review of the adapted exercises remains outstanding.

## Historical boxing asset generation — 12 November 2026

Generated on November 12, 2026 for this project. The original reference was used as a palette/character-direction cue only. Its slogan, watermark, lettering, and source illustration were not copied, traced, or uploaded to the provider. No customer video, face, identity, or other personal information was submitted.

## Models and source files

The user's requested provider is **KIE** and the requested image model is **Nano Banana 2**. Image tasks use the exact model ID `nano-banana-2`. Animation tasks used `kling/v2-5-turbo-image-to-video-pro` with each corresponding generated poster as the first frame, plus one `kling-3.0/video` motion revision. **All seven were classified as rejected by the earlier review procedure** and remain quarantined outside instructional playback. That procedure used the old infinite-tolerance frame sampler, which could repeat a keyframe and falsely suggest static motion. Their actual motion quality has not been revalidated; perform fresh exact-time review before any future reuse. These historical classifications do not establish that the videos are valid or invalid.

The earlier app's movement illustrations used the deterministic, articulated SceneKit rig in `TechniqueSimulationView.swift`. Card poses and playback share that exact rig. The earlier stills in `assets/rigged` were rendered from the same Swift source by `scripts/assets_render_rig.py`. This is code-generated 3D animation, not KIE output. Runtime playback does not contact KIE and the app never contains the KIE key.

| Asset | Model | Location |
| --- | --- | --- |
| Six concept/brand posters | Nano Banana 2, 1K, 16:9 | Previously shipped at `ios/ComboFlow/Resources/Media/{id}.jpg`; replaced by senior exercise posters |
| Six rejected five-second video attempts | Kling 2.5 Turbo image-to-video | `assets/generation/rejected/{id}.mp4` — excluded from app |
| Rejected three-second motion revision | Kling 3.0 standard | `assets/generation/rejected/jab-motion-v2.mp4` — excluded from app |
| Six actual technique simulations and matching static poses | Deterministic SceneKit rig | `ios/ComboFlow/Views/TechniqueSimulationView.swift`; `assets/rigged/{id}.png` and `{id}.mp4` |
| Store campaign background | Nano Banana 2, 2K, 9:16 | `assets/store/nano-banana-2-background.png` |
| Training-sequence app icon | Nano Banana 2, 1K, 1:1 | `assets/store/app-icon-generated.png`; final iOS icon in `AppIcon.appiconset` |

Historical technique IDs: `jab`, `cross`, `hook`, `one-two`, `one-two-hook`, `slip-cross`.

`assets/generation/tasks.json` is the authoritative manifest: exact prompts, task IDs, input parameters, model IDs, state, result URLs, and SHA-256 download digests. It contains no credential. KIE output URLs expire; the downloaded app assets are retained locally and in the repository. Review images in `assets/generation` are inspection aids, not app UI or App Store screenshots.

## Generation and review

All posters use the same visual direction: one original athletic faceless matte-yellow mannequin, black boxing gloves, shorts and shoes, a dark studio, a subtle floor ring, full-body framing and soft studio light. App Store marketing compositions must use actual simulator/device screenshots over the generated background. Do not use AI-invented UI as evidence of shipped functionality.

The native simulations are **stylized movement illustrations**, not motion-capture recordings or certified biomechanical reference data. Before release, a qualified boxing instructor must check stance, limb identity, guard, punch order, elbow position, rotation, and recovery at normal and slow speed for every technique. Correct the rig or replace inaccurate motion. Do not train the feedback model on rejected generated videos or use them to claim medically valid joint/hip activation percentages.

The earlier app was required to retain its short written technique steps, controlled-speed guidance, and safety cues; the illustration alone is insufficient instruction. Coach review is a release requirement, not represented as already completed.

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

The earlier boxing previews were 1376×768 H.264 MP4 files, 30 frames/second, 3.6–5.6 seconds, with no audio. They started and finished in guard. Refer to the current rig source and manifest for senior exercise previews. `assets/rigged/manifest.json` records the source-rig hash and artifact hashes. The in-app view renders the same rig live rather than decoding these preview videos. Pause keeps the current animation time, and resume continues from it; new nonanimated card views initialize their technique-specific poster pose.

The four historical App Store composites in `assets/store/app-store/` are opaque 1206×2622 PNGs using actual simulator screenshots plus the Nano Banana 2 campaign background: home, technique library, training log, and the 3D movement preview. The empty log is shown honestly with zero sessions; no demonstration scores or fabricated training history were added. The paywall is not used as marketing evidence while production products are unconfigured. Regenerate these from a final release-candidate build after product, billing, and copy changes.

## Historical boxing generation spend

Initial balance: 544.6 credits. Final balance: 53.3 credits. This batch consumed **491.3 credits**, approximately **US$2.46** at the provider's published US$0.005 per credit. This includes failed-quality (but technically completed) video outputs. No top-up or subscription was purchased. Additional video generation was stopped after QA rejected the revision.

## Provider references

- [Nano Banana 2 model and pricing](https://kie.ai/nano-banana-2)
- [Nano Banana 2 API](https://docs.kie.ai/market/google/nanobanana2)
- [Kling 2.5 model and pricing](https://kie.ai/kling-2-5)
- [Kling image-to-video API](https://docs.kie.ai/market/kling/v25-turbo-image-to-video-pro)
- [Grok Imagine Video 1.5 model and pricing](https://kie.ai/grok-imagine-video-1.5)
- [Grok Imagine Video 1.5 API](https://docs.kie.ai/market/grok-imagine/1-5-preview)
- [Kling 2.6 motion control API](https://docs.kie.ai/market/kling/motion-control)
- [Kling 2.6 motion control pricing](https://kie.ai/kling-2.6-motion-control)
- [KIE file upload service](https://docs.kie.ai/file-upload-api/quickstart)
- [Task status and result retrieval](https://docs.kie.ai/market/common/get-task-detail)

Provider pages listed commercial use at generation time. The developer must retain applicable provider terms and confirm third-party output rights before publication; this document does not claim legal clearance or instructor approval.
