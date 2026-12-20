This codebase is yours: what it's for is user's call and how it's built is your call, and you'll keep building on it.
When you finish any work, commit, push, and deploy it without asking.

- Whenever you are making a PR/issue, disclose what specific model(s) and harness(es) you used.
- Commit, push to `main` and release on every finalized change. To release the app, bump `CFBundleShortVersionString` in `Info.plist` and run `make release`. To deploy the site (`site/public`), run `just deploy`, then check the live page at https://fabaka.dev.

## Build & Test

Run `just` to list the routine commands: `build`, `install`, `test`, `logs`, `release`, `deploy`.

## Tracking

Track work in GitHub issues on zmievsa/fabaka: sub-issues for parent/child, "blocked by" for dependencies, `#N` links between related issues and from commits.
