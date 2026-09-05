---
name: mobile-onboarding-catalog
description: Use benchmark examples and reusable patterns to design or audit consumer mobile onboarding. Apply when the task needs concrete flow references, paywall placement examples, or onboarding benchmarks.
---

# Mobile Onboarding Catalog

Named, reusable onboarding patterns distilled from ~20 benchmark consumer apps, each mapped to the cognitive-bias rule it exploits and the apps that prove it. This is the pattern layer; [CATALOG.md](CATALOG.md) is the evidence layer (per-app flows, exact numbers, sources, resource directory) and [SCREENS.md](SCREENS.md) is the reference layer (wireframe transcriptions of real onboarding screens, mapped to these patterns - read it before generating screens).

This skill pairs with `ux-psychology`. When a pattern below references "rule N", that is a rule in [ux-psychology/SKILL.md](../ux-psychology/SKILL.md) - apply that rule's Action/Copy lines too. This skill answers "what do the best apps actually build"; ux-psychology answers "why it works".

## The two dominant onboarding models

Every strong consumer flow is one of two shapes. Pick one before designing screens.

- **Value-first / freemium** - deliver a real core experience (or a signed commitment) inside onboarding, then a soft or trial paywall later. Best when the product's value is self-evident in one action (a lesson, a meditation, a personalized feed). Apps: Duolingo, Headspace, Spotify, Fabulous, BeReal.
- **Quiz-funnel / commitment-first** - a long personalization quiz builds a plan/projection, then a hard paywall banks on the sunk time and emotional investment. Best when value needs proving via personalization (a plan, a projection, a reading). Apps: Noom, Cal AI, Runna, Flo, Babbel, RISE.

Universal across both: the account/paywall gate comes AFTER value or investment, never first (Duolingo's +20% DAU from moving signup behind the first lesson is the canonical proof - see CATALOG).

A third, narrow option: **no onboarding at all**. When the first action IS the value (a browse app like Mobbin, an AI chat's first prompt), the best flow gets out of the way - AI products dominate the shortest flows in Mobbin's 1,460-flow study, and only 7% of AI apps personalize up front (they let the product learn from usage). Length itself is not the enemy: the average app runs 25 onboarding screens, and finance/health/education winners run the longest flows - they just make them feel short (P14-P16, P3).

## Pattern router

Read [PATTERNS.md](PATTERNS.md) after selecting the flow model.

- Value-first flows usually need P1, P2, P6, P10, P14, and P16.
- Quiz-funnel flows usually need P3 through P10, P12, P14, and P17.
- Social or recap products can also use P11.
- Empty-workspace products can also use P13 and P16.
- Read only the cited pattern sections for a focused audit.

## Generation workflow

1. Pick a model (value-first vs quiz-funnel vs no-onboarding) from the app's value type.
2. Open with an outcome-first welcome (P14), never a feature list. Pull the closest reference screen from [SCREENS.md](SCREENS.md) before writing any screen.
3. Sequence the eureka funnel (ux-psychology REFERENCE "Eureka sequences"): core value or quiz first, then 1-3 ownership preferences (P6), then interactive commitment (P7), then the gate framed as saving progress. Signup is the last screen, never the first.
4. Place the paywall per P8 (Day-0, anchored) or defer per the value-first model.
5. Prime notifications per P10; add a virality loop per P11 if there's a shareable asset; consider a founder's touch at the aha seam (P15).
6. Replace any explainer screens or tour popups with just-in-time guidance + a persistent checklist (P16).
7. Cross-check every screen against the matched ux-psychology rules before writing markup.

## Audit workflow

For an existing flow: map each screen to a pattern above, then check the linked ux-psychology rule's failure modes. Report **pattern absent/violated -> the exemplar app that does it -> concrete change**, citing the reference screen in [SCREENS.md](SCREENS.md) so the change is concrete rather than abstract. Compare the flow's paywall placement and quiz length against the CATALOG benchmarks - and against the platform average (iOS 26.5 screens, Android 24.9, web 21.0), since "too long" is usually the wrong diagnosis.

## Ethics

Same honesty line as ux-psychology. Quiz-funnels (P3/P4) must use every answer in the output - a long quiz over a canned result is Barnum fraud. Paywalls (P8/P9) must state trial terms and real charge dates. Invite gates (P11) must name their price. These patterns reduce friction toward what the user already wants; they must not fabricate urgency or trap.
