# Sources

The original 22 links come from a thread by @beegnyc (2026-12-20): https://x.com/beegnyc/status/2134363157141582132. The thread's prompt, kept as the study brief:

> go through these links. watch with sound on. flag any link you can't open and keep going.
> for each link, study the editor's choice. what breaks if you remove it? note why it works, when to skip it, and how you would spot the same problem in a different edit.
> compare both sides of each cut. ask what pulls you into the next shot, like matching motion or letting sound lead.
> save those choices as one reusable editing skill for my next project.

## How they were studied (2026-12-20)

- Links 01 to 16 (YouTube) and 20 to 22 (Notion video breakdowns): a 3 minute window around the linked second was cut and watched with its sound by Gemini Carbon (`agy`, video and audio read natively), together with the full transcript (YouTube captions, or whisper.cpp large-v3-turbo). One note for each link.
- Links 17 to 19 (X articles): the full article text was read. Their embedded pictures were not studied.
- All 22 links opened. Nothing was skipped.

Additional source 07b comes from the owner. I checked the caption and sampled frames, without audio review.

## Limits

- Times in the notes are to about half a second. Frame counts and dB values that a tutorial did not state are estimates by ear and eye. RULES.md keeps only the values a source stated or that are safe as starting points.
- Spot checks against the real files with ffmpeg: the music drop in link 03 (a 4 dB dip in the stated two seconds) and the near silence in link 12 (about -35 to -39 dB in the stated two seconds) were confirmed. One stated "drop to silence" in link 12 was not silent on measurement. Read the notes as good on what happens and approximate on when.
- Cut times: for link 02 the note's cut times differ from ffmpeg scene detection on the same clip by 0.2 to 1.3 s. The shots it describes are the right ones (checked on a pair image). Use `scripts/cut-ledger.sh` for cut times, never a note.
- Link 05: the first window ended before the demo it points to. A second window (note `05b`) covers the demo and was watched with sound.
- Link 08: no speech in the tutorial. The window shows the speed-ramp method; no title appears in it, so "slow down for the title" rests on the curator's line.
- Link 19: the article text does not describe the "earlier shot, wider" choice. Rule 19 rests on the curator's line.
- Link 20: the gesture cuts were seen scrubbed with the sound muted by the presenter.
- Link 21: the finished spot is never played in the window.

## The links

| # | Rule | Source | Linked moment |
|---|---|---|---|
| 01 | compress an action | Andrew, "The Power of SIMPLE Editing" https://www.youtube.com/watch?v=pdLEHfkwgV8&t=43s | 0:43 |
| 02 | action on the beat | Tim Runia, "The ONLY 5 Editing Secrets You Need to Tell Any Story" https://www.youtube.com/watch?v=dhpazqW_OaU&t=529s | 8:49 |
| 03 | land a joke | Sleepy Charlie, "How to Edit like a GOD" https://www.youtube.com/watch?v=D6N_0QChktI&t=137s | 2:17 |
| 04 | leave a pause | Tommy DeWitt, "My Edits Have 100M+ Views. Here's How I Know When to Cut." https://www.youtube.com/watch?v=o1kDjW1xXSQ&t=520s | 8:40 |
| 05 | set up the next feature | Y Combinator, "This Is How You Should Actually Make Launch Videos" https://www.youtube.com/watch?v=v12aSIZIXUs&t=2001s | 33:21 |
| 06 | when to move the camera | Herman Huang, "Why Your Video Transitions SUCK (And How to FIX IT)" https://www.youtube.com/watch?v=FZS0olGLPIw&t=65s | 1:05 |
| 07 | match cuts | Karl Shakur, "The PERFECT Match Cut Transition (Tutorial)" https://www.youtube.com/watch?v=CWb6ldBOhNE&t=184s | 3:04 |
| 07b | eye trace | AL, The Creator https://www.instagram.com/reel/DhQpkn_IvD4/ | 0:06–0:15 |
| 08 | speed through the cut | HOBO Ae, "Furys flow style edit tutorial, after effects" https://www.youtube.com/watch?v=rLU8DswsFwc&t=172s | 2:52 |
| 09 | flash transitions | aaronWORLDD, "My Favourite Transition is Stupidly Simple" https://www.youtube.com/watch?v=XWalJh17XPQ&t=248s | 4:08 |
| 10 | before and after | Creative Mind new journey, "Create Insane Motion Graphics With Claude" https://www.youtube.com/watch?v=tsGB-DIwZbo&t=316s | 5:16 |
| 11 | colour for focus | Andrew, "How to Color Grade like a Pro but I don't waste your time" https://www.youtube.com/watch?v=RNwucCAbc-Q&t=186s | 3:06 |
| 12 | solo effects test | Tim Runia, "The ONLY 3 Sound Effects You Need to Tell Any Story" https://www.youtube.com/watch?v=JOm_EqBoW0M&t=584s | 9:44 |
| 13 | drop the music | Christopher Balladarez, "How I Sound Design My Cinematic Films (Tutorial)" https://www.youtube.com/watch?v=MrDjaN-Fos0&t=286s | 4:46 |
| 14 | steady pulse | Skymography, "How To Sound Design ANYTHING." https://www.youtube.com/watch?v=c0YINYT4Ozw&t=777s | 12:57 |
| 15 | reverb on the end | Gaku Lange, "How I Improved My Sound Design (and you can too)" https://www.youtube.com/watch?v=x7DITSVQChM&t=416s | 6:56 |
| 16 | sound bridges | Elliott Sauvage, "MY SOUND DESIGN PROCESS, Skoda Spec Ad Breakdown" https://www.youtube.com/watch?v=1SzotB2c7m8&t=646s | 10:46 |
| 17 | open a launch script | Andrey (Skale), "How we write the scripts behind million-view launch videos" https://x.com/dchernyshuk/status/2132843830336700657 | article |
| 18 | texture | VETTED with Fixe Studio, "video editing is now the most important art form" https://x.com/actuallyvetted/status/2068044580822368455 | article |
| 19 | reuse a shot wider | VETTED with Red5, "how to stand out as a video editor in 2026" https://x.com/actuallyvetted/status/2052724566179610766 | article |
| 20 | cut on a gesture | Beech, GTE x Polymarket breakdown https://quickest-seed-e77.notion.site/GTE-video-breakdown-2a801074825d80aba27dda3393469379 | 6:04 |
| 21 | graphics on their own layer | Beech, Whop GTA-inspired spot breakdown https://quickest-seed-e77.notion.site/GTA-video-breakdown-23801074825d80b6b155f1571f27f653 | 5:27 |
| 22 | hold the final figure | Beech, Whop $2B milestone breakdown https://quickest-seed-e77.notion.site/Whop-2b-video-breakdown-2af01074825d80469a8ee66daa1113f6 | 10:17 |

The raw study notes are in [study/notes/](study/notes/), one file for each watched link (`05b` is the second window of link 05, and `07b` is a separate reel). The link list in the script's input format is [study/links.tsv](study/links.tsv). The articles 17 to 19 are linked, not copied.
