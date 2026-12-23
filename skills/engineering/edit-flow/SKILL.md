---
name: edit-flow
description: Editing taste for video - how a human editor carries motion and sound across cuts so a film flows instead of being a row of good shots. Gives a work order (audio spine, assembly, flow pass, sound pass, stranger test), a cut ledger that names what pulls the viewer into every next shot, 22 studied editing rules with skip conditions and checkable symptoms, and scripts to study new tutorial links by watching them with sound. Use when planning, building or reviewing any video edit (launch film, product demo, ad, UGC cut, Remotion, HyperFrames or raea composition), when a draft "has no flow", feels stop-start, or every shot looks good but the whole does not, before a sound design pass, or when the user gives tutorial links to learn editing from.
---

# Edit Flow

A draft where every shot looks good and everything moves can still have no flow. Flow lives **between** shots: what the picture and the sound do across each cut. This skill makes that explicit and checkable.

It adds to the build skills, it does not replace them. Build with `/launch-motion-library`, `/hyperframes`, `/raea`, `/video-decompiler` or the project's own skill. Where a house rule of the build skill disagrees with a rule here, the house rule wins (see "Known conflicts" in [RULES.md](RULES.md)).

## Work order

1. **Audio spine first.** Before any picture: the song cut to length (intro, build, peak, breather, out), scratch voice, rough effects. Decide if music or effects lead. Mark the beats. Picture is cut to this.
2. **Assembly before polish.** Whole film end to end with simple cuts. No grade, no effects, no transitions until the order works. Cut what does not move the story, even when it is the best-looking shot.
3. **Flow pass.** Fill the cut ledger (below) for every cut. Fix each cut that has no pull.
4. **Sound pass.** One category at a time: base, whooshes, risers, hits, mechanics, ambience. Then the solo effects test (rule 12).
5. **Restraint pass.** Delete every transition and effect that does not connect scenes, build rhythm or add meaning. Two transitions back to back cancel each other.
6. **Stranger test.** Watch once as a first-time viewer, muted, then with sound. Show it to a person who is not an editor. If they cannot follow it, that is the fault to fix first.

## The cut ledger

For a rendered draft, make the skeleton, then judge each row by looking at the pair image and listening to the cut:

```bash
bash SKILL_FOLDER/scripts/cut-ledger.sh draft.mp4 out/ledger   # cuts.tsv, pairs/NNN.jpg, ledger.md
```

Each row of `ledger.md` needs one **pull** - the thing that takes the eye and ear into the next shot:

| Pull | What it means | Rule |
|---|---|---|
| matched motion | same direction and same speed on both sides | 8, 20 |
| eye trace | the next detail appears where the viewer was looking, even if its shape changes | 7b |
| matched position | main shape at the same spot and size | 1, 7, 10, 22 |
| sound leads | a cue, a whoosh or the next voice starts before the cut | 6 |
| sound continues | one sound runs unbroken across the cut | 13, 16 |
| look or gesture | a glance, a point, a gesture that the next shot completes | 6, 20 |
| beat | the action in the new shot lands on the beat | 2 |
| cause | the old shot makes a need that the new shot answers | 5 |
| contrast | a deliberate break: silence, a hold, a hard stop | 3, 4, 22 |

A cut with no pull is a swap. Either give it one or remove the cut. "contrast" is allowed only after a steady pattern exists to break.

## The five faults that cause "no flow"

Check these first; in code-made films they are nearly always present.

1. **Every shot eases in and eases out.** Ease-out meets ease-in at each cut, so the film brakes and restarts at every cut. Keep speed through the cut: exit fast, enter fast, slow down in the middle of the shot, and decelerate fully only for text or a hold (rule 8).
2. **Cuts sit on the beat, actions land late.** Cut 3 to 10 frames before the beat so the action's peak hits the beat (rule 2).
3. **Each shot has its own sound.** Effects start and stop inside shot boundaries. Run one sound envelope across the group, and let whooshes start about 0.5 s before the cut (rules 16, 6).
4. **The eye has to hunt.** Pause on the last frame. Check where the viewer looks first after the cut (rule 7b). Under 10 frames a shot, lock the main shape to one point and size (rule 7).
5. **Music from wall to wall, no silence.** Nothing can land because nothing stops. Drop the music where a real sound can carry the beat, and put a hold or silence after the loudest moment (rules 13, 3, 22).

## Rules

The 22 studied choices are in [RULES.md](RULES.md): the rule, why it works, when to skip it, and a symptom to check for. Read the group that matches the pass you are in:

- pacing and story (1 to 5) - assembly
- motion and visual focus (6 to 11) - flow pass
- sound design (12 to 16) - sound pass
- launch scripts and breakdowns (17 to 22) - before the script and at the ending

Where each rule came from, what was watched and what could not be verified: [SOURCES.md](SOURCES.md).

## Learn from new links

To add rules from new tutorials (any link `yt-dlp` can read, or a local video file):

```bash
bash SKILL_FOLDER/scripts/study-links.sh links.tsv out/study   # one notes/NN.md for each link
```

`links.tsv` has one row for each link: `id<TAB>url<TAB>second<TAB>focus`. The script cuts a 3 minute window around the second, gets the transcript, and has a model that can watch video with sound write the note (prompt in the script). Then add a rule to RULES.md only when the note states a choice, a skip condition and a symptom. Record in SOURCES.md what the model could not see or hear. Timings in a note are to about half a second; do not copy frame-exact numbers from it as fact.

## Report

For a reviewed draft, give: the ledger with a pull for each cut, the cuts changed and why, the result of the solo effects test, who watched it with sound, and the weakest two seconds. Stills cannot certify pacing or sound; say so when no playback review was possible.
