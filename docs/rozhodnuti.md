# Deník rozhodnutí – Oathline

Nejnovější nahoře. Každé rozhodnutí: datum (formát DD.MM.RRRR), co, proč. Kopie je v projektu Roguelike v Claude (`claude/rozhodnuti.md`).

## 14.12.2026 – Zvuk má hierarchii
- **Zvuky boje jdou přes mix se stejnou logikou jako efekty** (Tom: zvuky se v bitvě „hrozně overlappují“, kvalita nahrávek to nespraví): přednost mají rány, kde jde o hrdinu, silné rány a smrti; každá kategorie má rozpočet a vytlačí nejméně důležitý zvuk; rány v jednu chvíli se slijí; zvuk má polohu a mimo obraz je tišší; varianty se střídají; sběrnice s kompresorem a limiterem a ztišení drobných zvuků pod velkým momentem. Švih slyšet jen u hrdinů, u nepřátel jen na obrazovce a když je volno. Po review v bitvě se rozhodne, co dál.
- **V bitvě zvuk jako v RTS, ne jako v duelu** (Tom po poslechu: „pořád overwhelming“, nejvíc švih u každé postavy a hluboká rána; „asi systém pro soulsovky, kde jsou 1 on 1 duely“): běžné rány nese vřava, smyčka boje, jejíž hlasitost roste s počtem bojujících na obrazovce. Vlastní zvuk mají jen rány vybraných hrdinů, rány do hrdinů, silné rány a smrti; švih jen silný úder. Běžná rána je krátká a bez basů, hluboký úder jen silná rána a smrt. Detail jednotlivých ran zůstává v Hit labu a pro finishery.

## 13.12.2026 – Pocit zásahu se ladí v Hit labu
- **Zásah má vrstvy, které jdou zvlášť vypnout a ladit:** hitstop, flash, reakce, cuknutí páteře, knockback, výpad do kontaktu, stopa čepele, jiskry, krev a skvrna, shake, zvuk. Tři úrovně (normální, silný, smrt), čísla v `data/hit_feel.json`. Tom: „cílem je cítit ten útok na straně uživatele, než že se jen provede útok a odeberou HP“.
- **Ladí se odděleně v Sandboxu (Hit lab) na tankovi,** pak se totéž zapne v bitvě (Tom: „oddělil bych to v sandboxu, abychom si to mohli perma přehrávat dokola“). Je to jen obraz a zvuk, pravidla boje se nemění.
- **V bitvě bude hierarchie:** shake a výrazné efekty jen u silných zásahů a smrti, ne u každé rány, jinak je bojiště s 15–25 jednotkami nečitelné. Zásahy do hrdinů dostanou víc než nepřítel do nepřítele.
- **Rána má místo** (Tom: reakce „barebones“, ragdoll „zmrazený“): podle čepele se pozná zóna (hlava, trup, paže, nohy) a ta řídí reakci, cuknutí té části a u silného zásahu krátký částečný ragdoll jen zasažené části (zbytek hraje animaci, pak se vrátí). Při smrti tělo povolí hned a vede ho zasažená část. Běžný zásah zůstává procedurální (levné pro 20 jednotek), fyzika jen u silných zásahů a smrti.
- **Tank seká v řadě A → B → C** (UAL 2), třetí úder je silný; zatím jen v Hit labu, v bitvě až se sladěním kontaktu.
- **Pravidla souboje** (Tom: „pojďme to udělat podle tvých doporučení“): poškození v okamžiku dopadu čepele (rána do mrtvého nebo odešlého cíle propadne), při střetu se rány střídají, probíhající útok se zásahem nepřerušuje, ležení na zemi je stav simulace. Reakce mají prioritu (cuknutí < zapotácení < knockdown < smrt), celá reakce nejvýš jednou za ~0,4 s.
- **Mapa animací v plné výbavě** (dokument „Oathline – animační sekvence hrdinů“ v Claude Docs): knockdown dávají Nájezd, Úder štítem se zušlechtěním Odražení, Rozběh jezdce a schopnosti velitelů, třetí úder tanka jen zapotácí; jezdec zůstává na koni a dostává silné zapotácení; lučištník před nepřítelem na blízko couvá (nové pravidlo v simulaci); omráčení = hvězdičky nad hlavou; finisher až po kombech; řadoví lapkové sdílejí animace podle zbraně, střelec lapků má jiné animace než náš lučištník, velitelé každý vlastní.
- Zjištěno: simulace ubere zdraví ve chvíli, kdy útok začne, čepel dopadne až o 0,2–0,5 s později; v bitvě se to musí sladit, než tam efekty zapneme.

## 11.12.2026 – Audit podle Blender skillů
- **Lučištník má borovou zeleň `#27705E`** místo trávově zelené `#3C8A4C`. Na trávě dioramatu splýval (kontrast 2,0, odstín jen 36° od trávy), teď kontrast 2,8 a odstín 69°. Role zůstává zelená, jen modřejší a tmavší. Jezdec má kontrast s trávou 1,1, nechávám: nese ho kůň a obrys.
- **Smazáno 16 starých modelů** (první generace postav, hladký pilot tanka a koně, starý druhý velitel). Nic je nenačítá; skripty, které je stavěly, zůstávají, kdyby bylo potřeba se k nim vrátit. `SK_Knight.glb` zůstává jako záložní model.
- **Prostředí se slučuje do pár sítí** (1 413 → 144 vykreslení na Mostě přes řeku) a chůze se zpomaluje podle velikosti postavy.
- **Les a domy jsou součást dioramatu.** Brod a les, Lesní ves a Závěrečná bitva přešly na nový vzhled (ráno, odpoledne, odpoledne). Domy Lesní vsi jsou dál jen dekorace, simulace o nich neví (jako dřív).
- Rozhodl Claude na Tomovo „jdi na to“ (Tom může vrátit). Těžký úder Kuna čeká na průchod animacemi.

## 17.11.2026 – Velitelé podle postavy
- **Každý velitel má vlastní postavu a profil, který z ní plyne** (Tom: „rozlišíme ty bosse, klidně i hmotností, šířkou, výškou, stats“; „budeme se muset lišit hlavně v gameplayi“). Obrys má hráči napovědět, jak s velitelem bojovat, dřív než si přečte kartu. Podporuje pilíř Velíš rodu: hráč volí, kterého hrdinu na koho pošle.
- **Hejtman Kuno je těžký:** největší, nejvíc zdraví a zbroje, pomalé silné údery, pomalý krok; odhození ho posune o třetinu a omráčení trvá poloviční dobu (přerušit chystaný Rozmach jde dál). **Pálič Vok je rychlý a křehký:** bez zbroje, nejrychlejší krok i údery, pochodeň v ruce. **Ostrostřelec Jíra je daleko:** nejdelší dostřel (11 m), silné pomalé rány, couvá od hrdiny, který se přiblíží, ale nejvýš 7 m od svého místa (pak stojí a střílí; jinak by vznikl pat). **Setník Bořivoj je zeď:** velký štít zepředu zachytí část zásahu (oblouk 110°, ×0,55), ze strany a zezadu ne; podsaditý a pomalý, těžší, kratší omráčení.
- **Pravidla jsou obecná a z dat** (`mass`, `stun_mult`, `front_guard`, `kite`, `scale`), takže je může dostat i další nepřítel. Bez nich se nic nemění (stejná hmotnost = strkání těl půl na půl jako dřív).
- **Rozlišitelnost se měří:** obrysy velitelů a lapky z bitevní kamery se porovnávají v testu (překryv IoU nejvýš 0,8).
- Rozhodl Claude (Tom může vrátit): konkrétní vzhled (rohatá přilba a kožešina Kuna, holá hlava a ohořelá zástěra Voka, plášť po kotníky a maska Jíry, klobouk s krempou a štít s křížem Bořivoje) a čísla profilů. Most přes řeku je se schopnostmi o něco těžší (34/40 místo 40/40), protože rychlý Vok dřív dobíhá; v mezích invariantu, nechávám, dokud playtest neřekne jinak. Hejtman je proti tankovi bez Výzvy těžší než dřív (Hradba 3/6 místo 5/6), test chce aspoň třetinu.

