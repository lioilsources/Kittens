# PLAN.md — **Doutnák: Třaskavá zvířátka**

Repo a balíček (`com.ol1n.kittens`) zůstávají pod pracovním názvem Kittens.

## 1. Cíl
Mobilní karetní hra s bombami a doutnákem, kde rozhoduje **rychlost hodu správné karty**.
Rychlé tahy s časovým limitem, přežití na životy, lobby a **hra mezi telefony na stejné Wi-Fi,
bez účtů a serverů**. iPhone a Android hrají spolu. Bez společné Wi-Fi stačí hotspot jednoho
z telefonů, případně přímé spojení stejných platforem (viz §9).

Prototyp v1 = ověřit *feel* (limit tahu, swipe, penalizace). Síť až po feelu.

---

## 2. Pravidla v1 (baseline, iterujeme)

**Setup**
- 2–5 hráčů, 3 životy každý, 5 karet do ruky.
- Bomby a Zneškodni se míchají do decku až po rozdání. Vrchní karta decku je otočená = "cíl".

**Tah** (jen hráč na tahu, hodiny běží od převzetí tahu)
- Limit `turnLimit` = 3,0 s (každé kolo −0,25 s, min 1,5 s).
- Platný hod = shoda **barva nebo číslo** s vrchní kartou (mění Otoč).
- Odměna podle času k překročení čáry decku:
  - ≤ 1,0 s → dobíráš 0
  - 1,0–limit → dobíráš 1
  - vypršel čas / neplatná karta → **−1 život**, dobíráš 2
- Po hodu tah přechází po směru hry.

**Bomba**
- Objeví se na vrchu → fuse = 3 tahy. Hráč na tahu, když fuse dojde → −2 životy. Bomba se zamíchá zpět.
- Zneškodni: hoď během svého tahu, bomba se zamíchá zpět (kam chceš; v1 náhodně).
- Odpal: bomba zůstává, fuse se nastaví na 1 a tah přeskočí na zvolený cíl.

**Reakce** (kdykoliv v cizím tahu, swipe do strany na avatar)
- **Ne!** – zruší poslední zahranou akční kartu. Dva Ne! → platí první (host timestamp), druhý propadá.
- **Kradež** – když hráč na tahu váhá > 2,0 s, ukradneš mu tah; on dobere 2.
- **Štít** – hoď do 1,0 s od zahájení animace ztráty života → život zachráněn.

**Konec**
- Hráč s 0 životy = duch: zůstává, 1× za kolo může hodit Ne!.
- Poslední živý vyhrává.

**Deck v1 (72)**
| Karta | Počet | Pozn. |
|---|---|---|
| Základ 4 barvy × 1–10 | 40 | |
| Bomba | 4 | |
| Zneškodni | 6 | |
| Odpal | 4 | vybírá cíl |
| Ne! | 6 | reakce |
| Štít | 4 | reakce |
| Kradež | 4 | reakce |
| Otoč | 2 | shoda = ±1 číslo, barva ignorována |
| Slepá | 2 | vrch skrytý 2 tahy |

---

## 3. Technologie
- **Flutter**, čistý widget tree (bez Flame). Důvod: hra je UI-heavy (ruka, avatary, lobby), fyziku
  nepotřebujeme, swipe a animace zvládne `GestureDetector` + `AnimationController`.
- **Herní logika = čistý Dart package** `fuse_core` bez Flutter závislostí → testovatelná unit testy,
  spustitelná v CLI simulaci.
- Stav: `Riverpod` (nebo co používáš); engine je jediný zdroj pravdy.
- Síť (fáze 3): lobby a transporty z repa `lioilsources/MatchMatching`, schované za `Transport`.
  Hlavní cesta je LAN (iOS i Android), Multipeer a Nearby jsou doplněk. Podrobně §9.

---

## 4. Architektura

```
fuse_core/            čistý Dart
  model/              Card, Hand, Deck, Player, GameState (immutable)
  rules/              MatchRule, TurnReward, BombFuse, Reactions
  engine/             GameEngine: apply(Command) -> (GameState, [Event])
  commands.dart       PlayCard, Reaction, TimerExpired, ...  (s clientTimestamp)
  events.dart         CardPlayed, LifeLost, BombSurfaced, TurnStarted, ...
  clock/              GameClock (injektovatelný, zrychlitelný / zpomalitelný)
  bots/               Bot: (GameState, myId) -> Command?  s nastavitelnou reakční dobou
  replay/             Log commandů + seed → deterministické přehrání

app/                  Flutter
  transport/          Transport interface
                        LoopbackTransport   (in-process, N hráčů v jednom procesu)
                        LobbyTransport      (fáze 3, nad MatchMatching: LAN / Multipeer / Nearby)
  session/            HostSession (drží engine, rozhodčí) / ClientSession (posílá commandy, přijímá state)
  ui/
    lobby/            create / join / ready
    table/            deck, hráči po obvodu, timer ring
    hand/             vějíř, swipe-to-throw, swipe-to-target
    debug/            DebugPanel (viz §6)
```

