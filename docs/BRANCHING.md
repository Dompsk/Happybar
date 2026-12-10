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
- `Scripts/check-version.sh` verifies that `Scripts/install.sh` version is newer than the latest tag
- `Scripts/release.sh X.Y.Z` performs the full release (bump, commit, tag, push, package, GitHub release)
- App reads version from `CFBundleShortVersionString`
- `install.sh` sets `CFBundleShortVersionString` and `CFBundleVersion`
- Update checker compares installed version with GitHub release tag

## Notes
- Keep `main` always releasable.
- Prefer small PRs for easier review.