## 15.11.2026 – Lapkové podle standardu hrdinů
- **Lapkové se staví stejnou stavebnicí jako hrdinové** (Tom: „jdi na ty lapky nejdřív, ať máme podklady“). Stejné tělo a kostra, takže animace rytíře a lučištníka platí beze změny.
- **Každý typ nepřítele má vlastní model a obrys shora:** lapka se sekerou (kápě s roztřepeným límcem), kopiník (železný klobouk s krempou, prošívanice, kulatý štít na zádech), střelec (kápě s dlouhým cípem, toulec u boku), velitel (nosová přilba s kroužkovým závěsem, kožešina, kroužková košile, roztrhaný rudý varkoč). Všichni čtyři velitelé zatím sdílejí jeden model a liší se zbraní.
- **Lapkové nemají barvu žádného hrdiny ani lesk řádu:** řádek palety 6 (rez, bláto, nebarvená vlna, matné železo a mosaz místo oceli a zlata) a 7 pro velitele (krvavě červená, černěné železo). Řádky nepřátel přepisují celé buňky, ne jen sloupce barvy role (jako ve staré paletě). Kopiník má hnědou prošívanici, protože slonová kost patří knězi.
- Rozhodl Claude (Tom může vrátit): konkrétní oblečení a barvy výše; staré `SK_Brigand` a jeho zbraně zůstávají v repozitáři (nic je už nenačítá).

## 15.11.2026 – Ostatní třídy podle tanka
- **Tank je měřítko** (Tom: „vypadá to naprosto topově, použij stejný přístup pro další třídy“). Kněz, lučištník, asasín a jezdec s koněm jsou postavení stejnou stavebnicí, se stejným tělem a proporcemi; každá třída splňuje 40 % barvy třídy z bitevní kamery (měří `tests/prototype_shots.gd`). Postavy dál vznikají interně, externí grafik zatím není potřeba.
- **Animace tříd se teď neřeší** (Tom): nové modely jsou na stejných kostrách a používají dosavadní animace. Řetězení úderů do komba je zapsané v `docs/napady.md` na později.
- Rozhodl Claude (Tom může vrátit): kněz má otevřenou vousatou tvář, slonový šat a navy štólu, hůl se zlatým kruhem; lučištník zelenou kápi s perem a zelený toulec; asasín pláštěnku přes levé rameno, fialový nárameník a šátek přes ústa; jezdec okrovou přilbu s karmínovým chocholem; kůň je hnědák s okrovou čabrakou přes záď, hruď a krk (bez ní by srst srazila barvu třídy jezdce pod 40 %) a lakovanou čelenkou.

## 14.11.2026 – Název, vizuální směr a prototyp (fáze 2)
- **Hra se jmenuje Oathline** (Tom). V projektu se mění viditelná identita (název projektu a okna, titulek menu, README, dokumentace); vnitřní identifikátory, cesty a názvy starých buildů (`Knights_test_*`, `Rytiri_test_*`) zůstávají.
- **Vizuální směr** (Tom, zadání 14.11.2026; dokument „Oathline – vizuální audit a stylový průvodce“ je zdroj pravdy): čitelnost a klid bojiště podle Bad North, řemeslo postav podle The Valiant, stylizace a rostliny podle Northgard. Světlý, lehce hrdinský svět; žádný fotorealismus, karikatura ani temná fantasy.
- **Barva třídy zabírá aspoň 40 % plochy postavy viděné z bitevní kamery** (Tom). Ruší rozhodnutí z 30.10.2026 „stříbrná zbroj pro všechny, barva hrdiny jen na látce“. Ocel zůstává společným materiálem, ale nesmí převládat. Barvy: tank královská modrá, kněz slonová, lučištník lesní zelená, jezdec okrová, asasín tlumená fialová. Měří se z herní kamery maskou, ne odhadem.
- **Jeden vzhled pro všechny mapy** (Tom): směr dioráma. Staré světlo a shader se převedou nebo odstraní tam, kde s novým standardem kolidují, ale až po kontrole závislostí (fáze 3); v prototypu se nic naslepo nemazalo.
- **Dvě denní doby: jasné ráno a pozdní odpoledne** (Tom). Svítání a soumrak jsou zrušené (soumrak byl hnědofialový a hrdinové v něm splývali).
- **Animace: Quaternius UAL jako hlavní zdroj, Mixamo jen na konkrétní mezery** (Tom). Před každým importem se ověří licence a zapíše do evidence v `docs/context/grafika.md`. UAL 1 a 2 Standard: CC0 podle `License.txt` v balíku (ověřeno 14.11.2026). Mixamo zatím použité není.
- **Prototyp = tank a Most přes řeku** (Tom). Jsou měřítkem pro další postavy a mapy; ostatní třídy se nevyrábějí, dokud Tom prototyp nevyhodnotí a nerozhodne, jestli postavy vznikají dál interně, nebo u externích grafiků.
- Rozhodl Claude v rámci prototypu (Tom může vrátit): štít tanka je součást sítě na předloktí, ne samostatný model; střeh se štítem a blok jsou jen obraz (klid v boji a každý druhý zásah), pravidla boje se nemění; výška jednotek se bere z terénu a z paluby mostu jen v obraze, simulace zůstává plochá; břeh řeky se vlní jen dovnitř pásu řeky, aby hrdinové nestáli ve vodě; k mostu vede vyšlapaná cesta.

## 08.11.2026 – Sandbox před pilotem hladkých modelů
- **Nejdřív sandbox, pak pilot** (Tom): testovací sandbox se vším (schopnosti, komba, přísahy, pouta, znamení, nepřátelé, vzhled) a galerie postav, aby se okrajové případy daly najít bez procházení běhu. Po Tomově potvrzení pilot hladkých modelů na tankovi a koni (zkosení, měkké látky a váhy, úchop zbraně, proporce).
- **Sandbox je v hlavním menu i v exe pro testery.** Je to nástroj, ne herní funkce, proto nemusí podporovat pilíř. Před vydáním na Steam se schová nebo zůstane jako vývojářský režim (rozhodne Tom).
- **Sandbox nesmí ovlivnit hru:** přepínače jen v `setup.sandbox`, běh je nikdy nenastaví; pravidla podvodů (nesmrtelnost, neomezené schopnosti, figuríny, bez konce) jsou v simulaci.
- **Postavy svítí jako prostředí** (Tom: hrdinové a lapkové přesvícení): příčinou byly obrácené normály prostředí a přepálené slunce, opraveno 08.11.2026.

