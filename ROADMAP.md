# ROADMAP — Kittens

Mobilní speed karetní hra s bombami a doutnákem (Dart `fuse_core` + Flutter `app/`), hra mezi telefony na Wi-Fi bez účtů.

Rozdíl mezi plánem a skutečným stavem k **31. 12. 2026**, ověřeno proti hlavní větvi repa. Co z repa ověřit nejde, je označené „neověřeno“.

## Stav

- Stav: aktivní
- Poslední commit 2026-12-31
- Sdílené balíčky: žádost o hodnocení; chybí Ol1n Pass, telemetrie

## Zbývá

- [ ] Před vydáním: `docs/index.html`, `privacy.html`, `support.html` na GitHub Pages (v repu jen `docs/release.md`); texty a screenshoty do obchodů s názvem Doutnák; Ol1n Pass a telemetrie (v `pubspec.yaml` je jen `ol1n_liveops`); nákupy balíčků ($0,99) a celá hra $4,99 (nic v kódu neověřeno).
- [ ] Fáze 2: swipe-to-target a animace letu, karty Ne!/Štít/Kradež okna, remízové okno, duch/Slepá/Otoč, balanc přes CLI sim a otevřené otázky §8.
- [ ] Fáze 3: avatar hráče, záloha přes QR kód s adresou hosta, test iPhone + Android na Wi-Fi i hotspotu; 3b bez Wi-Fi je zapojená (`match_matching_p2p`), zbývá zkouška dvou Androidů a dvou iPhonů ve hře.
- [ ] Fáze 4: onboarding první partie, zvuky a hudba s vypínačem, nastavení hráče (jméno, avatar, skin, zvuk, haptika), přístupnost.
- [ ] Do hry: obtížnost botů lehký/střední/těžký místo posuvníků, statistiky po partii (nejrychlejší hod, přežité bomby).
- [ ] Úklid ladění z vydané verze (DebugPanel, puppet lišta): commit „Hide the developer tools from players“ ho nejspíš řeší, plán má ještě `[ ]` (neověřeno); dostupnost mimo pevninskou Čínu a věk 13+ nastavit v obchodech.

## Údržba

Po milníku odškrtni hotové, doplň nové a oprav datum. Podrobnosti patří do plánů, tady je jen výtah.
