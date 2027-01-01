# Kittens (KittenCards)

<!-- Max 80 řádků. Co se nevejde, jde do docs/ a sem jeden odkaz. Veřejné repo: žádné LAN IP, domovské cesty, ID. -->

## Účel
Doutnák: Třaskavá zvířátka, mobilní speed karetní hra s bombami a doutnákem: rychlost hodu, časový limit tahu, hra na životy.
Hra mezi telefony na stejné Wi-Fi i napřímo bez ní (knihovna MatchMatching), bez účtů a serverů (`app/lib/lan`, plán §9).

## Build a test
```
cd fuse_core && dart pub get && dart test       # gate: core
dart run fuse_core:sim --players 4 --games 500 --seed 1
cd app && flutter test                          # gate: aplikace
flutter run --dart-define=FUSE_AUTOSTART=bots   # rovnou partie botů
flutter run --dart-define=FUSE_AUTOSTART=lan    # na dvou zařízeních: první založí hru, druhé se připojí
```

## Mapa
- `fuse_core/` – čistý Dart: model, engine, pravidla, boti, replay, CLI simulace (`bin/sim.dart`)
- `app/` – Flutter aplikace: stůl, swipe, doutnák, puppet mode, DebugPanel, scénáře
- `Prompts/` – plány fází (`00-PLAN_KITTENS.md`)
- iOS v CI i release staví vlastní runner na M2 (proměnná repa `IOS_RUNNER`; bez ní runnery GitHubu). PR z forků na něj nesmí.

## Invarianty
- Zprávy mezi telefony: nekompatibilní změna JSON zvedá `lanProtocolVersion` (`app/lib/lan/messages.dart`).
- Herní logika žije ve `fuse_core` bez závislosti na Flutteru; aplikace ji jen používá.

## Kam dál
README.md, `Prompts/00-PLAN_KITTENS.md`