## 07.11.2026 – Směr zkoušky stylu (2.0s)
- **Dioráma:** bojiště je ostrov, jehož okraje padají útesy do mlhy (Bad North). Důvod: mapa je jasně ohraničená, kamera má co rámovat a hrací plocha se čte jako stolní hra.
- **Tenký tmavý obrys** (hrany z hloubky a normál) na všem. Důvod: postavy a předměty se čtou z výšky i na malém monitoru, obrys spojuje low-poly s ilustrovanými referencemi.
- **Paleta a světlo podle denní doby mapy** (`data/looks.json`: poledne, svítání, soumrak), ne jedna globální. Důvod: každá bitva má vlastní náladu bez nových assetů.
- **Zkušební mapa Most přes řeku.** Ostatní mapy zůstávají zástupné, dokud Tom směr neschválí.
- **Lapkové mají vlastní model** z tanka (stejná kostra, paleta a animace), ne kostičky: kápě, železný klobouk s krempou, otevřená tvář s vousem, bez plátu. Řádky palety 6 (lapkové) a 7 (velitelé) předefinují celý řádek včetně navy sloupců, protože lapkové nepatří k řádu; sloupec 13 je kůže. Tom může vrátit.
- Rozhodl Claude podle Tomova „na dotazy pokračuj podle nejlepšího uvážení“ (07.11.2026); Tom schvaluje na snímcích.

## 07.11.2026 – Znamení rodu a balanc běhu (2.3e)
- **8 znamení rodu podle návrhu** (Korouhev předků, Kronikář, Polní kaplan, Krvavá linie, Těžká korouhev, Prokletý relikviář, Mladá krev, Rohy z hradu), polovina je obchod. Bojové bonusy jsou zapečené do hodnot hrdinů (rozhodnutí 07.11.2026): Korouhev předků je Síla +10 % všem (návrh měl +10 % útoku jen v první fázi bitvy). Krvavá linie dává nástupci náhodnou pasivku padlého (návrh: vybereš), aby po bitvě nepřibyla další obrazovka; přísahy se dál dědí přes dědictví.
- **Kde se získávají:** elita má mezi 4 nabídkami vždy jednu novou schopnost a jedno znamení (návrh: jedno nebo druhé; s jedním aktem by hráč viděl znamení skoro nikdy), Lesní kaple a Opuštěný tábor lapků nabídnou výběr ze 2. Boss zatím nic, dokud je jen jeden akt.
- **Ekonomika slávy:** z bitvy se připisuje jen nově získaná sláva a bitva dá zhruba 20–35 (dřív kolem 100, takže strop 120 byl po každé bitvě plný a utrácení nemělo váhu). Strop 120 zůstává (schválený 07.11.2026), kdo šetří, může ho naplnit.
- **Tank bez Výzvy u bosse:** Úder štítem silnější (16 poškození, omráčení 2,5 s), Ochranný kruh kněze silnější (3,5 m, 6 za sekundu). U bosse se teď dá vyhrát s každou alternativní schopností: Hradba a Svaté světlo skoro vždy, Úder štítem a Ochranný kruh zhruba v polovině bitev automatického velitele (dřív Úder štítem 1 z 6); test hlídá aspoň třetinu. Výzva zůstává pro bosse nejlepší volba, to je v pořádku.

## 07.11.2026 – Nikdy neustoupí platí až od střetu
- **Nikdy neustoupí = neodejde z boje** (Tom): do střetu se hrdina hýbe volně (rozestavení, přesuny, i dozadu). Jakmile se střetne s nepřítelem (bdělý nepřítel do 2,5 m), je v boji zaklesnutý a bojuje, dokud kolem něj nepřátelé nepadnou nebo neutečou, nebo dokud nepadne on. Rozkaz na místo, ke spojenci nebo na jinou skupinu by ho z boje vytáhl, proto se zeptá a porušení stojí slávu. Nahrazuje variantu A z 28.10.2026 (nesměl couvnout od nejbližšího nepřítele od začátku bitvy, i od spící skupinky na druhém konci mapy, takže byl přilepený k místu ještě před bojem).
- Při rozkazu na nepřítele se poprvé za bitvu ukáže upozornění, že ze střetu už neodejde (jen upozornění, ne dialog: rozkaz do boje přísahu neporušuje). Zaklesnutý hrdina má nad hlavou a na kartě ikonu zámku. Důvod: cena se platí jedním vědomým rozhodnutím (kam a kdy ho pošlu), ne neustále (pilíř Přísaha má cenu); Útok +25 % zůstává, pokud balanc nevyjde moc silný.

## 07.11.2026 – Vzhled Royal Court Enamel ve hře, morálka nepřítele, linie nástupců
- **UI je světlé „Royal Court Enamel“** podle Figmy (Tom schválil): světlé enamel panely s tmavým obrysem, slavnostní nadpisy (Cinzel), příběhový text (EB Garamond), UI (Inter), všechna písma OFL v `art/fonts/`. Barvy a styly jsou na jednom místě (`scripts/ui/ui_theme.gd`, hodnoty = proměnné Figmy), ikony z Figmy jako SVG v kódu. Bitevní HUD je světlý a kompaktní. Důvod: Tom chtěl royal téma, ne temné jako Darkest Dungeon.
- **Morálka nepřítele je vidět** (z návrhu UI): v liště ukazatel ztrát nepřítele s hranicí zlomu (70 %), po zlomení jednorázové odhalení a tlačítko All In! se štítkem ONCE a odpočtem, za kolik sekund hrdinové dobojují sami; pak stav „dal hráč“ nebo „sami“. Pravidla se nemění, simulace jen vydává stav (`morale_state`). Důvod: All In! se dřív objevilo bez varování a hráč nevěděl, kdy přijde (pilíř Velíš rodu).
- **Linie rodu:** nástupce nese „Successor of Sir X“ (soupiska, stránka rodu, výběr dědice přísahy), pamětní deska padlého ukáže, kdo po něm nastoupil. Padlí jsou jen pamětní deska, nehrají. Pilíře Smrt má váhu a Každý run je příběh rodu.
- **Dialog přísahy ukazuje Power / Restriction / If broken:** každá přísaha má v datech krátkou větu síly a omezení (`power`, `restriction`), aby hráč při porušení viděl, co ztrácí (pilíř Přísaha má cenu).

## 07.11.2026 – Výměna schopností, zušlechtění, stránka rodu
- **Každá třída má 3 schopnosti** (výchozí + 2 nové), hrdina dál jen jednu na klávese 1–5. Novou schopnost dá elita (jedna ze 4 nabídek je vždy výměna), Kovář (40 slávy, výběr ze 2) a Mnich (kněz, výběr ze 2). Nástupce začíná výchozí schopností třídy.
- **Zušlechtění** (2 na schopnost, 30 celkem) patří jedné schopnosti: nabízí se jen pro tu, kterou hrdina má, a při výměně propadne. Karta nabídky výměny to řekne předem, spolu s tím, jak nová schopnost sedí k přísaze a jaké kombo s druhem získá nebo ztratí (05.11: hráč musí vědět, do čeho jde).
- **Kombo musí spojovat dvě třídy.** Vražda ve tmě z návrhu (Kouř + Úder ze stínu) spojovala dvě schopnosti asasína, které jeden hrdina nemůže mít naráz; nahradil ji **Závoj milosti** (Kouř + Požehnání: kouř a léčení na jednom místě). Hlídá to test nad daty. Ústupová palba zatím kombo nemá (zapsáno v nápadech).
- **Stránka rodu:** z každé obrazovky běhu (tlačítko v soupisce) detail sestavy: schopnost a zušlechtění, přísaha a jak sedí, pasivky, vlastnosti, pouto; čáry ukazují, kdo má s kým pouto, a komba dvojic s tím, co jim chybí. Tom: dosud bylo všechno na jednom řádku textem. Vzhled je zástupný, komponenty půjdou do Figmy.
- Animace nových schopností zatím zástupné (animace schopnosti třídy, kruh na zemi), modely a animace v Blenderu později.

