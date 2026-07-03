---
name: release
description: >-
  Cut a new versioned release of MangaDex Client by pushing a `v*` tag, then
  curating and publishing the draft release that the "Release" workflow
  creates. Use when the user asks to "create a release", "cut a release",
  "release a new version", "tag a release", "publish a release", or asks to
  make a new release tag after merging a PR.
disable-model-invocation: true
---

# Release

Cut a release for `mangadex-client`. A release is built and published by the
`release.yml` workflow, not by hand: pushing a `v*` tag triggers the
**Release** workflow, which builds and tests the app, packages a DMG, creates
a DRAFT GitHub release authored by `github-actions[bot]`, and uploads the
`.dmg`. The release is then curated and published by editing that draft.

## Critical rule

NEVER run `gh release create` in this repo. Creating the release manually
makes the human the author and reduces the workflow to merely attaching
assets. Editing and publishing the bot-created draft preserves
`github-actions[bot]` as author.

## Procedure

### 1. Pre-flight

1. `git fetch --tags --quiet` and confirm `origin/main` is the intended
   release point. Tag the exact `origin/main` HEAD commit; do not require a
   local `main` checkout (local branches are often stale).
2. Find the latest tag: `git tag --sort=-v:refname | head -1`.
3. List what is new since it: `git log --oneline <latest-tag>..origin/main`.
4. Decide the next version (semver, `vX.Y.Z`). When the bump size is
   ambiguous, ask the user: patch (`v1.0.1`) for a single small fix, minor
   (`v1.1.0`) for features or a batch of changes, major (`v2.0.0`) for
   breaking changes. Do not guess silently.
5. **Verify the app version matches the target tag BEFORE tagging.** The DMG
   filename derives from `MARKETING_VERSION` in `MangaDexClient/project.yml`
   (via `CFBundleShortVersionString`), which is decoupled from the git tag.
   Read it and compare to the target `X.Y.Z`:

   ```bash
   grep MARKETING_VERSION MangaDexClient/project.yml
   ```

   If it does not match the target tag, STOP and inform the user — do not
   tag yet. Once they confirm, bump `MARKETING_VERSION` in `project.yml` to
   `X.Y.Z` and land it on `main` (via the normal gated-commit flow) so the
   tag points at a commit whose DMG carries the matching version.

### 2. Create and push the tag

```bash
git tag -a vX.Y.Z <origin/main-HEAD-commit> -m "vX.Y.Z

- <one line per notable change, referencing PR #N>"
git push origin vX.Y.Z
```

The tag push triggers the workflow. Confirm it started:

```bash
gh run list --workflow=release.yml --limit 3
```

### 3. Wait for the draft

The workflow builds, tests, packages the DMG, and creates a DRAFT release
under `GITHUB_TOKEN`. Wait for the run to finish (`gh run watch <id>` or poll
`gh run list`), then confirm the draft exists, is bot-authored, and has the
DMG attached:

```bash
gh release view vX.Y.Z   # author should be github-actions[bot]; asset: *.dmg
```

If the run fails, fix forward and re-push a new tag rather than hand-creating
a release.

### 4. Curate release notes

Write notes grouped by theme:

- `## H2` sections by area (e.g. Features, Fixes, Performance). Append
  `(new)` to section titles for net-new capabilities.
- One bullet per notable change, referencing PR/commit where useful.
- Link to files with absolute `github.com/.../blob/main/...` URLs so links
  work from the Releases page.
- Note the macOS floor (14) and that the DMG is ad-hoc signed; see
  [SIGNING.md](../../../SIGNING.md) for the Gatekeeper step.

### 5. Publish the draft

Publishing is an outward-facing action. Confirm the curated notes with the
user, then publish by EDITING the draft (never create):

```bash
gh release edit vX.Y.Z --notes-file <notes.md> --title vX.Y.Z \
  --draft=false --latest
```

## Notes

- Tag format is `vMAJOR.MINOR.PATCH`. The tag push is the only release
  trigger; non-tag pushes and PRs only build and test.
- The DMG is unsigned for distribution (ad-hoc signed). First-launch
  Gatekeeper steps live in `SIGNING.md`.
