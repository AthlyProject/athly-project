# Paywall — tests and manual QA

## Who gets blocked

Backend (`BillingService.isEntitled`) is the source of truth. Access is allowed when **any** of these holds:

- `PAYWALL_ENABLED` is not `true` (server kill switch)
- role `ADMIN`, or email in `ADMIN_EMAILS` (case-insensitive)
- account younger than 14 days (trial)
- subscription `active`/`cancelled` with `subscriptionExpiresAt` in the future (RevenueCat webhook)

Guarded routes (403 `BILLING_SUBSCRIPTION_REQUIRED`): `ai-planner`, `training-plans`, `weekly-goals`, `workouts`, `goals`.
Always open: auth, users (profile, account deletion), billing, waitlist, notifications, assessment, equipments, effort zones, Connect IQ, Zepp.

The app (`EntitlementManager`) mirrors that answer, also unlocks on an active RevenueCat entitlement (covers webhook lag), caches the last answer per user for offline use (no cache → fail-open), and re-checks on launch, foreground, purchase/restore, RevenueCat updates and any 403 above.

## Automated

| Layer | Command | What it covers |
|---|---|---|
| Backend e2e | `cd athly-backend && BILLING_E2E_DATABASE_URL=postgresql://… npx jest --config test/jest-e2e.json billing-paywall --forceExit` | Real `AppModule` over HTTP + Postgres: guard matrix, admin bypass, trial boundaries, subscription states, webhook transitions, kill switch, founder flag. Runs in CI (`.github/workflows/backend-tests.yml`). |
| iOS UI | `xcodebuild test -scheme AthlyRunner -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:AthlyRunnerUITests` | Full app with `-uiTest` (`UITestHarness`): stubbed backend + scripted purchases. Blocking/dismissible paywall, purchase success/cancel/fail, restore, store unavailable, sign out, delete account, founder pricing, 403 mid-session lockout, return-to-app lockout, offline cache. |

The harness only compiles in Debug and only activates with the `-uiTest` launch argument.

## Manual (sandbox, before enabling in production)

Local StoreKit: Edit Scheme → Run → Options → StoreKit Configuration → `Config/Athly.storekit`. (RevenueCat still needs its API key; for the full loop prefer a sandbox Apple ID.)

- [ ] Expired account → blocking paywall, no close button; yearly preselected; prices match App Store Connect
- [ ] Buy yearly in sandbox → app unlocks immediately; RevenueCat webhook marks the user `active` (check `/billing/entitlement`)
- [ ] Cancel in sandbox → access stays until expiry; after `EXPIRATION` webhook the paywall returns on next foreground
- [ ] Fresh install, same Apple ID → "Restaurar compra" unlocks
- [ ] Waitlist email → Founder offering shown
- [ ] Admin email in `ADMIN_EMAILS` → never sees paywall even with no purchase
- [ ] `PAYWALL_ENABLED=false` → nobody blocked, no trial banner
- [ ] Airplane mode on a previously entitled account → app still opens