## 07.11.2026 – Chytrý shuffle mapy
- **Hráč má mít vždy na výběr** (Tom po playtestu, kde tester dostal tři události za sebou): na cestě mapou nikdy dvakrát za sebou stejný typ bez boje (událost, elita, tábor), nejvýš 2 uzly bez boje za sebou a rozcestí vždy nabízí různé typy. Když žádný typ nesedí, zbytečná cesta z rozcestí zmizí, aby mapa nepředstírala volbu. Hlídá test na 200 mapách.
- Odměnu po bitvě jde odmítnout za +15 slávy, padlí v bitvě odměnu nedostanou (podle návrhu 05.11).

## 07.11.2026 – Hra v angličtině
- **Texty ve hře, data a komentáře v kódu jsou anglicky**, hra je jen anglicky (bez české lokalizace, lokalizace se řeší až před vydáním). Tom: trh bude mířený na angličtinu. Dokumentace, deník rozhodnutí, commity a naše komunikace zůstávají česky. Klíče v datech se nemění.
- Názvy drží `docs/glosar.md`: House of the Wolf, The Count's Forest, třídy Tank, Priest, Archer, Cavalier, Assassin, vlastnosti Attack, Power, Toughness, Haste, Might, znamení rodu = relic. Osobní jména zůstávají česká, tituly se překládají (Father Jan, Captain Kuno). Pracovní název hry Knights (na Steamu rozhodne Tom).

## 07.11.2026 – Pouta rostou vítězstvími, komba na Q a E
- **Pouto se buduje společnými vítězstvími**, ne jako odměna z nabídky: dvojice, která bitvu vyhraje a oba přežijí, má +1 společné vítězství. 2 vítězství = úroveň 1 (hráč vybere typ pouta ze dvou), 4 = úroveň 2 (silnější efekt a kombo), 6 = úroveň 3 (pokrevní). Každý hrdina má nejvýš jedno pouto. Žal po padlém roste s úrovní. Nástupce začíná od nuly. Hostina v táboře dá vybrané dvojici +1 vítězství, Přísaha samotáře pouta zakazuje. Tom: vztah má vzniknout ze společně odbojovaných bitev.
- **Kombo pouta nahrazuje souhru** jako samostatnou odměnu: od úrovně 2 spojí schopnosti obou hrdinů do jedné silnější akce, spouští se klávesou Q nebo E (nejvýš 2 komba naráz, 1–5 zůstávají jednotlivým schopnostem). Kombo spotřebuje po jednom použití z obou schopností. Cílení je buď kotvené na hrdinu (tank, nemíří se), nebo se míří jedna schopnost. 15 komb je v návrhu. Důvod: hráč chtěl vidět souhru přímo v boji; dvě klávesy navíc jsou mez, kterou ovládání unese (05.11 „žádný druhý slot“ platí dál pro jednotlivé schopnosti).
- **Tom schválil otevřené body návrhu:** strop slávy 120 (místo 50; sláva je měna běhu); tábor dává volbu ze čtyř možností (místo jen odpočinku z 29.10); znamení rodu jsou relikvie běhu, které zvednou Sílu hrdinům (bonus zapečený v hodnotách hrdinů, invariant z 28.10 platí); osobní přísahu padlého dědí jen nástupce, přísahu rodu kdokoli bez přísahy; datový test hlídá poměr interakcí schopnost × přísaha zhruba 35/45/20 (dobré/neutrální/špatné).
- **Pořadí stavby:** 1) vlastnosti, přísahy, přepočet pasivek; 2) pouta s úrovněmi, žalem a komby (nejdřív výchozí schopnosti); 3) nabídky, tábor, události; 4) výměna schopností a zušlechtění; 5) znamení a balanc.

## 06.11.2026 – Osobní přísahy, přísahy rodu a vlastnosti hrdinů
- **Přísahy jsou osobní pro třídu** (3 na třídu, navržené proti jejím třem schopnostem: jedna sedí k výchozí, jedna k alternativě, jedna se schválně tluče) **plus 3 přísahy rodu**, které sedí každému hrdinovi (Pod korouhví, Přísaha milosti, Přísaha předků). Tom: přísahy mají působit osobně, kněz s „Nikdy neustoupí“ je divný. Osobní přísahu padlého dědí jen nástupce, přísahu rodu kdokoli bez přísahy.
- **Vlastnosti hrdinů:** Útok, Moc (síla schopnosti, léčení), Odolnost, Pohotovost a souhrnná Síla (Útok i Moc). Každá třída má jiné hlavní vlastnosti; bonus k vlastnosti, na které hrdinovi nezáleží, hra označí jako promrhaný. Přísahy rodu a znamení dávají Sílu, osobní přísahy a pasivky konkrétní vlastnost. Tom: „+ útok“ je knězi jedno, přísahy rodu mají být overall ability power.
- Interaktivní model systému: artefakt „Stavitel oddílu“; podrobnosti v dokumentu „Odměny a jádro běhu – návrh“.

## 05.11.2026 – Odměny podle návrhu, rody až po schopnostech
- **Návrh odměn a jádra běhu schválen** (dokument „Odměny a jádro běhu – návrh“): pouta mezi hrdiny, nové přísahy a pasivky, druhá schopnost, znamení rodu, 12 událostí, tábor se čtyřmi volbami, sláva jako měna běhu. 
- **Žádný druhý slot na schopnost** (Tom souhlasí): hrdina má dál jednu schopnost na klávese 1–5, ovládání se nemění. Schopnosti jsou součástí powerupů ve čtyřech vrstvách: výměna schopnosti (3 na třídu, elita, kovář, události), zušlechtění přilepené ke schopnosti (při výměně propadne), přísaha (chování a cena) a pouto se souhrou (souhra = schopnosti dvou hrdinů). Důvod: pět hrdinů v reálném čase je dost akcí, druhý slot by z velení udělal mačkání kláves a rozbil ovládání, které tester rychle pochopil.
- **Interakce schopností a přísah jsou zapsané v datech a vždy vidět** (karta nabídky, varování před porušením přísahy, co propadne při výměně). Poměr interakcí cílí zhruba 35 % dobrých, 45 % neutrálních, 20 % špatných; hlídá ho test nad daty. Tom: hráč musí vědět, do čeho jde, a kdyby byla většina interakcí špatná, nemělo by smysl je vymýšlet.
- **Struktura rodů (Medvěd, Sokol) až po schopnostech**; teprve pak se rozhodne, které třídy dostanou nové modely (Tom). Sdílené třídy mezi rody stačí přebarvit (paleta, znak rodu).

## 30.10.2026 – Směr stylu a kdy začít polish
- **Vizuální směr: čistý low-poly ve stylu Bad North** (ploché barvy, jasné siluety, měkké světlo a stíny, okluze, mlha a barevné ladění scény, malé čitelné postavy). Tom: „něco na styl Bad North, za mě top“. Důvod: tenhle styl Claude dotáhne sám (pevné geometrické tvary: zbroj, helmy, zbraně, budovy), organické tvary a ručně malované textury by potřebovaly artistu. Slabé místo jsou animace: zlepšit převodem hotových pohybů z knihovny na kostru (názvy kostí podle UE5).
- **Polish až po bráně, ne až po „všem“:** pravidla boje se zásadně nemění, odměny s vazbami a rizikem (15–20) dělají runy různými, hráč mimo nás dohraje run a chce znovu (playtest 1.8). Pak vertical slice prvního aktu ve finální kvalitě (styl hrdinů a nepřátel, kit map, styl UI, zvuk, úvod příběhu), ze slice Steam stránka a demo, pak výroba dalšího obsahu. Assety se nevyrábějí před schváleným stylem (dělaly by se dvakrát); kit map (2.2f) proto až ve slice.
- **Zkouška stylu hned a levně:** tank a kousek bojiště ve stylu Bad North (světlo a obraz, zkosené hrany, proporce, měkké váhy); podle výsledku Tom rozhodne, jestli styl stačí, nebo se hrdinové a animace zadají externě.

