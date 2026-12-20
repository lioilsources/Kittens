# Re-skin: Jednorožci a Dinosauři

Zadání od Olina z 20. 12. 2026: hra dostane dva vizuální skiny, Jednorožce a Dinosaury. Pravidla
se nemění: bomba s doutnákem zůstává jádrem hry i značky Doutnák. Mění se jen postavy, prostředí,
rub karet a stůl.

## Obrázky (36, v `reskin/batch.jsonl`)

Skin má 18 obrázků. Prompty jsou anglicky a v obrázku nesmí být žádný text: názvy a čísla karet
kreslí appka.

| id | počet | rozměr | použití |
|---|---|---|---|
| `<skin>/card_<kind>` | 8 | 832×1248 | akční karty: bomb, defuse, detonate, nope, shield, steal, twist, blind |
| `<skin>/number_<color>` | 4 | 832×1248 | základní karty, jedna ilustrace na barvu, číslo kreslí appka |
| `<skin>/card_back` | 1 | 832×1248 | rub karty |
| `<skin>/table` | 1 | 768×1344 | pozadí stolu (na výšku) |
| `<skin>/avatar_1..4` | 4 | 1024×1024 | avatary hráčů a botů |

`<skin>` je `unicorns`, nebo `dinos`.

## Generování (L40S)

- Model: Qwen Image přes ComfyUI, GPU okno přes `qctl` (žádá se o něj session L40S).
- Na každý řádek 4 varianty (seed 1–4). Výstup do `/cold/kittens-reskin/<skin>/<id>_<seed>.png`.
- Výběr variant se dělá na Macu, ne na L40S. Vybrané varianty jdou do `app/assets/skins/<skin>/`
  jako WebP. Do gitu jde jen výběr.

## Kód (až budou obrázky)

- `Skin` v UI: `classic` (dnešní ikony), `unicorns`, `dinos`. Volba v nastavení se ukládá
  do `shared_preferences`.
- Výchozí skin pro nové hráče je `unicorns`, `classic` zůstává jako „legacy“ volba.
- Engine (`fuse_core`) se nemění.

## Otevřené

- Koťátka: dnes ve hře žádná grafika koček není, „legacy“ je tedy současný vzhled s ikonami.
  Kočičí skin by se k bombě a doutnáku znovu přiblížil hře, od které se appka odlišuje.
