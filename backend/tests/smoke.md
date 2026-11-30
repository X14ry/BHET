# Integration smoke test

A full user journey against a **running** server, with real HTTP and a real Socket.IO connection. It complements the Jest suite (`npm test`), which tests each module in isolation.

Script: [`scripts/smoke.js`](../scripts/smoke.js) (Node only, so it runs the same on Windows, macOS and Linux).

## Run it

```bash
cd backend
npm run dev                 # terminal 1: NODE_ENV=development (the default in .env)
npm run smoke               # terminal 2: against http://localhost:4000
npm run smoke -- --base-url=http://192.168.1.10:4000   # another host
```

The server **must** run with `NODE_ENV=development`. The script reads the simulated email codes (`devOtp`) from the API answers, because there is no real email provider. A production server never returns them, so the script stops with a clear message there.

## What it checks

| #   | Step                                                              | Passes when                                                                                            |
| --- | ----------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------ |
| 1   | `GET /health`                                                     | `status: ok`, `db: up`                                                                                 |
| 2   | Register 2 users, verify the emails with the codes, log in        | both get tokens                                                                                        |
| 3   | Complete both profiles (name, gender, Friends, area, 3 interests) | `profileComplete: true`                                                                                |
| 4   | Discovery                                                         | user A finds user B (all pages are searched; the demo users may come first)                            |
| 5   | Mutual like                                                       | the first like is not a match; the like back is; `connection:new` reaches A over the socket            |
| 6   | Chat message over the socket (`chat:send`)                        | the ack carries the stored message, B receives `chat:message` live, and it is in the REST history      |
| 7   | Propose a meetup at a seeded public venue, B accepts              | status `ACCEPTED`, A receives `meetup:updated` live, the share text names the venue                    |
| 8   | A blocks B                                                        | `blocked: true`; B's app gets `connection:removed` with reason `UNMATCHED` (a block is never revealed) |
| 9   | After the block                                                   | neither appears in the other's discovery, the connection is gone, and B can no longer send a message   |

Expected output ends with:

```
SMOKE TEST PASSED (9 steps)
```

Any failed check prints `SMOKE TEST FAILED at step N: ...` and the exit code is 1.

## Clean-up

Both accounts (`smoke-<time>-<random>-a@smoke.bhet.test`, `...-b@...`) are deleted with `DELETE /me` at the end, also after a failure, so the script can be repeated. As designed, the account deletion and block audit rows stay, with the user reference set to `NULL`.

## Last run

2026-11-29, against a freshly migrated and seeded MySQL 8.0 database (with the 40 demo users): 9/9 steps passed, twice in a row. Afterwards the users table held only the 40 demo users again.