## 30.10.2026 – Soupiska tříd podle tanka
- **Každá třída dostane vlastní model podle Tomova zadání** (kněz, lučištník, jezdec s koněm, asasín), tank je vzor stylu, měřítka a stavby zbroje. Postavy po jedné: kněz první, další až po Tomově schválení stylu (chyba stylu se neopakuje čtyřikrát).
- **Barvy:** zbroj, zlato a karmín jako jeden řád; navy řádu na detailech (štóla, znak); **barva hrdiny na plášti a hlavní látce**, protože karty, kruhy a hlavně pohled zezadu podle ní hrdiny rozlišují (zadání chtělo navy pro všechny, Tom zvolil navy základ + barvu hrdiny).
- **Jen animace, které hra používá** (klid, chůze, útok, schopnost, zásah, smrt; kůň klid, krok, cval, zásah, pád). Úskok, vrhací nože, nabitá a vícenásobná střela, ochranné gesto, plížení, těžký útok, sesednutí a vzepnutí koně až s mechanikou (`napady.md`).
- Zbraně jsou samostatné modely připnuté na kost ruky; každá postava se staví skriptem v repozitáři, aby šla kdykoli postavit znovu.
- **Kněz má hůl a útočí na dálku** (Tom: „měl bych hůl a udělal ho ranged, než palcát“): zlaté světlo z hole na 6 m. Styl kněze Tom schválil („skvělý“).
- Rozšířené zadání (rig, kontrola kvality, prezentace, postup po etapách) platí se stejnými pravidly. Odchylky: herní síť postavy je jedna (díly jsou ve stavěcím skriptu, ne jako samostatné objekty) a formát je GLB; společná sestava všech pěti tříd (lineup) až budou hotové všechny.

## 30.10.2026 – Výcvik ve hře
- **Výcvik je interaktivní, ne demo:** v první bitvě panel krok po kroku řekne, co udělat (výběr, rozkaz pravým, pauza, útok na skupinu, schopnost, H, velitelé), a krok skončí, až to hráč udělá. Nic neblokuje, jde přeskočit, po dokončení se už neukáže (na úvodní obrazovce „Výcvik znovu“). Kroky jsou v datech (`vycvik.json`). Důvod: pasivní demo hráči přeskakují a naučí se z něj málo; učení akcí je levnější a funguje v každé bitvě. Tom: onboarding bude součástí hry.
- **Výcvik zastaví bitvu, když se něco děje** (nepřátelé jdou na oddíl, začne boj, velitel chystá schopnost), posune kameru na to místo a poradí, jak zareagovat; karta výcviku je přišpendlená šipkou k tomu, čeho se krok týká. Tom: hráč má vždy vidět, co se děje, a podle výcviku zareagovat.

## 30.10.2026 – Karta hrdiny bez rozkazů; směr odměn
- **Z karty hrdiny pryč text rozkazu, Poslat a ✕**; tlačítko schopnosti ukazuje klávesu. Rozkaz zrušíš klávesou H. Tom: ovládání má v ruce, karta má být přehledná.
- **Směr pasivek a přísah (odměn): interakce mezi hrdiny, která dává smysl, odmění a zároveň je riskantní.** Vzor: Slib odříkání (schopnost má o 1 použití víc, ale kněz hrdinu nesmí léčit). Nové odměny navrhujeme hlavně takto (vazba na jiného hrdinu, síla za omezení, pilíře Velíš rodu a Přísaha má cenu).

## 30.10.2026 – Pravé tlačítko provádí akci
- **Pravé tlačítko vždy provede akci:** rozkaz vybraným hrdinům, cílenou schopnost i rozkaz z tlačítka Poslat. Levé vybírá (a cílení schopnosti potvrzuje taky, pro zvyk z jiných her). Tom: rozkaz pravým a schopnost levým bylo obrácené ovládání, „ux fail“.

## 30.10.2026 – Kamera s pevným úhlem a tvorba map
- **Kamera má pevný úhel podle mapy, bez otáčení.** Úhel, výchozí výřez a hranice posunu jsou v datech scénáře (`camera`). Hráč výřez jen posouvá (WASD, šipky, myš u okraje obrazovky) v hranicích mapy a trochu přibližuje kolečkem. Malé mapy mají výřez úplně pevný (Obrana Lesní vsi). Pravé tlačítko je jen na rozkazy. Tom: s pevnou kamerou víme, kde se hrdinové budou prolínat a co bude vidět; mapy, grafika i testy se dělají pro jeden pohled. Úplně pevný výřez všude ne: bitvy ve fázích jsou dlouhé a hrdinové by byli moc malí.
- **Mapy se skládají z modulárních assetů.** Claude dělá kit assetů (from scratch v Blenderu, ve stylu rytíře), kostru mapy (řeka, přechody, lesy, skupinky nepřátel, kamera v datech; z ní vygenerovaná scéna) a nástroj, který zapíše blokující assety (skupina Překážky) do dat scénáře. Tom rozmísťuje assety a dělá vzhled mapy v editoru Godotu. Dekorace jednotky neblokují. Hotové balíky (Kenney, Quaternius, Synty) jsou záloha, kdyby vlastní kit nestačil (napady.md).

## 30.10.2026 – Schopnosti 3× a ovládání podle zvyklostí RTS
- **Každá schopnost má 3 použití za bitvu** (Požehnání a Nájezd se nabíjejí 20 s, Výzva 15 s, Salva 12 s, Úder 15 s). Tom: bitva ve fázích byla moc těžká, nepřešel ani první bitvu. Automatický velitel vyhrával, protože schopnosti používá dokonale, takže balanc „se schopnostmi“ je pro člověka horní mez.
- **Ovládání podle zvyklostí RTS:** klik na hrdinu vybere jen jeho, v bitvě se hrdinové netahají, Ctrl+A vybere všechny, druhý klik na kartu natočí kameru, pod kurzorem náhled, co udělá pravé tlačítko, rozkaz ke spojenci jen při kliku přímo na něj. Tom: nešlo odznačit celý oddíl a často misclickoval. Ovládání jen z karet zatím ne: výběr na bojišti je zvyklost žánru; rozhodne se po dalším hraní.
- Prolínání na mostě je spíš věc mapy (úzký most), ne pohybu (Tom).

## 29.10.2026 – Bitva ve fázích, méně nepřátel, schopnosti bez slávy
- **Polovina nepřátel a v každé bitvě velitel:** běžná bitva 7–8 nepřátel, elita 9, boss 9, obrana 12 ve 3 vlnách po 4. Tom: moc nepřátel dělalo shluky na jednom místě a jednotky se do sebe prolínaly; méně, ale významnějších postav.
- **Bitva ve fázích:** nepřátelé stojí ve skupinkách (u mostu stráž, na břehu střelci, dál tábor) a skupinka se probudí, až se hrdinové přiblíží, až ji někdo zasáhne, nebo když se bojuje kousek od ní. Rozestavení před bitvou zůstává jen v obraně; ostatní bitvy začínají v pauze. Tom: „kdyby to bylo ve fázích, kdy přejdu most, najdu 2 strážce, přijdu do kempu, bude tam zbytek“.
- **Nejvýš 3 pěší útočí na jednoho hrdinu**, ostatní čekají stranou; těla se odtlačují. Proti shlukům a prolínání.
- **Schopnosti mají pevný počet použití za bitvu a nabíjení, slávou se nekupují:** Výzva 3× (15 s), Salva 3× (12 s), Úder ze stínu 2× (15 s), Nájezd 1× (omráčí, nadělá paseku), Požehnání 1×. Tom: hrdinové mají v bitvě ve fázích převahu, takže omezené schopnosti dávají rozhodnutím váhu a nejde se po každé skupince znovu doléčit.
- **Kněz léčí sám jen v boji** (bdělý nepřítel do 10 m), ne mezi skupinkami.
- **Sláva zůstává pro kroniku, události a porušení přísahy**, v bitvě už není měnou. Přísaha Slib chudoby (dřív za slávu) je teď Slib odříkání: +1 použití schopnosti, ale kněz hrdinu neléčí (pilíř Přísaha má cenu).
- **Velitelé** (Pálič Vok, Ostrostřelec Jíra, Setník Bořivoj, Hejtman Kuno) mají schopnost, kterou ohlásí textem a červeným kruhem; hráč má čas uhnout, nebo ji přerušit omráčením (Nájezd). Dává smysl reagovat v reálném čase.
- Obtížnost scénáře se ladí násobky `foe_hp` a `foe_dmg` (méně nepřátel, ale silnějších).

