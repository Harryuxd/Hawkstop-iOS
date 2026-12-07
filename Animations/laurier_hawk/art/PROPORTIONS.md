# Head and body proportions

The wing-spread hawk uses the existing artwork with a native Rive rig adjustment:

- Head group `2:1` scales uniformly to `0.74` around the neck anchor at unscaled artboard `(200, 200)`. Its head bone `2:2` is the fourth tendon in the body mesh. The top mesh rows follow this bone through texture coordinate `v=0.43`.
- The mouth mesh belongs to the same head group, keeping its open/close motion registered with the resized face.
- Torso bone `1:30` scales horizontally to `0.9`. The resting shoulder groups sit at local x ±40, keeping the sleeves and wing roots connected to the slimmer torso.
- The whole hawk group scales uniformly to `0.92` around the feet. Compared with the previous wide version, the head is roughly 17% smaller and the body roughly 23% narrower. The shadow is correspondingly narrower.
- The logo remains at its existing central position and original aspect ratio. The hawk stays centered above the streak number.
- The SwiftUI static fallback mirrors the head/body scales and resting cuff positions. Its head and body image masks overlap slightly at the feather collar.

No new image generation or edits to the supplied logo were needed.
