---
name: aso-appstore-screenshots
description: Create App Store screenshot sets from an app and simulator captures. Use for planning, generating, or revising store listing screenshots.
user-invocable: true
---

# App Store screenshots

Create a clear, consistent screenshot set that shows real app value and meets the requested App Store dimensions.

## Resume state

Check `screenshots/aso-state.md` first. Reuse confirmed benefits, source image ratings, pairings, brand color, target size, approved style, and final paths.

If an older run stored equivalent state elsewhere, import the useful facts into this file. Do not require a specific agent memory system.

Report the current phase in one short status line. Continue from the first incomplete phase.

## Route the work

- For new benefits or product positioning, read [discovery.md](references/discovery.md).
- For source image review, retake advice, or benefit pairing, read [pairing.md](references/pairing.md).
- Before any image edit, read [design-spec.md](references/design-spec.md).
- For scaffold creation, variants, sizing, final files, and showcase output, read [generation.md](references/generation.md).

Read only the references needed for the current phase.

## Workflow

1. Inspect existing state and source images.
2. Confirm or infer three to five benefit headlines.
3. Rate and pair simulator captures with those benefits.
4. Select one brand color from the app assets and source images.
5. Create deterministic scaffolds with `compose.py`.
6. Generate three edited variants per benefit with the available image editing tool.
7. Normalize every candidate to the exact target dimensions before review.
8. Use the first approved image as the style reference for later images.
9. Copy selected images to `screenshots/final/` and create a showcase image.

Proceed through clear phases without a pause. Ask the user only when a missing source image blocks a benefit, product positioning is ambiguous, or the user wants to choose among variants.

When the user requests autonomous completion, make those choices from the documented criteria. Keep the alternatives available for review.

## Core rules

- Lead with benefits that a source screen can prove.
- Start every headline with a strong action verb.
- Put the strongest download reason first.
- Keep type, frame, background, and composition consistent across the set.
- Use realistic, full app states. Exclude debug, login, settings, loading, and empty screens unless the benefit requires one.
- Preserve app content during image editing. Do not invent controls, data, or product claims.
- Verify pixel dimensions for every file in `screenshots/final/`.

## Completion

Finish when each benefit has one selected final image, every final image has the requested dimensions, and the state file identifies all source and output paths.

Tell the user which App Store display slot each file fits. Show the showcase image when it helps review the set.
