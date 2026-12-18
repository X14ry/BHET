# Down migrations

Every migration from `008_` on has a file here that undoes it:
`../008_name.sql` → `008_name.down.sql`. The runner refuses to start when one
is missing (`db/migrate.js`).

- Undo the up file in reverse order (drop what it added, restore what it changed).
- Use `IF EXISTS` where MySQL allows it, so a half-applied migration can still be rolled back.
- Roll back with `npm run migrate:down` (latest one), `-- --steps N` or `-- --to 008`.
- With `NODE_ENV=production` rolling back needs `--confirm`; take a backup first.
- `tests/migrations.test.js` rolls every reversible migration back and applies it
  again, and checks that the schema comes back the same.

Migrations `001`-`007` predate this rule and cannot be rolled back.
