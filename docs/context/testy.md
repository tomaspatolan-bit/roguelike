# Kontext: testy a ověřování

Soubory: `tests/`

## Jak testy běží
Claude nemá Godot v cloudu. Testy se pouštějí na Tomově počítači přes Blender MCP (Python v Blenderu spustí Godot):
- Godot: `C:\Users\sirko\Desktop\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe`
- Pracovní kopie: `C:\Users\sirko\Documents\roguelike` (nejdřív `git pull`)
- Snímky: `C:\Users\sirko\Blender\Roguelike\godot_shots`

Test scény ukládá snímky, jen když dostane složku: `--script res://tests/screenshot_battle.gd -- <složka> [klíč scénáře]`. Snímky jiného scénáře než mostu mají předponu klíče.

Postup: `git pull` → `--headless --import` → test simulace → test scény (otevře okno na ~1 min, spouštět jen když to Tomovi nevadí) → prohlédnout snímky.

**Netestovaný kód se nepushuje.** Změny se na Tomův počítač přenesou jako patch: `git diff --cached --binary` → `/mnt/user-data/outputs/<nové jméno>.patch` → `device_commit_files` do `C:\Users\sirko\Blender\Roguelike\patches\` → v pracovní kopii `git checkout -- .` a `git apply`. **Patch pokaždé pod novým jménem**, stejná cesta se může přenést ze staré cache (ověř md5). Po pushi na Tomově počítači smaž nesledované soubory, které commit přidal (jinak `git pull` odmítne).

## Co který test hlídá
| Test | Hlídá | Očekávaný výsledek |
| --- | --- | --- |
| `sfx_mix.gd` | mix zvuku: sběrnice s kompresorem a limiterem, rozpočet zásahů a vytlačení méně důležitého, slévání ran, švih s prioritou −1 nehraje, varianty bez opakování, high-pass na drobných zvucích, vřava zesílí s bojem a utichne; `--headless --script res://tests/sfx_mix.gd` | „VÝSLEDEK: OK“ |
| `test_battle_sim.gd` | údery (`_test_blows`: dopad až po nápřahu, rána mimo dosah propadne, třetí úder tanka zapotácí, knockdown a jezdec v sedle, střídání ran, lučištník couvá), invarianty simulace, klid (hrdina mimo boj nekmitá, kněz léčí), počet použití a nabíjení schopností, balanc každého scénáře (rozkazy z `auto_command` každý krok; bez schopností / se schopnostmi podle `ability_hint`), schopnosti, místa kolem hrdiny (`_test_slots`), kněz léčí jen v boji (`_test_priest_combat`), skupinky (`_test_pods`: spí, probudí je blízkost, zásah a poplach), skupiny nepřátel, rozkazy (na místo, na skupinu, ke spojenci, bez rozkazu, pomsta), rozkaz zpět s přísahou, přísaha, vlastnosti a všechny přísahy (`_test_oaths_and_stats`), poměr interakcí schopnost × přísaha (`_test_interaction_ratio`), pouta a komba (`_test_bonds_and_combos`), nové schopnosti, zušlechtění a výměna (`_test_new_abilities`), nová komba (`_test_new_combos`), každá alternativní schopnost zvlášť (ostatní výchozí) na Mostě, Lesní vsi a u bosse (`_alt_balance`, 6 bitev, aspoň polovina výher, u bosse jen výpis, nápověda ji používá), morálka, Do boje!, terén, kopiníci, vlastnosti | kód 0, „OK: všechny testy prošly“ |
| `passives_ingame.gd` | pasivky a přísahy ve skutečné hře: zapnutí přes menu na kartě (`_on_passive`), hodnoty v bitvě, ikonky, hořící zem, omráčení, Úkryt, deník (Druhý dech, Poslední pomazání), Probodnutí, Mstitel; sada A = Most, B = Brod (jezdec s Rozběhem vyrazí, až je tank v boji); spouští se s oknem: `--script res://tests/passives_ingame.gd -- <složka> <A\|B>` | „VÝSLEDEK: OK“, snímky `pasivky_<sada>_*.png` |
| `test_run.gd` | mapa aktu na 50 semínkách (patra, šířky, cesty, typy, obsah), pravidla běhu na podvržených výsledcích (nástupci, dědictví (osobní jen nástupci, rodu kdokoli), pouta (`_test_bonds`: vznik po 2 výhrách, výběr typu, úroveň 2, smrt a nástupce, samotář), chytrý shuffle na 200 mapách (`_test_shuffle`), odměny 2+1, padlí bez nabídky, odmítnutí (`_test_offers`), 12 událostí s cíli a efekty (`_test_new_events`), tábor se čtyřmi volbami (`_test_camp_choices`), výměna schopností (`_test_abilities_run`: elita, zušlechtění, nástupce, Kovář, Mnich), nabídky, elita 2 ze 4, sláva, zranění, uprchlíci u bosse, porážka, porušená přísaha), události a tábor, vůdce, 20 celých běhů s náhodnou cestou (nic neuvízne, 30–99 % vítězných) | „VÝSLEDEK: OK“ |
| `screenshot_run.gd` | běh přes obrazovky: stránka rodu s pouty (`00_dum.png`), start → mapa → bitvy (auto), elita, událost, tábor, dědictví, odměna → boss → kronika; s oknem: `--script res://tests/screenshot_run.gd -- <složka>` | „VÝSLEDEK: OK“, snímky `beh_*.png` |
| `anim_sheet.gd` | řada pěti hrdinů se zbraněmi, jejich útok v několika okamžicích, schopnost, zásah a smrt (kontrola vzhledu animací bez bitvy); s oknem: `--script res://tests/anim_sheet.gd -- <složka>` | „VÝSLEDEK: OK“, žádné „CHYBÍ animace“, snímky `sheet_*.png` |
| `ragdoll_sheet.gd` | pět hrdinů a dva nepřátelé padnou: vznikne ragdoll, těla nepropadnou zemí a po 3 s leží (nikdo nestojí, neletí); s oknem: `--script res://tests/ragdoll_sheet.gd -- <složka>` | „VÝSLEDEK: OK“, snímky `ragdoll_*.png` |
| `vycvik.gd` | výcvik jako hráč: kroky jdou po sobě, karta je přišpendlená, bitva se zastaví u nepřátel, u boje a u velitele, Rozumím výcvik ukončí; s oknem: `--script res://tests/vycvik.gd -- <složka> [scénář]` | „VÝSLEDEK: OK“, snímky `vycvik_*.png` |
| `sandbox.gd` | sandbox jako tester: otevře se z menu s panelem, všechny mapy ve vzhledu dioráma i bez něj, svítání a soumrak, bez nepřátel mapy, přidání klikem (ne do vody), zlomení morálky, zabití, nekonečná bitva, každá schopnost každé třídy (15), každé kombo přes předvolbu (15), znamení, vlastnosti, počáteční zdraví, pouto přidat a odebrat, léčení, rychlost, galerie (všechny postavy, každá animace, zblízka, ragdoll, chybějící animace) a zpět se zapamatovaným nastavením; s oknem: `--script res://tests/sandbox.gd -- <složka>` | „VÝSLEDEK: OK“, „Schopnosti: použito 15“, „Komba: spuštěno 15“, „chybějící animace: žádné“, snímky `sandbox_*.png` |
| `gallery_shots.gd` | galerie postav: řada, bitevní pohled, tank zepředu, z boku, zezadu a v útoku, jezdec zepředu, z boku a v chůzi (porovnání vzhledu před a po), tank s knihovními a s našimi animacemi ve stejných okamžicích (`gal_tank_lib_*`, `gal_tank_own_*`); s oknem: `--script res://tests/gallery_shots.gd -- <složka>` | „VÝSLEDEK: OK“, snímky `gal_*.png` |
| `screenshot_look.gd` | vzhled bojiště (zkouška stylu): scénář se načte, snímky bez UI (start, oddálená kamera, boj, zblízka) a s UI; s oknem: `--script res://tests/screenshot_look.gd -- <složka> [scénář]` | „VÝSLEDEK: OK“, snímky `look_<scénář>_*.png` |
| `prototype_shots.gd` | vizuální prototyp (fáze 2): **existence všech modelů z `units.json`**, **sloučení prostředí nic neztratí** (`Diorama.last_merge`: přes 100 kusů, vrcholy před = po), **obrysy velitelů** (každý velitel a lapka maskou z bitevní kamery, IoU každé dvojice nejvýš 0,8, `silhouette_iou` ve zprávě), (model, zbraň, druhá zbraň, střela, kůň; chybějící = CHYBA), všech pět hrdinů a čtyři typy lapků (lapka, kopiník, střelec, velitel) zblízka zepředu a zezadu, řada lapků (`proto_01_lapkove_rada`), okamžiky animací (klid, chůze, střeh, blok, útok, zásah, smrt), **test barvy třídy** (každý hrdina ze sklonu 48° ve 4 natočeních, tank i ve střehu, normálně a jako maska; podíl sloupců barvy třídy na ploše postavy včetně zbraní a koně), Most přes řeku ráno a odpoledne ze stejné kamery, detail prostředí, **měření** (čas snímku bez omezení FPS přes 150 snímků, počet vykreslení a primitiv); s oknem: `--script res://tests/prototype_shots.gd -- <složka>` | „VÝSLEDEK: OK“, pokrytí barvou třídy aspoň 40 % u každého hrdiny ve všech pohledech, snímky `proto_*.png` a `proto_report.json` |
| `hit_lab_shots.gd` | Hit lab: načte se, tank udeří v každé úrovni a při kontaktu je vidět flash, hitstop, stopa meče, jiskry, pak cuknutí páteře a knockback; kill = ragdoll po směru rány; blok na štít; bitevní kamera; všechny vrstvy vypnuté = žádný flash; každá vynucená zóna (zásah tam dopadne, cukne ta část, hlava = Hit_Head); zóna podle čepele; fyzika zásahu povolí hlavu a vrátí se do animace; pád: zasažená hlava letí hned rychleji než nohy; knockdown (leží s hvězdičkami, vstává, stojí); řada A → B → C s dokončením A_Rec a heavy C; smyčka 12 s se všemi úrovněmi a novým nepřítelem po smrti; s oknem: `--script res://tests/hit_lab_shots.gd -- <složka>` | „VÝSLEDEK: OK“, snímky `hit_*.png` |
| `screenshot_battle.gd` | scéna se načte, bitva začíná v pauze (drag & drop jen v rozestavení obrany), po zlomení morálky jde dát povel Do boje!, bitva doběhne bez chyb | „Výcvik se ukázal: OK“, „Výcvik prošel kroky: OK“ (výcvik zapnutý, `tutorial_mode = 1`; ostatní testy se snímky ho vypínají), „Bitva začíná v pauze: OK“, „povel Do boje!: OK“, „Rozkazy klikem: OK“, „Start: OK“, „Pauza: OK“, „Rozkaz pravým tlačítkem v pauze: OK (čas stál: OK)“, „Rozkaz pravým tlačítkem na spojence: OK“, „Výběr tažením: OK“, „Klik na hrdinu vybere jen jeho: OK“, „Karta a Ctrl+A: OK“, „Kamera s pevným úhlem a hranicemi: OK“, „H drží místo, karta bez Poslat, schopnost s klávesou: OK“, „Náhled rozkazu nad nepřítelem: OK“, „Komba pout na Q a E: OK“, schopnosti jako v testu simulace, cílené přes klik („Cílená schopnost pravým tlačítkem: OK“, „Cílená schopnost přes klik: OK“), u mostu „Bitva skončila: win“ (u jiných scénářů jen doběhne), žádné ERROR v logu |

