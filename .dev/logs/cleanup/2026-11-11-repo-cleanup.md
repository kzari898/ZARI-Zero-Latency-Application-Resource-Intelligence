---
title: Repo cleanup - untrack secrets and build output, move clutter to .dev/rough
status: done
created: 2026-11-11
updated: 2026-11-11
area: cleanup
---
## Request
Clean the repo and move unneeded files to `.dev/rough/` in an organised way.

## Actions
- SSH key pair `Downloads` / `Downloads.pub` (committed, likely pushed): `git rm --cached`, moved to `~/.ssh/zari_repo_ed25519(.pub)`.
- Untracked (kept on disk): `backend/node_modules/`, `ZariBackend/bin/`, `ZariBackend/obj/`, `ZariBackend/.vs/`.
- Moved to `.dev/rough/` (see `.dev/rough/README.md`): prototypes, stale analyzer report, thesis docs, IDE .iml files.
- `.gitignore`: added SSH key patterns, build output, `node_modules`, `.dev/rough/`.
- Kept `blobs/` (used by `windows/CMakeLists.txt` for the TFLite DLL).
- Nothing committed; changes are staged/unstaged in the working tree.

## Outcome
About 6,500 files leave git tracking on the next commit. The app/build is unaffected.

## Follow-ups
- URGENT: revoke the leaked SSH key on GitHub/servers; it stays in git history (purge with git filter-repo if needed).
- `functions/.env` untracked - see logs/cleanup/2026-11-11-untrack-env-ignore-graphify.md.
- graphify-out ignored and graph refreshed - see logs/tooling/2026-11-11-graphify-finalise.md.