**Klíčové principy**
- **Host je autoritativní vždy**, i lokálně/singleplayer. Klient posílá `Command(clientTs)`,
  host přiřadí `serverTs` a rozhodne. UI hraje optimisticky animaci, ale nikdy nemění stav sám.
- **Timer žije na hostu.** Klienti zobrazují odhad (start tahu + limit − odhad latence).
  `TimerExpired` je command generovaný hostem, ne klientem.
- **Remízové okno** 80 ms pro reakce: dva Ne! v okně → rozhodne normalizovaný čas
  (`clientTs − lastMeasuredOffset`), fallback pořadí příchodu.
- **Determinismus**: deck seed + log commandů = kompletní replay. Základ pro testování i bug reporty.

---

## 5. Gesto a UI ruky
- Ruka: vějíř, karty se překrývají max z 50 %, aktuálně "vybraná" karta se zvedne při dotyku.
- **Hod na deck**: swipe nahoru; karta sleduje prst; platí až po překročení **čáry** (y < deckLine).
  Krátký/šikmý swipe → karta se vrátí (bez penalizace).
  Čas hodu = `crossLineTs − turnStartTs`.
- **Reakce**: swipe do strany, karta "letí" na avatar; drop zóna = avatar cíle. Cíl nutný jen u
  Odpal/Kradež; Ne! a Štít mají cíl implicitní.
- Timer: kruh kolem decku, barva zelená (≤1 s) → žlutá → červená; haptika na 1 s a na vypršení.
- Neplatný hod: karta se odrazí zpět + haptic error, hned viditelná ztráta života.

---

## 6. Testovací flow — hraju sám za víc hráčů

Tři úrovně, každá pokrývá jinou věc.

### 6.1 Unit + CLI simulace (`fuse_core`, žádné UI)
- Testy pravidel: každé pravidlo z §2 má test.
- `dart run fuse_core:sim --players 4 --games 500 --seed 1` — boty proti sobě, výstup:
  průměrná délka partie, rozložení ztrát životů podle příčiny (timeout / neplatný / bomba),
  jak často rozhoduje Kradež. **Tohle je primární nástroj pro balancování** limitu a decku.

### 6.2 Hot-seat na jednom telefonu ("puppet mode")
Jedna aplikace, `LoopbackTransport`, N hráčů v jednom procesu. Já ovládám všechny.
- **Přepínač pohledu**: horní lišta s avatary; tap = přepnu, čí ruku vidím a za koho házím.
  Hráč na tahu je zvýrazněn a lze nastavit **auto-follow** (pohled se sám přepne na hráče na tahu).
- **Boti pro zbytek**: každý hráč má režim `human / bot / paused`. Typicky: já = 1 hráč,
  ostatní boti s nastavitelnou reakcí (0,5 s / 1,5 s / náhodně) a "IQ" (hraje první platnou / hraje
  chytře / dělá chyby 20 %).
- **DebugPanel** (swipe z pravého okraje):
  - `clock speed` slider 0,1×–2× (zpomalím si hru, abych stihl reagovat za více hráčů)
  - `pause` / `step` (krokování po commandech)
  - vnutit kartu do ruky libovolného hráče (otestuji Ne! vs Ne!, Štít okno atd.)
  - vnutit bombu na vrch, nastavit fuse
  - přepsat `turnLimit` za běhu
  - zobrazit event log + serverTs
  - `export replay` (JSON) / `load replay`
- **Scénáře** (`scenarios/*.json`): předpřipravené stavy – "bomba fuse 1 na mně, mám Štít",
  "dva hráči mají Ne!", "duch v kole" – jedním tapem načtu a hraju.

