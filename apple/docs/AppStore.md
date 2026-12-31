# Preparing Hearth for App Review

Hearth is a native iPhone and iPad client for a self-hosted Hearth server. There is no default public server. A local demo is available before sign-in. Keep the server requirement visible in the listing, welcome screen and review notes.

## Before external testing

- Verify Developer Program membership, agreements, team, app record and name availability. Another product is already listed as [Hearth for HomeKit](https://apps.apple.com/us/app/hearth-for-homekit/id6757917280). Check name and branding independently.
- Verify the app ID `com.zaintechsavvy.hearth`, the notification service suffix `.notification-service` and the shared group `group.com.zaintechsavvy.hearth`. Check HomeKit, Push Notifications, Time Sensitive Notifications and App Groups on the correct targets, plus the distribution entitlements on the signed archive.
- Resolve the [Apple Developer Program License Agreement](https://developer.apple.com/support/terms/apple-developer-program-license-agreement/) section on HomeKit APIs before distribution. The shared layout uses salted match codes derived from Apple Home information. Hashing does not establish permission to send it off the device. Review every outbound field and obtain clarification or redesign the mapping. Preserve household layouts when migrating.
- Review the broad transport security exception in Info.plist. Prefer a narrower local-network exception when feasible. Test local HTTP, remote HTTPS and private VPN hosts on hardware. Document any exception that remains for App Review.
- Publish a working, public privacy policy and link it in the app and in App Store Connect. Audit the app and extension privacy manifests, required-reason API declarations, server access, accounts, photos, notifications, camera and mic use, optional assistant providers, retention, deletion and data shared across the household. Distinguish self-hosting from data accessible to the developer. Verify encryption compliance. Keep credentials out of source control.
- Confirm support details and the [installation guide](../../docs/install.md). Test a new owner, a second member and a disconnected remote phone. Verify deletion under Settings → Account. Exercise real hardware without the debugger, including wall mode, production push delivery and permission denial.

## Listing draft

**Name candidate** — Hearth: Home Dashboard

**Subtitle** — A shared dashboard for iPad

**Category suggestion** — Lifestyle, with Utilities as the secondary category.

Try a sample home right away. Connecting your own devices requires a Hearth server. Run it as a Home Assistant add-on or with Docker, or join a household that already has one.

Give everyone a familiar place for lights, temperature and the front door. Arrange the controls you use most. Let your wall iPad rest on a clock and wake it when you walk up. Check recent changes by room or device in Activity, including who made a change when Hearth knows. Use your iPhone when you’re away from the wall.

Apple Home features require permission and compatible accessories. Ask Hearth model features depend on device and Apple Intelligence availability. Remote access requires an address you can reach outside the house.

Use the current, rights-cleared captures for the large iPhone and 13-inch iPad. Confirm the UI is accurate, camera footage has permission, and album artwork can be used in marketing. Submit an accurate age rating, content rights answers, accessibility claims, territories, price, support URL and privacy disclosures. Never include real household addresses or member data.

## Archive and review

1. Use an [eligible Xcode and SDK](https://developer.apple.com/app-store/submitting/). Verify version and choose a unique build number for both targets. Select the Hearth scheme and generic iOS device, then Product → Archive. Check the signed archive’s privacy report, embedded extension, versions and entitlements in Organizer.
2. Validate, then distribute to App Store Connect when authorized. Complete export compliance and TestFlight details. Run internal tests followed by an external group with a fresh household. Resolve Beta App Review feedback.
3. Supply private reviewer contact details and a working isolated review environment for account features. Give reviewers a path to test the important controls, including sample hardware or a demonstration as necessary. If relying on demo mode alone, confirm the requirements in [guideline 2.1](https://developer.apple.com/app-store/review/guidelines/#app-completeness). Never give access to a real home.
4. Select the tested build, complete the listing, choose a release method, add for review and submit. Keep the review environment available throughout.

Suggested reviewer walkthrough — Open **Try the demo**, change a light, adjust the temperature, open Activity and try the iPad clock in Settings → Wall Tablet. Explain which actions are simulated, how to reach the separate test server, and how to exercise any features outside the demo.