## Invarianty
1. **Před každým pushem** projde `gdparse` na změněných `.gd` souborech.
2. **Změna simulace nebo dat** = projde `test_battle_sim.gd`.
3. **Změna scény, UI nebo grafiky** = projde `screenshot_battle.gd` a snímky si prohlédnu.
4. **Nový invariant v kontextovém souboru** = ideálně i nový test, který ho hlídá.

## Export pro testery (Windows)
- Šablony exportu Godot 4.7.2 jsou na Tomově PC v `%APPDATA%\Godot\export_templates\4.7.2.stable` (stačí `windows_*_x86_64*.exe` a `version.txt` z oficiálního `.tpz`).
- `export_presets.cfg` (v `.gitignore`, leží jen na Tomově PC): preset „Windows Desktop“, `include_filter="*.json"`, `exclude_filter="tests/*, docs/*"`, `binary_format/embed_pck=true` (jeden soubor), `application/modify_resources=false`.
- Příkaz: `Godot_v4.7.2-stable_win64_console.exe --headless --path <repo> --export-release "Windows Desktop" <repo>\builds\Rytiri.exe` (`builds/` je v `.gitignore`).
- **Kam s buildem:** ZIP do větve `testovaci-buildy` (osiřelá větev jen s buildy a README s tabulkou verzí; kód tam není). GitHub Release ze sezení Clauda vytvořit nejde (zakázáno), Tom ho může udělat ručně na webu. Repo je soukromé: tester potřebuje přístup (collaborator s právem čtení), nebo mu Tom ZIP pošle přímo.
- Kontrola: exe se spustí (`--quit-after 600 --log-file …`) bez chyb, v souboru jsou JSONy. Pro testera ZIP s exe a návodem „Jak hrát.txt“ (ovládání, SmartScreen: Další informace → Přesto spustit).