### 6.3 Více instancí (síť, fáze 3)
- LAN: víc simulátorů a fyzické telefony na stejné Wi-Fi. Povinná dvojice je iPhone + Android.
- Multipeer a Nearby jen na fyzických zařízeních (scénáře v `MatchMatching/docs/TEST-MATRIX.md`).
- Host ve `puppet` režimu může stále ovládat boty; klienti jsou ostatní zařízení.
- **Latency injector** v `Transport`: umělé zpoždění/jitter 0–300 ms, abych viděl remízová okna
  bez skutečné špatné sítě.
- Lobby test: join/leave během lobby, host odejde → hra skončí s hláškou (v1 bez migrace hosta).

---

## 7. Fáze a milníky

**Fáze 0 – core (bez UI)**
- [x] model + engine + pravidla v1, unit testy
- [x] GameClock injektovatelný
- [x] boti (basic) + CLI sim
- [x] replay log
- ➡️ `fuse_core/` – interpretace nejasných pravidel viz `fuse_core/README.md`

**Fáze 1 – feel na jednom telefonu**
- [x] table UI, ruka, swipe-to-throw s čárou, timer ring, haptika
- [x] LoopbackTransport + HostSession
- [x] puppet mode: přepínač pohledu, human/bot/paused
- [x] DebugPanel (clock speed, pause/step, vnucení karty, replay)
- [x] scénáře
- ➡️ `app/` – ovládání, architektura a rychlý start viz `app/README.md`
- ✅ Výstup: rozhodnutí o `turnLimit`, odstupňování dobírání, zda Kradež zůstává

**Fáze 2 – akční karty a reakce**
- [ ] swipe-to-target, animace letu na avatar
- [ ] Ne!/Štít/Kradež okna, remízové okno
- [ ] duch, Slepá, Otoč
- [ ] balanc přes CLI sim

**Fáze 3 – hra mezi telefony** (návrh v §9)
- [x] 3a: MatchMatching jako knihovna `match_matching_lobby` v0.1.0, LAN backend
- [x] 3a: JSON pro `PlayerView` a `HostEnvelope`, události filtrované podle hráče
- [x] 3a: verze protokolu v handshaku (`lanProtocolVersion` v `app/lib/lan/messages.dart`; zvednout při každé nekompatibilní změně zpráv)
- [x] 3a: lobby (založit, připojit, jméno, boti na volná místa). Tlačítko „připraven“ nahradil odpočet 3 s před hrou i po každé pauze
- [ ] avatar hráče (s nastavením hráče ve fázi 4)
- [x] 3a: clock sync, umělá latence v testech, reconnect s resyncem celého stavu
- [x] 3a: oprávnění k místní síti (iOS; Android ho chce až od `targetSdk` 37) a rada v lobby. iOS neumí odmítnutí zjistit, proto je rada vidět pořád
- [ ] záloha přes QR kód s adresou hosta (sítě, které blokují hledání)
- [ ] 3a: test iPhone + Android na Wi-Fi i na hotspotu
- [x] 3b: bez Wi-Fi: Multipeer (iPhone–iPhone) a Nearby (Android–Android) přes plugin `match_matching_p2p`
- [ ] 3b: zkouška na dvou Androidech a na dvou iPhonech přímo ve hře

**Fáze 4 – polish**
- [ ] onboarding první partie (tutoriál s pomalými hodinami a scénáři)
- [ ] zvuky a hudba s vypínačem (dnes je jen haptika)
- [x] vizuál karet: skiny Jednorožci a Dinosauři (`01-RESKIN.md`)
- [ ] nastavení hráče: jméno, avatar, skin, zvuk, haptika
- [ ] přístupnost: pomalejší režim, omezení pohybu, popisky pro čtečku

**Fáze 5 – vydání do obchodů** (viz §10)

---

## 8. Otevřené otázky (dořešit během fáze 1)
- Zneškodni: bomba náhodně zpět, nebo výběr pozice hráčem?
- Má se ruka při ≥ 10 kartách nějak trestat (např. kratší limit)?
- Kradež: 2,0 s práh vs. 3,0 s limit – je okno 1 s dost?
- Zkracování limitu po kolech – lineárně, nebo skokově po každé eliminaci?
- Migrace hosta při odpojení – v1 ne, ale nechat dveře otevřené (stav je serializovatelný).

---

## 9. Hra mezi telefony

Bez účtů, bez serveru, bez internetu. Jeden telefon je host (drží engine), ostatní se připojí.