## 29.10.2026 – Bitva v reálném čase s pauzou
- **Rozkazy jdou dávat kdykoli**, i během bitvy: výběr hrdinů (klik, Shift) a pravé tlačítko na místo, nepřítele nebo spojence. Tom: hráč musí reagovat na to, co dělá nepřítel; má jen jeden pokus a prohra kvůli tomu, že nepřítel udělal něco jiného, než čekal, by ho naštvala.
- **Pauza na mezerníku** kdykoli (čas stojí, rozkazy a schopnosti jdou dál). Bez pauzy by rozhodovala rychlost klikání, ne úsudek. Zpomalení času nezavádíme.
- **Signál jako omezený zdroj zrušen** (nahrazuje rozhodnutí o signálu z dnešního dne níž).
- Další krok: nepřítel musí být čitelný a zajímavý (viditelné úmysly, vůdce, který mění plán), aby reagování mělo smysl; balanc pro hráče s plnou kontrolou podle playtestu.

## 29.10.2026 – Rozkazy místo tras a výchozího chování
- **Hrdina jedná podle rozkazu hráče:** na místo (dojde a drží ho), na skupinu nepřátel (jde po celé skupině, i když se hýbe) nebo ke spojenci (zůstane s ním). Bez rozkazu a po splnění rozkazu drží místo a brání se tomu, kdo přijde. Před bitvou hra varuje, kdo rozkaz nemá. Tom: „řídil bych se hlavně tím, kam uživatel vyšle svoje hrdiny; předejdeme tím bugům, kdy jednotky nebudou nic dělat“.
- **Zrušeno:** trasy, výchozí chování tříd (Drží frontu, Léčí frontu…), postup oddílu v útoku a obranný obvod. Typ bitvy mění jen nepřítele (útok: drží pozice, střet: jde proti vám, obrana: vlny).
- **Signál zůstává a dostal úkol:** zastaví čas a jen při něm jde rozkazy během bitvy měnit. V tutoriálu se to vysvětlí. Tím padá otázka z 29.10., jestli signál vymazat.
- Zůstává: schopnosti, Do boje!, léčení kněze, přísahy (Nikdy neustoupí: rozkaz k ústupu při signálu přísahu poruší; Přísaha pomsty: dokud žije viník, jde po něm a rozkaz neposlechne).

## 29.10.2026 – Oprava obrany
- V obraně hrdinové pomáhají každému z oddílu, s kým nepřítel bojuje (i kousek za hranicí obrany), a nepřítele, který se drží stranou, jdou po chvíli dorazit. Mezi vlnami stojí na místech a lišta ukazuje odpočet další vlny. Tom: hrdinové se v obraně nehýbali a v jednu chvíli se zastavili úplně.

## 29.10.2026 – Ragdoll a postoj rytíře
- **Padlí padají jako ragdoll** (fyzika): hrdinové s fyzikálními kostmi, nepřátelé jako tuhé tělo. Těla zůstávají ležet na bojišti. Tom chtěl, aby smrt vypadala opravdově (pilíř Smrt má váhu).
- **Rytíř drží paže u těla** ve všech animacích; stál v A-póze kostry jako „Y“.

## 29.10.2026 – Obrana a animace boje
- **Obrana:** nepřítel přichází ve vlnách, oddíl brání společné místo (do 7 m od něj), nikdo nevybíhá sám. Morálka nepřítele se nezlomí, dokud přicházejí vlny. První obranná mapa: Obrana Lesní vsi (3 vlny).
- **Animace boje hrdinů** podle třídy: tank a jezdec seknutí mečem, kněz palcátem, asasín bodnutí dýkou, lučištník výstřel z luku; schopnost (Výzva, Požehnání = zvednuté paže), zásah, smrt (hrdina padne a leží). Zbraně v ruce jsou zatím zástupné.
- Po bitvě se hrdina doléčí o 30 % (bylo 20 %) a tábory jsou na mapě častější; auto-hraní běhu s Lesní vsí bez toho vyhrávalo jen 1 z 20.

## 29.10.2026 – Typ bitvy řídí chování oddílu
- **Výchozí chování se řídí typem bitvy:** útok (nepřítel drží pozice, oddíl postupuje k cíli a k nepříteli), střet (oba jdou proti sobě, oddíl čeká), obrana (držíte místo; zatím jako střet, první obranná mapa přijde). Důvod: chování „reaguj na toho, kdo přijde“ proti nepříteli na pozici vedlo k patu.
- **Pak instrukce pro hrdiny** (úkoly), společné pro všechny typy bitev, případně zvlášť pro typ. Až po typech bitev.
- **Požehnání je mířené** (kruh 4 m do 10 m od kněze), léčení kněze dosáhne na 9 m.
- **Signál** zůstává do playtestu s hráčem mimo nás; když ho nepoužije, vymažeme ho (Tom ho nepoužil ani jednou).
- Pasivky a přísahy dostanou synergii (podle třídy, mezi hrdiny, s úkolem); kněz „Nikdy neustoupí“ nepotřebuje.

## 29.10.2026 – Mapa aktu (2.1)
- **Zranění se nesou mezi bitvami** (po bitvě +20 % zdraví samo, tábor vyléčí vše). Mění pravidlo zkušebního běhu, že se zranění vyléčí; jinak by tábor neměl smysl.
- **Kovář odložen**, dokud nebude výbava.
- **Běh končí, až padnou všichni** v jedné bitvě (ústup řešíme v 2.6).
- Elita: odměna 2 ze 4 nabídek. Události: rozhodnutí s cenou (sláva, zranění, přísaha, uprchlíci, kteří se vrátí u bosse). Tábor jen odpočinek.
- Hrdinové po zlomení morálky dobojují sami, když hráč 25 s nedá Do boje! (pojistka proti patu).

## 29.10.2026 – Struktura hry
- **Běh → 3 akty → 7 pater → uzly.** Akt = jedna mapa s bossem nahoře; na každém patře hráč navštíví jeden uzel (bitva, elita, událost, tábor, boss). Po bossovi následuje další akt, po bossovi 3. aktu je běh vyhraný.
- **Zánik oddílu ukončí celý běh**, další začíná od aktu 1 (žádné opakování aktu). Padlý hrdina běh neukončí (nástupce). Mezi běhy jen meta progrese do šířky (síň předků, odemčené rody), ne do síly.
- Lore je kulisa, ne jednotka postupu. Diagram: `docs/struktura-hry.md`.

