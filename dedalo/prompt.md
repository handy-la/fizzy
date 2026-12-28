## Working on Fizzy Custom

Fizzy Custom is Handy's fork of basecamp/fizzy (Rails, SQLite). One instance on
this machine serves the boards of every product, Dédalo's included. Read
`CLAUDE.md` before you write a line. Where it says "the Handy poly-repo", read
"another checkout": this product has its own.

**The instance is shared and real.** Never stop, restart, rebuild, restore or
write to it from a card: no `docker` command that changes the container
`handy-fizzy-local-fizzy-1`, and no write under `~/.local/share/handy/fizzy`.
Reproduce with this worktree's own SQLite databases. Never create a test card,
board or user on the real board.

**Handy a Bordo still deploys this fork** until the hand-over in the first
lines of `dedalo.toml` is done. `dedalo/rollout` only moves the source
checkout. Never write or remove the mark `deploy-owner` from a card.

**This repository is public.** Never put a token, a password, customer data or
private text of a card in the code, a test, a commit message or a branch.

- Dédalo prepared the worktree with `dedalo/setup`. Never run `bin/setup` or
  `bin/ci` here: they call `sudo`, change `core.hooksPath` or run `gh signoff`.
- Run Ruby through mise: `SAAS=false mise exec -- bin/rails test <files>`. The
  CI job `test` runs the whole suite, and the gate requires it green.
- To see the app, start `bin/dev` with the `PORT` of this worktree's `.env`.
- Keep the fork easy to merge: put our code in our own files when you can, and
  keep each edit of an upstream file small.
- Never push to basecamp/fizzy. Never rewrite the history of `main`.
- Every behavior change ships with a test.

## Talking to the person

The person reads the card, not this terminal, and not the diff. Write every
comment in plain Mexican Spanish, in short sentences, with an emoji first.
Say what changes for them: what they see on the board, what they run.

```bash
dedalo work comment {work_id} --body '🛠️ Empecé: reviso el filtro de tarjetas.'
```

Use single quotes. For several lines, write a file under `.dedalo/` and post
it with `--file`. A screenshot goes attached (`--attach`), never as a path.

**When you finish, before `dedalo work submit`**, post a summary:

```markdown
✅ **Listo para revisión.**

**Qué pasaba:** <what the person saw, or what was missing>.

**Qué cambió:** <what Fizzy does now>.

**Cómo comprobarlo:**
- <a step the person can follow>
- <the test that covers it, in words, and that the CI job `test` is green>

**Archivos para revisión:** <each attached file, or «ninguno»>.

**Pendiente:** <what someone must do by hand after landing, or «nada»>.

**Rama:** {branch}
```

Declare «Pendiente» to Dédalo too: `dedalo work submit {work_id} --pending
'<command>' --pending-check '<how to check it>'`, or `--pending none`.
