# Money Tracker

Editable Flutter Android source project started from the supplied reference videos.

## Included in this source
- Money Tracker branding and dark/yellow account-management visual style.
- Dashboard with net worth, assets, liabilities, account balances, and recent transactions.
- Account creation with account types, currency, opening balance, icon, and exclude-from-totals option.
- Expense, income, and transfer transaction flows.
- Categories and transaction review state.
- Receivables and payables account types.
- Local SQLite storage.
- SMS permission, historical SMS reading interface, and Android incoming-SMS receiver bridge.
- Initial historical SMS import window of the last three calendar months.
- English/Amharic language selector foundation.
- Source comments and build notes.

## Build
This project requires Flutter SDK, Android SDK, and a JDK supported by the installed Flutter/Android Gradle Plugin.

1. Install Flutter and Android Studio / Android SDK.
2. From this folder run `flutter pub get`.
3. Run `flutter doctor` and resolve Android toolchain issues.
4. Connect an Android device or start an emulator and run `flutter run`.
5. To build a sideloadable APK, run `flutter build apk --release`.
6. The expected APK output is `build/app/outputs/flutter-apk/app-release.apk`.

The current authoring environment did not have Flutter, Dart, Gradle, or Android SDK installed, so an APK could not be compiled and device-tested here. The source project is provided for an Android build environment.

## SMS limitations and privacy
The Android bridge requests READ_SMS and RECEIVE_SMS and reads messages locally. SMS permissions are sensitive and may be restricted by Google Play policy; this project is intended for development/testing and direct installation unless the app qualifies for the applicable policy exception. Do not publish it to Google Play without reviewing current SMS permissions policy and obtaining required declarations/approval.

Bank-specific SMS parsers are not yet complete. The initial parser recognizes common transaction terms and amount patterns but should be expanded and tested against real, redacted examples from each institution. It does not upload SMS content. A detected SMS is not guaranteed to be a complete or authoritative ledger record; reconcile opening balances and unsupported formats.

## Before production
- Add institution-specific parsers with fixture-based tests for every bank/wallet actually supported.
- Test SMS_RECEIVED behavior on target Android versions and OEM battery restrictions.
- Add robust backup/restore and database migrations.
- Review security, accessibility, localization, and privacy disclosures.
- Test on a physical Android device.

## Known MVP limitations
- The interface currently has English labels with an Amharic language toggle foundation; full-screen translation is not complete.
- Multi-currency account records are supported, but exchange-rate conversion for consolidated net worth is not implemented. Keep totals in one currency until FX conversion is added.
- SMS parsing is deliberately a conservative starter parser, not production-grade support for every Ethiopian bank. It only imports messages it can match to an existing account and may misclassify formats; test with redacted real examples before relying on it.
- Editing/deleting transactions, budget creation, full receivables/payables repayment workflows, voice entry, receipt OCR, and advanced charts are planned follow-on work and are not yet complete in this initial source build.
- The source has not been compiled or run because Flutter/Android build tools were unavailable in the authoring environment.
