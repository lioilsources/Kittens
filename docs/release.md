# Release Kittens — ruční kroky

Pipeline je z repa Distribution (`release-ios.yml`, `release-android.yml`, `ci.yml`); release spouští
tag `v*` (skill `release-flutter`). iOS jde do TestFlightu, Android do GitHub Release a do Firebase
App Distribution (krok se přeskočí, dokud není `FIREBASE_ANDROID_APP_ID`).

Bundle id `com.ol1n.kittens` (dřív `cz.kittens.fuse`, nikdy nevydáno). Složka v Distribution: `Kittens`.

Skript neudělá tyto kroky v účtech:

1. **Apple Developer**: App ID `com.ol1n.kittens` (bez App Group a extension), distribuční profil
   App Store pro `com.ol1n.kittens` → `Distribution/Apple/Kittens/*.mobileprovision`.
2. **App Store Connect**: nová aplikace Kittens, bundle `com.ol1n.kittens`, SKU `ol1nkittens`;
   v TestFlightu interní skupina „Alfa“ s přístupem ke všem buildům.
3. **Google Play** (firemní účet, rovnou produkce): aplikace `com.ol1n.kittens`.
4. **Firebase App Distribution** (volitelně): Android aplikace `com.ol1n.kittens`,
   `google-services.json` → `Distribution/Android/Kittens/`.
5. **Secrets**: `Distribution/scripts/setup-gh-secrets.sh --repo lioilsources/Kittens --app Kittens`
   (vygeneruje i upload keystore do `Distribution/Android/Kittens/`).

## Podpisový tým iOS

Team ID se do veřejného repa necommituje. Lokálně ho drží gitignorovaný
`app/ios/Flutter/Team.xcconfig` (`DEVELOPMENT_TEAM = …`), který `Debug.xcconfig` a `Release.xcconfig`
načítají přes `#include?`. CI ho dostává ze secretu `IOS_TEAM_ID`.
