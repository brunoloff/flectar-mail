# AGENTS.md — brunoloff fork of Flectar Mail

This file exists only on the `brunoloff` branch of
[brunoloff/flectar-mail](https://github.com/brunoloff/flectar-mail), a fork of
[flectar/mail](https://github.com/flectar/mail). It must never be part of a
pull request to upstream.

## Top priority: stay modular

This is someone else's project. Every change must be easy for the upstream
maintainer to accept or reject on its own, and easy for this fork to keep
pulling upstream improvements forever. In practice:

- **One logical change per branch.** A fix, a feature, a refactor: each gets
  its own `brunoloff-<topic>` branch. Never bundle unrelated changes, even
  small ones, even "while I'm here" cleanups.
- **Minimal diffs.** Touch as few lines and files as possible. No drive-by
  reformatting, renaming, reordering, or dependency bumps. Follow the existing
  style and architecture rather than "improving" it.
- **Prefer additive changes.** New files, new modules, new functions, settings
  and extension points beat rewriting existing code. Where existing code must
  change, keep the hunk small and self-contained so upstream merges rarely
  conflict.
- **Keep fork-only things out of PR branches.** Personal tweaks (this file,
  `CLAUDE.md`, the debug-info block at the end of `.cargo/config.toml`, any
  personal defaults) live only on `brunoloff`. Mark fork-local hunks inside
  shared files with a `brunoloff fork-local` comment.
- **Don't fight upstream.** If upstream solves the same problem differently,
  drop ours and take theirs.

## Branches and remotes

| Name | Role |
| --- | --- |
| `upstream` remote | `flectar/mail`, read-only (push URL is disabled) |
| `origin` remote | `brunoloff/flectar-mail`, the fork |
| `main` | Pristine mirror of `upstream/main`. Never commit to it. |
| `brunoloff` | Default branch: what we actually build and use. `main` + fork-local commits + merged `brunoloff-*` topic branches. |
| `brunoloff-<topic>` | One topic each. |

Topic branches come in two kinds:

- **Upstreamable** (fixes or features meant for a PR): branch from
  `upstream/main`, **not** from `brunoloff`, so the PR contains nothing
  fork-local. Then merge the branch into `brunoloff` to use it.
- **Personal** (never going upstream): may branch from `brunoloff`.

## Routine workflows

Start an upstreamable change:

```bash
git fetch upstream
git switch -c brunoloff-<topic> upstream/main
# ...work, commit...
git switch brunoloff && git merge --no-ff brunoloff-<topic>
```

Pull upstream improvements:

```bash
git fetch upstream
git switch main && git merge --ff-only upstream/main && git push origin main
git switch brunoloff && git merge upstream/main
```

Use merges, not rebases, on `brunoloff` (it is pushed and shared). `rerere` is
enabled in this clone so a resolved conflict is resolved once.

Before opening a PR, rebase the topic branch on the latest `upstream/main`,
check `git diff upstream/main...HEAD` contains only the topic, then
`git push origin brunoloff-<topic>` and open the PR from the fork against
`flectar/mail:main`.

When upstream merges a PR, the next `git merge upstream/main` into `brunoloff`
absorbs it cleanly; delete the topic branch. When upstream rejects one, keep
the branch merged into `brunoloff` and treat it as personal.

When the maintainer pushes commits to one of our open PR branches, merge the
updated branch into `brunoloff`, so the fork runs the reviewed version.
**Exception: database migrations.** They are numbered by position
(`PRAGMA user_version` counts them), so a migration that isn't in upstream yet
can take the slot of upstream's next migration in the real local database. The
database would then skip upstream's migration for good. Merge such a branch
only up to the commit before the migration, or wait until upstream merges it.

## Upstream rules that every PR must follow

Read [CONTRIBUTING.md](CONTRIBUTING.md). Key points:

- Open an issue before substantial features, architecture changes, new
  dependencies or protocol changes.
- Disclose material use of generative tools in the PR description.
- Add or update tests for behaviour changes.
- Don't edit `lang/*/LC_MESSAGES/` (Weblate owns them). If `.slint` strings
  change, regenerate and commit only `lang/flectar-mail.pot`.
- Shared code gates platforms with capability aliases (`mobile`, `desktop`,
  `linux_desktop`), never OS names; see [platform/README.md](platform/README.md).
- Never commit real mail, credentials or tokens; use `.example` domains.
- UI changes: check light and dark themes, and phone/tablet preview sizes.

Validation before a PR:

```bash
cargo fmt --all -- --check
python3 scripts/check-platform-gates.py
cargo clippy --workspace --all-targets --locked -- -D warnings
cargo test --workspace --locked
slint-viewer --edition 1.19 --check ui/app.slint
```

For Slint UI work, use the skill in [.agents/skills/slint/](.agents/skills/slint/SKILL.md).

## Build notes (this fork)

`.cargo/config.toml` ends with a fork-local block that keeps debug info
minimal: line tables only for workspace crates, none for dependencies, split
into unpacked files. Backtraces still show file:line; for a full debugger
session on one crate, override locally, e.g.
`CARGO_PROFILE_DEV_DEBUG=2 cargo build`.

That block exists only on `brunoloff`. Topic branches cut from `upstream/main`
build with upstream's `debug = 1`, which makes each of the app's ~40
integration-test binaries about 1.3 GB and fills this disk. When building or
testing on such a branch, pass the same settings on the command line, without
committing them:

```bash
cargo --config 'profile.dev.debug="line-tables-only"' \
      --config 'profile.dev.package."*".debug=false' \
      --config 'profile.test.debug="line-tables-only"' \
      --config 'profile.test.package."*".debug=false' \
      test --workspace --locked
```

Add `CARGO_INCREMENTAL=0` for one-off validation runs. The incremental cache
under `target/debug/incremental` grows to more than 10 GB.

`scripts/brunoloff-install-local.sh` (fork-local) builds a release binary and
installs it with a desktop launcher under `~/.local`. It relaxes the release
profile (no LTO, 16 codegen units) and runs cargo in a memory-capped systemd
scope (`FLECTAR_BUILD_MEMORY_MAX`, default `12G` of RAM; beyond that it spills
into swap), because upstream's release
profile peaks near 15 GB and an OOM kill on this machine has taken down the
desktop apps alongside the build. Run it again after pulling upstream;
`--no-build` reinstalls the existing binary and `--uninstall` removes it all.
