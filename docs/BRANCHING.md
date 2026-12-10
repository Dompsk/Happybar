# Branching & Versioning Guide

## Branches
- `main`: stable, released code. Every merge must include a version bump and tag.
- `dev`: integration branch for upcoming release.
- `feature/*`: one branch per feature or fix (e.g. `feature/clipboard-pause`).
- `hotfix/*`: urgent fixes branched from `main`.

## Workflow
1. Create a feature branch from `dev`:
   ```bash
   git checkout dev
   git pull
   git checkout -b feature/my-feature
   ```
2. Commit small, focused changes.
3. Push the feature branch:
   ```bash
   git push -u origin feature/my-feature
   ```
4. Open a Pull Request into `dev`.
5. After review and tests, merge into `dev`.
6. When ready to release:
   - Merge `dev` into `main`
   - Bump version in `Scripts/install.sh` and UI if needed
   - Update `CHANGELOG.md`
   - Bump version using `Scripts/release.sh X.Y.Z` (updates install.sh, commits, tags, pushes, creates release)
   - Commit: `chore: bump version to X.Y.Z`
   - Tag: `git tag -a vX.Y.Z -m "Happybar X.Y.Z"`
   - Push: `git push origin main --tags`
   - Create GitHub Release with notes

## Versioning
- Use semantic versioning: `MAJOR.MINOR.PATCH`
- Enable the version check hook (optional but recommended):
  ```bash
  git config core.hooksPath Scripts/git-hooks
  ```
- Single source of truth: repo-root `VERSION` file. `install.sh` reads it (fallback to its `VERSION=` line) and bundles it into the app; never hard-code version literals in Swift views (use `AppVersion.current`)
- `Scripts/check-version.sh` verifies the `VERSION` file is newer than `origin/main:VERSION`
- `Scripts/release.sh X.Y.Z` performs the full release (bump VERSION + install.sh, commit, tag, push, verify bundle version, package `Happybar-X.Y.Z.zip`, GitHub release)
- App reads version from `CFBundleShortVersionString`, falling back to the bundled `VERSION` resource (`AppVersion.current`)
- `install.sh` sets `CFBundleShortVersionString` and `CFBundleVersion` from `VERSION`
- Update checker compares installed version with the raw `VERSION` on GitHub (5s timeout), falling back to the Releases API (10s timeout); the download asset is always `Happybar-{version}.zip` (`AppVersion.assetFileName`)

## Notes
- Keep `main` always releasable.
- Prefer small PRs for easier review.