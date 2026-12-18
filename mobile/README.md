# BHET mobile (Flutter)

Flutter client for BHET (Android first, iOS-compatible). Setup, real-device instructions and the build plan are in the [root README](../README.md).

```bash
flutter pub get
flutter analyze            # must report "No issues found!"
flutter test               # unit + widget tests (live tests are skipped)
flutter run --flavor dev --dart-define-from-file=config/dev.json
```

Every run and build needs a flavor: `dev`, `staging` or `prod` (`lib/core/config/flavor.dart`; table in the root README, section 4). The API address is a compile-time setting (`lib/core/config/app_config.dart`), read from `config/<flavor>.json`. Without it the app uses `http://10.0.2.2:4000/api/v1`, the Android **emulator**'s alias for the host machine. A real phone needs the laptop's LAN IP.

## Code layout

| Path | Contents |
| --- | --- |
| `lib/core/config/` | `AppConfig`: API URL, timeouts; `Flavor`: dev / staging / prod and which developer extras each has |
| `lib/core/network/` | `dio_client.dart` (dio + providers), `auth_interceptor.dart` (token + single-flight refresh), `api_exception.dart` (typed errors, friendly messages), `session_events.dart` |
| `lib/core/storage/` | encrypted key-value store (Keystore/Keychain), `TokenStorage` |
| `lib/core/theme/` | Material 3 light/dark themes, colours, spacing scale |
| `lib/core/router/` | `go_router` routes, the redirect rules, the tab shell |
| `lib/core/realtime/` | the Socket.IO connection behind a small `RealtimeClient` interface (reconnect with backoff, token renewal) |
| `lib/core/l10n/` | all user-facing text (`S`), ready for a Nepali translation |
| `lib/core/utils/` | validators (mirror the server), age, `SubmitNotifier` for forms |
| `lib/core/widgets/` | loading / error / empty states, status banner, form fields |
| `lib/features/<feature>/data/` | models (hand-written `fromJson`/`toJson`) and repositories |
| `lib/features/<feature>/providers/` | Riverpod notifiers (no logic in widgets) |
| `lib/features/<feature>/presentation/` | screens and widgets |

## Tests

| Folder | What |
| --- | --- |
| `test/unit/` | validators, age, error mapping, router redirects (setup vs. Discover), session controller, forms, **auth interceptor** (refresh once for parallel 401s, no loops, offline vs. expired), response parsing, photo URL fix-up, account switching on one phone, refresh keeping the current cards; Phase 10: **every repository** (`repositories_test.dart`: the method, path, query and body each call sends, parsing of the documented response shapes, plain-text share, server error codes and field errors as `ApiException`) |
| `test/widget/` | onboarding + 18+ gate, register → verify → login → setup, login errors, session expiry, logout; the four setup steps → preferences → Discover, resuming setup, photo add/cancel/too large/make main/delete; discovery like/pass/hide, refusals, mutual screen, paging, full profile; preferences; connections; every screen at **200% text size** on a 320 dp phone; tap-target and contrast guidelines | Phase 8: chat (optimistic send, REST fallback, retry, typing, Seen, reconnect catch-up, older pages, ended chats, live list and badge), meetups (planner, accept/decline/change/withdraw, share, Plans tab, live updates), safety (shield on cards/profile/chat, hide/block/report/unmatch, blocked users, Safety Center); Phase 9: settings, trusted contacts, export, delete account, notifications, check-in, offline; Phase 10: `demo_tasks_test.dart`, the 5 evaluation tasks of the README demo script, tap by tap from the home tabs |
| `test/helpers/` | `FakeApi` (in-memory HTTP for dio), `FakeBackend` (a stateful stand-in for the signed-in API and its socket events, with the real response shapes and rules), `FakeRealtime` (the socket), a fake photo picker |
| `test/integration/` | the real auth stack; profile → photos → preferences → discovery → match → connections; real Socket.IO chat, meetups, share text, block — against a **running backend** (skipped unless enabled). The expired-token socket test also needs a backend with `ACCESS_TTL=6s` and `--dart-define=LIVE_SHORT_TTL_SECONDS=6` |

Run the live tests against a backend started with `NODE_ENV=development` (it returns the emailed codes as `devOtp`):

```bash
cd ../backend && npm run dev
cd ../mobile && flutter test test/integration \
  --dart-define=LIVE_API_TESTS=true \
  --dart-define=API_BASE_URL=http://127.0.0.1:4000/api/v1
```
