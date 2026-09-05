---
name: ux-psychology
description: Apply cognitive-bias rules to conversion interfaces. Use for behavioral UX critiques or designs involving gates, pricing, progress, retention, sharing, tutorials, or first-run motivation.
---

# UX Psychology

Twelve cognitive-bias rules for generating or critiquing UI. Rules 1-6 drive conversion on a single screen; rules 7-9 drive retention and acquisition across the product; rules 10-12 drive onboarding completion (most apps lose ~77% of users in the first 3 days - these are the counter). Each rule fires on a trigger surface - when the UI you're building or reviewing matches a trigger, apply that rule. For the psychology, evidence, and worked app examples behind each rule, see [REFERENCE.md](REFERENCE.md).

## Rule router

Read the matched sections in [RULES.md](RULES.md):

- Forms and settings: rules 1 and 12.
- Progress, onboarding, and setup: rules 2, 3, 4, 7, 10, 11, and 12.
- Paywalls, pricing, renewal, and warnings: rules 3, 5, and 6.
- Results, profiles, and dashboards: rules 7 and 8.
- Sharing and referral: rule 9.

Read [REFERENCE.md](REFERENCE.md) only when evidence, failure modes, or worked examples affect the design.

## Critique workflow

When reviewing an existing screen:

1. Identify which trigger surfaces the screen contains (form? gate? price? progress? warning? reveal? profile? share? tutorial? first-run?).
2. For each matched rule, check its Action and Copy lines in [RULES.md](RULES.md). Each violation is a finding.
3. Report findings as: **rule → violation → concrete rewrite** (the exact replacement default, copy, or layout change).

## Generation workflow

When building a new screen, run the trigger list before writing markup. Apply every matched rule in the first draft - defaults pre-filled, progress pre-seeded, gates delayed, prices anchored. Don't bolt them on after.

## Ethical boundary

These patterns reduce friction toward what the user already wants; they must not manufacture false urgency or trap users. Loss-aversion framing must state *true* consequences (files really will be deleted). Never fabricate scarcity, hide cancel paths, or use confirm-shaming for harmless dismissals - "I accept the risk" is for real risk only.

The retention/virality rules have the same honesty line. Effort justification must stage *real* computation - collecting inputs the output never uses is Barnum-effect fraud. Labels must be grounded in the user's actual data, not universally flattering horoscopes. Share-gates must say what unlocking costs ("Invite a friend to see your full recap"), never harvest contacts silently.