| Cesta | Kdo s kým | Co potřebuje | Fáze |
|---|---|---|---|
| **LAN** (mDNS + TCP) | iPhone i Android dohromady | stejná Wi-Fi nebo hotspot jednoho telefonu | 3a, výchozí |
| Multipeer | jen iPhone / iPad | nic, funguje i bez Wi-Fi | 3b |
| Nearby Connections | jen Android | nic, funguje i bez Wi-Fi | 3b |

- **Hráč cestu nevybírá.** Vidí jeden seznam her v okolí, appka hledá všemi dostupnými cestami.
  Když jsou v místnosti obě platformy bez Wi-Fi, poradí zapnout hotspot.
- **Celá partie jede jednou cestou.** Host nemíchá LAN a Multipeer hráče v jednom lobby.
- **Pauza:** zastaví i spustí ji kdokoli, platí pro všechny.
- **Základ je MatchMatching:** nalezení, handshake, seznam hráčů, reconnect i RTT už umí a má testy.
  Protokol se nepíše znovu, herní zprávy se vezou v něm.
- **Hledání na iOS jen přes mDNS.** UDP broadcast a multicast chtějí zvláštní oprávnění od Applu.
- **Záloha, když síť hledání blokuje** (hotely, školy): QR kód s adresou hosta. Pokud síť izoluje
  zařízení mezi sebou, nepomůže ani QR a zbývá hotspot.
- **Oprávnění:** iOS `NSLocalNetworkUsageDescription` a `NSBonjourServices`, Android `MulticastLock`
  a podle cílového SDK oprávnění k místní síti (ověřit při implementaci). Žádat až po klepnutí
  na „Hrát s přáteli“, ne při startu.

**Férovost a výpadky** (ve hře na desetiny sekundy rozhoduje)
- Rychlost hodu se počítá z času na telefonu hráče po clock syncu. Host ho přijme jen v mezích
  naměřené latence, jinak platí čas příchodu.
- Remízové okno 80 ms (§4) zatím v enginu není, patří do fáze 2.
- Hráč vypadne: hra se zastaví na 10 s, pak ho převezme bot. Po návratu dostane celý stav a místo zpět.
- Host odejde nebo zamkne telefon: hra se pozastaví, po 30 s skončí s hláškou. Bez migrace hosta.
- Různé verze appky: verze protokolu v handshaku, při neshodě srozumitelná výzva k aktualizaci.
- Klient dostává jen `PlayerView`, cizí karty se po síti neposílají.

## 10. Co v plánu chybělo (kontrola 30. 12. 2026)

Pořadí (rozhodnuto 30. 12. 2026): jazyky a úklid ladění, pak síť (fáze 3a).

**Před vydáním do obchodů nutné**
- [ ] Ladění pryč z vydané verze: DebugPanel, puppet lišta, scénáře a replay jsou dnes vidět všem
- [ ] `docs/index.html`, `privacy.html`, `support.html` na GitHub Pages (dnes 404), včetně místní sítě
- [ ] Lokalizace: PR #1 (45 jazyků) je otevřený a v konfliktu s `main`. Texty jsou natvrdo česky.
      Sloučit dřív než lobby, ať se nepřekládá dvakrát
- [ ] Ol1n Pass, telemetrie a hodnocení podle společných pravidel (hodnocení už v appce je)
- [ ] Nákupy (rozhodnuto 30. 12. 2026): Jednorožci a Klasika zdarma, každý další balíček
      (první jsou Dinosauři) $0,99, celá hra $4,99 se slevou $1 za každý koupený balíček.
      Ol1n Pass odemyká vše. ID `com.ol1n.kittens.pack.<packId>`
- [ ] Dostupnost všude kromě pevninské Číny, cílová skupina 13+, nikdy Kids ani Families
- [ ] Texty a screenshoty do obchodů s novým názvem a skiny; stránka na olin.now je ještě „Kittens“ s koťaty

**Do hry**
- [ ] Balanc přes CLI sim a rozhodnutí z §8
- [ ] Obtížnost botů pro hráče (lehký / střední / těžký) místo posuvníků IQ a reakce
- [ ] Statistiky po partii: nejrychlejší hod, přežité bomby

## 11. Název

- Obchody: **Doutnák: Třaskavá zvířátka** (26 znaků, limit je 30). Pod ikonou jen **Doutnák**.
- „Doutnák“ se nepřekládá, část za dvojtečkou ano.
- Překlady nesmí vyjít jako „Exploding Kittens“ ani „Výbušná koťátka“, ani v jiném jazyce:
  žádné kotě a žádné slovo „vybuchující“. Totéž platí pro klíčová slova, popisy a screenshoty.
