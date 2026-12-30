# kelolakelas-ios

KelolaKelas unified native iOS app (**Swift 6 / SwiftUI / Swift Concurrency**) for Parents, Teachers, and Tenant Admins.

- **Bundle ID:** `com.kelolakelas.app`
- **Minimum iOS:** `17.0`
- **Universal Links:** `applinks:www.kelolakelas.com`, `applinks:kelolakelas.com` (fallback scheme `kelolakelas://`)
- **Environments:** `dev` (`https://dev-api.kelolakelas.com`), `staging` (`https://staging-api.kelolakelas.com`), `production` (`https://api.kelolakelas.com`)

## Structure

- `Packages/KelolaKelasCore/` — Modular SwiftPM package (models, Keychain store, single-flight refresh `actor`, `APIClient` without `Origin` header, `SessionManager`, `PushRegistrationManager`, `DeepLinkRouter`, WIB/Rupiah formatters, Bahasa Indonesia error mapper, and XCTest suite).
- `App/` — SwiftUI app entry point, auth flow views, role-aware `ParentShellView` / `TenantOpsShellView`, and explicit tenant switcher sheet.
- `project.yml` — XcodeGen specification for generating `KelolaKelas.xcodeproj`.

## Local Development

```bash
# Run core unit tests (works on macOS with Command Line Tools or Xcode)
swift test --package-path Packages/KelolaKelasCore

# Generate Xcode project & open in Xcode (requires full Xcode + XcodeGen)
brew install xcodegen
xcodegen generate
open KelolaKelas.xcodeproj
```

No secrets are committed to this repository. Push notifications and Universal Links activate once APNs/Team ID configuration and `.well-known/apple-app-site-association` env vars are provisioned.
