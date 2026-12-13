# Zvuky k nahrání (foley mobilem)

Sepsáno 13.12.2026. Nahrává se **až po hotové bázi animací**, aby zvuky seděly na finální údery.

## Jak nahrávat
- Tichá místnost (skříň s oblečením nebo auto), mobil 10–30 cm od zdroje, mikrofon mobilu (spodní hrana) ke zdroji.
- Aplikace, která ukládá **WAV** (bez komprese), 44,1 nebo 48 kHz. Ověřit v nastavení aplikace.
- Každý zvuk **5–10×**, s pauzou 1–2 s mezi pokusy (stačí jeden soubor na položku, rozstříhám ho).
- Na začátek nahrávky řekni, co to je („sek do zelí, deset krát“).
- Surové soubory pošli, ořez, hlasitost a vrstvy dělá Claude.

## Seznam

| Soubor (předpona) | Co nahrát | Čím | Kolikrát |
| --- | --- | --- | --- |
| `swing_light` | rychlý švih | tenký prut, pásek nebo hůlka těsně kolem mobilu | 10 |
| `swing_heavy` | pomalejší těžký švih | násada od smetáku, ručník stočený do válce | 8 |
| `hit_flesh` | sek do těla | úder nožem nebo hranou ruky do zelí, melounu | 10 |
| `hit_flesh_crunch` | křupnutí (silný zásah, smrt) | zlomení řapíkatého celeru, mrkve | 8 |
| `hit_cloth` | rána do prošívanice, kápě | plácnutí do bundy nebo zimní deky | 8 |
| `hit_metal_light` | lehký kov (meč o zbroj) | nůž o nůž, klíč o pánev | 10 |
| `hit_shield` | rána do štítu | víko od hrnce nebo plech + dřevěné prkénko (úder do prkénka s plechem přiloženým) | 10 |
| `hit_wood` | úder do dřeva (štít lapka, násada) | vařečka o prkénko | 8 |
| `body_fall` | pád těla na zem | těžký batoh nebo pytel hozený na koberec / trávu | 6 |
| `armor_move` | pohyb ve zbroji | svazek klíčů a řetízek v ruce, kožená bunda | 6 |
| `step_grass` | kroky v trávě | boty v trávě nebo na rohožce | 10 |
| `step_wood` | kroky na mostě | boty na dřevěné podlaze | 10 |
| `grunt_effort` | výdech při úderu | ty, krátké „hm!“ / „ha!“ (různé síly) | 10 |
| `grunt_hurt` | zasažený | krátké heknutí, různé síly | 10 |

Pojmenování po zpracování: `<předpona>_01.wav`, `_02.wav`… ve složce `audio/sfx/`. Hra vybírá variantu náhodně a mírně mění výšku tónu.

## Co ne
- Prostředí (řeka, les, vítr, tábor) a hudba: z knihoven s licencí pro komerční použití (Sonniss GDC, CC0 z Freesound a Kenney), licence do evidence v `docs/context/grafika.md`.
- Zvuky z AI by se musely uvést na Steamu (rozhodnutí 26.10.2026); vlastní nahrávky ne.