## Historie významných změn
- 11.12.2026: `prototype_shots.gd` kontroluje sloučení prostředí (první verze ztratila všechny stromy a most a počet vykreslení přitom vypadal jako velká výhra).
- 17.11.2026: `test_battle_sim` `_test_commanders` (profil velitelů podle postavy, hmotnost, omráčení, štít zepředu, ustupování střelce); `prototype_shots.gd` měří obrysy velitelů a fotí všechny velitele zblízka bez ostatních postav.
- 17.11.2026: `prototype_shots.gd` kontroluje, že existují všechny modely jednotek (chybějící zbraně dřív testy nepoznaly).
- 15.11.2026: `prototype_shots.gd` fotí i lapky zblízka a jejich řadu.
- 15.11.2026: `prototype_shots.gd` měří barvu třídy a dělá detailní snímky u všech pěti hrdinů.
- 14.11.2026: `prototype_shots.gd` (snímky, test barvy třídy a měření vizuálního prototypu); `sandbox.gd` prochází vzhledy `morning` a `afternoon`. Pracovní kopie na Tomově PC je v této relaci připojená jako složka, soubory se přenášejí přímo (`device_commit_files`), patch není potřeba.
- 08.11.2026: `gallery_shots.gd` porovnává knihovní a naše animace tanka.
- 08.11.2026: `gallery_shots.gd` (snímky z galerie pro pilot hladkých modelů).
- 08.11.2026: `sandbox.gd` (sandbox a galerie), `_test_sandbox` v testu simulace (přepínače, příkazy, předvolby všech komb).
- 07.11.2026: `screenshot_look.gd` (snímky vzhledu bojiště pro zkoušku stylu).
- 07.11.2026: `test_run` `_test_relics` (8 znamení, účinky, elita a Lesní kaple) a v celých bězích sláva za bitvu (15–70) a za běh (do 300); alternativní schopnosti u bosse musí vyhrát aspoň třetinu. Build `Knights_test_2026-11-07e.zip` (2.3e).
- 07.11.2026: test Nikdy neustoupí přepsaný na zámek v boji (`_test_stand_firm`: zaklesnutý tank necouvá od nepřítele, v bitvách se opravdu zaklesne; `_test_retreat_order`: před střetem volný pohyb, upozornění, zámek přebije starší rozkaz, uvolnění po pádu nepřítele, rozkaz ze střetu přísahu poruší). Auto-velitel (`apply_orders`) zaklesnutému hrdinovi nedává rozkazy, které by přísahu porušily.
- 07.11.2026: písma v `art/fonts/` potřebují před testy `--headless --import` (jinak UI spadne na systémové písmo, testy projdou). Složku snímků dávat absolutně (relativní `shots` skončí v repu). Nové kontroly: `morale_state` (stavy B, D, E), linie nástupce v běhu.
- 07.11.2026: testy kroku 2.3d (schopnosti, komba, každá alternativní schopnost v bitvách, výměna v běhu, snímek stránky rodu).
- 07.11.2026: testy kroku 2.3c; `screenshot_run` v táboře volí Výcvik a dokončuje volby po událostech.
- 07.11.2026: čtvrtý build dne `Knights_test_2026-11-07d.zip` (Nikdy neustoupí až od střetu), nahradil build c.
- 07.11.2026: třetí build dne `Knights_test_2026-11-07c.zip` (commit 883e92f, vzhled Royal Court Enamel, morálka nepřítele v liště, linie nástupců), nahradil build b ve větvi `testovaci-buildy`.
- 07.11.2026: druhý build dne `Knights_test_2026-11-07b.zip` (commit e8f8882, krok 2.3d: výměna schopností, zušlechtění, 15 komb, stránka rodu), nahradil ranní ZIP ve větvi `testovaci-buildy`.
- 07.11.2026: build pro testery `Knights_test_2026-11-07.zip` (commit 61e60a3, hra v angličtině, přísahy, pouta, komba) ve větvi `testovaci-buildy`, starý ZIP zůstává v její historii. V ZIPu `Knights/Knights.exe` a anglický `How to play.txt`. Export kopíruje ZIP do `C:\Users\sirko\Blender\Roguelike\builds`, odkud jde přenést do cloudu.
- 07.11.2026: testy pout a komb; `passives_ingame` vypne pouta na zkoušku; `screenshot_run` a auto-běhy vybírají pouto.
- 07.11.2026: testy vlastností a 18 přísah, test poměru interakcí; Přísaha pomsty se testuje na asasínovi, `passives_ingame` sada B bez Slibu odříkání.
- 30.10.2026: třetí build pro testera (`Rytiri_test_2026-10-30_2.zip`, commit dd0748e, modely všech pěti hrdinů), nahradil ranní ZIP ve větvi `testovaci-buildy` (starý zůstává v její historii).
- 30.10.2026: `screenshot_battle.gd` se scénářem `brod_a_les` hlásí „Výcvik prošel kroky: CHYBA (krok 2 z 7)“ i před změnami jezdce (rozkaz na místo se v testu na Brodu nevyvolá); výcvik se kontroluje na mostě, kde projde.
- 30.10.2026: test „bez rozkazu bojuje s tím, kdo přijde blízko“ má nepřátele bdělé a nehybné (spící hrdina sám nenapadá).
- 30.10.2026: `ragdoll_sheet.gd` bere posledního nepřítele scénáře (po přeladění nebyl `e11` a test hlásil chybu skriptu); `anim_sheet.gd` bere animace zásahu a smrti z dat třídy.
- 30.10.2026: druhý build pro testera (`Rytiri_test_2026-10-30.zip`, větev `testovaci-buildy`).
- 30.10.2026: `vycvik.gd` (výcvik krok po kroku jako hráč, zastavení bitvy, přišpendlení karty); `screenshot_battle.gd` pokračuje, když výcvik bitvu zastaví.
- 30.10.2026: `screenshot_battle.gd` prochází výcvik akcemi testu a zavře ho Rozumím; `passives_ingame.gd` a `screenshot_run.gd` mají výcvik vypnutý.
- 30.10.2026: `screenshot_battle.gd` testuje kameru (pevný úhel, hranice); testy se snímky vypínají posun myší u okraje (`TacticalCamera.edge_scroll_all = false`).
- 30.10.2026: `passives_ingame.gd` sada B požehná tanka, kterého test sám zraní (jinak se Požehnaná zbroj nemusela projevit); cílená schopnost na nepřítele, kterého by klik netrefil (překryv), se použije přímo. `screenshot_battle.gd` testuje výběr podle zvyklostí RTS (klik vybere jen hrdinu a nepohne s ním, Ctrl+A, karta) a náhled pravého tlačítka.
- 29.10.2026: bitva ve fázích: testy skupinek, míst kolem hrdiny, léčení jen v boji, počtu použití; auto-hraní volá `auto_command` každý krok; balanc bez dávky „bez rozkazů“; scéna začíná v pauze.
- 29.10.2026: první export pro testera (`Rytiri_test_2026-10-29.zip`).
- 29.10.2026: reálný čas: `screenshot_battle.gd` testuje pauzu a rozkaz pravým tlačítkem v pauze; test signálu v simulaci zrušen.
- 29.10.2026: rozkazy místo tras a chování: testy chování a tras nahrazené testy skupin a rozkazů, auto-hraní ve všech testech dává rozkazy z `suggest_orders` (v `passives_ingame` jde jezdec na skupinu kvůli Rozběhu), scéna testuje rozkazy klikem a varování před bitvou.
- 29.10.2026: `ragdoll_sheet.gd`.
- 29.10.2026: `anim_sheet.gd` (animace hrdinů), test vln a obrany (`_test_waves`). Po změně GLB nejdřív `--headless --import`.
- 29.10.2026: `test_run.gd` a `screenshot_run.gd` přepsané na mapu aktu; balanc elit (stačí 20/40).
- 29.10.2026: test kmitání a nečinnosti kněze (`_test_calm`), test limitu schopností navíc a nabíjení.
- 28.10.2026: `test_run.gd` a `screenshot_run.gd` (zkušební běh). Test balancu běží i na Táboře na Vraní skále.
- 28.10.2026: `passives_ingame.gd` (pasivky ve hře); odhalil, že oheň dával slávu za každý zásah v každém snímku.
- 28.10.2026: testy přepsané na hrdiny a schopnosti.
- 28.10.2026: testy nositele praporu a asasína. Dlouhé běhy Godotu spouštět přes `Popen` s logem do souboru (volání Blenderu má limit 60 s).
- 2026-10-28: testy přísah a postojů, drag & drop ve scéně, přenos změn patchem.
- 2026-10-28: založeno.