## 29.10.2026 – Brána 1: pokračujeme
- **Model hry potvrzen, stavíme fázi 2.** Tom: o každé odměně vážně uvažoval, běh působí skvěle.
- Playtest s hráčem mimo nás (krok 1.8) zůstává otevřený a doplní se během fáze 2; jeho výsledek může model ještě korigovat.
- Větev `prapor-asasin` (bitva na hrdiny + zkušební běh) sloučena do `main`.

## 29.10.2026 – Po playtestu zkušebního běhu
- **Schopnost navíc za slávu jen jednou za bitvu na hrdinu** (`glory.extra_uses_max`). Důvod: neomezená použití za slávu dělala z Požehnání nekonečné léčení.
- **Nabíjení schopnosti** (`cooldown` v datech schopnosti): Požehnání 20 s, ostatní zatím bez nabíjení.
- **Do další bitvy běhu si rod nese nejvýš 50 slávy** (`glory.carry_max`).
- **Kněz pomáhá v boji**, když nikdo v jeho dosahu nepotřebuje léčit (léčí dál, couvne pod polovinou zdraví). Oddíl nechodí za asasínem, který se toulá sám.

## 28.10.2026 – Zkušební běh
- **Nástupce nastoupí za každého padlého** (stejná třída, nové jméno, bez pasivek). Smrt tedy stojí získané pasivky a příběh hrdiny, ne místo v sestavě. Běh končí, až padnou všichni v jedné bitvě.
- **Přísaha padlého** přechází na hrdinu bez přísahy podle volby hráče, nebo zanikne. Porušená přísaha po bitvě zmizí.
- **Vůdce nepřátel:** když padne, morálka jeho oddílu se zlomí. Závěrečná bitva má úkol „Hejtman Kuno padne“.
- **Uprchlíci se vrátí** v závěrečné bitvě (u vůdce).
- Hra startuje do menu (Zkušební běh / Volná bitva).

## 28.10.2026 – Pasivky a přísahy
- **15 pasivek** (2–3 na třídu + Veterán a Mstitel pro kohokoli) a **3 přísahy** (Nikdy neustoupí, Přísaha pomsty, Slib chudoby). Pasivky jsou čitelné efekty a obohacují mířené schopnosti (Ohnivá salva, Drtivý nájezd, Druhý nájezd), pohyb hrdiny nemění.
- **Získávají se po bitvě volbou 1 ze 3** (pasivka nebo přísaha pro konkrétního hrdinu). Hrdina má nejvýš 1 přísahu.
- Do zkušebního běhu jdou všechny. Do té doby je jde zapnout na zkoušku v rozestavení.
- Playtest bitvy na hrdiny: Tomovi se líbí mířené schopnosti (Salva, Nájezd s omráčením). Další schopnosti a pasivky mají stavět na mířeném rozhodnutí.

## 28.10.2026 – Rody a hrdinové před pasivkami
- **Nejdřív rody a hrdinové, pak pasivky a jejich bonusy.**
- **Hrdina je konkrétní postava** (jméno, třída, povaha), ne jen třída. Když padne, nastoupí nástupce a může zdědit jeho přísahu.
- **Na zkušební běh jeden rod (Vlk).** Druhý (Medvěd) až bude běh fungovat. Náčrt rodů: Vlk 5 vyvážených, Medvěd 4 odolnější s berserkrem, Sokol 6 lehčích se sokolníkem.
- Návrh Rodu Vlka a jeho hrdinů je v dokumentu „Rod Vlka a jeho hrdinové“ (ke schválení).

## 28.10.2026 – Změna směru: hrdinové a jejich schopnosti místo praporu
- **Nové pilíře:** (1) Velíš rodu: rod určuje, s kým a jak bojuješ, v bitvě ovládáš jeho hrdiny. (2) Přísaha má cenu. (3) Smrt má váhu: padlí zůstávají padlí a odkazují nástupcům. (4) Každý run je příběh rodu. Pilíř „Prapor je srdce oddílu“ je zrušený.
- **Z bitvy mizí** aura praporu, nositel praporu, pokřiky a postoje. Důvod (Tom, po playtestu): prapor byl jediné, co drželo jednotky naživu, hráč ztrácel kontrolu a bitva byla nepředvídatelná; simulace to potvrzovala (výsledky 0/40 nebo 40/40, smrt nositele rozhodovala).
- **Žádné bonusy pro celý oddíl v bitvě.** Hráč se v bitvě soustředí jen na hrdiny.
- **Hrdina:** pevné výchozí chování podle třídy, jedna aktivní schopnost na kartě s počtem použití za bitvu (obnova po bitvě). Později až 3 sloty na schopnosti, odemykají se během běhu.
- **Pasivky** dostávají hrdinové jako odměny na mapě běhu. **Přísahy** jsou zvláštní druh pasivky: silnější, ale s omezením. Pasivky mají být čitelné efekty, pohyb hrdiny mění jen výjimečně.
- **Sláva** zůstává jako společná rezerva rodu: plní se činy hrdinů, utratí se za použití schopnosti navíc u kteréhokoli hrdiny. Zaznamenává se, kdo slávu přinesl (kronika).
- **Rod** zůstává jako sestava: jiní hrdinové, jejich velikost, velikost skupiny. Bonusy rodu jsou zapečené přímo v hodnotách hrdinů, ne jako zvláštní bonus v bitvě.
- **Zůstává:** signály, povel Do boje!, morálka nepřátel, trasy, nepřátelé na pozicích.
- **Odloženo na zkušební běh (1.7):** obnova silných schopností až v táboře, přenos slávy mezi bitvami, prapor jako symbol nebo příběh.

## 28.10.2026 – Postoje podle třídy, nepřátelé na pozicích, nové UI
- **Postoje podle třídy** (data u třídy): tank Stát pevně / Krýt prapor / Prorazit, kněz Léčit frontu / U praporu, lučištník Ostřelovat / U praporu, jezdec Výpad / Záloha, asasín Lovit střelce / Číhat. Důvod: obecné postoje v automatické bitvě nedávaly smysl (Tom).
- **Nepřátelé na Brodu drží pozice** 30 s: lapkové a kopiníci brody, střelci břeh a střílí přes řeku. Zasažený pěšák vyrazí i se skupinou. Důvod: aby se vyplatilo jít na nepřítele a rozdělit oddíl.
- **Nové UI (zástupné, Tom převezme):** lišta velení nahoře, karty rytířů dole, malý deník vpravo nahoře, ikonky stavu nad hlavami a na kartách. Ikonky kreslené vektorově v kódu.

## 28.10.2026 – Druhá mapa Brod a les
- **Mapa A „Brod a les“:** dva brody po stranách (zpomalí), úzká lávka uprostřed, za ní les se stezkou, nepřátelé ze dvou stran. Důvod: ověřit jednotky a jejich chování mimo most, rozdělení oddílu a trasy.
- **Trasy:** kreslení čarou zjednodušenou na nejvýš 4 body, jen v rozestavení. Na trase rytíř bojuje jen s tím, kdo mu vstoupí do cesty. Rytíř s přísahou Nikdy neustoupí nemá trasu zpět.
- **Nový nepřítel kopiník** (2× poškození proti jízdě, Fanatik). **Vlastnosti nepřátel** v datech: Zoufalec, Fanatik, Zbabělec.
- **Asasína les nezpomaluje.** Jezdec je jízda (kopí proti němu).
- **Zjištění:** na Brodu zatím nejlíp vychází sevřená obrana uprostřed s knězem jako nositelem; nepřátelé jdou k nám, takže trasy nejsou nutné. Další krok: nepřátelé drží pozice.

