# Generation and delivery

Read [design-spec.md](design-spec.md) before this phase.

## Dimensions

Use one requested App Store portrait size:

| Display | Size |
|---|---|
| iPhone 6.5 inch | 1242 x 2688 |
| iPhone 6.7 inch | 1290 x 2796 |
| iPhone 6.9 inch | 1320 x 2868 |

Default to 1290 x 2796 when the user gives no size.

## Scaffold

Resolve the directory that contains this skill. Run `compose.py` once for each benefit. It produces a 1290 x 2796 scaffold with the headline, frame, source screen, and background.

Use this form:

```bash
python3 "$SKILL_DIR/compose.py" \
  --bg "#HEX" \
  --verb "VERB" \
  --desc "BENEFIT" \
  --screenshot "path/to/source.png" \
  --output "screenshots/01-benefit/scaffold.png"
```

Create all independent scaffolds in one command batch when practical.

## Image edit

Create three variants for each benefit. Run independent image-edit calls in parallel when the tool supports parallel calls.

For the first benefit, use its scaffold as the image reference. Ask the tool to preserve the headline, app screen, layout, and background. Ask it to improve the device rendering and visual finish under the design specification.

After the user selects the first image, copy it to `screenshots/final/01-benefit.jpg`. Use that image with each later scaffold as the style reference.

For a revision, include the scaffold, first approved style image, and selected candidate when the tool supports multiple references.

## Normalize output

Inspect dimensions after every image edit. Crop excess width from the center. Preserve the top edge. Resize to the exact target dimensions without stretching.

Normalize all three candidates before presentation. Verify each final file with an image metadata tool.

## Selection and state

Present the three normalized candidates together. Record the selected version, source screen, output path, target size, background color, and requested changes in `screenshots/aso-state.md`.

When the user requests an autonomous result, select the strongest candidate with the design specification. Keep all three candidates for review.

## Output layout

```text
screenshots/
  aso-state.md
  01-benefit/
    scaffold.png
    v1.jpg
    v1-final.jpg
    v2.jpg
    v2-final.jpg
    v3.jpg
    v3-final.jpg
  final/
    01-benefit.jpg
```

After all final images pass the dimension check, run `showcase.py` for up to three images. The showcase is a review artifact. The files in `screenshots/final/` are the upload artifacts.
