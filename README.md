# Day Trading Learning Game (MVP)
This is a minimal Flutter MVP for a learning game that teaches core day-trading concepts.

## What is included
- Flutter project skeleton (main.dart)
- Sample lesson content and quiz engine
- Simple simulator stub that reads a bundled CSV (sample day)
- Trade journal stored locally using Hive (placeholder instructions)
- GitHub Actions workflow to build an APK automatically (requires secrets)

## How to build locally (you need Flutter & Android SDK)
1. Install Flutter SDK: https://flutter.dev/docs/get-started/install
2. Ensure `flutter doctor` passes and Android toolchain is installed.
3. From this project root:
   ```
   flutter pub get
   flutter build apk --release
   ```
4. Release APK will be at:
   `build/app/outputs/flutter-apk/app-release.apk`

## How to build in CI (GitHub Actions)
- A sample `.github/workflows/android.yml` is included. It uses actions/checkout and sets up Java/Android SDK.
- To sign releases you'll need to add secrets and adjust `keystore` steps.

## Note about the APK
I cannot compile the APK inside this chat environment. The zip contains the full source and CI workflow so you can produce an APK either locally or via GitHub Actions / Codemagic.

## Next steps I can do for you:
- Expand lesson contents to exactly match the video transcript (if you paste the transcript or give permission to fetch it).
- Add more historical days for simulation.
- Integrate live market data and broker connectivity (requires API keys).
