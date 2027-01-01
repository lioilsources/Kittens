# Doutnák: Třaskavá zvířátka

Doutnák: mobilní speed karetní hra s bombami a doutnákem. Rozhoduje rychlost hodu
správné karty, tahy mají časový limit, hraje se na životy. Hraje se proti botům, nebo mezi telefony
napřímo i bez Wi-Fi sítě, bez účtů a serverů; iPhone s Androidem na společné Wi-Fi nebo hotspotu.

Značka je **Doutnák**, v obchodech „Doutnák: Třaskavá zvířátka“; část za dvojtečkou se překládá. Repo a balíček (`com.ol1n.kittens`) zůstávají pod původním pracovním názvem.

| Složka | Obsah |
|---|---|
| [`Prompts/00-PLAN_KITTENS.md`](Prompts/00-PLAN_KITTENS.md) | plán: pravidla v1, architektura, testovací flow, fáze |
| [`fuse_core/`](fuse_core/) | čistý Dart: model, engine, pravidla, boti, replay, CLI simulace |
| [`app/`](app/) | Flutter aplikace: stůl, swipe, doutnák, puppet mode, DebugPanel, scénáře |

```sh
cd fuse_core
dart pub get && dart test
dart run fuse_core:sim --players 4 --games 500 --seed 1

cd ../app
flutter test
flutter run                                        # úvodní obrazovka
flutter run --dart-define=FUSE_AUTOSTART=bots      # rovnou partie botů
```

## Stav

- [x] **Fáze 0** – core bez UI (engine, pravidla v1, testy, boti, CLI sim, replay)
- [x] **Fáze 1** – feel na jednom telefonu (stůl, swipe, timer, puppet mode, DebugPanel, scénáře)
- [ ] **Fáze 2** – akční karty a reakce v UI, balanc
- [ ] **Fáze 3** – hra mezi telefony (LAN, pak Multipeer a Nearby)
- [ ] **Fáze 4** – polish
- [ ] **Fáze 5** – vydání do obchodů
