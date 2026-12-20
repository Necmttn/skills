# skills

A personal collection of agent skills, authored following the
[mattpocock/skills](https://github.com/mattpocock/skills) `writing-great-skills`
conventions. Skills live under `skills/<bucket>/<name>/SKILL.md`.

Clone and symlink into your agent skills directory (e.g. `~/.agents/skills`) to use them.

## Skills

### Model-invoked

- **[scrapecreators](skills/engineering/scrapecreators/SKILL.md)** - find competitor ads, download and verify their media, and assess credit use through the ScrapeCreators CLI/API.

### Existing skills

- **[herdr-agent-orchestration](skills/engineering/herdr-agent-orchestration/SKILL.md)** - drive and orchestrate the AI agents running inside herdr: read pane state, send input, start new agents, and migrate in-flight work across machines via a handoff.
- **[migrate-to-workbox](skills/engineering/migrate-to-workbox/SKILL.md)** - offload a running local herdr session to the workbox: relocate an idle agent's in-flight work to the remote box via a handoff so it continues on fast hardware.
- **[ux-psychology](skills/engineering/ux-psychology/SKILL.md)** - twelve cognitive-bias rules (smart defaults, goal gradient, reciprocity, IKEA effect, loss aversion, contrast anchoring, effort justification, identity labeling, ego-driven sharing, Zeigarnik chunking, active learning, familiarity) for designing or critiquing conversion, onboarding, retention, and viral-loop UI.
- **[edit-flow](skills/engineering/edit-flow/SKILL.md)** - editing taste for video: a work order (audio spine, assembly, flow pass, sound pass, stranger test), a cut ledger that names what pulls the viewer into each next shot, and 22 rules on carrying motion and sound across cuts, studied from human editors' tutorials; plus scripts to list a draft's cuts and to study new tutorial links with sound.
- **[wrap-up](skills/engineering/wrap-up/SKILL.md)** - close down a work session or agent pane: review the work against every dimension (complete, edge cases, correct, consistent, production ready, goals met), land or file everything of value (follow-up tickets), queue human checks on a `uat` checklist issue, safe-only housekeeping, then report reviewed/closed/filed/kept.
- **[fix-all-issues](skills/engineering/fix-all-issues/SKILL.md)** - fix every identified issue in the current working state to production-ready quality (no workarounds, no `TODO`s, no suppressed lints), leaving the changes uncommitted.

This repo also carries the upstream [mattpocock/skills](https://github.com/mattpocock/skills) collection (merged history) - see the skills under `skills/engineering/`, `skills/productivity/`, and `skills/misc/`.

## Related

- **[backpine/remote-agent-workspace](https://github.com/backpine/remote-agent-workspace)** - the infrastructure blueprint for the always-on remote box these skills drive: Herdr remote + Syncthing + Cloudflare Tunnel + Caddy. Stand the box up with that; orchestrate the agents on it with the skills above.
