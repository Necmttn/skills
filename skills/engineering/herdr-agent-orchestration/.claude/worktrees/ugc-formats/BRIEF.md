# Lane brief: UGC formats for Shopify app acquisition

Scope note: this lane runs on the owner's Mac. The global rules in `~/.claude/CLAUDE.md` apply.
Coordinator: the Claude session in herdr pane `wBM:p1` (workspace "Projects").

## Goal

The owner plans to build small-scope Shopify apps (reference concept: https://discountkit.app/, an old app idea rebuilt with better UX).
The owner wants UGC video as an acquisition channel for such apps.
Find the UGC formats that already move Shopify merchants to install apps.
The owner's example of the target format: "this is how I increased my Shopify store income 2-3x".

## Questions to answer

1. Which short-video formats promote Shopify apps or Shopify store tactics, and get reach? (TikTok, Instagram Reels, YouTube Shorts.)
2. For each format: the hook line template, the beat structure, the length, the on-screen proof (dashboard screenshot, screen recording, before/after), and the call to action.
3. Who makes them: merchant founders, ecommerce educators, agencies, faceless tutorial accounts, or paid UGC creators?
4. Which Shopify app companies run UGC or creator programs today? Give evidence (ad library entries, creator posts with disclosure, affiliate programs).
5. Which formats fit a small utility app (discounts, badges, size chart, shipping bar)? A utility app has no dramatic story, so name the angle that works.
6. What does not work? Give counter-examples with low reach.

## Method

- Search by task in treg (`catalog_search`): TikTok keyword video search, TikTok hashtag posts, Instagram reels search, YouTube search, Meta and TikTok ad libraries. Read `catalog_get` for the price before each paid call.
- Use the lazyreel MCP tools (`niche_report`, `study_videos`, `breakout_laws`) where they fit. Use the `scrapecreators` skill for creator and ad data.
- Seed queries: "shopify app", "shopify apps you need", "best shopify apps", "shopify tips", "increase aov shopify", "shopify conversion rate", "shopify store revenue", "how i scaled my shopify store", "shopify discount app", "shopify bundle app".
- Sample at least 150 videos. Tag each with a format label. Rank formats by median views and by count of breakout videos.
- Open at least 30 videos (transcript or frame study) before you name a format. Metadata alone is not evidence.

## Limits

- Research only. Do not post, message creators, or start campaigns.
- treg spend cap for this lane: 3.00 USD. Stop and report if you reach it.
- Do not send the owner's name, email, or project names to an outside service.
- Write only inside this worktree: `/Users/necmttn/Projects/shopify-app-radar/.claude/worktrees/ugc-formats`.

## Deliverables

- `research/raw/videos.jsonl`: one record per sampled video (url, platform, creator, views, likes, date, query that found it, format label, app named).
- `research/ugc-formats.md`: ranked formats. Each format has a hook template, beats, 3 or more example links with view counts, the creator type, and the fit for a small utility app. End with a 5-video test plan for a new app.
- `docs/handoffs/ugc-formats.md`: recovery record (goal, artifact paths, checks run, remaining work, next action).
- Every claim in the report links to a video or a raw record.

## Delivery

- Publication hold: this repository has no remote. The coordinator holds publication. Commit your work on branch `research/ugc-formats` with normal hooks. Do not create a remote or a PR.
- The coordinator runs the cross-engine review. Do not start a review yourself.
- When complete, reply `DONE` with the report path and the commit SHA.
