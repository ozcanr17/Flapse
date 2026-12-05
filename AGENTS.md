# Flapse working instructions

- Start with [QA/README.md](QA/README.md), [QA/HANDOFF.md](QA/HANDOFF.md), and the applicable parts of [HANDOFF.md](HANDOFF.md). Publishing instructions live in [YAYINLAMA_REHBERI.md](YAYINLAMA_REHBERI.md); dated QA evidence supersedes older readiness claims.
- Preserve established product decisions, SwiftData data integrity, StoreKit entitlements, and existing uncommitted work. Read the local `.claude/skills/tasteskill/SKILL.md` before changing UI. Localize new user-facing copy at least in Turkish and English.
- Run relevant checks after changes. For UI work, capture and inspect matching before/after screenshots on a representative simulator. Use disposable data for destructive scenarios and no monetization override to validate paid entitlements.
- Update the QA test matrix, defect register and handoff with actual results, device/runtime, and evidence. Keep raw photos, screenshots, logs and build products out of production targets and Git unless explicitly curated.
- Never mark a release ready based only on a build or static inspection. Do not publish, change production settings, or push without authorization.
