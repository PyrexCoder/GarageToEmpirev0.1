# Art — code-built models (Phase 8)

Every facility, station, decor item, the delivery van and all 15 products are real part-based
models built in Luau (`src/server/Art`). At boot `ArtLibrary.Install()` puts them where the game
already looks for models; anything you've placed in those folders yourself is kept and wins.

| Folder | Models | Builder |
|---|---|---|
| `ServerStorage/PlayerFacilityModels` | Garage, Storage Unit, Warehouse, HQ | `Art/Facilities.lua` |
| `ServerStorage/StationModels` | Shelf, Shelf_2 (Metal), Shelf_3 (Pallet Rack), PackingTable, Desk, OpsComputer, RingLight, Conveyor, ServerRack | `Art/Stations.lua` |
| `ServerStorage/StationModels` | PottedPlant, Palm, Poster, Couch, Rug, NeonSign, NeonStrip, GoldPlant | `Art/Decor.lua` |
| `ReplicatedStorage/Vehicles` | DeliveryVan, DeliveryVanVIP | `Art/Vehicles.lua` |
| `ReplicatedStorage/ProductModels` | one per SKU id | `Art/Products.lua` |

**Keep them in the place (to look at or edit in Studio):** with Studio *not* playing, run in the
command bar:
```
require(game.ServerScriptService.Art.ArtLibrary).Install({ replace = true })
```
Generated models carry `GeneratedArt = true`; `replace` only swaps those. To hand-edit one,
remove its `GeneratedArt` attribute so later bakes leave it alone.

## Style
Clean, bright, modern startup. Soft white (`Kit.WHITE`), light oak (`Kit.WOOD`), matte black
(`Kit.BLACK`), one accent — the UI blue (`Kit.ACCENT`) — used sparingly (Dock, sign glow, screens,
pallet beams, LEDs, a stripe or pillow). Real proportions: 1 m ≈ 3 studs (a character is ~5.5).
Palette and part helpers live in `Art/ArtKit.lua`. Decorative pieces use `Kit.deco` (no collision,
not raycast, so the camera and clicks pass through).

## Contracts (don't break these when editing)
- **Pivots:** set with `Kit.setPivot` / `Kit.finish`, which sets `PrimaryPart.PivotOffset` — Roblox
  ignores `WorldPivot` when a model has a PrimaryPart. The preview tool warns if a pivot is off.
- **Facilities:** pivot at base centre, open front facing −Z; `BuildArea` (cols×4 × rows×4,
  top y = 1.2); `Dock` on the BuildArea's front edge; `Wall…` parts take wall paint (nothing else
  is named Wall… or Sign); `Sign` with a `BrandGui` SurfaceGui on its Front face; `EntryPoint`,
  `VanDock` (on the apron), `VanSpawn` Attachments on `Floor`. Wall dressing stays inside the
  4-stud margin around the grid.
- **Stations:** footprint = catalog cells × 4 studs (x by z at rotation 0), pivot at base centre.
  Shelves need `Board1`–`Board3` and are open on ±X. Conveyor runs along Z with `Paint = "status"`
  lights; `Conveyor_Junction` is used where a chain turns or branches. Colourable decor tags its
  fabric parts `Paint = "fabric"`. Desk chair at z = −1.6, seat top y ≈ 2
  (seated staff). OpsComputer gets its prompt on the PrimaryPart.
- **Van:** pivot on the ground under its centre, nose −Z; body panels `Paint = "body"`; a `Sign`
  part per side (brand on the Front face).
- **Products:** face −X; pivot 0.4 × the largest side above the base (they're scaled to the
  shelf box size and land flush on the board).

## Previews without Studio
`tools/artpreview/run.py` runs the builders under a small Roblox mock and renders PNGs
(`tools/artpreview/out/`, git-ignored). Needs the `luau` CLI (`LUAU=/path/to/luau`) and matplotlib.
```
python3 tools/artpreview/run.py Facilities 1 2 3 4
python3 tools/artpreview/run.py Stations Shelf Shelf_2 Shelf_3 Desk --sheet stations
python3 tools/artpreview/run.py Products basic_tshirt hoodie --sheet products
```
The renderer sorts faces roughly, so touching faces sometimes show through; judge shapes and
proportions, not occlusion.

## Screenshot checklist (one group at a time)
1. **Facilities** — DEV Reset save, then DEV Next tier ×3. Per tier: from the road (whole front,
   sign readable), from inside looking at the back wall, and one with a character standing next to
   the Dock for scale. Paint the walls once (Build → Style) to check only the walls change.
2. **Stations** — DEV +$10K, place one of each (Shelf, Packing Table, Desk, Ring Light; Conveyor and
   Server Rack need DEV Next tier). Upgrade a Shelf to Metal, and at Warehouse to Pallet Rack, with
   product on it. Hire someone at the Desk (they should sit in the chair). One wide shot of the
   floor, then close-ups of the Shelf levels side by side and the Desk.
3. **Van** — wait for a van at the Dock (front three-quarter view, sign on the side with a brand
   name set), then DEV Toggle passes for the gold VIP van.
4. **Products** — launch several products (DEV +$10K, DEV Next tier for higher ones) and shoot a
   stocked Shelf up close from the aisle side for each, especially Gaming Chair and Luxury Watch.
5. **Decor** — place one of each (DEV +100 Credits to unlock premium ones), one wide shot.

## Mesh wishlist (most to gain from a real mesh later)
Ordered by how much a modelled mesh would improve them over parts:
1. **Gaming Chair, Office Chair (Desk), Couch** — curved shells, padding and seams; parts read blocky.
2. **Sneakers, Snapback Hat, Hoodie, Jacket** — soft, curved garments; recognisability jumps with real shape.
3. **Delivery van** — rounded body, wheel arches, lights; it's on screen every payout.
4. **Headphones, Smartwatch, Luxury Watch** — small curved products; the band and watch faces want real geometry.
5. **Palm, Snake Plant, Gold Plant trees** — leaves and fronds are flat slabs; meshes (or a few
   textured cards) look far better.
6. **Fragrance bottle, Water Bottle, Candle jar** — fine as cylinders; a bevelled mesh with a label
   texture would polish them.
7. **Ring Light** — the ring is 20 segments; a torus mesh is cleaner and cheaper.
8. **Facilities** — fine as parts; a roof-edge/fascia mesh kit and window frames would add finish.
   Lowest priority since the shapes are rectangular.
