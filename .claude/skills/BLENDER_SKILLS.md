# Blender skilly (převzaté)

Výběr 21 skillů a sdílených referencí z balíku [arjun988/blender-skills](https://github.com/arjun988/blender-skills) (commit `7b6c2b1`, licence MIT, viz `LICENSE-blender-skills`). Převzato 11. 12. 2026 na Tomovo přání, aby měl Claude v Blenderu po ruce ověřené postupy technical artu.

## Co je tu a proč

| Oblast | Skilly | Proč pro Oathline |
| --- | --- | --- |
| Postavy, kůň, rig, animace | `character-artist`, `creature-artist`, `rigging`, `animation` | modely hrdinů a lapků, kůň, odložené animace a kombo |
| Styl a světlo | `lowpoly-style`, `stylized-style`, `lighting`, `lookdev` | stylizovaný low-poly, dioráma, ráno a odpoledne |
| Prostředí | `environment-artist`, `vegetation-artist`, `prop-artist`, `set-dressing`, `scene-assembly`, `historical-worlds` | sjednocení zbylých map, středověké reálie |
| Export a výkon | `godot-export`, `export-pipeline`, `lod-pipeline`, `asset-optimization` | GLB do Godotu, počet vykreslení, LOD |
| Řízení a kontrola | `blender-director`, `qa-review`, `genre-strategy-sim` | plán práce, kontrola před exportem, kamera taktické hry |
| Sdílené | `references/` | rozpočty polygonů, kontrolní seznamy, shoda s referencí |

**Vynechané:** `meshy-3d` (posílá obrázky placenému cizímu API a potřebuje klíč), žánry a styly mimo směr hry (horror, PS1 a retro, manga, anime, voxel, sci-fi a další) a disciplíny, které nepoužíváme (sochání, retopologie, UV a textury, simulace látek a fyziky, export do Unity a Unrealu). Rozhodovací strom v `blender-director` je odkazuje taky; ty tu nejsou.

## Co má přednost

Skilly jsou obecné. Kde se liší od projektu, **platí `docs/context/grafika.md` a `CLAUDE.md`**:

- **Materiál:** jedna paletová textura v2 (řádek = role, sloupec = materiál) a ORM, ne PBR textury a UV rozbalování z `materials` a `texture-workflow`.
- **Stavba:** postavy se staví skriptem ze stavebnice `art/tools/char_kit.py` a těla `art/chars/hero_body.py`, ne ručním modelováním. Každý model musí jít postavit znovu ze skriptu v repu.
- **Názvy:** `SK_` (skinnutá postava), `SM_` (statická síť, zbraně), `A_` (animace), kostra `Armature` a `Armature_Horse`. Předpona `COL_` a jiné konvence z `references/naming-conventions.md` se nepoužívají.
- **Export:** `char_kit.export_glb`, skelet `Armature` vždy ve výběru se sítí (jinak GLB nemá akce), GLB i `.import` do commitu.
- **MCP:** na Tomově PC běží oficiální Blender MCP (`execute_blender_code`, `get_objects_summary`, `render_viewport_to_path` a další). Skilly píšou o komunitním `blender-mcp` od ahujasid; názvy nástrojů ber z jejich schémat.
- **Animace:** zdrojem je Quaternius UAL (CC0), převod `art/anims/retarget_ual.py`; Mixamo jen na mezery, s ověřenou licencí.
