# Midas proportions

The hatchling uses the small shell cap and a head scale of 0.47. The baby and first flight stages use 0.445 and 0.405. Their torso meshes split at texture coordinate v = 0.54 so only the chest grows taller. The lower row preserves leg length and the point where the feet land. Both wing roots move up with the chest.

The three jersey stages share the following rig.

- Head group `2:1` scales uniformly to 0.66 at the raised neck. The beak mesh moves with the head. Its bone `2:2` is the fourth tendon and controls the top rows through v = 0.43.
- The fifth tendon uses chest bone `6:20` to stretch the jersey vertically by 34% above the waist at y = 267. The lower torso keeps its original proportions. Both bones use a horizontal scale of 0.9.
- A shared parent raises both shoulders 20 units without changing the cuff or wing animation tracks. The supplied crest moves up 13 units and retains its aspect ratio.
- Each wing measures 160 × 138 before the joint folds it. Its pivot stays at (0.075, 0.53) in the sprite. The widest pose spans 390 of the 400 artboard units.
- The SwiftUI fallback mirrors the rig with separate masks for the head, jersey and legs. Update those masks and the wing positions when changing the anchors.
