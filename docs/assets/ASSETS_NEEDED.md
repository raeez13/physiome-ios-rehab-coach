# Assets Needed for the README

The README references a number of product screenshots and GIFs that do not yet
exist in the repository. This file lists exactly what is needed so the visuals
can be captured consistently. Until they are added, the README uses labelled
placeholder comments (for example `<!-- Add docs/assets/live-tracking-demo.gif here -->`).

All media should live in `docs/assets/` using the filenames below. Capture on a
real device or the iOS Simulator where pose tracking is available. Avoid showing
any personal information, real patient data, or local file paths on screen.

## Priority 1 — Top-of-README demo

| Item | Filename | Shows | Recommended size | How to record |
|---|---|---|---|---|
| Hero demo GIF | `hero-demo.gif` | A short end-to-end loop: exercise selection → alignment → live tracking with rep counting | 320–400 px wide, < 8 MB, ~8–12 s | Screen-record a full short session, trim, then convert to GIF (for example with `ffmpeg` or Gifski). Keep the frame rate around 12–15 fps to keep the file small. |

## Priority 2 — Key feature screenshots

These are arranged as a table in the README. Portrait phone screenshots work best.

| Item | Filename | Shows | Recommended size |
|---|---|---|---|
| Home / exercise selection | `home-exercise-selection.png` | The exercise list and session launch screen | ~750 px wide (portrait) |
| Alignment / preparation | `alignment-stage.png` | The alignment stage before tracking starts, with joint-visibility guidance | ~750 px wide (portrait) |
| Live tracking | `live-tracking.png` | Live camera preview with the skeleton overlay, rep count and feedback card | ~750 px wide (portrait) |
| Tracking-quality warning | `tracking-warning.png` | A low-light / out-of-frame / occlusion guidance message | ~750 px wide (portrait) |
| Safety pause overlay | `safety-pause.png` | The conservative safety pause overlay with rest countdown and resume | ~750 px wide (portrait) |
| Pain report sheet | `pain-report.png` | The detailed pain report sheet (body area, score, notes, next action) | ~750 px wide (portrait) |
| Session summary | `session-summary.png` | The completion screen / session review after stopping | ~750 px wide (portrait) |

## Priority 3 — Optional extras

| Item | Filename | Shows | Notes |
|---|---|---|---|
| Open-palm pause GIF | `open-palm-pause.gif` | The hand-pose open-palm gesture triggering a pause | Optional, but a strong demonstration of the gesture flow |
| App icon | `app-icon.png` | The PhysioMe app icon | The `AppIcon.appiconset` currently has no image file; add one here if available |

## Already available

These exist in the repository and are reused directly in the README:

- ML evaluation confusion matrices under `PhysioMe./ml/models/runs/` (KIMORE and UI-PRMD runs).

## Tips for small, clean GIFs

- Keep clips short (under ~12 seconds) and crop to the phone screen only.
- Aim for 320–400 px width for the hero GIF; larger screenshots can stay full width.
- Convert with a quality-aware encoder so the file stays under a few MB.
- Double-check no personal data, names, or local paths appear on screen before committing.
