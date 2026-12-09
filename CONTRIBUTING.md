# Contributing

Thanks for your interest in improving AIBar!

## Development setup

1. macOS 26 or later with Xcode 26 (or the Swift 6.2+ toolchain).
2. Clone the repository and build:

   ```bash
   scripts/build.sh --run
   ```

   You can also open `Package.swift` in Xcode.

## Guidelines

- Keep the app dependency-free: Apple frameworks only.
- Match the existing style — small types, `@MainActor` for UI code, doc comments on
  non-obvious behaviour.
- Use native controls and Liquid Glass APIs rather than hand-rolled imitations.
- Test both the floating window and a dedicated window, with at least two accounts.
- Never commit secrets, signing identities, or personal data.

## Commit messages

Use [Conventional Commits](https://www.conventionalcommits.org/):

```
feat: add per-account custom URLs
fix: keep focus in prompt after switching accounts
docs: explain the link policy
```

## Pull requests

1. Fork and create a branch from `main`.
2. Make your change and confirm `scripts/build.sh` succeeds.
3. Update `README.md`, `docs/` and `CHANGELOG.md` if behaviour changes.
4. Open a pull request describing what changed and how you tested it.
