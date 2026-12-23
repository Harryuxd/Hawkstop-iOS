# Laurier Golden Hawk

A Golden Hawk with the real Laurier mascot's broad yellow head, split brow, black wraparound sunglasses, large downward beak, and open smile. The feathered wings, tail, and three-toed feet keep its bird silhouette. Its purple jersey carries the user's supplied Laurier Golden Hawk SVG, imported as native Rive vector paths with the original `#FEBC0F` fill.

`scene.rml` contains the editable rig and the `LaurierHawk` artboard with three state machines: `Idle`, `Wave`, and `Celebrate`. The transparent artwork was generated and edited with the built-in image-generation tool; `art/golden-hawk-mascot-head.png` is the current reference-matched artwork with a blank shirt. A twenty-vertex Rive mesh has separate body, head, and wing bones. The supplied `art/laurier-golden-hawk.svg` is preserved unchanged; `art/laurier-golden-hawk.rml` holds its converted vector paths as a reusable component. The logo follows the body during animation. Both image and logo are embedded in the `.riv`, with no network access, scripts, or fonts required. See [the generation prompt](art/PROMPT.md), [shirt edit notes](art/SHIRT_EDIT.md), and [head edit prompt](art/HEAD_EDIT.md).

From the repository root:

```sh
rive Animations/laurier_hawk --verify
rive inspect Animations/laurier_hawk --summary
rive Animations/laurier_hawk --screenshot --advance=1
rive Animations/laurier_hawk
```

The last command opens the live preview. To update the app's bundled animation:

```sh
rive Animations/laurier_hawk --publish
cp Animations/laurier_hawk/build/laurier_hawk.riv Hawkstop/Resources/Animations/laurier_hawk.riv
```

Publishing locally requires `rive login`. The current workspace plan adds Rive's splash screen to exports. Removing it requires a suitable Rive plan: https://rive.app/pricing.

`spread-wings.rml` adds a separate `LaurierHawkSpread` artboard and `Spread Wings` state machine. Its four-second loop starts with both wings down, performs repeated bird-like upstrokes and downstrokes with a small body bob, and returns to rest. Shared shoulder controls move the skinned sleeves and wing roots together. The head uses a 74% scale, the torso a 90% width, and the whole hawk a 92% scale, making both head and body smaller. Three loose golden feathers drift and tumble down during the wingbeats. The exact logo stays centered, and the beak animation remains active. The original three modes remain available. See [the rig notes and layer prompts](art/SPREAD_WINGS.md), [beak animation notes](art/BEAK_ANIMATION.md), and [proportion settings](art/PROPORTIONS.md).

The iOS app uses the concurrency API in RiveRuntime 6.31.0 or later. `LaurierHawkView(mood: .spreadWings)` appears in the daily streak celebration, with its symmetrical body centered over the number. The component also exposes `.idle`, `.wave`, and `.celebrate`, pauses in inactive scenes, and displays a static pose for Reduce Motion, loading, or failure. The new mode's static pose has both wings down. Its SwiftUI preview shows all four modes.

## Weekly progression

The new transparent rig parts in `art/` were generated with Imagegen from the revised eight-pose Midas sheet. The egg, cap, shell, chick head, feathered body and wing are individual 512 × 512 atlas cells. The copies named `midas-*.png` in the app also support static sharing and Reduce Motion.

| First week | Artboard | State machine |
| --- | --- | --- |
| 1 | Egg | Grow |
| 2 | Crack | Grow |
| 3 | Hatch | Grow |
| 4 | Baby | Grow, GrowFast at 6 |
| 8 | Flight | Grow, GrowFast at 10 |
| 12 | LaurierHawkSpread | Jersey, JerseyFast at 15 |
| 18 | LaurierHawkSpread | YoungAdult, YoungAdultFast at 21 |
| 24 | LaurierHawkSpread | FullFlight |

Use `rive . --artboard=Hatch` from this directory to preview the hatchling. Run `rive . --publish=local` and copy `build/laurier_hawk.riv` into `Hawkstop/Resources/Animations/` after changes.

To review all stages on the iOS Debug build, use launch arguments `-HawkstopShowStreak YES -HawkstopMidasGallery YES`. For a single week, replace the gallery flag with `-HawkstopPreviewWeek 12`. These arguments only select the preview. Normal weekly login rules still apply.
