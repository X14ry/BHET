# Changelog

Changes made under the production upgrade plan ([UPGRADE_PLAN.md](UPGRADE_PLAN.md)). Newest first.
History from before the upgrade is in the README (sections 9-11 and "UI redesign").

---

## Phase 0: foundations (2026-12-18)

The groundwork the later phases depend on: CI, build flavors, down migrations and a coverage floor. There are no user-facing features and no database migrations.

### Added

- **Down migrations** (`backend/db/migrate.js`):
  - `npm run migrate:down` rolls back the latest migration (`-- --steps N`, `-- --to NNN`).
  - Every migration from `008` must have `db/migrations/down/NNN_name.down.sql`; the runner refuses to start without it.
  - Rolling back with `NODE_ENV=production` needs `--confirm`.
  - A rollback is all-or-nothing: if any target has no down file, nothing is rolled back.
  - Migrations 001-007 stay as they were (not edited, checksums unchanged) and can't be rolled back.
  - `tests/migrations.test.js` covers rollback with fixture migrations, and checks that every reversible migration gives back the same schema after up → down → up.
- **Coverage floor:** `npm run test:coverage`. Jest fails below 93 % statements, 83 % branches, 95 % functions or 94 % lines. The measured baseline was 93.86 / 84.0 / 96.0 / 94.91.
- **CI** (`.github/workflows/ci.yml`), on every push and pull request:
  - backend: lint, `npm audit` of production dependencies, tests with coverage, against a MySQL 8 service
  - admin panel: lint, tests, build, and a check that the committed build is current
  - app: `flutter analyze`, `flutter test`
  - No repository secrets are needed.
- **Admin panel tooling:** ESLint 10 (`npm run lint`, 0 warnings) and Vitest 5 + Testing Library (`npm test`). The first 20 tests cover the API client (session handling, a single shared token refresh, sign-out when the refresh is refused), the Nepal-time range and money helpers, and the sign-in form.
- **App flavors** `dev`, `staging` and `prod` (`mobile/lib/core/config/flavor.dart`, `android/app/build.gradle.kts`):
  - Each has its own application id and app name, so all three install side by side.
  - Each has its own config file: `config/<flavor>.json`, with only the `*.example.json` committed.
  - The flavor is read from `--flavor` itself (Flutter's `appFlavor`). A release build without one counts as `prod`.

### Changed

- **Developer-only code is compiled out** of the builds that shouldn't have it. Each feature sits behind a compile-time constant (`kPaymentSimulator`, `kDevTools`):
  - **Simulate payment:** dev and staging only. Its strings moved to `lib/core/dev/dev_strings.dart`.
  - **Change server address,** and the saved address overriding the built one: dev only.
  - **Development email-code hint:** dev only.
  - **Component gallery:** dev and staging, debug and profile builds only.
- **Plain HTTP** (`usesCleartextTraffic`) is allowed only in the dev flavor; it used to be on in every build. Staging and prod also refuse to start with a non-HTTPS API address.
- **Staging and prod release builds need `android/key.properties`.** Without it they stop with an error instead of being signed with the debug key; dev builds still fall back to the debug key.
- **Firebase:** a flavor whose application id is missing from `google-services.json` builds without push, with a `BHET:` warning, instead of failing.
- **Fixed the time-of-day flaky test:** "booking a free activity … is confirmed at once" now books a session more than 24 hours away, so `canCancel` no longer depends on when the test runs. It was confirmed passing at 19:25 Nepal time, when the old version failed.
- **Security fix:** `websocket-driver` 0.8.0 → 0.8.3 (inside firebase-admin's unused Realtime Database client) fixes a high-severity advisory published since the last audit (GHSA-7487-9gcw-9w8w and others). This was a lockfile-only change. `npm audit --omit=dev` now reports 0.
- The README (sections 3, 4 and 6) and `mobile/README.md` now cover flavors, `migrate:down`, coverage and CI.

### Test results

| Suite | Before | After |
| --- | --- | --- |
| Backend (`npm test`) | 491 / 492 (1 flaky) | **503 / 503** (+11 migration tests) |
| Flutter (`flutter test`) | 369 passed, 19 skipped | **377 passed**, 19 skipped (+7 flavor rules, +1 prod eSewa bar) |
| Admin (`npm test`) | none | **20 passed** |
| Backend lint / admin lint / `flutter analyze` | clean / none / clean | clean / clean / clean |
| Admin build | builds | builds |

### How to test

1. `cd backend && npm run lint && npm run test:coverage`. All tests should pass and the coverage summary should be at or above the floor.
2. `cd admin-web && npm install && npm run lint && npm test && npm run build`.
3. `cd mobile && flutter analyze && flutter test`.
4. On the phone: `flutter run --flavor dev --dart-define-from-file=config/dev.json`. It installs as **BHET Dev**, next to the old BHET app. Log in and check that the eSewa page in test mode still offers "Simulate payment".
5. Optional, to see the production check: `flutter build apk --flavor prod --release ...` stops and asks for `key.properties`.
6. Rollback on a scratch database: point `DB_NAME` at a throwaway database, run `npm run migrate`, then `npm run migrate:down`. It reports that `007_session_management.sql` has no down migration and changes nothing. That is expected until `008` exists.

### Known issues and notes

- **Push in the dev build is off** until `com.bhet.bhet.dev` is added as an Android app in the Firebase project (`bhet-bfe78`) and `google-services.json` is downloaded again. `com.bhet.bhet.staging` needs the same before Phase 4.
- **The old `com.bhet.bhet` app on the phone is now the prod id.** The dev build installs as a separate "BHET Dev" app. You can uninstall the old one; it held only dev data.
- **CI hasn't run yet:** it starts when this is pushed to GitHub. Some tests may behave differently on Linux than on Windows, and any that do will be fixed then.
- **22 moderate `npm audit` advisories remain in backend dev tooling** (`glob` under Jest 29). They don't reach the server; fixing them needs a major Jest upgrade, planned with Phase 3.
- **Node 20 reached end of life in April 2026.** The backend still targets it (and firebase-admin 13 is pinned for it). Moving the runtime to Node 22 LTS is added to Phase 3.
