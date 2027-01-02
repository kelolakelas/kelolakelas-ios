# kelolakelas-ios

KelolaKelas unified native iOS app (**Swift 6 / SwiftUI / Swift Concurrency**) for Parents, Teachers, and Tenant Admins.

- **Bundle ID:** `com.kelolakelas.app`
- **Minimum iOS:** `17.0`
- **Universal Links:** `applinks:www.kelolakelas.com`, `applinks:kelolakelas.com` (fallback scheme `kelolakelas://`)
- **Environment:** `production` (`https://api.kelolakelas.com`)

## Implemented Feature Parity

- **Public Catalog & Discovery:** Browse/search/filter/sort/paginate classes (`/kelas`), class detail with reviews, public tenant profile (`/tenant/[id]`), voucher preview, group class checkout (`Idempotency-Key`, VA/QRIS/hosted card), and private class schedule requests.
- **Auth & Onboarding:** Login, Parent & Tenant registration (with optional phone/address), Forgot/Reset password, Invitation verification & acceptance (new user registration and existing account acceptance), Platform Admin web-only handoff view.
- **Parent Portal:** Catalog, Child Progress (sessions, attendance summary, evaluation report detail & chat link), Enrollments & Billing (VA copy, QRIS render & share, card checkout, cancellation, class reviews, private schedule requests & recommendation accept/decline), Realtime Chat (exponential backoff reconnect & REST polling fallback), Account & full Student CRUD (add/edit/delete with nickname/gender/DOB).
- **Tenant & Teacher Ops Portal:** Overview & 30-day sales summary, Teacher Sessions (date filters, fixed bulk attendance labels, reschedule, substitute tutor), Evaluation Reports (CRUD, search, enrollment picker, report chat), Private Schedule Requests (status filter, subset approve with 409 recovery, custom reject reason & recommended slots, payment link delivery), Interactive Realtime Chat (staff/schedule-request/report/notification rooms), Enrollments monitoring, Classes/Categories/Schedules, Vouchers CRUD, Transactions/Manual Refund/CSV Export share, Finance (wallet, ledger, bank accounts, withdrawals), Members/Invitations/Owner Account Requests, Custom Roles & Permissions, and Tenant Profile/Location Settings.

## Structure

- `Packages/KelolaKelasCore/` — Modular SwiftPM package (models, Keychain store, single-flight refresh `actor`, `APIClient` without `Origin` header, `LocalCacheStore`, `SessionManager`, `PushRegistrationManager`, `DeepLinkRouter`, Catalog/Invitation/Chat/Parent/Tenant controllers, and XCTest suite).
- `App/` — SwiftUI entry point (`UNUserNotificationCenterDelegate`), `Assets.xcassets` (`AppIcon` + `AccentColor`), brand theme & reusable components, Auth/Catalog/Chat views, `ParentFeatureShellView`, `TenantOpsFeatureShellView`, and `App/Tenant/*` admin views.
- `project.yml` — XcodeGen specification for generating `KelolaKelas.xcodeproj`.

## Local Development

```bash
swift build --package-path Packages/KelolaKelasCore
swift test --package-path Packages/KelolaKelasCore

brew install xcodegen
xcodegen generate
open KelolaKelas.xcodeproj
```

## Push Notification (APNs) Activation

No secrets or Apple Developer Team ID are committed to this repository. Once APNs signing is provisioned:
1. Enable Push Notifications capability (`aps-environment`) in Xcode / `project.yml` `entitlements.properties`.
2. Provision `.well-known/apple-app-site-association` Team ID env vars on `kelolakelas-web` to enable verified Universal Links.
