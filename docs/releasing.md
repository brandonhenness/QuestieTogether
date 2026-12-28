# Publishing Questie Together

Pushes and pull requests run tests and check that two builds of the installable ZIP match. Publishing a GitHub release, including a prerelease, runs those checks again and sends the verified addon to CurseForge. A tag or a saved draft alone does not publish a file.

## Local builds and public betas

Starting with `0.2.0`, use separate counters for local tests and public betas. Include the full version when naming a ZIP, referring to a build or asking for a bug report. Players can check the loaded version with `/qtg status`.

| Build | Example version | When to advance |
| --- | --- | --- |
| Local test | `0.2.0-local.1` | Increase the local number for each changed build installed locally or sent to testers. Rebuilding the same files keeps the same number. |
| Public beta | `0.2.0-beta.1` | Increase the beta number only when preparing a public beta for GitHub and CurseForge. |

For example, `0.2.0-local.1` and `0.2.0-local.2` can lead to `0.2.0-beta.1`. For another build of the same version, advance the relevant counter to `0.2.0-local.3` or `0.2.0-beta.2`. Compare numbers within each channel.

For a standalone bug fix, advance the patch number and keep the current release channel. For example, the single-gear fix after `0.2.0-beta.1` ships as `0.2.1-beta.1`. Start both counters at 1 for a new base version.

Use the same version in both TOCs and the newest heading in `CHANGELOG.md`. Mark test builds **Local build**. The packager accepts these builds and the publisher rejects them. Local builds leave the README download link and published tags unchanged.

## Repository setup

Under **Settings → Secrets and variables → Actions**, set the repository variable `CURSEFORGE_PROJECT_ID` to the numeric ID on the [CurseForge author dashboard](https://authors.curseforge.com/). Store a [CurseForge upload token](https://support.curseforge.com/support/solutions/articles/9000197321-curseforge-upload-api) as the repository secret `CF_API_TOKEN`. Only trusted maintainers should be able to publish releases or change their workflows. Never put a token in a file or release note.

The uploader looks up WoW Forever 1.60.1 under game version type 88568. When updating the game interface, review the version checks in `tools/package.py`, `tools/publish.py` and their tests together.

## Release steps

1. Give the tested code its public version in both TOCs and the changelog. Summarize the changes since the last public release in `docs/<version>.md`, for example `docs/0.2.0-beta.1.md`. Update the README download link, notes link and ZIP name for the release. Run `python tools/test.py`, `python -m unittest discover -s tests -p "test_*.py"` and `python tools/package.py` with the dependencies in the README.
2. Commit and push. Wait for CI, then draft a release on the tested commit with the matching tag, for example `v0.2.0-beta.1`.
3. Add player-facing notes and attach the single `dist/QuestieTogether-<version>.zip`. Attach it before publication for immutable releases. For mutable releases without a ZIP the workflow can add one.
4. Select **pre-release** for a test build. Publish and follow **Actions → Publish to CurseForge**. Alpha tags stay alpha, beta and rc tags map to beta, and plain versions map to release unless marked as a prerelease.
5. Check the reported file ID in CurseForge. An accepted upload can still be waiting for moderation.

## Recovery

For missing configuration or a definite upload rejection, fix the cause and rerun the failed job. A successful file ID is recorded as a status on the tagged commit, so rerunning skips that upload. An interruption during upload leaves an unresolved status. Check the project's file list before retrying. If no file was accepted, publish a new version after fixing the cause. Avoid moving a published tag.