## 28.10.2026 – Zkušební běh před Bránou 1
- **Před Bránou 1 postavíme zkušební běh:** 3 bitvy (Most → druhá mapa → závěrečná bitva s vůdcem), mezi nimi odměna 1 ze 3, padlí zůstanou mrtví, dědictví přísahy, uprchlíci se vrátí v závěrečné bitvě, kronika rodu na konci. Důvod: háček hry je vidět až mezi bitvami, jedna bitva neodpoví, jestli hra jako celek dává smysl.
- **Pořadí:** druhá mapa s trasami a vlastnostmi nepřátel → postoje na míru třídám → zkušební běh → playtest (Tom + hráč mimo nás) → Brána 1.
- **Podmíněné instrukce až podle playtestu**, jen když postoje na míru nestačí.
- Mimo zkušební běh: výběr rodu, meta progrese, ukládání, finální grafika.

## 28.10.2026 – Morálka a dobojování
- **Morálka nepřátel:** po ztrátě 70 % se nepřítel zlomí. Reakce podle typu jednotky: pěšáci zoufale dobojují (silnější útok), střelci utečou z bojiště. Důvod: bitva nekončí naháněním posledních nepřátel a dává smysl (bitvy se rozhodovaly útěkem).
- **Povel Do boje!:** jednorázový, objeví se po zlomení morálky, všichni rytíři opustí postoje a dobojují (i tank se Stát pevně, útok vpřed není ústup).
- **Pojistka dobojování:** když je síla jedné strany pod 15 % druhé a morálka se nezlomila, rytíři dobojují sami a hra se zrychlí na 2×.
- **Ústup s praporem** a otázka, jestli prohraná bitva končí run, se řeší ve fázi 2 (stavba runu). Platí zatím: prohra = ztráty, ne konec runu.

## 28.10.2026 – Nikdo nestojí bez práce, postoje na míru třídám
- **Rytíř v Držet pozici bez cíle jde pomoct nejbližšímu bojujícímu spolubojovníkovi.** Důvod: na konci bitvy stáli rytíři daleko od sebe a nic nedělali. Tank s přísahou Nikdy neustoupí stojí dál (otevřená otázka pro Toma).
- **Směr: postoje na míru třídám** (2 na třídu, třetí jako odměna v runu), např. jezdec Výpad/Záloha, asasín Lovit střelce/Číhat. Až po druhé mapě.
- **Pořadí:** oprava nečinnosti → druhá mapa s trasami → doplnit zážitek → Brána 1 (dává hra smysl?).

## 28.10.2026 – Prapor, jádro tříd a opakování bitev
- **Bitvy se neopakují.** Žádné opakování po prohře, žádné vracení času, žádné cvičiště. Prohra v runu znamená ztráty (padlí rytíři, propadlá odměna, ústup), ne nutně konec runu; přesná pravidla ve fázi 2. Tlačítka „Znovu stejně“ a „Nové rozestavení“ zůstávají jen v prototypu pro playtesty.
- **Hloubka rozhodnutí přes informace o nepříteli:** hráč před bitvou uvidí, kudy nepřátelé půjdou a jaké mají podmínky (stejný slovník jako instrukce hráče). Pojistky proti „hádance s jedním řešením“: trochu náhody v boji, podmínky nepřátel jako odhalovaná informace (průzkum, fáze 2).
- **Prapor nese kterákoli třída, volí se v rozestavení a během bitvy se nepředává.** Padlý prapor dál někdo zvedne (přednostně postoj Chránit prapor, který to má v popisu).
- **Efekt praporu určuje třída nositele:** tank −15 % zranění v auře, kněz léčí v auře, lučištník aura 7 m, jezdec +25 % rychlost v auře, asasín aura 4 m a +30 % útok. Postih za nošení není; cenou je, že rytíř dělá svou práci jinak.
- **Nositel nemá postoj Chránit prapor.**
- **Praporečník jako třída zaniká, místo něj asasín** (rychlý, křehký, přednostně jde po střelcích).
- **Jádro tříd je pevné: tank, kněz, lučištník, jezdec, asasín.** Mění se jen po úvaze a zápisu sem.
- **Do budoucna:** každý hrdina si najímá vlastní jednotky; prapor nese vždy hrdina, nikdy najatý voják (nápad, fáze 2+).
- Plán dalších kroků: trasy s druhou mapou (1.5), pak podmíněné instrukce a viditelné úmysly nepřátel (1.7).

## 28.10.2026 – Po prvním playtestu
- **Přísaha určuje povolené postoje** (data `forbidden_postures`, `posture_names`). Důvod: postoj „Držet pozici“ vracel rytíře na místo, což byl skrytý ústup a porušení přísahy, o kterém hra nevěděla.
- **„Nikdy neustoupí“ = varianta A:** rytíř smí Útočný a „Stát pevně“ (bojuje s tím, co přijde, nikam se nevrací), Chránit prapor má zakázaný. Porušit přísahu jde jen vědomým rozkazem při signálu. Varianta B („Jen vpřed“) je v `napady.md` jako budoucí přísaha.
- **Ovládání:** drag & drop rytířů s výběrem podle postavy na obrazovce; kamera WASD/šipky a pravé tlačítko; signál na mezerník (klávesa S patří kameře).
- **Netestovaný kód se nepushuje**, na Tomův počítač jde jako patch.

## 28.10.2026 – Prototyp v Godotu
- **Godot 4.7.2** (verze na Tomově počítači). Repozitář `tomaspatolan-bit/roguelike`, práce na větvích.
- **Testy běží na Tomově počítači přes Blender MCP**, protože v cloudu Godot stáhnout nejde. Postup v `CLAUDE.md`.
- **Obsah jako JSON** v `data/` (jednotky, rod Vlka, scénář). Simulace bitvy oddělená od scény, aby šla testovat bez okna.
- **Barva role přes řádek palety** (shader `knight_palette.gdshader`): jeden model rytíře pro všechny role.

## 28.10.2026 – Tým a engine
- **Tým:** Tom + Claude. Tom = ředitel, designér, tester, art direction, business. Claude = kód, data a obsah, simulace balancu, technická práce v Blenderu, dokumentace a plánování.
- **Engine: Godot 4** (místo Unrealu). Důvod: scény i skripty jsou čitelný text, takže Claude může projekt přímo upravovat, testovat a hlídat. Model rytíře jde do Godotu přes `SK_Knight.glb`.
- **Pracovní paměť:** `CLAUDE.md`, `docs/stav.md` (aktuální sprint) a tento deník. Bez zápisu rozhodnutí neexistuje.

## 26.10.2026 – Grafika a pipeline
- Stylizovaný low-poly rytíř z tuhých dílů, paletová textura s řádky pro role, kostra s 27 kostmi. Herní síť ~5 400 trojúhelníků, LOD1 ~2 200.
- Steam: obsah vytvořený AI (grafika, texty, zvuk) se musí uvést na stránce hry; AI nástroje pro kód a vývoj se neuvádějí.

## 25.10.2026 – Koncept a bitva
- Háček: rod → prapor → přísahy rytířů, padlí odkazují přísahy a výbavu nástupcům.
- Bitva: hybrid. Příprava (rozestavení, postoje) + bitva běží sama + pokřiky praporu za slávu (bez zastavení času) + 1–2 signály praporu (zastavení času). Pravidla „když–pak“ jen pokud prototyp ukáže potřebu.
- Pilíře: velíš rodu, ne vojákovi · prapor je srdce oddílu · přísaha má cenu · každý run je příběh rodu.
- Webové demo „Most přes řeku“: bez pokřiků se prohrává, s nimi vyhrává. Zjištění: útočný postoj vede ke ztrátám mimo auru praporu; střelci + kněz můžou vytvořit pat.
