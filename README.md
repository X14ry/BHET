# BHET: Social Discovery with Clear Intent

BHET is a mobile app for adults (18+) who want **friends** or **dating**, with an explicit connection intention, coarse-location privacy, an always-visible safety toolkit and a public-venue meetup planner.

University project: CIS099-2 Mobile Application Development (Option 1: build and run on a real device).

| Layer     | Stack                                                              |
| --------- | ------------------------------------------------------------------ |
| API       | Node.js 20+ · Express 4 · mysql2 · zod · JWT · bcrypt · multer · sharp · Socket.IO |
| Database  | MySQL 8.0 (single source of truth)                                 |
| Mobile    | Flutter (stable) · Riverpod · go_router · dio                      |
| Push      | Firebase Cloud Messaging only (optional, behind `FCM_ENABLED`)     |

> **Privacy principle:** exact coordinates are never sent to other users. They see only an area label (for example "Lalitpur") and a distance band ("within 5 km"). The app does not request GPS permission.

**Contents:** [Architecture](#architecture) · [Data model](#data-model) · [Repository layout](#repository-layout) · [1. Prerequisites](#1-prerequisites) · [2. Database](#2-database) · [3. Backend](#3-backend) · [4. Mobile app](#4-mobile-app) · [Real phone](#running-on-a-real-android-phone) · [Release APK](#release-apk) · [5. Demo script](#5-demo-script-the-5-evaluation-tasks) · [6. Quality gates](#6-quality-gates) · [7. Security notes](#7-security-notes) · [8. Known limitations](#8-known-limitations) · [9. Build phases](#9-build-phases) · [10-11. Design decisions](#10-design-decisions-phase-0) · [UI redesign](#ui-redesign-figma-steps-1-8) · [12. Troubleshooting](#12-troubleshooting)

---

## Architecture

The phone talks to one Node.js process on the laptop over the same Wi-Fi: REST (JSON) for everything, plus one Socket.IO connection for live events. MySQL is the single source of truth. Firebase is optional and only carries push notifications.

```mermaid
flowchart LR
  subgraph PHONE["Android phone: Flutter app"]
    direction TB
    UI["Screens and widgets<br/>Material 3, light and dark"]
    PROV["Riverpod providers<br/>state, no business logic in widgets"]
    REPO["Repositories<br/>one per feature"]
    DIO["dio + AuthInterceptor<br/>single-flight token refresh"]
    RT["RealtimeClient<br/>socket_io_client, backoff"]
    SEC[("Secure storage<br/>Keystore / Keychain")]
    LN["Local notifications"]
    UI --> PROV --> REPO --> DIO
    PROV --> RT
    DIO -.-> SEC
    PROV --> LN
  end

  subgraph LAPTOP["Laptop: Node.js API, port 4000"]
    direction TB
    MW["helmet, cors, hpp, rate limits<br/>requireAuth, zod validation"]
    LAYERS["routes, controller, service, repo"]
    SOCK["Socket.IO 4<br/>one private room per user"]
    SWEEP["Safety check-in sweep<br/>every minute"]
    ERR["Error handler<br/>error envelope"]
    MW --> LAYERS
    LAYERS --> ERR
    SOCK --> LAYERS
    SWEEP --> LAYERS
  end

  DB[("MySQL 8<br/>InnoDB, utf8mb4")]
  FILES[("uploads folder<br/>re-encoded JPEGs")]
  FCM["Firebase Cloud Messaging<br/>optional"]

  DIO -->|HTTP JSON /api/v1| MW
  RT -->|WebSocket| SOCK
  LAYERS -->|parameterised SQL| DB
  LAYERS --> FILES
  LAYERS -.->|push if FCM_ENABLED| FCM
  FCM -.-> LN
```

- **Backend layers:** routes, then controller (HTTP only), then service (rules, transactions), then repo (SQL only). Socket events call the same services and Zod schemas as REST, so the two can't drift apart.
- **Events after commit:** services emit Socket.IO events (and pushes) only after their transaction commits, to every socket of each user involved.
- **App:** feature-first folders (`data/` models + repository, `providers/`, `presentation/`). Repositories wrap dio and turn every failure into a typed `ApiException`; tests replace the HTTP transport and the socket with fakes.

## Data model

MySQL 8, InnoDB, utf8mb4, all times UTC. The schema is in `backend/db/migrations/` (`001_init.sql` plus two later migrations). Deleting a user cascades to all personal data. Reports and audit rows survive with `NULL` user references (anonymised moderation history).

```mermaid
erDiagram
  users ||--o| profiles : "has"
  users ||--o| discovery_preferences : "sets"
  users ||--o{ user_interests : "chooses"
  interests ||--o{ user_interests : "chosen in"
  users ||--o{ photos : "uploads (max 4)"
  areas ||--o{ profiles : "coarse location"
  areas ||--o{ venues : "contains"
  users ||--o{ interactions : "likes, passes, hides"
  users ||--o{ connections : "user_a or user_b"
  connections ||--o{ messages : "contains"
  users ||--o{ messages : "sends"
  connections ||--o{ meetup_plans : "plans"
  venues ||--o{ meetup_plans : "public place of"
  meetup_plans |o--o{ meetup_plans : "replaced by (change)"
  users ||--o{ trusted_contacts : "saves (max 3)"
  users ||--o{ blocks : "blocks"
  users |o--o{ reports : "reports or is reported"
  connections |o--o{ reports : "context"
  report_reasons ||--o{ reports : "labels reason"
  users |o--o{ audit_log : "actor"
  users ||--o{ refresh_tokens : "sessions"
  users ||--o{ otp_codes : "codes"
  users ||--o{ device_tokens : "push devices"

  users {
    BIGINT id PK
    VARCHAR email UK
    VARCHAR password_hash "bcrypt"
    ENUM role "USER or ADMIN"
    ENUM status "ACTIVE SUSPENDED DELETED"
    TINYINT email_verified
    DATE date_of_birth "age computed server-side"
    DATETIME last_active_at
  }
  profiles {
    BIGINT user_id PK, FK
    VARCHAR display_name
    VARCHAR gender "code from meta/genders"
    VARCHAR bio "max 300"
    ENUM intention "FRIENDS or DATING"
    BIGINT area_id FK
    TINYINT show_area
    TINYINT profile_complete
  }
  discovery_preferences {
    BIGINT user_id PK, FK
    ENUM intention_filter "FRIENDS DATING ANY"
    TINYINT age_min
    TINYINT age_max
    SMALLINT max_distance_km "null means anywhere"
    JSON show_gender "null means everyone"
  }
  interests {
    BIGINT id PK
    VARCHAR name UK
    VARCHAR category
  }
  user_interests {
    BIGINT user_id PK, FK
    BIGINT interest_id PK, FK
  }
  photos {
    BIGINT id PK
    BIGINT user_id FK
    VARCHAR url "relative, /uploads/key"
    VARCHAR storage_key
    TINYINT position "1 to 4"
  }
  areas {
    BIGINT id PK
    VARCHAR name
    VARCHAR city
    DECIMAL latitude "centroid, never sent"
    DECIMAL longitude "centroid, never sent"
  }
  venues {
    BIGINT id PK
    VARCHAR name
    BIGINT area_id FK
    ENUM category
    VARCHAR public_note
    TINYINT is_active
  }
  interactions {
    BIGINT id PK
    BIGINT from_user_id FK
    BIGINT to_user_id FK
    ENUM type "LIKE PASS HIDE"
  }
  connections {
    BIGINT id PK
    BIGINT user_a_id FK "always the lower id"
    BIGINT user_b_id FK
    ENUM intention
    ENUM status "ACTIVE UNMATCHED BLOCKED"
  }
  messages {
    BIGINT id PK
    BIGINT connection_id FK
    BIGINT sender_id FK
    VARCHAR body "max 1000"
    VARCHAR client_id "unique per sender"
    DATETIME read_at
  }
  meetup_plans {
    BIGINT id PK
    BIGINT connection_id FK
    BIGINT proposed_by FK
    BIGINT venue_id FK
    BIGINT parent_plan_id FK
    DATETIME scheduled_at
    VARCHAR note
    ENUM status "PROPOSED ACCEPTED DECLINED CANCELLED COMPLETED"
    DATETIME checkin_sent_at
  }
  trusted_contacts {
    BIGINT id PK
    BIGINT user_id FK
    VARCHAR name
    VARCHAR phone
    VARCHAR email
  }
  blocks {
    BIGINT blocker_id PK, FK
    BIGINT blocked_id PK, FK
  }
  reports {
    BIGINT id PK
    BIGINT reporter_id FK "null after deletion"
    BIGINT reported_id FK "null after deletion"
    BIGINT connection_id FK
    ENUM reason
    TEXT details
    ENUM status "OPEN REVIEWING ACTIONED DISMISSED"
    BIGINT reviewed_by FK
  }
  report_reasons {
    VARCHAR code PK
    VARCHAR label
  }
  audit_log {
    BIGINT id PK
    BIGINT actor_id FK "null after deletion"
    VARCHAR action
    VARCHAR entity
    BIGINT entity_id
  }
  refresh_tokens {
    BIGINT id PK
    BIGINT user_id FK
    CHAR token_hash UK "HMAC-SHA256"
    DATETIME expires_at
    DATETIME revoked_at
    DATETIME rotated_at
  }
  otp_codes {
    BIGINT id PK
    BIGINT user_id FK
    ENUM purpose
    CHAR code_hash "HMAC-SHA256"
    TINYINT attempts
  }
  device_tokens {
    BIGINT id PK
    BIGINT user_id FK
    VARCHAR fcm_token UK
    ENUM platform
  }
  icebreakers {
    BIGINT id PK
    VARCHAR text UK
  }
```

`icebreakers` is a standalone catalog (3 random prompts on a new connection). `reports.reason` is an ENUM; `report_reasons` only holds its display labels. Two rules MySQL can't express with `CHECK` on cascading foreign keys are enforced in the service layer: `user_a_id < user_b_id`, and no self-blocks.

---

## Repository layout

```
bhet/
├── README.md                     this file
├── docker-compose.yml            optional MySQL 8 + phpMyAdmin
├── .env.example                  settings for docker-compose only
├── docker/mysql-init/            first-run SQL for the Docker MySQL (creates bhet_test)
├── backend/                      Node.js API
│   ├── package.json
│   ├── .env.example              every backend setting, documented
│   ├── .eslintrc.cjs  .prettierrc
│   ├── scripts/                  create-env.js (random secrets), make-admin.js, api-routes.js (docs index), smoke.js (integration smoke test)
│   ├── src/
│   │   ├── server.js             HTTP (+ Socket.IO) bootstrap, graceful shutdown
│   │   ├── app.js                Express app (no listen; used by tests)
│   │   ├── routes.js             mounts every module under /api/v1
│   │   ├── config/               env.js (zod-validated), db.js (pool), logger.js (pino)
│   │   ├── middleware/           error, rate limit, auth, validation, upload, admin
│   │   ├── modules/<feature>/    routes → controller → service → repo (+ schema)
│   │   ├── sockets/              Socket.IO handlers
│   │   └── utils/                ApiError, asyncHandler, helpers
│   ├── db/
│   │   ├── migrations/           001_init.sql, 002_indexes.sql, ...
│   │   ├── seeds/                001_catalogs.sql, ...
│   │   ├── migrate.js  seed.js   runners (npm run migrate / seed)
│   │   └── create_local_db_user.sql
│   ├── tests/                    jest + supertest (use the bhet_test database); smoke.md documents the smoke test
│   └── docs/                     API.md, Postman collection
├── admin-web/                    web admin panel (React + Vite); `npm run build` → backend/public/admin
└── mobile/                       Flutter app
    ├── pubspec.yaml  analysis_options.yaml
    ├── lib/
    │   ├── main.dart
    │   ├── core/                 config, network, storage, theme, router, utils, widgets
    │   └── features/<feature>/   data/(models, repository) · providers/ · presentation/(screens, widgets)
    ├── test/                     unit/ + widget/ + integration/ (live, opt-in) + helpers/ (fakes)
    ├── tool/generate_icons.dart  draws the icon and splash source images (assets/branding/)
    ├── tool/screenshots/         renders every screen to docs/screens/ (the redesign checklist)
    └── android/ ios/
```

Backend modules: `auth users profiles preferences discovery interactions connections chat meetups venues safety trustedContacts notifications verification activities payments admin meta health`.
Mobile features: `onboarding auth profile preferences discovery connections chat meetups activities safety verification settings notifications` (plus `dev`, the component gallery, left out of release builds).

---

## 1. Prerequisites

| Tool | Version | Check with |
| --- | --- | --- |
| Node.js | 20 LTS or newer (22 LTS works) | `node -v` |
| npm | 10+ | `npm -v` |
| MySQL | 8.0.x (local install) **or** Docker Desktop | `mysql --version` / `docker --version` |
| Flutter SDK | latest stable, Dart 3.x | `flutter --version` and `flutter doctor` |
| Android Studio | with Android SDK + platform tools | `flutter doctor` shows ✓ Android toolchain |
| Git | any recent | `git --version` |
| Android phone | USB debugging enabled | `flutter devices` lists it |

**Install links:** [Node.js](https://nodejs.org/) · [MySQL 8.0](https://dev.mysql.com/downloads/mysql/8.0.html) · [Docker Desktop](https://www.docker.com/products/docker-desktop/) · [Flutter](https://docs.flutter.dev/get-started/install) · [Android Studio](https://developer.android.com/studio)

---

## 2. Database

Pick **one** option.

### Option A: local MySQL 8 (Windows, macOS, Linux)

1. Make sure the MySQL service is running.
   - Windows: `Get-Service MySQL80` should say *Running* (or open *Services* and start it).
   - macOS (Homebrew): `brew services start mysql@8.0`
   - Linux: `sudo systemctl start mysql`
2. Create the app user and both databases. Edit `backend/db/create_local_db_user.sql` and replace `REPLACE_WITH_DB_PASSWORD_FROM_ENV` with the `DB_PASSWORD` you will use, then run it as root:
   - Windows: open **MySQL 8.0 Command Line Client** from the Start menu, enter the root password, then:
     ```
     source C:/path/to/bhet/backend/db/create_local_db_user.sql
     ```
   - macOS / Linux:
     ```bash
     mysql -u root -p < backend/db/create_local_db_user.sql
     ```

### Option B: Docker

```bash
cp .env.example .env            # Windows PowerShell: Copy-Item .env.example .env
# edit .env: set MYSQL_ROOT_PASSWORD and MYSQL_APP_PASSWORD
docker compose up -d            # add --profile tools for phpMyAdmin on http://localhost:8080
docker compose ps               # wait until bhet-mysql is "healthy"
```

If a local MySQL already uses port 3306, set `MYSQL_HOST_PORT=3307` in `.env` and `DB_PORT=3307` in `backend/.env`.

---

## 3. Backend

```bash
cd backend
npm install
npm run setup:env -- --db-password=YOUR_DB_PASSWORD   # creates .env and .env.test with random JWT secrets
npm run migrate                                       # creates database "bhet" and all tables
npm run seed                                          # catalogs + 40 demo users (see "Demo accounts")
npm run dev                                           # http://localhost:4000 (auto-restarts on change)
```

Check it works:

```bash
curl http://localhost:4000/api/v1/health
# {"data":{"status":"ok","db":"up"}}
```

### Demo accounts

`npm run seed` creates **40 clearly fictional demo users** across Kathmandu, Lalitpur, Bhaktapur and Pokhara. Each bio ends with "(Demo profile)". They have complete profiles and an even split of Friends and Dating. They get no photos from the seed; see *Demo profile photos* below.

| Email | Password |
| --- | --- |
| `demo01@demo.bhet.test` … `demo40@demo.bhet.test` | `BhetDemo2026` |

Odd numbers (`demo01`, `demo03`, …) chose **Friends**; even numbers chose **Dating**. To demo "It's mutual" on two phones, log in as `demo01` on one and `demo03` on the other, and like each other. Demo users are never seeded when `NODE_ENV=production`.

#### Demo profile photos

Demo photos must show **nobody real**: use AI-generated faces you are allowed to use, never photos of real people taken from the web (Pinterest, Instagram, search results).

1. `npm run demo:photos -- --list` prints each demo account's number, name and gender (all are 18-35, in Nepal).
2. Download one face per account from [Generated Photos](https://generated.photos/faces) (free account; filter by adult age, gender and ethnicity) and save it as `<number>.jpg` in a folder, for example `demo-faces/01.jpg` for Aarav. Keep the folder out of git.
3. `npm run demo:photos -- demo-faces` attaches them. Each image goes through the normal photo pipeline (metadata stripped, resized) and replaces that account's photos, so it is safe to re-run. Missing numbers are skipped.

Generated Photos' free licence requires a visible attribution link wherever the faces are used. The app's About screen credits them, and so should the report: "Demo profile photos: AI-generated faces from [Generated Photos](https://generated.photos)."

| Script | What it does |
| --- | --- |
| `npm run dev` | Start with auto-reload (nodemon) |
| `npm start` | Start without reload |
| `npm run migrate` | Apply pending SQL migrations |
| `npm run migrate:down` | Roll back the latest migration (`-- --steps N`, or `-- --to 008` to keep 008 and roll back what came after; `--confirm` needed in production). Every migration from `008` has a down file in `db/migrations/down/`; 001-007 can't be rolled back. |
| `npm run seed` | Run idempotent seeds (safe to repeat); demo users are skipped when `NODE_ENV=production` |
| `npm run db:reset` | Drop, migrate and seed the dev database (refused in production) |
| `npm run lint` | ESLint (0 warnings allowed) + Prettier check |
| `npm run format` | Auto-format with Prettier |
| `npm run make-admin -- <email>` | Give an existing account the moderator role (`--revoke` to remove it) |
| `npm run docs:routes` | Regenerate the route index in `backend/docs/API.md` from the code |
| `npm test` | Jest suite; recreates the `bhet_test` database each run |
| `npm run test:coverage` | The same with coverage; fails if coverage falls below the floor in `package.json` (`jest.coverageThreshold`) |
| `npm run smoke` | End-to-end smoke test against the **running** dev server (`tests/smoke.md`) |
| `npm run demo:photos -- <folder>` | Attach AI-generated faces `01.jpg` … `40.jpg` to the demo accounts (`--list` shows who is who) |

Configuration is validated at startup. A missing or invalid value stops the server with a message naming the variable. Every setting is documented in `backend/.env.example`.

---

## 4. Mobile app

```bash
cd mobile
flutter pub get
flutter analyze
flutter test
```

**Flavors.** The Android app has three flavors, and every `flutter run` / `flutter build` needs `--flavor` (`lib/core/config/flavor.dart`, `android/app/build.gradle.kts`):

| Flavor | App (id) | API | Config file | Developer extras |
| --- | --- | --- | --- | --- |
| `dev` | BHET Dev (`com.bhet.bhet.dev`) | your laptop, plain HTTP allowed | `config/dev.json` | Change server address, dev email-code hint, component gallery, Simulate payment |
| `staging` | BHET Beta (`com.bhet.bhet.staging`) | public staging API, HTTPS only | `config/staging.json` | Simulate payment (eSewa test mode only) |
| `prod` | BHET (`com.bhet.bhet`) | production API, HTTPS only | `config/prod.json` | none: they are compiled out |

Copy `config/<flavor>.example.json` to `config/<flavor>.json` (git-ignored) and fill in the address. The three flavors install side by side. **Push** works in a flavor only when `android/app/google-services.json` lists its application id: add the Android app `com.bhet.bhet.dev` (and later `.staging`) to the Firebase project, then download the file again. Until then that flavor builds and runs without push, and Gradle prints a `BHET:` warning.

### Running on a real Android phone

1. Enable **Developer options → USB debugging** on the phone and connect it by USB. `flutter devices` should list it.
2. Put the phone and laptop on the **same Wi-Fi**.
3. Find the laptop's LAN IP: Windows `ipconfig` (IPv4 Address), macOS `ipconfig getifaddr en0`, Linux `hostname -I`.
4. Backend: keep `HOST=0.0.0.0` and set `PUBLIC_BASE_URL=http://<laptop-ip>:4000` in `backend/.env`.
5. Allow inbound TCP port 4000 through the firewall. Windows (admin PowerShell):
   ```powershell
   New-NetFirewallRule -DisplayName "BHET API 4000" -Direction Inbound -Protocol TCP -LocalPort 4000 -Action Allow -Profile Private
   ```
6. Run the app. Copy `mobile/config/dev.example.json` to `mobile/config/dev.json` (git-ignored), put your laptop's IP in it, then:
   ```bash
   flutter run --flavor dev --dart-define-from-file=config/dev.json
   # or, without the file:
   flutter run --flavor dev --dart-define=API_BASE_URL=http://<laptop-ip>:4000/api/v1
   ```
   **Always pass one of these on a real phone.** Without them the app uses `http://10.0.2.2:4000/api/v1`, which only exists inside the Android emulator (it is the emulator's alias for the host machine). On a phone, every request then waits until it times out. A debug build says so: "Can't reach the BHET server … This build uses http://10.0.2.2:4000, which only works in the Android emulator."
   On the **Android emulator**, `flutter run --flavor dev` is enough.

   **Android Studio / VS Code:** the **Run** button passes the flavor and the file too, once the run configuration has them. In Android Studio go to *Run → Edit Configurations… → (your Flutter configuration)*, set *Build flavor* to `dev` and *Additional run args* to `--dart-define-from-file=config/dev.json`. `mobile/.vscode/launch.json` already has both for VS Code.

   **Already installed a build without the address?** There's no need to rebuild. On the "No connection" screen (or the login screen, or *Settings → Server address*) tap **Change server address** and enter the laptop's address, for example `192.168.31.60:4000`. The app checks that the server answers at `/health`, saves the address on the phone and restarts on it. A saved address wins over the one in the build; **Use the built-in address** removes it. The option exists only in the **dev** flavor (in debug builds, and in builds made without an address); staging and prod never show it.
7. **Check it works:** register a new account. With `NODE_ENV=development` the 6-digit code is shown in the app ("Development build: your code is …") and printed in the backend console. Verify, then log in; a new account goes to the four-step profile setup, then preferences, then Discover. You can also log in straight away as a demo user (`demo01@demo.bhet.test` / `BhetDemo2026`), whose profile is complete, so they land on Discover.

If the app says it can't reach BHET:

- open `http://<laptop-ip>:4000/api/v1/health` in the **phone's** browser;
- if that fails, it's the network or firewall, not the app.

Only the **dev** flavor allows plain HTTP for this local setup (`usesCleartextTraffic`, set per flavor in `android/app/build.gradle.kts`). iOS still has `NSAllowsLocalNetworking`; it goes when iOS gets flavors.

**First time on a new laptop:** `flutter doctor` must show ✓ for *Android toolchain*. If it says "cmdline-tools component is missing" or "Android license status unknown", see [Troubleshooting](#12-troubleshooting). The first Gradle build downloads a lot (about 40 minutes on a slow link); later builds take about 3 minutes.

### Release APK

The API address is compiled in, so build with the laptop's LAN IP:

```bash
cd mobile
flutter build apk --flavor dev --release --dart-define-from-file=config/dev.json
# -> mobile/build/app/outputs/flutter-apk/app-dev-release.apk
flutter install --flavor dev --release        # installs it on the connected phone
```

Or copy `app-dev-release.apk` to the phone and open it (allow "install unknown apps" for the file manager). If the laptop's IP changes on another network, build again with the new IP.

**Signing.** Without extra setup a **dev** release APK is signed with the **debug key**. That is fine for the demo, but it must not be published. **Staging and prod release builds refuse to build without your own key.** To sign with your own key:

1. Create an upload keystore once (keep it and its passwords safe; they can't be recovered):
   ```bash
   keytool -genkey -v -keystore ~/bhet-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias bhet
   ```
   On Windows `keytool` is in Android Studio's JDK: `"C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe"`, with a path such as `C:\Users\<you>\bhet-upload.jks`.
2. Create `mobile/android/key.properties` (git-ignored, like every `*.jks`/`*.keystore`):
   ```properties
   storePassword=<store password>
   keyPassword=<key password>
   keyAlias=bhet
   storeFile=C:/Users/<you>/bhet-upload.jks
   ```
   A relative `storeFile` is resolved from `mobile/android/app/`.
3. Build with the same command. `android/app/build.gradle.kts` uses this key whenever `key.properties` exists.

---

## 5. Demo script: the 5 evaluation tasks

About 10 minutes on **one phone**, with two demo accounts. Each task below is also an automated widget test that follows exactly these taps (`mobile/test/widget/demo_tasks_test.dart`), so a renamed button breaks the test before it breaks the demo.

**Before the demo (laptop):**

```bash
cd backend
npm run db:reset      # fresh database: catalogs + 40 demo users, no likes yet (dev only)
npm run dev           # keep it running; NODE_ENV=development
```

Install the app ([real phone](#running-on-a-real-android-phone) or [release APK](#release-apk)). Open `http://<laptop-ip>:4000/api/v1/health` in the phone's browser first: it must show `"status":"ok"`.

**Accounts:** both use the password `BhetDemo2026`.

- `demo01@demo.bhet.test` is **Aarav** (Friends, Thamel, Kathmandu).
- `demo03@demo.bhet.test` is **Bibek** (Friends, Basantapur, Kathmandu).

They appear in each other's Discover stack, usually within the first five cards.

**Warm-up (Bibek likes Aarav first, so Aarav's like completes the match):** log in as `demo03`. On **Discover**, tap **Pass** until Aarav's card shows, then tap **Like**. Then **Profile** → **Log out**.

| # | Task | Steps (logged in as `demo01` / Aarav) | What to point out |
| --- | --- | --- | --- |
| 1 | **Set intention** | **Profile** tab → **Edit profile** → **Save** (step 1 of 4) → step 2: tap **Dating** → **Save** → Back. Then do the same again and choose **Friends** (the rest of the demo uses Friends). | The badge on the Profile tab changes at once, with text + icon + colour (never colour alone). The same badge is on every card, profile and connection. |
| 2 | **View why-shown** | **Discover** tab: read the card. Tap the card to open the full profile, then go back. Tap **Pass** until **Bibek** shows, then tap **Like**: **It's mutual!** shows the conversation starters. Tap **Say hello**. | "Why you're seeing this" (for example "You both chose Friends. You are both in Kathmandu.") is built on the server from real data only. Location is only "Area, City" plus a distance band, never coordinates. |
| 3 | **Plan a public meetup** | In the chat with Bibek: calendar icon (**Plan a meetup**) → pick a venue (filter by area or category) → date and time → optional note → **Send proposal**. | "Exact location is never shared. Choose a public venue." There is no address field, only seeded public venues. The plan shows "Waiting for their answer". |
| 4 | **Share plan with a trusted contact** | **Profile** → **Log out**, log in as `demo03` (Bibek). **Profile** → gear (**Settings**) → **Trusted contacts** → **Add a trusted contact** (for example "Didi", any phone number) → **Save contact**. Back to the **Plans** tab → the plan → **Accept** → **Share my plan**. | The trusted contact is suggested; the phone's share sheet opens with a plain-text summary (venue, time, partner's first name). BHET sends nothing itself and never tracks anyone. |
| 5 | **Find block and report** | Still as Bibek. **Discover**: the **shield** on any card → **Report** → choose a reason → **Send report** ("Also block" is on by default). Then **Chats** → Aarav's chat → **shield** in the app bar → **Block** → confirm. | Safety is at most 2 taps from every card and every chat. The blocked person is not told (Aarav's chat simply ends). **Profile** → **Privacy & security** → **Blocked users** lists both, with **Unblock**. |

**Optional extras if time allows:**

- **Safety check-in:** the "Are you safe?" prompt opens 60 minutes after an accepted meetup's start time. A plan must be at least 15 minutes ahead, so this can't be shown live in 10 minutes. `mobile/test/widget/notifications_test.dart` shows it.
- **Dark mode:** Settings → Appearance.
- **200 % text:** phone Settings → Display → Font size. Screens scroll instead of overflowing.
- **Export my data / Delete account:** in Settings. Use a throwaway account for deletion.

**Two phones instead:** log in as Aarav on one and Bibek on the other. Likes, messages, plans and blocks then appear live on the other phone.

**Reset afterwards:** `npm run db:reset` (refused when `NODE_ENV=production`).

---

## 6. Quality gates

Run these before a hand-in or demo. Each one ends in a clear pass or fail.

| Gate | Command | Pass means |
| --- | --- | --- |
| Backend lint | `cd backend && npm run lint` | ESLint 0 warnings, Prettier clean |
| Backend tests | `npm test` | all Jest suites pass (needs MySQL; recreates `bhet_test`) |
| Dependencies | `npm audit` | `found 0 vulnerabilities` |
| Clean database | `npm run db:reset` (or `migrate` + `seed` on an empty DB) | 6 migrations applied, 3 seed files, 40 demo users, 7 activities |
| Server | `npm run dev`, then `curl http://localhost:4000/api/v1/health` | `{"data":{"status":"ok","db":"up"}}` |
| Smoke test | `npm run smoke` (server running) | `SMOKE TEST PASSED (9 steps)`: register 2 → profiles → mutual like → socket message → meetup proposed + accepted → block → hidden from discovery ([details](backend/tests/smoke.md)) |
| Admin panel | `cd admin-web && npm install && npm run lint && npm test && npm run build` | lint clean, Vitest passes, `✓ built`; `http://localhost:4000/admin/` shows the sign-in page |
| Mobile packages | `cd mobile && flutter pub get` | resolves |
| Mobile analyzer | `flutter analyze` | `No issues found!` |
| Mobile tests | `flutter test` | all pass (live tests are skipped unless enabled, see `mobile/README.md`) |
| Release build | `flutter build apk --flavor dev --release --dart-define-from-file=config/dev.json` | `app-dev-release.apk` built |
| Device | `flutter run --flavor dev --dart-define-from-file=config/dev.json` on a phone | the [demo script](#5-demo-script-the-5-evaluation-tasks) works |

**CI.** `.github/workflows/ci.yml` runs the backend (lint, `npm audit` of production dependencies, tests with the coverage floor, against a MySQL 8 service), the admin panel (lint, tests, build, and a check that the committed build in `backend/public/admin` is up to date) and the app (`flutter analyze`, `flutter test`) on every push and pull request.

**Results:** the Phase 10 run (2026-11-29) is in the [Phase 10 notes](#phase-10-hardening-and-handover). The latest mobile run (2026-12-02, after the redesign) is in the [STEP 8 notes](#step-8-polish): analyzer clean, 355 tests passed, debug APK built. The latest backend run is from STEP 7 (2026-12-01): 418 tests passed. The device gate is still open (see [Known limitations](#8-known-limitations)).

---

## 7. Security notes

| Area | What is done | Where it is checked |
| --- | --- | --- |
| SQL injection | Every query uses mysql2 `?` placeholders. Dynamic SQL fragments (discovery filters, partial profile updates) are built only from fixed whitelists, never from input. Reviewed again in Phase 10. | code review; `discovery.test.js`, `profile.test.js` |
| Passwords | bcrypt (`BCRYPT_COST`, default 12); max 72 bytes; 8+ characters with a letter and a digit | `auth.test.js` |
| Tokens and codes at rest | Refresh tokens are random strings; only HMAC-SHA256 hashes are stored. They are rotated on every use, and **reusing an old one revokes every session** (theft detection). One-time codes are hashed the same way, expire after 10 minutes and lock after 5 wrong tries. | `auth.test.js`, `authUtils.test.js` |
| Access tokens | JWT, 15 minutes. Suspension and role changes apply on the next request (the user is re-read). | `auth.test.js`, `admin.test.js` |
| Input validation | Zod schemas on every endpoint and socket event. They are strict (unknown keys → `422`) and clean text (control, bidi-override and zero-width characters removed; lengths in Unicode characters). Socket payloads over 16 KB are dropped. | every module's tests |
| Authorization (IDOR) | Every resource is scoped to the caller. Someone else's photo, connection, chat, meetup or trusted contact answers `404` (existence is not revealed). Admin routes need the `ADMIN` role, which only a server script can grant. | `photos`, `connections`, `chat`, `sockets`, `meetups`, `trustedContacts`, `admin` tests |
| Blocks | A block hides both people from each other everywhere (discovery, likes, chat, meetups) and is never revealed to the blocked person | `safety.test.js`, smoke test step 8-9 |
| Uploads | Type checked by magic bytes; fully re-encoded by sharp; **all metadata (EXIF, GPS) removed**; 40-megapixel cap; random 128-bit file names; at most 4 photos per user (locked, race-safe) | `photos.test.js`, `storage.test.js` |
| Rate limits | 300 requests / 15 min / IP; login 10 / 15 min per IP+email; codes 5 sent / 10 checked per 15 min; likes 100 / day (in the DB); reports 5 / hour (in the DB); messages 20 / 10 s; account deletion 5 wrong passwords / 15 min | `auth`, `interactions`, `safety`, `chat`, `account` tests |
| Location privacy | Area centroids never leave the server; others see "Area, City" (or only the city) plus a distance band. The app has no location permission. `whyShown` uses only real stored facts. | `discovery.test.js` |
| Push and notifications | Never contain message text, places or times (lock screens). The token is removed at log-out. | `push.test.js`, `settings_notifications_test.dart` |
| Secrets | `.env`, `.env.*`, Firebase files, `key.properties` and keystores are git-ignored. Settings are validated at start-up (JWT secrets: 32+ characters and different from each other). | `env.test.js` |
| Logs | pino redacts `Authorization`, cookies, passwords, codes and every token field. Unknown errors return a generic message; details go only to the server log. | `src/config/logger.js`, `src/middleware/error.js` |
| HTTP | `helmet`, CORS origin from `CORS_ORIGIN`, `hpp`, configurable `TRUST_PROXY`, 100 KB JSON body limit | `src/app.js` |
| App storage | Tokens in the Android Keystore / iOS Keychain (`flutter_secure_storage`). Message and profile text is always shown as plain text. | `auth_controller_test.dart` |
| Dependencies | `npm audit`: 0 vulnerabilities. `uuid` is pinned through `overrides` (see Phase 2 notes). | quality gates |

**Before any real deployment** (out of scope for this MVP): HTTPS (then remove `usesCleartextTraffic` / `NSAllowsLocalNetworking`), a real email provider, a shared rate-limit store, signed photo URLs, your own release keystore, and a strict `CORS_ORIGIN`.

---

## 8. Known limitations

**Not verified in this project's build environment:**

- **The full demo script has not been walked through on a phone since the redesign.** During the redesign the app was installed and run on a physical Android phone (a Realme RMX3151, over wireless debugging); the latest build (STEP 8, 2026-12-02) installs and opens there. Everything else is verified: the analyzer, 355 widget and unit tests, 418 backend tests (STEP 7), the debug APK build, and the smoke test (last run in Phase 10, before the redesign). Follow [Running on a real Android phone](#running-on-a-real-android-phone) and the [demo script](#5-demo-script-the-5-evaluation-tasks) once before the evaluation.
- **No eSewa payment has been completed on a phone yet.** The payment flow is tested with a fake eSewa page, and the sandbox was checked from the server side (the form is accepted, the status API answers). Paying for real in the sandbox needs the eSewa test login in the app's payment page; see [Payments: eSewa](#payments-esewa-test-mode-by-default).
- **Push notifications work, but only one notification has been tried.** Firebase project `bhet-bfe78`: `mobile/android/app/google-services.json` and `backend/firebase-service-account.json` are both in place (both git-ignored), and `FCM_ENABLED=true`. On 2026-12-02 the phone registered its token, a test push was sent (`sent: 1, failed: 0`), and the phone received it. Pushes triggered by real events (a new message, a match, a meetup) have not been checked one by one on the phone. On another machine, put the two Firebase files back, since they are not in git.
- **iOS** was never built (no Mac). The code is iOS-compatible, and `Info.plist` has the needed texts.

**MVP scope (by design, see the master prompt):**

- **No real identity or age verification.** The 18+ gate uses the declared date of birth, checked on the phone and again on the server. The Identity verification screen is a labelled demo: nothing is uploaded, and a moderator sets the status through the admin API.
- **No email provider.** Verification and reset codes are simulated: printed to the server console and returned as `devOtp` **only** when `NODE_ENV=development`. In production nobody could verify an email until a provider is added (`backend/src/utils/otp.js`).
- **Payments are eSewa only** (paid activities and wallet top-ups), in eSewa's sandbox by default. There are no cards and no payouts to hosts.
- **No ads, AI matching, live GPS tracking, calls, photo moderation AI or social login.**
- **Moderation is manual.** A person reviews reports in the [web admin panel](#moderator-admin-access) (`/admin`); nothing is flagged automatically.
- **English only.** All strings are in `lib/core/l10n/app_strings.dart`, ready for Nepali.

**Technical limits:**

- An access token stays valid for up to 15 minutes after logout or a password change. Refresh tokens are revoked at once, and suspension applies at once.
- **One API process only.** Socket.IO rooms and the IP rate limits (login, codes, global) are in memory: they reset on restart and aren't shared between processes. Likes and reports are counted in MySQL and survive restarts.
- **Photos are public by URL.** The names are random and unguessable, but anyone holding a URL can load it (no signed URLs).
- The meetup note is free text, so it *could* contain an address. The planner tells people not to write one.
- Distances use area centroids, so "Within 5 km" is approximate by design.
- The safety check-in arrives 60 minutes after the start time, through the socket or a push. If the phone is offline and Firebase isn't set up, the Plans tab still shows the check-in card the next time the app opens.
- `firebase_messaging` 17 deprecates `getToken`; it is kept on purpose, because backend `firebase-admin` 13.10 (Node 20) sends to registration tokens (Phase 9 notes).
- Plain HTTP on the local network for the demo (see Security notes → before deployment).

---

## 9. Build phases

| Phase | Scope | Status |
| --- | --- | --- |
| 0 | Foundations: layout, Docker, env validation, logger, DB pool, `/health`, migrations, catalog seeds | ✅ Done |
| 1 | Auth and users | ✅ Done |
| 2 | Profile, preferences, photos, meta | ✅ Done |
| 3 | Discovery, interactions, connections, demo users | ✅ Done |
| 4 | Chat (REST + Socket.IO) | ✅ Done |
| 5 | Meetups, venues, trusted contacts, safety, admin, notifications, API docs | ✅ Done |
| 6 | Flutter foundation + auth | ✅ Done (device run: see Phase 6 notes) |
| 7 | Flutter profile, preferences, discovery, connections | ✅ Done (device run: see Phase 6 notes) |
| 8 | Flutter chat, meetups, safety | ✅ Done (device run: see Phase 6 notes) |
| 9 | Flutter settings, notifications, polish | ✅ Done (device run: see Phase 6 notes) |
| 10 | Hardening and handover | ✅ Done (device run: see [Known limitations](#8-known-limitations)) |
| UI | Figma redesign, STEPs 1-8 (pink + teal theme, activities and eSewa booking, polish) | ✅ Done (see [UI redesign](#ui-redesign-figma-steps-1-8)) |

---

## 10. Design decisions (Phase 0)

- **IDs:** `BIGINT UNSIGNED AUTO_INCREMENT` everywhere. **Module system:** CommonJS.
- **Time:** all `DATETIME(3)` columns hold UTC; every DB session runs `SET time_zone = '+00:00'`.
- **Deleting a user** cascades to all personal data. `reports` and `audit_log` keep their rows with the user reference set to `NULL` (anonymised moderation history).
- **Pair ordering** (`connections.user_a_id < user_b_id`) and "no self-block" are enforced in the service layer, because MySQL forbids `CHECK` constraints on columns used by cascading foreign keys.
- **Additions to the section 5 schema (deliberate):**
  - `report_reasons` table: display labels for the `reports.reason` ENUM.
  - `photos.storage_key`: needed to delete the stored file.
  - `messages.client_id`: unique per sender, so retried optimistic sends are stored once.
  - `meetup_plans.parent_plan_id` (counter-proposals) and `checkin_sent_at` (safety check-in).
  - `FIREBASE_STORAGE_BUCKET` env var, needed only when `STORAGE_DRIVER=firebase`.
- **Health** responds at both `/health` and `/api/v1/health`, using the standard `{ data: ... }` envelope.
- **Zod 4** is used instead of Zod 3, because Zod < 4.6.6 has a high-severity advisory (GHSA-mrhx-c7xc-m3w5).

### API documentation

- `backend/docs/API.md`: every endpoint, the error codes and the Socket.IO events. Its route index is generated from the code.
- `backend/docs/bhet.postman_collection.json`: import into Postman. Set `baseUrl`, run *Auth → Login*, and the following requests reuse the saved tokens and ids.

`tests/apiDocs.test.js` fails if a route is missing from either file, or if the docs mention a route that doesn't exist.

### Moderator (admin) access

No API grants the moderator role. There are two ways to get a moderator, both run in `backend/`:

- **A moderator-only account** (recommended): `npm run create-admin -- admin@bhet.local`. It creates the account with its email already confirmed and no dating profile, so it never appears in Discover. It prints a strong generated password once; add `--password <yours>` to choose one instead. Running it again for the same email sets a new password and ends that account's sessions. This account opens **only the admin panel**: in a browser at `/admin/`, and in the app it goes straight to the admin panel (with Log out at the top) instead of profile setup.
- **Promote an existing user:** `npm run make-admin -- you@example.com` (`--revoke` removes the role). That person keeps the normal app and also gets **Settings → Moderation → Admin panel**.

The development database has a moderator-only account `admin@bhet.local`, made on 2026-12-02. Its password was handed over separately and isn't written here; run `create-admin` again to set a new one.

**Web admin panel:** open **`http://<server>:4000/admin/`** in any browser (for example `http://localhost:4000/admin/` on the laptop) and sign in with that account's email and password. Other accounts are refused. It has six tabs, plus a seventh outside production:

- **Dashboard:** open reports, reports under review, verifications waiting, active and suspended users, and all the money that has come in through eSewa.
- **Reports:** newest first, filtered by status. Start review, mark *Action taken* or *Dismiss*, and suspend or reinstate the reported person.
- **Verifications:** the demo identity checks waiting for review, oldest first. Approve or reject.
- **Users:** search by email, name or user id, filter by status, and suspend or reinstate.
- **Activities:** create, edit, hide and delete the activities people book, with their weekly times (Nepal time). **Sessions and people** lists each session's places taken and who booked (contact phone, payment, refunds). A moderator can **cancel a whole session** (every place is cancelled, paid places are refunded in full to the wallet at once, everyone gets a notification with the reason, and nobody can book it until it is reopened) or **cancel one booking** with a refund.
- **Money:** for a date range (Nepal time): money in through eSewa, what was spent on activities, refunds, and what user wallets hold now; a table of each activity's takings; and **who paid for what**: every payment with the person, the activity and session, eSewa or wallet, the amount and whether it was refunded. Payments made with the test-mode *Simulate payment* button are marked *Test payment*.
- **Developer tools** (only when `NODE_ENV` is not `production`; the server answers 404 there and the tab is hidden). A badge in the top bar shows the environment and eSewa mode. *Fill a session* creates demo attendees who book through the real booking code (confirmed places paid with simulated wallet money, and eSewa holds), so cancelling and refunds can be tried without a phone. *Add simulated wallet money* tops up any account, for example your own test login, to try wallet payments in the app. *Remove demo attendees* deletes them again. Simulated money is marked `SIMULATED` and never counts as real revenue.

The panel is a **React** app (React 19, built with Vite) in `admin-web/`. The **Node.js** API server (Express) serves its build at `/admin` from `backend/public/admin`. That build is kept in the repository, so the panel works as soon as the server runs. After changing the panel:

```bash
cd admin-web
npm install
npm run build   # writes backend/public/admin; the running server serves it at once
npm run dev     # optional: hot reload on http://localhost:5173/admin/ (forwards /api to localhost:4000)
```

It signs in through `POST /auth/login` and uses only the `/api/v1/admin/*` routes; every action is audited. Moderators can also open it inside the app: **Profile → Settings → Moderation → Admin panel** (shown only to moderator accounts). The routes and curl examples are in `docs/API.md` → *Admin*.

### Payments: eSewa (test mode by default)

Paid activities and wallet top-ups use **eSewa ePay v2**. Out of the box (`ESEWA_ENV=test`) they run in eSewa's **sandbox**: no real money, and nothing to configure. Checked against eSewa's sandbox on 2026-12-01 and against eSewa's developer docs on 2026-12-03.

1. In the app: **Activities** → a paid activity (e.g. *Sunset trails*) → **Book a place** → … → **Pay** → **eSewa**, or **Profile** → **Wallet** → **Top up**.
2. On the eSewa page log in with the sandbox account **9711111111** (also 9711111112 and 9711111113), password **Nepal@123**, then token **123456** (MPIN **1122** in the eSewa app). These are the IDs on eSewa's [Test credentials](https://developer.esewa.com.np/pages/Test-credentials) page; the older 98068000xx IDs are no longer listed there.

   eSewa's sign-in page has a Google reCAPTCHA ("I'm not a robot") check, and **LOGIN** stays disabled until it is ticked. Android WebViews block third-party cookies by default, which stops reCAPTCHA from completing, so the app allows them for the payment page only (`allowThirdPartyCookies` in `esewa_launcher.dart`, 2026-12-02).
   If eSewa shows **"Service is currently unavailable"**, that is eSewa's own sandbox timing out (their docs list it as "Server connection timeout"). Nothing is charged; try again later.

   **When eSewa's sandbox login does not work** (for example on 2026-12-04 it answered "Invalid eSewa ID or password" for the documented test ID, then "Service is currently unavailable", with a reCAPTCHA quota warning), tap **Simulate payment (test mode)** above the eSewa page. The server then completes the payment without eSewa, through the same code as a real one (`POST /me/payments/:id/simulate`, `providerRef: "SIMULATED"`). It exists only in test mode: with `ESEWA_ENV=live` the server refuses it (`403 PAYMENT_SIMULATION_DISABLED`). Use it for demos, and say in the demo that it stands in for eSewa.
3. eSewa sends you back to the app, the server checks the payment with eSewa's status API, and the booking is confirmed (or the wallet credited).

The phone must reach `PUBLIC_BASE_URL` (eSewa returns the payer there). The server signs the form; the secret key never reaches the app. For real payments set `ESEWA_ENV=live`, `ESEWA_PRODUCT_CODE` and `ESEWA_SECRET_KEY` from your eSewa merchant account. Details: `backend/docs/API.md` → *Payments and wallet (eSewa)*.

### Push notifications (optional)

Off by default; the app works fully without them (Socket.IO plus local notifications). To turn them on:

1. Create a Firebase project and download a service-account key.
2. Save it as `backend/firebase-service-account.json` (git-ignored).
3. In `backend/.env`, set `FCM_ENABLED=true` and `FIREBASE_SERVICE_ACCOUNT_PATH=firebase-service-account.json`.
4. App (Android): in the same Firebase project add an Android app with package name `com.bhet.bhet`, download `google-services.json` and save it as `mobile/android/app/google-services.json` (git-ignored). The Gradle build applies the Google Services plugin only when that file exists. Rebuild the app.
5. App (iOS, optional): add `GoogleService-Info.plist` to `ios/Runner` in Xcode and enable the Push Notifications capability with an APNs key. This was not tested (no Mac was available).

Without step 4 the app logs "Push notifications are off (Firebase not configured)" once, and Settings → Notifications says push is not set up in this build. Everything else still works.

## 11. Design decisions (Phases 1-10)

### Phase 1: auth

- **Schema change:** migration `003_refresh_token_rotation.sql` adds `refresh_tokens.rotated_at`. It separates a token that was *exchanged* (replaying it means it was copied, so every session of that user is closed) from one closed by logout or a password change (replaying it is just an invalid session). Without it, logging out on one phone could sign the user out everywhere.
- **Refresh tokens** are opaque random strings, not JWTs. Only an HMAC-SHA256 (keyed with `JWT_REFRESH_SECRET`) is stored. One-time codes are stored the same way, because a plain SHA-256 of a 6-digit code can be reversed by trying every value.
- **Login needs a verified email** (`403 EMAIL_NOT_VERIFIED`). The app sends unverified users to the code screen. A password reset also verifies the email.
- **No account enumeration where it's cheap to avoid it:** login gives the same answer and timing for an unknown email and a wrong password; `forgot-password` and `resend-otp` always answer the same. Register does say `EMAIL_TAKEN`, which sign-up UX needs.
- **Wrong current password** in `change-password` is `400`, not `401`, so the app's "401 means refresh" logic doesn't log the user out.
- **Ages** are computed in UTC from the date of birth; a 29 February birthday counts as reached on 1 March.
- **Known limitation:** an access token stays valid for up to 15 minutes after logout or a password change (other sessions' *refresh* tokens are revoked immediately). Suspension is enforced immediately, because every request re-reads the user's status.

### Simulated email (development only)

There is no email provider. With `NODE_ENV=development` each verification or reset code is printed to the server console as `[DEV ONLY, simulated email] ...` and returned as `devOtp` in the API response. Tests never see `devOtp`; in production the code is not delivered and an error is logged. See `backend/src/utils/otp.js`.

- **Clients (Phase 6):** each refresh token works once, so the app must run at most one `/auth/refresh` at a time and let other waiting requests reuse its result. Two parallel refreshes with the same token would look like token theft and close every session.

### Phase 2: profile, preferences, photos, meta

- **Profile completeness** (only complete profiles appear in discovery): display name, gender, intention, area and 3-10 interests. Bio and photos are optional, so the Phase 3 demo users don't need image files. `GET /me` returns `missing` in setup-step order, which drives the app's progress bar.
- **Partial updates:** `PUT /me/profile` and `PUT /me/preferences` change only the fields sent, which suits the stepped setup. Both bodies are strict: an unknown key such as `dateOfBirth` is a `422`, not silently ignored. The date of birth can't be changed after registration, so nobody can bypass the 18+ gate.
- **Gender is a fixed list** (`GET /meta/genders`, an addition to the contract). Free text could not be matched by the "show me" filter.
- **Photos:** the type is checked by magic bytes, then the image is fully re-encoded by sharp to a JPEG of at most 1080 px with **all metadata removed** (EXIF, GPS, XMP, ICC). Inputs over 40 megapixels are rejected (decompression bombs). Each user's photo writes take a lock on their `users` row, so parallel uploads can't exceed 4 (tested).
- **Photo URLs** are stored relative (`/uploads/<key>`), and the API adds `PUBLIC_BASE_URL` when it responds. A new laptop IP on another Wi-Fi network therefore doesn't break existing photos.
- **Local photos are public by URL:** the 128-bit random names make them unguessable, but anyone holding a URL can load it, including someone who was blocked later. Signed URLs would fix this; they are out of MVP scope.
- **Firebase storage** (`STORAGE_DRIVER=firebase`) uses Firebase download-token URLs, so the bucket can stay private. It has unit tests against a fake bucket only, because it needs real credentials. `firebase-admin` is pinned to **13.10.0**: 14.x requires Node 22, and the pinned stack is Node 20. firebase-admin 13's Google libraries depend on a `uuid` version with a moderate advisory (GHSA-w5hq-g745-h8pq, which only applies when a `buf` argument is passed). `package.json` `overrides` pins the patched `uuid@11.1.1`, which still supports CommonJS, and `npm audit` reports 0 vulnerabilities.
- **Device tokens** (`/me/device-token`) are registered now; sending pushes arrives in Phase 5. A token re-registered by another account moves to that account (shared phone).
- **Moved to Phase 5** (where the master prompt lists them): `GET /me/export`, `DELETE /me` and `/me/trusted-contacts`.

### Phase 3: discovery, interactions, connections

- **Discovery filters are mutual:** a card appears only if you fit *their* intention, age, gender and distance preferences as well as they fit yours. The master prompt asks for this explicitly for age ("either side's age range"); I applied the same rule to the other filters, so nobody is shown to people they asked not to see.
- **Hide is respected both ways:** someone who hid you never appears to you either. Someone who merely *passed* on you can still appear; that leaks nothing, but a like from you won't match.
- **Interactions are final** (LIKE↔PASS is a `409`), except that **HIDE always works**. It also unmatches an active connection, because Hide sits in the chat safety menu too.
- **Connection intention:** when the two intentions differ (possible with an `ANY` filter), the connection is stored as `FRIENDS`, the lower-commitment choice.
- **Race-safe matching:** the transaction locks both users' rows in id order and runs under **READ COMMITTED**. A test with 6 simultaneous mutual-like pairs first caught `ER_LOCK_DEADLOCK` between *unrelated* pairs: under REPEATABLE READ, the checks for not-yet-existing rows took gap locks. With the fix, 25 simultaneous pairs gave 0 errors, one match each and one connection row each. Removing the lock makes the test fail every time.
- **Daily like limit** is counted in the database (rolling 24 h), not in memory, so restarts don't reset it.
- **Area visibility:** with `showArea` off, others see only the city. The distance band is still shown, because it is computed from area centroids and is coarse.
- **Unmatching** writes an `UNMATCH` row to `audit_log`. The block, report and account-deletion audit entries arrive in Phase 5.
- **Not yet:** real-time `connection:new` / `connection:removed` events (Phase 4, Socket.IO) and the block/report endpoints (Phase 5). Block *exclusion* already works everywhere and is tested with rows inserted directly.
- **Tests:** discovery, interaction and connection tests clear the users table before each test. This is safe because `npm test` runs files one at a time (`--runInBand`). The test setup skips the demo seed; `tests/demoUsers.test.js` seeds, checks and removes the demo users itself.

### Phase 4: chat (REST + Socket.IO)

- **One set of rules for REST and sockets:** both call the same chat service and the same Zod schemas, so validation, text cleaning, permissions and idempotency can't drift apart.
- **Delivery by user room:** every socket joins a private `user:<id>` room at connect. New messages, read receipts and `connection:new`/`removed` go to *both users' rooms*, so every device gets each event once, and the chat list updates even when that chat isn't open. `chat:join` (checked against the database) only matters for typing indicators, which reach only people viewing that chat.
- **Every send is re-checked** against the database (participant, connection active, both accounts active, no block), not only at join. An unmatch therefore takes effect immediately, even for a socket that joined earlier. An unmatch also removes all sockets from that chat room.
- **Events are emitted after commit:** services announce matches and unmatches only once their transaction has committed, so clients never hear about a change that was rolled back.
- **Idempotent sends:** the app's `clientId` plus the `UNIQUE (sender_id, client_id)` key mean a retried optimistic send is stored and broadcast once (200 with the original message).
- **Text cleaning:** besides control characters, bidirectional-override and zero-width characters are stripped, since they are used to disguise text (e.g. a file name that reads backwards). The profile bio now uses the same cleaner. Lengths are counted in Unicode characters, matching MySQL's `VARCHAR`.
- **Rate limits:** 20 messages per 10 s per socket, and separately per user over REST. Socket payloads over 16 KB close the connection.
- **Token lifetime:** the socket handshake checks the access token once. A socket stays connected after the token expires (suspension is still checked on every send). When the connection drops, the app must reconnect with a fresh token; `TOKEN_EXPIRED` tells it to refresh first.
- **Graceful shutdown** now disconnects all sockets, closes HTTP and then the DB pool. Verified to exit with code 0.
- **Tests run one file at a time even with a plain `npx jest`:** `maxWorkers: 1` is in the Jest config. Several test files reset the shared test database, and running two of them in parallel made both fail (seen while testing this phase).

### Phase 5: meetups, safety, moderation, notifications, account

- **Meetup state machine** in one pure module (`meetups/stateMachine.js`): who may do what, from which state, and when (no accepting a past plan, no completing a future one). Every plan carries `allowedActions` for the person viewing it, so the app's buttons come from the server's rules. **One open proposal per chat**, so the conversation stays clear. "Propose a change" replaces it and links back via `parent_plan_id`.
- **Public venues only:** a plan references a seeded venue, never a typed address, and must be 15 minutes to 90 days ahead. The optional note is short and cleaned like chat text. (A note *could* still contain an address; it is free text, and the planner screen tells people not to.)
- **Share text** is plain text with only the partner's display name, the public venue and the time in `APP_TIMEZONE` (new setting, default `Asia/Kathmandu`). No links, no coordinates, no account details.
- **Safety check-in:** a sweep every minute (in the API process) sends `meetup:checkin` 60 minutes after an accepted meetup starts. Each plan is claimed with a conditional update, so it is sent exactly once.
- **A block never reveals itself:** the blocked person sees the chat end exactly like an unmatch. Blocking takes the same pair lock as liking (READ COMMITTED), so a like can't race a block into a new connection. Ending a connection by unmatch, block or deletion cancels its open plans.
- **Reports:** reason codes from the catalog, details cleaned and capped, 5 per hour per user (counted in the DB), optional `alsoBlock` in the same transaction.
- **Moderation is minimal and audited:** report queue + status, suspend / reinstate. Suspension revokes sessions, drops sockets at once and hides the user's chats from partners (`reason: UNAVAILABLE`), but keeps the connections, so a reinstated user gets them back. Admins can't suspend admins or themselves. The role can only be granted from the server (`npm run make-admin`).
- **Account deletion is a hard delete** of the users row; foreign keys cascade everything personal. Reports and audit rows survive with `NULL` user references (anonymised history), as the master prompt requires. Photo files are removed after commit, partners' apps drop the chat, and the password is required (5 wrong tries per 15 min). Re-registering with the same email works.
- **Export** includes everything the user created or received, but not reports *about* them (that would expose reporters), nor tokens, codes or the FCM token.
- **Push (FCM) is optional and private:** nothing is loaded unless `FCM_ENABLED=true`. Pushes never contain message text, places or times (lock screens), dead tokens are removed, and a failed push never fails the request or crashes the server (background errors are caught; an unhandled rejection would trigger shutdown). Tested with a fake transport; real delivery needs a Firebase project, which this repo can't test.
- **Docs can't drift from the code:** the route index is generated by walking the real Express router, including which routes sit behind `requireAuth` / `requireAdmin`. A test checks the docs and Postman both ways, and on its first run it caught a wrong route name in the Socket.IO section.
- **Tests:** `resetUsers()` also clears reports and audit rows. Those deliberately survive user deletion, so without this, rows from one test file leaked into another (seen in this phase).

### Phase 6: Flutter foundation and auth

- **Packages** (resolved by `flutter pub add`; their APIs were checked in the installed sources): `flutter_riverpod` 3.5, `go_router` 18.1, `dio` 5.11, `flutter_secure_storage` 11.2, `intl` 0.20.
- **Riverpod 3 retries failed providers automatically by default.** The app turns this off (`ProviderScope(retry: ...)`): every error screen has its own "Try again", and silent retries would hide connection problems.
- **Token refresh is single-flight:** if several requests get a 401 at once, they share one `/auth/refresh` and then retry once. The backend rotates refresh tokens and treats a reused one as theft, so two parallel refreshes would sign the user out everywhere. This is verified against the real backend: five parallel requests with an expired token led to exactly one refresh, and the session survived.
- **Offline is not logged out:** if the refresh call can't reach the server, the user stays signed in and sees "no connection". Only a refresh token the server *rejects* ends the session (back to login with "Your session has ended").
- **Saved session:** tokens and the account are kept in the encrypted platform store (Android Keystore / iOS Keychain) and trusted at start-up, so the app opens without a network; the server corrects it on the first request.
- **Email verification:** after verifying, the user logs in (the app never keeps the password in memory to log in automatically). Logging in with an unverified email sends a fresh code and opens the code screen.
- **Development codes:** when the backend runs with `NODE_ENV=development` it returns the emailed code; the app shows it in a banner clearly labelled "Development build". Other builds never receive it.
- **18+ gate:** the date of birth is asked before registration, and an under-18 date leads to a stop screen with no way forward. The app checks first and the server checks again (`UNDERAGE`). The gate is based on a declared date, not real age verification (see Scope honesty).
- **Accessibility:**
  - 48 dp minimum tap targets, set in the theme.
  - Every screen scrolls instead of overflowing; tested at 200% text size on a 320 dp-wide phone.
  - Status shown with text + icon + colour, plus semantic labels and live regions.
  - The platform guidelines (tap target size, labelled targets, text contrast) are checked by tests.
- **Strings** live in one class (`lib/core/l10n/app_strings.dart`), so Nepali can be added without touching screens. No code generation is used.
- **Landing screen:** Phase 6 had a temporary account screen; Phase 7 replaced it with profile setup and the main tabs (change password and log out moved to the Profile tab).
- **Verification done here:** `flutter analyze` (no issues), `flutter test` (49 passed; 3 live tests skipped by default), the live tests against a running backend (3 passed), and `flutter build apk --debug` (builds). The app was **not** run on a physical phone in this session: none was connected, and `flutter doctor` still reports missing Android cmdline-tools and SDK licences. Steps 1-7 of [Running on a real Android phone](#running-on-a-real-android-phone) do that.

### Phase 7: profile, preferences, discovery, connections

- **Packages:** `cached_network_image` 4.0 (photos) and `image_picker` 1.2. iOS needs the photo-library and camera texts in `Info.plist` (added); Android's system photo picker and camera intent need no extra permissions.
- **Where a signed-in user goes:** an incomplete profile always leads to setup; a complete one to Discover, with bottom tabs for Discover, Connections and Profile. The rule is one pure function (`resolveRedirect`) with its own unit tests.
- **Stepped setup** (about you → Friends or Dating → 3-10 interests → photos and area), with a progress bar. Each step saves to the server, and the server's answer (including `missing`) decides the next step, so setup resumes at the first missing field after a restart. A complete profile then gets a preferences step and goes to Discover. The same steps edit the profile later. Setup has its own **Log out**, so nobody is stuck halfway.
- **Photos are optional** (up to 4): gallery or camera, scaled down on the phone (2048 px, quality 85), refused above 5 MB before uploading; the server re-encodes and strips location metadata. "Make main photo" reorders; delete asks first. Photo URLs pointing at `localhost` are redirected to the API host the app uses, so a misconfigured `PUBLIC_BASE_URL` does not break photos on a phone.
- **Discovery cards** show the photo, name and age, the Friends/Dating badge, area and distance band (never coordinates), **"Why you're seeing this"** from the server, shared interests and bio. Like, Pass and Hide are labelled buttons (screen readers hear "Like Sita", "Hide Sita. You will never see them again"). A card leaves at once and comes back if the server refuses (for example the daily like limit), with the server's message. The next page loads while 2 cards are left.
- **It's mutual:** a like that completes a match opens the mutual screen with shared interests and conversation starters, then the connection or back to Discover.
- **Connections list:** badge, last message (or "say hello"), time and unread count; pull to refresh; an empty state that explains how connections happen.
- **Bugs found and fixed while testing this phase:**
  - *A match on the last card was lost.* The card leaves the screen before the server answers, so its buttons were gone when the match arrived and the mutual screen never opened. The buttons now keep what they need before sending, and the request keeps its state alive until the answer arrives (otherwise a refusal showed a generic error instead of the server's message). Tests cover both and fail if either part is undone.
  - *A shared phone could show the previous account's data.* The profile and the card stack are kept between screens; after logging out and in as someone else they still held the first person's profile and cards. Both now reload when the signed-in user changes (`sessionUserIdProvider`), not on other session changes. A unit test fails without the fix.
  - *Large text broke two layouts.* At 200% on a 320 dp phone the connections row squeezed the name to 31 dp (it overflowed by 185 px), and the photo grid's "Add photo" cell overflowed. The row was rebuilt, and the badge and photo-cell content now shrink to fit.
- **Verification done here:** `flutter analyze` (no issues), `flutter test` (95 passed; the 8 live tests are skipped by default; the mobile README lists what is covered), the live tests against a real backend with the 40 demo users (8 passed: the 3 auth ones plus 5 new: setup steps, photo upload/reorder/delete, preferences, two new users finding each other with a reason and shared interests, a like back creating a match, the connection in both lists), and `flutter build apk --debug` (builds). Still not run on a physical phone, for the same reason as Phase 6.

### Phase 8: chat, meetups and safety

- **Packages:** `socket_io_client` 3.1 (Socket.IO v4) and `share_plus` 13 (the phone's share sheet). Their APIs were checked in the installed sources.
- **One live connection per account.** It opens at sign-in and closes at sign-out (or when another account signs in), behind a small `RealtimeClient` interface so tests use a fake. Network drops reconnect on their own with backoff (1 s doubling to 30 s, with jitter). Every attempt sends the token stored at that moment.
- **Expired token on the socket.** The server refuses the handshake (`TOKEN_EXPIRED`), and Socket.IO does not retry a refused handshake. The app renews the token through the **same** single-flight refresh as the REST calls, then connects again. Two parallel refreshes would end the session (Phase 6 notes). This is checked against a real server with 6-second tokens, and the test fails if the renewal is removed.
- **Chat sending is optimistic.** A message shows at once as "Sending" and goes over the socket with a client id; when the socket is down or times out, it goes over REST with the **same** id. The server stores a client id once, so a retry or a fallback after a lost acknowledgement never creates a duplicate (checked live). A refused message stays as "Not sent: <reason>" with Retry and Delete.
- **Chat also has:**
  - **History:** loaded in pages, with "Load earlier messages".
  - **Typing:** "Sita is typing". It switches itself off after 6 seconds in case the "stopped" event is lost.
  - **"Seen":** receipts are sent while the chat is open.
  - **Catch-up:** after a reconnect the app re-joins the room and reloads the newest page, so messages sent while offline appear.
  - **A chat that ends while open** says why (unmatched, blocked by you, or the other person is unavailable) and closes the composer.
  - **Live lists:** the connections list and the unread badge on the Chats tab update from socket events.
  - **Plain text:** message text is always shown as plain text.
- **Plans tab and meetups.**
  - **Planner:** it says "Exact location is never shared. Choose a public venue." and has no address field. You pick from the seeded venues, filtered by area (your own area first) and category. Time defaults to tomorrow at 4 pm, and must be between 15 minutes and 90 days ahead. It is sent in UTC, because the server needs a time zone.
  - **Meetup detail:** shows only the buttons the server allows (`allowedActions`): Accept, Decline, Propose a change, Withdraw or Cancel (asks first), and Mark as completed.
  - **Changes arrive live:** a `meetup:updated` event updates the plan without a refresh.
  - **The chat** shows its open plan as a compact bar.
- **Share my plan** (accepted plans only) fetches the server's plain-text summary and opens the share sheet. The app lists the user's trusted contacts as suggestions; BHET never sends anything itself. Managing trusted contacts arrives with Settings in Phase 9.
- **Safety in at most 2 taps.** A shield is on every discovery card, on the full profile, on the connection profile and in the chat app bar. It opens a sheet with:
  - **Hide:** on cards only.
  - **Unmatch:** only where there is a connection; asks first.
  - **Block:** asks first, and says the person is not told.
  - **Report:** a reason from the server's list, optional details, and "Also block" switched on by default.
  - **Safety tips:** opens the Safety Center.

  After unmatching, blocking, or reporting with a block, the chat closes, the card leaves the stack, and the lists refresh. The Safety Center has the tips, the emergency number and a link to **Blocked users**, which lists blocks and offers Unblock (asks first). The Profile tab links to both.
- **Bugs found and fixed while testing this phase:**
  - *Opening Blocked users from the Safety Center crashed navigation.* A full-screen page pushed a page from inside the tabs, so the tab shell was on the stack twice. "Propose a change" from a meetup opened over a chat had the same problem. Full-screen flows (meetup, planner, report, Safety Center, blocked users) now live outside the tabs, and a test follows the real path chat → plan → change → back.
  - *After proposing a change, Back showed the replaced (declined) plan.* The new plan now replaces it, so Back returns to the chat.
  - *The planner ignored your area* when the profile had not been loaded yet. It now uses it as soon as it arrives.
  - *At 200% text the chat had no room for messages* (the plan card overflowed by 158 px on a 320 dp phone). The plan is now a compact bar, and banners plus the bar never take more than a third of the screen.
- **Not yet:** the "Are you safe?" check-in after a meetup (`meetup:checkin` from the server) belongs with notifications in Phase 9. *(Done in Phase 9.)*
- **Verification done here:**
  - `flutter analyze`: no issues.
  - `flutter test`: 144 passed; the 14 live tests are skipped by default.
  - Live tests against a real backend: 13 passed. The 5 new ones use real sockets: a new match announced live, a message sent over the socket and received live with typing and "Seen", a REST retry stored once, propose → accept → share text, and report then block ending both chats live with the right reasons.
  - The expired-token reconnect against a server with 6-second tokens: passed.
  - `flutter build apk --debug`: builds.
  - Still not run on a physical phone, for the same reason as Phase 6.

### Phase 9: settings, notifications and polish

- **Packages (latest that resolve on Flutter 3.47):** `connectivity_plus` 7.3, `flutter_local_notifications` 23.0, `firebase_core` 5.2 and `firebase_messaging` 17.1. Their APIs were read in the installed sources.
- **Android build changes this needed:**
  - `compileSdk 37` (required by flutter_local_notifications 23; Flutter's default is 36);
  - Android Gradle Plugin 9.1.1;
  - core library desugaring (`desugar_jdk_libs` 2.1.4);
  - the Google Services plugin 4.3.15, applied only when `google-services.json` is present.

  The first build after this downloads a lot and took about 40 minutes here; later builds take about 3 minutes.
- **Settings** (Profile tab → gear icon or the Settings button) has these sections:
  - **Account:** edit profile, discovery preferences, change password.
  - **Privacy:** "Show my neighbourhood". When it is off, others see only your city. It also explains that BHET never uses GPS.
  - **Safety:** trusted contacts, blocked users, Safety Center.
  - **Notifications.**
  - **Appearance:** same as phone, light or dark. The choice is saved on the phone and applied at once.
  - **Your data:** export, delete account.
  - **About BHET and privacy.**
  - **Log out.**

  The Profile tab now keeps only Edit profile, Preferences, Settings, Safety Center and Log out.
- **Trusted contacts** have their own screen. You can add up to 3 with a name plus a phone number and/or email; the form checks the same rules as the server, and the server's field errors appear next to the field. Removing a contact asks first. The trusted-contacts code moved into the `safety` feature, because the master layout has no `trusted_contacts` feature.
- **Export my data:** downloads `GET /me/export` and opens the share sheet with `bhet-export-YYYY-MM-DD.json`, so you can save it to Files or Drive or send it. The screen lists what is and isn't included, shows counts after the download, and warns that the file contains private messages.
- **Delete account:**
  - The screen lists what is deleted and what is kept anonymised, and offers "Export my data first".
  - It needs your password and an "I understand" tick, then asks once more.
  - A wrong password is shown on the password field.
  - Afterwards the session ends on the phone and the login screen says the account was deleted. The server has already removed the push token and ended the other person's chats live (checked against the live backend).
- **Notifications:**
  - **While the app is open,** live events update the screens, so nothing pops up. The exception is the **safety check-in**: on `meetup:checkin` the app opens "Are you safe?" on any screen.
  - **In the background without Firebase,** live events that still arrive (Android keeps the socket for a while) become local notifications.
  - **With Firebase,** the system shows pushes while the app is closed. A push that arrives while the app is open becomes a local notification, except for the chat that is already on screen. Socket events in the background are then left to the push, so nothing is shown twice.
  - **Tapping a notification** opens the right screen: chat, meetup or check-in. That also works when the tap starts the app, after the saved session has been read.
  - **Switches:** messages, new connections, meetup plans, safety check-ins and push. They are saved per phone, and each topic has its own Android channel.
  - **Lock-screen privacy:** notification text never contains message text, places or times, the same rule as the server's pushes.
- **Notification permission is never asked without an explanation.** Android 13+ requires a runtime permission. The Plans tab shows a "Turn on notifications?" card that says why (safety check-ins, plan answers) and has "Allow" and "Not now". Settings → Notifications shows whether the phone allows notifications, with "Allow notifications" and "Open phone settings" (Android stops prompting after two refusals). Nothing is requested at start-up.
- **Push token lifecycle:**
  - The token is registered with `POST /me/device-token` while you are signed in with push on, and again when Firebase rotates it.
  - It is removed with `DELETE /me/device-token` when you switch push off, and at **log-out, before the session ends**, so the next person on the phone gets no pushes for your account. The unit tests check this order.
  - A failed registration is retried at the next start.
- **Safety check-in ("Are you safe?")** is the Phase 8 leftover:
  - **Where it comes from:** the server's `meetup:checkin`, a `SAFETY_CHECKIN` push, a card on the Plans tab for every accepted plan that has started, and a banner on the meetup page.
  - **"I'm safe"** marks the meetup completed.
  - **"I need help"** opens the Safety Center in help mode: the emergency number first, then **Share my plan** for that meetup (the server's text, through the share sheet) and the trusted contacts.
  - **"Not now"** closes it.
  - If check-ins are switched off, the prompt never opens by itself, but the Plans card stays.
- **Offline:** while the phone has no network, a banner (icon + text) sits above every screen and screen readers announce it. Screens keep what they show, and failed requests still say "Can't reach BHET" with Try again.
- **Dark mode:** the theme already had light and dark variants. Now it can be chosen in Settings, and contrast is checked in both themes.
- **App icon and launch screen** (replaced in the redesign: white mark on pink, see [STEP 8](#step-8-polish)):
  - **The mark:** two interlocking rings, teal for Friends and pink for Dating, on the indigo brand colour.
  - **Android 8+** uses a vector adaptive icon, with a monochrome layer for themed icons on Android 13+. Android 7 and iOS use PNGs drawn by `mobile/tool/generate_icons.dart`, which has no image tools or extra packages.
  - **Launch screen:** the native one (Android 7-11 layer-list, the Android 12+ splash API, the iOS storyboard) shows the mark on indigo, and the in-app splash continues it.
  - **Notification icon:** a white silhouette, kept in release builds by `res/raw/keep.xml`.
- **Accessibility pass:**
  - Every new screen is tested at 200% text on a 320 × 640 dp phone with no overflow.
  - Every new screen meets the tap-target (48 dp), labelled-tap-target and text-contrast guidelines in **both** light and dark themes.
  - The check-in, banners and switches have spoken labels.
- **Bugs found and fixed while testing this phase:**
  - *Screen readers never heard the offline banner.* Every page route's modal barrier uses `BlockSemantics`, which hid the banner painted before it. The app is now its own semantics container, so the banner is announced.
  - *Going offline would have rebuilt every screen and lost typed text.* The banner wrapper changed the widget tree's shape. The shape is now the same online and offline, and a test checks that a half-typed message survives.
  - *Check-ins were missed on full-screen pages* (settings pages, meetup detail), because the listener lived in the tab shell. The listener and push registration now live at app level.
- **Deliberate exception:** `firebase_messaging` 17 deprecates `getToken`/`onTokenRefresh` in favour of `register()`/`onRegistered`, which return a Firebase *Installation ID*. The backend's pinned `firebase-admin` 13.10 sends to FCM *registration tokens* and has no installation-ID API, so the app keeps the token APIs. The three uses have a targeted `// ignore: deprecated_member_use` with the reason.
- **Verification done here:**
  - `flutter analyze`: no issues.
  - `flutter test`: 211 passed (67 new); the live tests are skipped by default.
  - Live tests against a real backend (MySQL 8 + `node src/server.js`): 18 passed, 5 of them new. They cover trusted contacts (normalised, limit of 3, someone else's contact → 404), device token register and remove, the export (complete, no password), and deletion (wrong password refused; then the session ends, the partner's chat is removed live, login fails, and the email can register again). The 6-second-token test was skipped, because it needs a specially configured server and is unchanged.
  - `flutter build apk --debug`: builds, and the APK contains the new icon, splash and notification resources.
  - Still not run on a physical phone, for the same reason as Phase 6. Push was not tested end to end, because no Firebase project is configured.

### Phase 10: hardening and handover

- **Quality gates:** every gate in [section 6](#6-quality-gates) was run. All passed before any change was made in this phase, so there were no analyzer, lint or test failures to fix.
- **Added: the integration smoke test** the master prompt's quality gates ask for (`npm run smoke`, [details](backend/tests/smoke.md)). It drives a running server over real HTTP and a real socket: register 2 users → complete profiles → mutual like → message over Socket.IO → propose + accept a meetup → block → hidden from discovery both ways. It deletes its accounts afterwards, so it can be repeated.
- **Added: unit tests for every repository** (`mobile/test/unit/repositories_test.dart`, 30 tests). They check what each call sends (method, path, query, body, whether it is signed in), how the documented response shapes are read, and that server errors arrive as `ApiException` with the server's code and field errors. The fake HTTP transport can now answer plain text, so `GET /meetups/:id/share-text` is tested in its real `text/plain` form.
- **Added: widget tests for the 5 key screens** (`mobile/test/widget/demo_tasks_test.dart`, 6 tests). They follow the [demo script](#5-demo-script-the-5-evaluation-tasks) tap by tap: Profile → Edit profile (intention), Discover card + full profile (why-shown), chat → planner (public meetup), Plans → meetup detail (share with a trusted contact), card and chat shield → report / block. The existing widget tests cover the same screens in more depth.
- **Security review:** every SQL statement was read again. All use placeholders; dynamic fragments come only from fixed whitelists. One hardening change: the partial profile update now accepts only *own* keys of its column map (`Object.hasOwn`). Before, `key in map` also matched inherited names such as `constructor`. That input was already rejected by the strict Zod schema, so this was not exploitable; it is defence in depth. Authorization (IDOR) tests exist for every resource type (see [Security notes](#7-security-notes)).
- **Release signing:** `android/app/build.gradle.kts` signs release builds with your keystore when `android/key.properties` exists, and falls back to the debug key otherwise (as before). Both paths were checked: a throwaway keystore was picked up by `gradlew signingReport`, then removed. The release APK was built with the fallback.
- **README:** architecture and ER diagrams (Mermaid, both checked with the Mermaid parser), demo script, quality gates, security notes and known limitations.
- **Verification done here (2026-11-29):**
  - Backend: `npm run lint` clean; `npm test` 369/369 passed (22 suites); `npm audit` 0 vulnerabilities.
  - Clean database: `migrate` + `seed` on a new, empty database (3 migrations, catalogs + 40 demo users); the server booted and `/health` returned `{"status":"ok","db":"up"}`.
  - Smoke test: `SMOKE TEST PASSED (9 steps)`, twice in a row. Afterwards only the 40 demo users were left.
  - Mobile: `flutter analyze` no issues; `flutter test` **247 passed** (36 new; the 19 live tests are skipped by default); live tests against the real backend 18 passed, plus the 6-second-token test, skipped as before because it needs a specially configured server.
  - `flutter build apk --release --dart-define=API_BASE_URL=http://192.168.1.10:4000/api/v1`: built `app-release.apk` (58.5 MB) in about 10 minutes. Checked inside the APK: the API address is compiled in; the permissions include INTERNET, POST_NOTIFICATIONS and network state, and no location permission; it is signed with the Android debug certificate (no `key.properties`).
  - **Not done:** a run on a physical phone (none connected; Android cmdline-tools and licences still missing) and push end to end (no Firebase project). See [Known limitations](#8-known-limitations).

### UI redesign (Figma, STEPs 1-8)

After Phase 10 the app was restyled to match two Figma overview boards (35 frames, pink + teal), one step at a time. Every earlier feature was kept. The new features the designs needed were added: activities and booking with eSewa, the wallet, simulated identity verification and the notifications list (see [eSewa](#payments-esewa-test-mode-by-default) and `backend/docs/API.md`).

- **Theme:** `lib/core/theme` (`BhetColors`, Material 3 light + dark, Plus Jakarta Sans bundled in `assets/fonts`). The shared components are in `lib/core/widgets`; a debug-only gallery shows each one in every state (`flutter run --flavor dev --route=/dev/components`).
- **One deliberate colour change:** buttons and pink text use `#D0286C`, a little deeper than the Figma `#E83880`. The Figma pink on the mint background is below the 4.5:1 contrast that the accessibility tests require. `#E83880` is still used for large areas (splash, icon, gradients).

#### STEP 8: polish

- **Page transitions** (`lib/core/theme/transitions.dart`):
  - On Android a new screen slides in a little from the right while it fades in. iOS keeps its native swipe-back transition.
  - "It's mutual", "You're ready" and "Booking confirmed" fade and grow in. The Explore / Bookings / Plans switcher changes at once, like tabs.
  - With *Remove animations* turned on in the phone's accessibility settings, screens change at once and nothing flies.
  - **Found and fixed:** the app had no page transitions at all before this step. go_router 18 looks for the `MaterialApp` of the separate `material_ui` package, doesn't recognise Flutter's own, and falls back to pages with no animation. Every route now builds its own `MaterialPage` (`BhetTransitions.page`).
- **Hero photos** (`lib/core/widgets/photo_hero.dart`):
  - The Discover card photo flies into the full profile.
  - A Chats row avatar flies into the chat bar, and from there into their profile photo.
  - An activity's picture flies into the activity.
  - Tags are namespaced per tab, because the bottom bar keeps every tab alive and a tag may appear only once.
- **Haptics** (`lib/core/utils/haptics.dart`): a like (swipe right or the heart) is a medium tap, a pass or hide a light click, and a match a heavy one. The phone's own vibration setting still applies.
- **Dark mode:** a new test opens 24 signed-in screens and 4 signed-out screens in the dark theme. It checks text contrast (4.5:1), labelled buttons and 48 dp targets. All passed without changes; the earlier steps had used theme colours throughout.
- **200% text size:** new tests open 20 screens at 200% on a 360 x 640 and a 412 x 915 phone (the Definition of Done sizes). The existing tests already covered about 40 routes on a 320 x 640 phone. No overflow was found.
- **Screen readers:** the dark-mode test checks every button for a label. The chat bar now reads "Chat with Maya" (first name, as in the design), while its spoken label keeps the full name ("View profile: Maya Chen").
- **App icon and native splash** (`flutter_launcher_icons`, `flutter_native_splash`, settings in `pubspec.yaml`):
  - The mark is the two interlocking rings in white on the brand pink. `mobile/tool/generate_icons.dart` draws the source images into `assets/branding/`.
  - Android 8+ has an adaptive icon with a monochrome layer (themed icons on Android 13+). Android 12+ uses the splash API. Older Android and iOS use images. Dark mode keeps the same pink, so there is no flash before the first Flutter frame (which is also pink).
  - To change them: edit and run the tool, then run `dart run flutter_launcher_icons` and `dart run flutter_native_splash:create`.
  - Two fixes to the generators' output: `flutter_launcher_icons` 0.14.4 wrongly rewrote an unrelated Xcode setting (`ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS = AppIcon`), which was reverted. `flutter_native_splash` re-indented all of `Info.plist`; only its one new key (`UIStatusBarHidden = false`) was kept.
- **Screenshots:** `flutter test tool/screenshots/screens_test.dart` (from `mobile/`) runs the real app with the fake backend and real fonts. It writes a 390 x 844 dp image of every screen to `mobile/docs/screens/`, plus four dark-theme ones. It is not part of `flutter test`. Photos are placeholder gradients, and the Place step's map is a placeholder in tests.
- **Verification (2026-12-02):** `dart format` no changes; `flutter analyze` no issues; `flutter test` **355 passed** (13 new in `test/widget/polish_test.dart`; the 19 live tests are skipped by default); `flutter build apk --debug` builds. The backend was not changed in this step.

#### Screenshot checklist: Figma frame → route → status

Compared against the two Figma overview boards. They are low resolution, so this checks layout, hierarchy, colour and components, not exact pixels. ✅ = matches the frame. ✅\* = matches, with the difference noted.

| # | Figma frame | Route | Screenshot | Status |
| --- | --- | --- | --- | --- |
| 1 | Splash | `/splash` | [01](mobile/docs/screens/01-splash.png) | ✅ |
| 2 | Welcome ("Meet people. Real people.") | `/welcome` | [02](mobile/docs/screens/02-welcome.png) | ✅\* no photo is bundled; a drawn illustration stands in until `assets/images/welcome.jpg` is added |
| 3 | Create your account | `/register` | [03](mobile/docs/screens/03-create-account.png) | ✅\* adds date of birth (the 18+ check) and the guidelines checkbox |
| 4 | Tell us about you | `/setup` (step 1) | [04](mobile/docs/screens/04-tell-us-about-you.png) | ✅\* photos are step 4, not on this page |
| 5 | What are you into? | `/setup` (step 3) | [05](mobile/docs/screens/05-what-are-you-into.png) | ✅ |
| 6 | You're ready | `/ready` | [06](mobile/docs/screens/06-youre-ready.png) | ✅ |
| 7 | Discover (card) | `/discover` | [07](mobile/docs/screens/07-discover.png) | ✅\* adds Hide between Pass and Like, and the Friends / Dating / Both toggle |
| 8 | Match profile / profile detail | `/discover/profile` | [08](mobile/docs/screens/08-profile-detail.png) | ✅ |
| 9 | Match filters | `/profile/preferences` | [09](mobile/docs/screens/09-match-filters.png) | ✅ |
| 10 | Go together | `/mutual/:id` | [10](mobile/docs/screens/10-go-together.png) | ✅ |
| 11 | No one new nearby | `/discover` (empty) | [11](mobile/docs/screens/11-no-one-nearby.png) | ✅ |
| 12 | Discovery loading | `/discover` (loading) | [12](mobile/docs/screens/12-discovery-loading.png) | ✅ |
| 13 | Activities | `/activities` | [13](mobile/docs/screens/13-activities.png) | ✅\* activities have no photos yet; each category has its own drawn picture |
| 14 | Sunset trails (activity detail) | `/activity/:id` | [14](mobile/docs/screens/14-activity-detail.png) | ✅\* same: a category picture instead of a photo |
| 15 | Enroll in activity | `/activity/:id/book` (Activity) | [15](mobile/docs/screens/15-enrollment-form.png) | ✅ |
| 16 | Time | booking step 2 | [16](mobile/docs/screens/16-booking-time.png) | ✅ |
| 17 | Place | booking step 3 | [17](mobile/docs/screens/17-booking-place.png) | ✅ (OpenStreetMap on the phone; a placeholder in the screenshot) |
| 18 | Pay | booking step 4 | [18](mobile/docs/screens/18-booking-pay.png) | ✅\* real eSewa (sandbox) and the wallet, instead of a demo card form |
| 19 | Availability | `/availability` | [19](mobile/docs/screens/19-availability.png) | ✅ |
| 20 | Booking confirmed | `/booking/:id/confirmed` | [20](mobile/docs/screens/20-booking-confirmed.png) | ✅ |
| 21 | Booking details + Payment receipt | `/booking/:id` | [21](mobile/docs/screens/21-booking-details-receipt.png) | ✅\* one screen for both frames, with Share receipt |
| 22 | Wallet | `/wallet` | [22](mobile/docs/screens/22-wallet.png) | ✅ |
| 23 | Chats | `/connections` | [23](mobile/docs/screens/23-chats.png) | ✅ |
| 24 | Chat with Maya | `/connections/:id` | [24](mobile/docs/screens/24-chat.png) | ✅\* adds the open-plan card and the safety tip |
| 25 | Report user | `/report` | [25](mobile/docs/screens/25-report-user.png) | ✅ |
| 26 | Safety center | `/safety` | [26](mobile/docs/screens/26-safety-center.png) | ✅ |
| 27 | Identity verification | `/verification` | [27](mobile/docs/screens/27-identity-verification.png) | ✅\* labelled "Demo verification" (nothing is uploaded) |
| 28 | Privacy & security | `/privacy` | [28](mobile/docs/screens/28-privacy-security.png) | ✅ |
| 29 | Your profile | `/profile` | [29](mobile/docs/screens/29-your-profile.png) | ✅ |
| 30 | Notifications | `/notifications` | [30](mobile/docs/screens/30-notifications.png) | ✅ |
| - | Bottom bar | all tabs | (in 07, 23, 29) | ✅\* Discover · Chats · pink **+** (Plan to meet) · Activities · Profile |
| - | Dark theme (derived; not in Figma) | any | [discover](mobile/docs/screens/dark-discover.png) · [chat](mobile/docs/screens/dark-chat.png) · [activity](mobile/docs/screens/dark-activity-detail.png) · [wallet](mobile/docs/screens/dark-wallet.png) | ✅ |

On the phone, the STEP 8 build installs and opens; the screens above were not checked one by one there (see [Known limitations](#8-known-limitations)).

## 12. Troubleshooting

| Symptom | Fix |
| --- | --- |
| `Invalid environment configuration: - JWT_ACCESS_SECRET: ...` | Run `npm run setup:env` or fill the value in `backend/.env`. |
| `Cannot reach MySQL at 127.0.0.1:3306` | Start the MySQL service or `docker compose up -d`. |
| `MySQL rejected user "bhet_app"` | `DB_PASSWORD` doesn't match the password in `create_local_db_user.sql`. |
| `Migration 001_init.sql changed after it was applied` | Never edit applied migrations; add a new one, or `npm run db:reset` in dev. |
| Phone can't reach the API | Same Wi-Fi? Firewall rule for 4000? Using the LAN IP, not `localhost`? Does `http://<laptop-ip>:4000/api/v1/health` open in the phone's browser? |
| `flutter doctor`: "cmdline-tools component is missing" / "Android license status unknown" | Android Studio → *Settings → Languages & Frameworks → Android SDK → SDK Tools* → tick **Android SDK Command-line Tools**, then run `flutter doctor --android-licenses` and accept. |
| Slow `npm install` / `EPERM` errors | The project is inside OneDrive. Pause OneDrive sync, or move the repo to a non-synced folder such as `C:\dev\bhet`. |
| First `flutter build apk` after Phase 9 takes very long | Gradle downloads AGP 9.1.1, the Firebase libraries and the desugaring library once (about 40 minutes on a slow link). Later builds take minutes. |
| `compileSdk 37` / "Failed to find target android-37" | Install *Android SDK Platform 37* in Android Studio → SDK Manager (flutter_local_notifications 23 needs it). |
| No notifications on Android 13+ | Settings → Notifications → **Allow notifications** (or phone Settings → Apps → BHET → Notifications). Without Firebase, notifications only appear while BHET is open or recently used. |
