# BHET production upgrade plan

**Status:** approved 2026-12-18 (including Phase 0 first and a stop after each 2.x step). Phase 0 is done; see [CHANGELOG.md](CHANGELOG.md). Decisions 1 and 3-12 in section 9 are still open.
**Date:** 2026-12-18
**Based on:** an audit of `main` at `1ccd616` (backend, migrations 001-007, mobile theme and widgets, admin-web, README, build config).

This plan turns the upgrade brief into small, reviewable steps. It covers Phases 1-5 from the brief. It also proposes a short **Phase 0** (foundations) and a few changes to the order, each explained where it appears. Everything marked **Decision** needs your answer before that step starts; section 9 lists them all.

---

## Contents

1. [What the audit found](#1-what-the-audit-found)
2. [Ground rules for every phase](#2-ground-rules-for-every-phase)
3. [Phase 0: foundations (proposed)](#3-phase-0-foundations-proposed)
4. [Phase 1: glassmorphism UI](#4-phase-1-glassmorphism-ui)
5. [Phase 2: new features](#5-phase-2-new-features)
6. [Phase 3: production hardening](#6-phase-3-production-hardening)
7. [Phase 4: APK for friend reviewers](#7-phase-4-apk-for-friend-reviewers)
8. [Phase 5: admin panel](#8-phase-5-admin-panel)
9. [Decisions needed](#9-decisions-needed)
10. [Migration list](#10-migration-list)
11. [Risks](#11-risks)
12. [Testing and acceptance](#12-testing-and-acceptance)
13. [Size estimate](#13-size-estimate)

---

## 1. What the audit found

### 1.1 Current system (confirmed by reading the code)

| Part | What is there | Size |
| --- | --- | --- |
| Backend | Express 4, CommonJS, mysql2 with `?` placeholders, zod 4 on every route, pino with redaction, helmet, hpp, Socket.IO 4.8.4. 19 modules in `backend/src/modules`. | ~10,400 lines in `src` |
| Database | MySQL 8, migrations `001`-`007`, a checksum-guarded runner (`backend/db/migrate.js`), 3 seed files, 40 demo users | 26 tables |
| Mobile | Flutter, Riverpod 3.5, go_router 18, dio 5, `flutter_secure_storage`, FCM, Material 3 with custom tokens (`lib/core/theme`), 39 shared widgets in `lib/core/widgets`, 15 feature folders | 181 Dart files, ~25,600 lines |
| Admin | React 19 + Vite 8, a single `App.jsx` with tabs (Dashboard, Reports, Users, Verifications, Money, Activities, Sessions, Dev tools). Its build is committed into `backend/public/admin`. | 16 source files |
| Tests | Backend: Jest + supertest against a real `bhet_test` DB. Mobile: unit and widget tests with `FakeBackend`, plus live tests in `test/integration`. **Admin: no tests and no linter.** | baseline in 1.4 |

### 1.2 Things that already meet the brief (keep them, don't rebuild)

- **Strings are already centralised** in one class, `S` (`mobile/lib/core/l10n/app_strings.dart`, 586 entries). Moving them to ARB files is mechanical.
- **The colour tokens are already centralised** in `BhetColors` (`mobile/lib/core/theme/colors.dart`): pink `#E83880`, text pink `#D0286C`, mint `#F0F8F8`, teal `#087888`, plus a dark palette (`pinkOnDark`, `backgroundDark`, and others). The glass theme reuses these and adds no new hues.
- **Refresh-token rotation with reuse detection** already exists (`auth/service.js`: reusing a rotated token revokes every session). A password change already revokes all refresh tokens.
- **The 18+ rule is already enforced on the server** (`auth/service.js:113`, `UNDERAGE`).
- **Photo uploads already** check magic bytes, re-encode through sharp and strip EXIF/GPS (`utils/image.js`), use random 128-bit names and limit size to 5 MB.
- **Input validation:** zod strict schemas on every route and socket event.
- **SQL:** parameterised everywhere, with dynamic fragments built only from whitelists.
- **Dev tools** answer 404 when `NODE_ENV=production` (`admin/devTools.js`).
- **The storage layer is pluggable** (`services/storage`: `local` and `firebase`), so an S3 driver slots in.
- **The safety check-in sweep** (`meetups/checkin.js`) already claims rows with a conditional UPDATE, so it is safe with several server instances. The new scheduled jobs reuse this pattern.

### 1.3 Gaps the brief doesn't mention

These are not in the brief, but the plan has to deal with them:

1. **There are no down migrations.** `migrate.js` only goes forward. Phase 0 adds down support. The current file pattern `^\d{3}_[\w-]+\.sql$` won't pick up `*.down.sql` files by accident, so old migrations stay untouched.
2. **Deleting an account hard-deletes money records.** `DELETE FROM users` cascades to `payments`, `bookings` and `wallet_transactions` (`users/exportRepo.js:151`). Revenue totals drop when a user leaves, which conflicts with "never delete data" and with keeping financial records. Phase 3 switches deletion to **anonymise**: personal data goes, financial rows stay with no link to the person.
3. **An access token stays valid for up to 15 minutes after logout or a password change.** `requireAuth` already re-reads the user on every request, so a `token_version` column makes "log out everywhere" take effect at once at almost no cost.
4. **The audit log records only actor, action, entity and id** (no details, IP or before/after values). Phase 3 extends it.
5. **There is a single `ADMIN` role** (`users.role ENUM('USER','ADMIN')`). RBAC needs a separate admin-role column; existing admins become Super admin.
6. **No CI exists.** `.github/` only holds an unrelated `modernize` hook folder, and the repo has a GitHub remote (`X14ry/BHET`).
7. **Backend tests depend on `backend/.env.test`, which is git-ignored.** CI has to generate its own test env.
8. **Known flaky test:** in `activities.test.js` ("is confirmed at once…"), `canCancel` depends on the time of day. It gets fixed in Phase 0 so CI is reliable.
9. **There are no golden tests today.** The brief says "update golden tests", so Phase 1 adds them.
10. **`usesCleartextTraffic="true"` is in the main Android manifest**, so it applies to every build, release included. It moves to the dev flavor only.
11. **A release build without `key.properties` silently signs with the debug key** (`android/app/build.gradle.kts`). For the staging and prod flavors this becomes a build error.
12. **Gender is a fixed code list** (`meta/constants.js` `GENDERS`), which women-only tables can use. How women-only eligibility is verified is a **decision** (section 9, item 3).
13. **Naming clash:** the app already has a "Plans" tab (1:1 meetup plans with a connection) and a "Go together." screen (the mutual-match screen). The brief's user-posted "Go together plans" need a distinct name in code and UI; see 2.2.
14. **eSewa has no recurring billing.** BHET Plus therefore has to be a prepaid pass (for example 30 days), not an auto-renewing subscription. This is a **decision** (item 5).

### 1.4 Baseline (2026-12-18, before any change)

| Check | Result |
| --- | --- |
| Backend `npm test` | **491 passed, 1 failed** of 492 (29 suites, 93 s). The failure is the known time-of-day flaky test (gap 8): run at 19:20 Nepal time, the next "Heritage photo walk" session was under 24 h away, so `canCancel` was `false`. Not a regression. |
| Flutter `flutter test` | **369 passed**, 19 skipped (the live API tests, which need a running backend) |
| Admin | no tests and no linter exist yet |

### 1.5 Demo-only shortcuts and relaxed settings to undo

Each item gets fixed in the phase shown, and `docs/SECURITY.md` tracks it.

| # | Shortcut or relaxed setting | Where | Fix | Phase |
| --- | --- | --- | --- | --- |
| S1 | Email codes printed to the console, plus `devOtp` in API responses | `backend/src/utils/otp.js` | A real email provider behind a `Mailer` interface. The console mailer is allowed only when `NODE_ENV=development`, and the server refuses to start in production without a provider. | 3 |
| S2 | Demo identity check (steps confirmed, nothing uploaded) | `modules/verification`, migration 004 | Live selfie with a random pose and a manual review queue (2.3) | 2.3 |
| S3 | "Simulate payment (test mode)" | `payments/routes.js` `/simulate`, `EsewaTestModeBar` | The server refuses it when `NODE_ENV=production` **or** `ESEWA_ENV=live`. In the app it is compiled into the dev and staging flavors only. | 0 (app gate), 3 (server) |
| S4 | CSP `upgrade-insecure-requests` turned off | `backend/src/app.js:45` | Turned back on whenever `NODE_ENV=production` (HTTPS only) | 3 |
| S5 | `CORS_ORIGIN=*` default | `config/env.js` | Production already refuses `*`. Socket.IO uses the same list, limited to the admin and app origins. | 3 |
| S6 | Cleartext HTTP in every Android build; `NSAllowsLocalNetworking` on iOS | `AndroidManifest.xml:11`, `ios/Runner/Info.plist` | A dev-flavor manifest only; staging and prod are HTTPS-only | 0 |
| S7 | Rate limits held in memory | `middleware/rateLimit.js` | A Redis store (`rate-limit-redis`), plus new limiters on report, payment, feedback and plan-post routes | 3 |
| S8 | Photos public by URL; `/uploads` served statically | `app.js`, `services/storage` | A private S3-compatible bucket with signed, short-lived URLs. `/uploads` only in dev. | 3 |
| S9 | Admin dev tools in the shipped admin bundle | `admin-web/src/components/DevTools.jsx` | Compiled out when the Vite mode is `production` (checked by grepping the build) | 3 |
| S10 | "Change server address" offered in release builds made without an address | `core/config/app_config.dart` | Dev flavor only | 0 |
| S11 | Release builds fall back to the debug key | `build.gradle.kts` | Staging and prod fail without `key.properties` | 0 |
| S12 | The API binds `0.0.0.0` on the LAN over HTTP | `.env`, `server.js` | Behind Caddy (TLS) in Docker; the API port is not published | 3 |
| S13 | Access token valid for 15 minutes after logout or a password change | `middleware/auth.js` | `users.token_version` checked on every request | 3 |
| S14 | Admins share the user login, have no 2FA and one role | `requireAdmin.js` | TOTP 2FA, four roles and a permission matrix | 3 |
| S15 | Tokens kept in `sessionStorage` in the admin panel | `admin-web/src/api.js` | Kept, with a strict CSP (no inline script) and a short admin access TTL. Moving to an httpOnly cookie is listed as a stretch goal. | 3 |
| S16 | Demo users can be seeded anywhere | `db/seeds/002_demo_users.js` | `users.is_demo`; the seed is refused when `NODE_ENV=production`; demo profiles visible only in staging | 4 |

---

## 2. Ground rules for every phase

- **Before coding a phase:** re-read the files it touches and check the plan still fits.
- **At the end of each phase (and of each Phase 2 sub-step, see 5.0):**
  - `cd backend && npm run lint && npm test`
  - `cd mobile && flutter analyze && flutter test`
  - `cd admin-web && npm run lint && npm test && npm run build` (lint and tests exist from Phase 0)
  - Update `docs/CHANGELOG.md` and the README sections affected.
  - Stop with a summary: what changed, how to test it, and the test counts.
- **Migrations:** new files only, starting at `008_`. Each `NNN_name.sql` has a matching `db/migrations/down/NNN_name.down.sql`. A test applies every migration, rolls each new one back, and applies it again (up → down → up).
- **No data deletion:** new columns are nullable or have defaults; enum changes only add values; existing rows are backfilled in the same migration.
- **No secrets in git:** every new setting goes into `backend/.env.example` with a placeholder and into the `env.js` schema, which fails fast in production when it is missing. Flutter gets per-flavor `config/<flavor>.json`; only `*.example.json` is committed.
- **Commits:** one per logical step, with a message describing the step. Nothing is pushed, published or uploaded without asking.
- **API docs:** `backend/docs/API.md` and the Postman collection stay in step. `tests/apiDocs.test.js` already enforces this for every new route.
- **Asking first:** deleting data, rotating production keys, publishing builds, uploading to Firebase, buying or configuring external services.

---

## 3. Phase 0: foundations (proposed)

**Why it comes first:** CI protects every later phase. Flavors are needed to gate the simulate button and dev tools from Phase 1 on. Down migrations must exist before `008`. The brief puts CI and flavors in Phase 3; moving them earlier changes the order, not the scope. **Decision** (item 2).

| Work | Files |
| --- | --- |
| **Down migrations:** add `--down [--to NNN]` to `migrate.js` (in production only with `--confirm`), plus a `db/migrations/down/` folder. The `schema_migrations` row is removed on rollback. Includes a test (`tests/migrations.test.js`). | `backend/db/migrate.js`, `backend/db/migrations/down/`, `backend/tests/migrations.test.js` |
| **CI:** GitHub Actions with a `backend` job (MySQL 8 service, generated `.env.test`, lint, test with coverage), an `admin` job (lint, test, build) and a `mobile` job (`flutter analyze`, `flutter test`). Runs on push and PR. | `.github/workflows/ci.yml` |
| **Coverage floor:** measure today's backend coverage and set Jest `coverageThreshold` to it, so it can't drop | `backend/package.json` |
| **Fix the time-of-day flaky test** (pick a session more than 24 h away, or inject the clock) | `backend/tests/activities.test.js` |
| **Admin tooling:** ESLint, Vitest and Testing Library, with first tests for `api.js` and `labels.js` | `admin-web/package.json`, `admin-web/src/**/*.test.jsx` |
| **Flutter flavors** (done: per-flavor manifest placeholders instead of separate manifests): Android `productFlavors` `dev`, `staging` and `prod`. Application IDs `com.bhet.bhet.dev`, `.staging` and `com.bhet.bhet`, so all three install side by side. App names "BHET Dev", "BHET Beta" and "BHET". A `Flavor` class from `--dart-define=FLAVOR`, plus `config/{dev,staging,prod}.example.json`. | `mobile/android/app/build.gradle.kts`, `mobile/android/app/src/{dev,staging,prod}/`, `mobile/lib/core/config/flavor.dart`, `mobile/config/*.example.json` |
| **Dev-only code behind a compile-time constant** (`Flavor.isDevTools`), so release AOT tree-shaking removes it. This covers simulate payment, the components gallery, "Change server address" and the dev OTP hint. Their strings move to a `DevStrings` class so they are removed too. | `esewa_launcher.dart`, `app_router.dart`, `app_config.dart`, `app_strings.dart`, new `core/dev/dev_strings.dart` |
| **Cleartext only in dev** (S6); staging and prod need `key.properties` (S11) | the manifests above, `build.gradle.kts` |
| **Changelog** | `docs/CHANGELOG.md` |

**Migrations:** none. **New packages:** none in the app; `vitest`, `@testing-library/react`, `jsdom`, `eslint` and `eslint-plugin-react-hooks` in the admin.
**How to test:** CI passes on a branch; `flutter build apk --flavor dev` / `--flavor staging`; `npm run migrate -- --down` on a scratch database.

---

## 4. Phase 1: glassmorphism UI

**Colours:** no new hues. Every glass colour is an existing `BhetColors` value at some opacity, for example a white fill at 55-70 % on light, `surfaceDark` at 55-65 % on dark, borders of white at 35-50 % or `border` at 60 %. Body text on glass is `textPrimary` (`#101010`) or `pinkStrong` (`#D0286C`); `pink` (`#E83880`) never carries text. Dark mode uses the dark palette that already exists.

### 4.1 Design system

| Work | Files |
| --- | --- |
| `GlassTheme extends ThemeExtension<GlassTheme>` with these tokens: `blurSigma` (16; range 12-20), `fillOpacity`, `borderOpacity`, `borderWidth` (1), `radiusSm/Md/Lg` (20/24/28), `shadow`, `backgroundBlobs` (the pink and teal blobs), and `effectsEnabled`. Light and dark variants; lerp for theme animation. | `lib/core/theme/glass_theme.dart`, `app_theme.dart` |
| A **performance-tier decision in one place:** `GlassEffects` (InheritedWidget + provider). Effects are off when "Reduce visual effects" is on, when Low-data mode is on (added in 2.5; the hook exists now), or when `MediaQuery.disableAnimations` is set. Off means a solid translucent fill, no `BackdropFilter`, and instant transitions. | `lib/core/theme/glass_effects.dart`, `features/settings/...` |
| Widgets: `GlassCard`, `GlassAppBar`, `GlassBottomNav`, `GlassSheet`, `GlassButton`, `GlassChip`, `GlassTextField`, `GlassDialog`, `GlassSnackBar`, and `GlassBackdrop` (the gradient and blob background, drawn once per screen and cached with a `RepaintBoundary`) | `lib/core/widgets/glass/*.dart` |
| **The existing `Bhet*` widgets keep their APIs** and delegate to the glass widgets (as `EmptyView` already delegates to `EmptyState`). Widget types the tests find by (`FilledButton`, `OutlinedButton`, `TextFormField` with `labelText`) and every `Key(...)` stay the same. | `bhet_button.dart`, `bhet_card.dart`, `bhet_chip.dart`, `bhet_text_field.dart`, `bhet_app_bar.dart`, `bhet_bottom_nav.dart`, `safety_bottom_sheet.dart`, `entry_page.dart`, `page_header.dart`, and others |
| **No blur inside scrolling items:** list rows (`ChatListTile`, `NotificationTile`, `ActivityCard`, chat bubbles) use `GlassSurface.flat`, a translucent fill with no `BackdropFilter`. A widget test walks the tree of every list screen and fails if a `BackdropFilter` sits inside a `Scrollable` item. | `test/widget/glass_rules_test.dart` |
| "Reduce visual effects" switch in Settings → Appearance | `features/settings/presentation/...` |
| Splash and icon: the same pink and mark with a frosted tile, regenerated by `tool/generate_icons.dart`. Adaptive and monochrome icons stay. | `tool/generate_icons.dart`, `assets/branding/*` |

### 4.2 Screens restyled (all flows and keys unchanged)

Onboarding and age gate · register, verify email, profile setup · intention · Discover with "why shown" chips · the mutual / "Go together." screen · chat, plan to meet, safety sheet · activities, booking, wallet, eSewa page · notifications · settings · Safety Center · profile.

The order runs by shared widgets first (most screens change "for free"), then each screen's own layout.

### 4.3 Accessibility and performance checks

- **Contrast test:** for each glass token pair (light and dark), the test blends the fill over the *worst* backdrop colour (the brightest or darkest blob) and asserts ≥ 4.5:1 for body text and ≥ 3:1 for large text and icons. It extends `test/widget/accessibility_test.dart`.
- **Existing guidelines** (`labeledTapTargetGuideline`, `androidTapTargetGuideline` ≥ 48 dp, `textContrastGuideline`) run on every restyled screen.
- **200 % text:** a test pumps the main screens at `textScaler: 2.0` and asserts no overflow errors.
- **Golden tests** (new) for the glass components and 6 key screens, in light, dark and reduced effects, using the bundled fonts. Goldens differ between Windows and Linux, so they are tagged `golden` and run only on the platform that made them. **Decision** (item 9) on where the reference images live.
- **Device profiling (Realme RMX3151):** `flutter run --profile --flavor dev` over wireless adb on Discover, Chats, Activities and Profile, before and after. The numbers go in the changelog (raster and UI frame times). This needs your phone connected.

**Migrations:** none. **Backend:** no change.

---

## 5. Phase 2: new features

### 5.0 Order and checkpoints

The brief orders 2.1-2.7. Tables need cities, per-city prices with a currency, partner venues, feature flags and a job scheduler, and those are spread over 2.5, 2.6 and Phase 3 in the brief. A short **2.0** builds them first. **Decision** (item 6): I stop for review after **each** sub-step (2.0 … 2.7), not only at the end of Phase 2.

Every sub-step brings its own migration, endpoints, API docs, Flutter screens (in the glass style), admin tools, notifications and tests.

### 5.1 Step 2.0: data foundations

| Area | Change |
| --- | --- |
| **Cities** | A new `cities` table (name, country code, IANA time zone, currency, active). `areas.city_id` FK backfilled from the existing `areas.city` text, which is kept. `utils/nepalTime.js` becomes `utils/cityTime.js`, taking the time zone from the city (Nepal stays the default). |
| **Money with a currency** | `currency CHAR(3) NOT NULL DEFAULT 'NPR'` on `activities`, `bookings`, `payments` and `wallet_transactions`. Existing `*_npr` columns are kept (nothing renamed). New tables store `amount_minor BIGINT` plus `currency`. A shared `utils/money.js` and Dart `Money` type format by currency. eSewa accepts NPR only, so the payment service refuses other currencies with a clear error. |
| **Partner venues** | `venues` gains `is_partner`, `is_safe_venue`, address, opening hours (JSON), contact, `commission_bps`, contract start and end dates, and photos (a `venue_photos` table). |
| **App config and feature flags** | `app_config` (key/value, with min app version, force update and maintenance banner) and `feature_flags` (key, enabled, optional per-city list, rollout %). A public `GET /api/v1/app-config` (cached 60 s), an admin read and write API, a Flutter `appConfigProvider` read at start and on resume, and a `FeatureFlag` widget. This is the Phase 3 "feature flags from the server" item, built early because 2.6 depends on it. |
| **Job scheduler** | `src/jobs/` gets a single scheduler that runs named sweeps on intervals, each using the claim-with-conditional-UPDATE pattern from `checkin.js`, so it stays safe with more than one process. The existing check-in sweep moves into it unchanged. |
| **Timestamps** | Already UTC in MySQL (`timezone: 'Z'`). The app formats in the device time zone, or the city's for event times. Audited across the DTOs. |

### 5.2 Step 2.1: BHET Tables (small-group meetups)

**Model:** the admin creates weekly **table slots** (city, partner venue, weekday and time, category/vibe, budget tier = ticket price, capacity range 4-6 per table, number of tables, women-only). A user **joins a slot**, which buys a ticket and puts them in that slot's pool. A **matching job** runs at T-48 h and splits the pool into tables. Anyone left unmatched gets an automatic wallet refund.

| Piece | Details |
| --- | --- |
| Tables | `table_slots`, `table_tickets` (user, slot, payment, status: `PENDING_PAYMENT → POOLED → SEATED → ATTENDED / NO_SHOW / CANCELLED / REFUNDED`), `table_groups` (slot, icebreaker, revealed_at, venue_revealed_at), `table_seats`, `table_see_again` (from, to), `venue_ratings` |
| Matching | `modules/tables/matching.js`, a **pure function** tested in isolation. It filters by hard rules (women-only, blocks in either direction, existing reports between the pair, intention compatibility, each user's age range). It then groups greedily, scoring shared interests and penalising age spread, and balances groups by intention mix and, on mixed tables, by gender. It is deterministic (seeded), so a re-run can be explained. Admin: run, re-run (before reveal only), edit groups by hand. |
| Timeline | Job sweeps: **T-24 h** reveals first names, shared interests and the icebreaker topic; **08:00 city time on the day** reveals the venue; **during the table** an in-app icebreaker card appears. Each step sends push + in-app notifications (2.7). Before each reveal, the API returns only what has been revealed so far. |
| After the table | Each guest marks "would like to see again" for any of the others; a mutual pick creates a `connections` row (new `connections.source` = `TABLE`, with existing rows = `MATCH`). Each guest rates the venue 1-5. Attendance is confirmed by a check-in at the table and reported no-shows, and feeds the reliability score (2.3). |
| Payment | The existing eSewa and wallet flow, with a new `payments.purpose` value `TABLE_TICKET`. Cancelling **more than 24 h before** refunds to the wallet; later, or a no-show, gets no refund. If BHET cancels, there is always a full refund. |
| Women-only | Only users who are eligible can see or join a women-only slot (rule: **Decision**, item 3). This is enforced on the server at join time and again at matching. |
| App | A **Tables** entry in the Activities tab switcher (next to Activities / Bookings / Plans), slot list and filters (city, day, vibe, budget), join and pay, a "My tables" timeline card, the reveal screens, the in-table icebreaker, post-table feedback |
| Admin | Slot CRUD, pool view, run/re-run matching, edit groups, cancel with automatic refunds, attendance (expanded in Phase 5) |

### 5.3 Step 2.2: "Go together" plans posted by users

- In code they are `group_plans` (to avoid clashing with `meetup_plans`). In the UI they are **"Go together" plans**; the existing mutual screen is renamed in code only (`MutualScreen` keeps its route and copy).
- Tables: `group_plans` (host, title, category, approved venue, start and end, spots, intention, women-only, status `OPEN/FULL/CANCELLED/EXPIRED/HIDDEN/REMOVED`) and `group_plan_requests` (`PENDING/ACCEPTED/DECLINED/WITHDRAWN`).
- Only venues where `is_active` is set can be chosen. A plan's date must be in the future, within 30 days. A job expires past plans.
- **Reports on plans:** `reports.plan_id` is added (nullable), with a new reason `UNSAFE_PLAN`. Plans have a moderation status (2.6/Phase 5 queue).
- Limits: the number of open plans per user per week is a server setting (higher with BHET Plus, 2.6). Requests are rate-limited.
- Blocks apply both ways (a blocked user can't see or request a plan), and the host sees requesters' public profiles only.

### 5.4 Step 2.3: trust layer

| Feature | Design |
| --- | --- |
| **Selfie verification** (replaces the demo, S2) | `POST /me/verification/challenge` returns a random pose (from a server list, valid 10 minutes). The app takes a **camera-only** selfie (no gallery). The upload is stored in a **private** storage prefix, never under a public URL. It goes into the admin queue, where the reviewer sees the selfie, the pose asked for and the profile photos side by side, then approves or rejects with a reason. The badge appears on approval. A `VerificationProvider` interface has a `ManualReviewProvider` now; an external provider (for example a liveness API) can be added later. Retention: the selfie is deleted N days after the decision (**Decision**, item 8). The existing `identity_verifications` rows and statuses are kept; the demo `id_document` step is retired (the column stays, unused). |
| **"Met in person" badge** | After a completed table or plan, both people confirm "we met" (a `met_confirmations` table). A mutual confirmation sets the badge for that pair, and the profile shows a count. |
| **Reliability score** | Computed from attended vs no-show tickets and plan attendance over the last 90 days. Only a label is shown ("Reliable" at ≥ 3 attended and no-shows ≤ 10 %; otherwise nothing), never a number. |
| **Privacy controls** | On `profiles`: `message_permission ENUM('EVERYONE','VERIFIED','MATCHES')` (enforced in chat and plan requests), `blur_photos_until_match` and `paused_until` (hidden from discovery, tables matching and plan lists while paused). **Blurring is done on the server:** a blurred copy is made at upload and sent to non-matches, so the original URL never reaches them. A blur done in the app would still leak the original photo. |

### 5.5 Step 2.4: safety upgrades

- **Safe-arrival check-in, generalised:** a new `safety_checkins` table covers meetups, tables and group plans. State: `SCHEDULED → ASKED → REMINDED → SAFE | HELP | ESCALATED`. The question goes out at the end time (meetups have no end time, so start + 2 h), a reminder after X minutes, and escalation after Y minutes. X and Y come from `app_config`. The existing `meetup:checkin` event and app card keep working.
- **Escalation:** the trusted contact is alerted with the plan's public details (venue name and area, time, the other person's first name; never a precise location). **Decision** (item 4): email through the email provider (free) now, with SMS (for example Sparrow SMS, paid per message) later behind the same `ContactAlerter` interface. Trusted contacts have no app account, so the alert goes out through those channels.
- **"I need help"** escalates at once and shows the safety screen (call 100 / Nepal Police and the existing tips).
- **The admin safety dashboard** lists unresolved alerts live over Socket.IO (an admin room) and lets an admin mark them resolved with a note (audited).
- **Safe Venues:** `venues.is_safe_venue` (from 2.0) shows as a badge on venue pickers, tables and plans.
- The existing safety sheet, Safety Center, tips and "share plan" stay as they are.

### 5.6 Step 2.5: made for Nepal, ready for other countries

| Feature | Design |
| --- | --- |
| **i18n** | Flutter `gen_l10n` with `lib/l10n/app_en.arb` and `app_ne.arb`, generated from `S` by a script so nothing is missed. `S` stays as a thin facade (`S.of(context).x`, or static getters bound to the current locale), so call sites change mechanically. `const Text(S.x)` loses its `const`. A language picker goes in Settings. Backend texts used in pushes (`notifications/texts.js`) also get `en` and `ne`, chosen by `users.locale`. **Translations:** I'll draft Nepali, but it needs a native speaker's review (**Decision**, item 10). Adding a language means adding one ARB file and one row in the backend texts. |
| **Romanised Nepali search** | A `search_aliases` column (or table) on interests, areas, venues and categories ("momo", "MoMo", "मम"), plus a small transliteration normaliser for Devanagari ↔ Roman, used by venue, plan and table search |
| **New-in-town mode** | `profiles.new_in_town_until` (set by the user, lasts 60 days). A badge, plus a "Starter tables" row (beginner-friendly, partner-venue slots in their city). |
| **Festival and seasonal events** | An `events` table (name in en/ne, kind `FESTIVAL/SEASONAL/SPONSORED`, city or all, dates, banner image, linked slots or activities), shown as banners and filters. Managed in the admin. |
| **Low-data mode** | An app setting, also switched on when the connection is metered. The server makes `thumb` (320 px) and `medium` (720 px) versions at upload, and the app asks for `thumb` in low-data mode. No autoplay (there are no videos today; the rule is written down for later). Effects are reduced (hooks into `GlassEffects`). |

### 5.7 Step 2.6: monetisation (behind feature flags, all off by default)

- **Ticket fees and venue commission:** each completed ticket or booking payment gets a `revenue_entries` ledger row (`TICKET_GROSS`, `PLATFORM_FEE`, `VENUE_COMMISSION`, `SUBSCRIPTION`, `REFUND`), with currency. The Money tab and `/admin/revenue` add these types. The identity tested today (received = events net + wallet held) is kept, and a fee identity is added.
- **BHET Plus:** a prepaid pass bought through eSewa or the wallet (**Decision**, item 5). It gives more plans per week, shows who requested to join, and opens table slots 24 h early. Flag `plus` is off by default. Tables: `plus_plans` and `user_subscriptions`.
- **Referral ("Bring a friend"):** `referral_codes` (one per user) and `referral_redemptions`. The referred friend's first table ticket is refunded as wallet credit **once they attend** (not at sign-up), so it can't be farmed. Limits per referrer and the same device / payment checks apply.
- **Sponsored events:** `events.sponsor_name` and `sponsor_url`, labelled "Sponsored by …" wherever shown.
- **Never charged:** check-ins, trusted contacts, reporting, blocking and verification. A test lists the safety routes and asserts none of them can return a payment-required error. No personal data goes to sponsors or venues: they get counts only.

### 5.8 Step 2.7: notifications

- New `notifications.type` values (added as each feature lands): `TABLE_REVEAL`, `TABLE_VENUE_REVEAL`, `TABLE_CANCELLED`, `PLAN_JOIN_REQUEST`, `PLAN_REQUEST_ACCEPTED`, `PLAN_REQUEST_DECLINED`, `CHECKIN_REMINDER`, `VERIFICATION_RESULT`, `REFUND`, `CAMPAIGN`.
- A `notification_settings` table: per-category on/off for push and in-app, plus quiet hours (start and end in the user's time zone). The push sender checks it. **Safety check-ins ignore quiet hours** (shown in the UI).
- Settings → Notifications screen in the app.
- As today, push texts never contain message text, exact places or times.

---

## 6. Phase 3: production hardening

### 6.1 Security

| Item | Change |
| --- | --- |
| HTTP | S4, S5, S12 above. Strict CSP for the admin (no inline script; Vite builds are compatible). HSTS when behind TLS. |
| Rate limits | Redis store (S7); new limiters on `POST /safety/reports`, payment creation and verify, feedback, plan posting and join requests, and verification uploads |
| Passwords | **Keep bcrypt at cost 12** (the brief allows it), which avoids a hash migration. Login rehashes automatically if the cost is raised later. |
| Sessions | `users.token_version` (S13): password change, "log out everywhere" and suspension bump it, and the access token carries it. Refresh-token reuse detection is already in place. |
| Uploads | An S3-compatible driver (`services/storage/s3.js`, AWS SDK v3 + presigner) with a private bucket and signed GET URLs (10 min TTL) for profile photos, selfies and feedback screenshots. Photo DTOs carry a stable `cacheKey`, so `cached_network_image` keeps its cache when the signed URL changes. A one-off script copies existing local uploads into the bucket (needs your go-ahead: it's an upload). |
| Admin 2FA | TOTP (`otplib`), QR code at first login, 10 one-time recovery codes (hashed). Required for every admin; the admin login becomes two steps. |
| RBAC | `users.admin_role ENUM('SUPER_ADMIN','MODERATOR','FINANCE','EVENTS_MANAGER')`, with existing `ADMIN` users backfilled to `SUPER_ADMIN`. `requireAdmin` stays; `requirePermission('refunds:write')` is added per route. A permission matrix lives in `src/modules/admin/permissions.js` with a test per route. |
| Audit log | Adds `details JSON` (before/after for changed fields, never secrets), `ip` and `user_agent`. Every admin route writes one entry; a test fails if an admin mutation route doesn't. |

### 6.2 Real services instead of demo shortcuts

- **Email** (S1): a `Mailer` interface with `ConsoleMailer` (dev only) and the chosen provider (**Decision**, item 1). Templates for the verification code, password reset, trusted-contact alert and deletion confirmation, in en and ne. `devOtp` stays only in development.
- **eSewa:** one real sandbox payment completed end to end (on your phone; it needs the eSewa test login, which failed on 2026-12-04, so this may need another try or eSewa support). `ESEWA_ENV=live` already exists, with validation. Simulate is refused by the server in production (S3), and the prod flavor doesn't contain it.
- **Dev tools** (S9): compiled out of the production admin build and returning 404 on the production server (already the case).

### 6.3 Infrastructure

| Item | Plan (assuming the recommended hosting, **Decision** item 1) |
| --- | --- |
| Environments | dev (your laptop), staging (public, eSewa sandbox, demo profiles), prod (live, later). A `backend/.env.<env>.example` for each. |
| Runtime | Node 20 reached end of life in April 2026. The backend moves to **Node 22 LTS**, which also allows firebase-admin 14 and a current Jest (clearing the dev-only `glob` advisories). Tested in CI before deploying. |
| Containers | `backend/Dockerfile` (multi-stage: builds admin-web, then a slim Node 20 runtime running as non-root). `deploy/docker-compose.yml` runs `api`, `mysql:8.0`, `redis:7`, `caddy` (automatic HTTPS) and a `backup` job. The Socket.IO Redis adapter (`@socket.io/redis-adapter`) is used. |
| Backups | A daily `mysqldump --single-transaction`, compressed and encrypted, kept 7 daily + 4 weekly, copied to object storage. A **restore drill** script restores into a scratch DB and runs row-count checks; it is documented and run once. |
| Health and logs | `/healthz` (liveness) and `/readyz` (DB + Redis) next to the existing `/health`. pino JSON logs to stdout. Uptime monitoring through a free external checker. |
| Errors | `@sentry/node` (API) and `@sentry/react` (admin), with PII scrubbing. `firebase_crashlytics` in the app (staging and prod flavors), with obfuscation symbols uploaded. |
| CI | From Phase 0, plus a Docker image build. Deploy stays manual (a documented `deploy.sh`) until you want automatic deploys. |

### 6.4 App quality

- **Network:** a dio retry interceptor (idempotent GETs, exponential backoff, at most 3 tries) and `Idempotency-Key` headers on payment and join POSTs (the server stores keys for 24 h). An audit of every screen for loading, empty and error states, using the existing `EmptyState`/`ErrorState`.
- **Force update:** `app_config.min_version` compared with the build's version shows a blocking "Update BHET" screen. In staging it points at the App Distribution link.
- **Feature flags** (from 2.0) are read on start and resume.
- **Analytics:** opt-in at onboarding and in Settings, off by default. The server stores **daily counters only** (event name, date, city, app version): sign-up completed, table joined, table attended, repeat meetup, plan posted. No user id, no device id, no content. A `GET /admin/metrics` endpoint reads them. No third-party analytics SDK.

### 6.5 Legal (for the Play Store later)

- Terms of Service, Privacy Policy and Community Guidelines screens. The texts are versioned in `legal_documents`, and acceptance (`legal_acceptances`: user, document, version, time) is recorded at sign-up and again when a version changes. **I'll draft templates; they are not legal advice and need your (or an adviser's) review** (**Decision**, item 11).
- **Account deletion** in the app already exists (`DELETE /me`). It changes to **anonymise** (gap 2): personal data is removed, financial rows stay with `user_id` set to NULL or pointed at an anonymised stub, and the user's photos and selfies are deleted from storage. A public web page `/delete-account` takes a deletion request by email confirmation (Play requires one).
- "Download my data" already exists (`GET /me/export`). It is extended with tables, plans, tickets, verification status and consents.
- 18+ is already enforced on the server; the tests stay.

---

## 7. Phase 4: APK for friend reviewers

- **Keystore:** you run the `keytool` command I give you, so I never see the passwords. It is stored outside the repo (for example `%USERPROFILE%\.bhet\keys\bhet-upload.jks`) and backed up in two places. `docs/RELEASE.md` records where it is, without passwords. `android/key.properties` is already git-ignored.
- **Build:** `flutter build apk --flavor staging --release --obfuscate --split-debug-info=build/symbols/1.0.0-beta.N`. R8 shrinking is on, with keep rules for Firebase, WebView and notifications. An arm64 split APK for testers (smaller) plus a universal one; an AAB for later. The symbols are uploaded to Crashlytics.
- **Version:** `1.0.0-beta.N+<build>`, where the build number goes up every release (a small script bumps it).
- **Distribution:** Firebase App Distribution in the existing `bhet-bfe78` project, with a `friends` tester group. The staging Android app (`com.bhet.bhet.staging`) has to be registered in Firebase, and its `google-services.json` added locally. Release notes and `docs/TESTER_GUIDE.md` (allowing installs from unknown sources, the test eSewa login). **Every upload needs your approval.**
- **Beta tester features:**
  - a "Beta" label in Settings and an "About this beta" page (payments are in test mode)
  - a "Send feedback" button and shake-to-report (using `sensors_plus`), sending text, an optional screenshot (a `RepaintBoundary` capture, with a preview so they can blank it out), the app version and the device model
  - a `beta_feedback` table and private screenshot storage
  - an admin inbox (Phase 5)
- **Demo profiles:** `users.is_demo`, backfilled for `demo01-40@demo.bhet.test`. They are shown only when `app_config.show_demo_profiles` is on (staging only; the production server refuses it). They are labelled "Demo profile" on cards. The Generated Photos credit stays in About.

---

## 8. Phase 5: admin panel

**Structure:** `App.jsx` grows by tabs today. It moves to `react-router` (hash or `/admin/*` paths), with one folder per section, a shared `DataTable` and `Form` on solid surfaces, and glass only for the shell, cards and headers. Each section shows only what the admin's role allows (and the server enforces it again).

| # | Section | Notes |
| --- | --- | --- |
| 1 | Dashboard | Active users (7/30 days), sign-ups, verified users, tables run, fill rate, repeat-meetup rate, no-shows, revenue by type, filters by date range and city. Daily aggregates are computed by a job (`daily_stats`), so the dashboard is fast. |
| 2 | Tables | Weekly slots by city and venue; capacity, price, women-only; run or re-run matching; view and edit groups; reveal times; cancel with automatic refunds; attendance |
| 3 | Plans moderation | Queue, reports on plans, hide / remove / warn host |
| 4 | Verification queue | Selfie, pose and profile photos side by side; approve or reject with a reason; history |
| 5 | Safety dashboard | Live alerts, check-in history, report queue with priority, repeat-offender flag (≥ 2 actioned reports in 90 days) |
| 6 | Venues | Partner details, Safe Venue, commission, contract dates, photos, ratings |
| 7 | Events and content | Festivals, sponsored events, icebreakers, categories, interests |
| 8 | Monetisation | Prices by city and currency, Plus plans and flag, referral codes, refunds, Money tab extended |
| 9 | Users | Profile, intention, verification, reliability, reports, bookings, wallet; warn, suspend or ban (all audited). Warnings are a new `user_warnings` table and are shown to the user. |
| 10 | Beta feedback | Inbox with screenshot, status new / in progress / fixed, app version |
| 11 | Notifications | Push campaigns to segments (city, interest), Super admin only, with a preview and a test send to yourself first. Campaigns respect quiet hours and opt-outs. |
| 12 | App config | Minimum version and force update, feature flags, maintenance banner, environment values (read-only, secrets masked) |
| 13 | Admins and roles | Invite by email link (single use, 48 h), assign roles, 2FA status, audit log viewer with filters |

---

## 9. Decisions needed

Items 1-2 are needed before work starts; the rest before the step shown.

| # | Decision | My recommendation | Needed by |
| --- | --- | --- | --- |
| 1 | **The "Fill in first" values:** API domain, admin URL, support email, hosting, email provider | Hosting: one small VPS (2 vCPU / 4 GB) with Docker Compose + Caddy, the cheapest option that runs MySQL + Redis + the API together. Email: Resend or Brevo (both have free tiers; both need a domain you own for good deliverability). Object storage: Cloudflare R2 (S3-compatible, free tier, no egress fees). You need to buy a domain. | Phase 3 (Phases 0-2 can go ahead without them) |
| 2 | Run **Phase 0** first (CI, flavors, down migrations) instead of inside Phase 3? | Yes | now |
| 3 | **Who can join women-only tables and plans?** | People whose profile gender is Woman **and** who are selfie-verified. Reviewers confirm the selfie matches the profile photos; they don't judge anyone's gender. | 2.1 |
| 4 | **How trusted contacts are alerted** when a check-in escalates | Email now; SMS later behind the same interface | 2.4 |
| 5 | **BHET Plus:** a prepaid pass (eSewa can't charge automatically each month) | A 30-day pass, with a reminder before it ends | 2.6 |
| 6 | **Checkpoints:** stop after each Phase 2 sub-step? | Yes. Each one is the size of a full phase. | 2.0 |
| 7 | **Account deletion anonymises money records** instead of deleting them | Yes (needed for accurate revenue and for financial record keeping) | Phase 3 |
| 8 | **Selfie retention** after a decision | Delete the image after 30 days; keep the decision, the date and the reviewer | 2.3 |
| 9 | **Golden test images** | Made and checked in CI (Linux) only, so the images are consistent | Phase 1 |
| 10 | **Nepali translations** | I draft them; you or a native speaker review before beta | 2.5 |
| 11 | **Legal texts** | I draft templates from your actual data practices; you or an adviser review them. They aren't legal advice. | Phase 3 |
| 12 | **External accounts** you create (I can't create them for you): domain, VPS, email provider, R2, Sentry, eSewa merchant (live, later), Firebase staging app registration | Only when we reach Phase 3 / 4 | Phase 3 |

---

## 10. Migration list

The numbers are provisional and assigned in build order. Each has a down file.

| # | File | Step | Contents |
| --- | --- | --- | --- |
| 008 | `008_cities_currency.sql` | 2.0 | `cities`; `areas.city_id` (+ backfill); `currency` on activities, bookings, payments, wallet_transactions |
| 009 | `009_partner_venues.sql` | 2.0 | Partner, Safe Venue, address, hours, contact, commission, contract columns on `venues`; `venue_photos` |
| 010 | `010_app_config_flags.sql` | 2.0 | `app_config`, `feature_flags` |
| 011 | `011_tables.sql` | 2.1 | `table_slots`, `table_tickets`, `table_groups`, `table_seats`, `table_see_again`, `venue_ratings`; `connections.source`; `payments.purpose += TABLE_TICKET`; new notification types |
| 012 | `012_group_plans.sql` | 2.2 | `group_plans`, `group_plan_requests`; `reports.plan_id`, reason `UNSAFE_PLAN` |
| 013 | `013_trust.sql` | 2.3 | Verification columns (method, pose, selfie key, reject reason, provider, decided_at) + `verification_attempts`; `met_confirmations`; profile privacy columns; blurred photo key |
| 014 | `014_safety_checkins.sql` | 2.4 | `safety_checkins`, `contact_alerts` |
| 015 | `015_localisation_events.sql` | 2.5 | `users.locale`, `search_aliases`, `profiles.new_in_town_until`, `events`, photo size keys |
| 016 | `016_monetisation.sql` | 2.6 | `revenue_entries`, `plus_plans`, `user_subscriptions`, `referral_codes`, `referral_redemptions`, sponsor columns |
| 017 | `017_notification_settings.sql` | 2.7 | `notification_settings`, remaining notification types |
| 018 | `018_security.sql` | 3 | `users.token_version`, `users.admin_role` (+ backfill), `admin_mfa`, `admin_recovery_codes`, `audit_log` details/ip/user_agent, `idempotency_keys` |
| 019 | `019_legal_deletion.sql` | 3 | `legal_documents`, `legal_acceptances`, `deletion_requests`; money FKs changed to `SET NULL` (columns made nullable) for anonymised deletion; `analytics_daily` |
| 020 | `020_beta.sql` | 4 | `beta_feedback`, `users.is_demo` (+ backfill) |
| 021 | `021_admin_ops.sql` | 5 | `admin_invites`, `push_campaigns`, `user_warnings`, `daily_stats` |

---

## 11. Risks

| Risk | Impact | Mitigation |
| --- | --- | --- |
| **Scope:** this is several months of solo work at the current pace | Slipping deadlines; half-finished features | Each sub-step ships on its own and stays behind a flag until done; checkpoints after every sub-step; Tables first because it's the core |
| `BackdropFilter` jank on the RMX3151 (budget GPU) | Dropped frames | The single-backdrop rule, no blur in lists, cached backdrop, auto-reduced effects; measured on the device before and after |
| The i18n refactor touches about 180 files and breaks `const` widgets | A large diff; merge conflicts with the Phase 1 restyle | Done in one mechanical commit by a script, after Phase 1 is merged, with the analyzer and tests as the safety net |
| The Tables matching quality on small pools (early on: few users per slot) | Unbalanced or cancelled tables | Minimum 4 per table; tables merge or are refunded; admins edit groups by hand; the pure-function design keeps it easy to test |
| The eSewa sandbox login kept failing on the phone (reCAPTCHA, "service unavailable") | "One real sandbox payment" may be blocked by eSewa, not by us | Retry on Wi-Fi and mobile data; if it keeps failing, contact eSewa merchant support; staging keeps simulate as a fallback for testers |
| Selfies are sensitive (biometric-like) data | Privacy and legal exposure | A private bucket, signed URLs, deletion after review, access limited to moderators and audited, and stated in the privacy policy |
| Women-only eligibility can be gamed (anyone can pick a gender) | Safety | Eligibility needs selfie verification as well; reports with reason UNSAFE_PLAN; suspension |
| Changing money FKs from CASCADE to SET NULL | Migration on live data | The migration runs before launch while the data is small; tested up → down → up; backup taken first |
| Signed photo URLs break image caching | Slow, data-heavy app | A stable `cacheKey` per photo version |
| Socket.IO across several processes | Lost events | Redis adapter; for now one API process is enough, but it becomes possible to add more |
| Golden tests are platform-sensitive | Flaky CI | Generated in CI on Linux only (decision 9) |
| External services cost money (VPS, domain, SMS, live eSewa) | Budget | Free tiers wherever possible; costs listed in `docs/DEPLOY.md` |
| Firebase or Play policy for dating and social apps (age, UGC moderation, deletion URL) | Store rejection later | Covered in Phase 3 legal; a store checklist in the final report |

---

## 12. Testing and acceptance

- **Per step:** all existing tests pass. New backend integration tests per route (including RBAC and audit checks). Unit tests for pure logic (matching, reliability, fees, money, quiet hours, transliteration). Flutter widget tests with `FakeBackend` extended for each new feature. Admin Vitest tests per section.
- **Coverage:** the backend floor is set in Phase 0 and raised as features land, never lowered.
- **End-to-end** (`mobile/integration_test/smoke_test.dart`, staging flavor against a local or staging API): sign up → verify email (the dev mailer's inbox endpoint in test mode only) → choose intention → join a table → pay (the sandbox, via the test-mode path, because automating eSewa's real login page with reCAPTCHA isn't possible) → check in → send feedback. Plus one **manual** real sandbox payment, recorded in `docs/RELEASE.md`.
- **Device:** a profile run on the RMX3151 with effects on and off, and the numbers recorded.
- **Accessibility:** contrast, tap targets, labels and 200 % text tests on the main screens.
- **Production build check:** a script `tool/verify_prod_build.sh` builds the prod APK and the production admin, then greps the compiled outputs (`libapp.so` strings and `backend/public/admin/assets/*.js`) for `simulate`, `/admin/dev`, `devOtp`, `DevTools` and `Change server address`, and fails if any is found. I'll show you its output.
- **`docs/SECURITY.md`:** a checklist with items S1-S16 and the Phase 3 items, each marked done with a link to its test.

---

## 13. Size estimate

These are relative sizes, to help you decide order and cuts. They are not promises.

| Step | Size | Notes |
| --- | --- | --- |
| Phase 0 | S | 1 session |
| Phase 1 | L | Shared widgets first, then about 30 screens |
| 2.0 | M | |
| 2.1 Tables | XL | The biggest single item |
| 2.2 Plans | L | |
| 2.3 Trust | L | |
| 2.4 Safety | M | |
| 2.5 Nepal / i18n | L | The i18n refactor is mechanical but wide |
| 2.6 Monetisation | M | |
| 2.7 Notifications | S-M | |
| Phase 3 | XL | Many small items plus a deployment |
| Phase 4 | M | Depends on Firebase and keystore setup on your side |
| Phase 5 | XL | Mostly UI; the backend pieces land with each feature |

**If time is short,** this order gives a credible beta soonest: Phase 0 → Phase 1 → 2.0 → 2.1 Tables → the Phase 3 essentials (email, HTTPS deployment, S-items) → Phase 4. The rest follows after the beta.
