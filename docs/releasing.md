# Publishing Questie Together

Pushes and pull requests run tests and check that two builds of the installable ZIP match. Publishing a GitHub release, including a prerelease, runs those checks again and sends the verified addon to CurseForge. A tag or a saved draft alone does not publish a file.

## Repository setup

Under **Settings → Secrets and variables → Actions**, set the repository variable `CURSEFORGE_PROJECT_ID` to the numeric ID on the [CurseForge author dashboard](https://authors.curseforge.com/). Store a [CurseForge upload token](https://support.curseforge.com/support/solutions/articles/9000197321-curseforge-upload-api) as the repository secret `CF_API_TOKEN`. Only trusted maintainers should be able to publish releases or change their workflows. Never put a token in a file or release note.

The uploader looks up WoW Forever 1.60.1 under game version type 88568. When updating the game interface, review the version checks in `tools/package.py`, `tools/publish.py` and their tests together.

## Release steps

1. Update both TOC versions and the changelog. Run `python tools/test.py`, `python -m unittest discover -s tests -p "test_*.py"` and `python tools/package.py` with the dependencies in the README.
2. Commit and push. Wait for CI, then draft a release on the tested commit with the matching tag, for example `v0.1.0-beta.1`.
3. Add player-facing notes and attach the single `dist/QuestieTogether-<version>.zip`. Attach it before publication for immutable releases. For mutable releases without a ZIP the workflow can add one.
4. Select **pre-release** for a test build. Publish and follow **Actions → Publish to CurseForge**. Alpha tags stay alpha, beta and rc tags map to beta, and plain versions map to release unless marked as a prerelease.
5. Check the reported file ID in CurseForge. An accepted upload can still be waiting for moderation.

## Recovery

For missing configuration or a definite upload rejection, fix the cause and rerun the failed job. A successful file ID is recorded as a status on the tagged commit, so rerunning skips that upload. An interruption during upload leaves an unresolved status. Check the project's file list before retrying. If no file was accepted, publish a new version after fixing the cause. Avoid moving a published tag.
