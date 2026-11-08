# Bucket list verification — November 6, 2026

- Xcode simulator build: passed with no errors or warnings in the final build.
- Catalog: 100 experiences available to Waterloo students and 100 to Brantford students. Each list contains 25 experiences in each suggested year. 50 experiences are shared and have one completion record; 50 more are local to each campus, giving 150 distinct IDs and titles.
- Assets: all 150 records resolve to one of 48 bundled, credited images. Source and rights notes are separate from the content evidence manifest.
- Runtime: both campus menus display 100; completing a shared experience updates both lists to 1/100. Undo returns both to zero. Test completion was undone.
- Migration: tested on the iPhone SE simulator with backed-up files. Real progress and a retired memory survive, exact legacy synthetic starter data is excluded, a replacement experience starts incomplete and the original legacy file remains unchanged. Original simulator files were restored after the check.
- Search: “Wilf” returns the dip, trivia and farewell meal (three results).
- Journey: Year 1 and Year 2 display 0/25; chapters use the selected campus and respect filters.
- Detail: the actual selected item image fills the backdrop through the same PosterDetailBackdrop used by events. Wilf’s dip and Brantford Orientation were visually inspected. Close, scroll and pull-down dismissal work. The native memory editor opens and cancels without changing its fields.
- Event regression: an existing Home event still opens and closes using the shared presentation.
- Layout: visually checked at the regular size on iPhone 17 and iPhone SE (375 pt, iOS 18). Dark Mode and the largest accessibility text size were inspected; the header and cards switch to vertical layouts so titles and metadata wrap. Simulator appearance and type-size preferences were restored, and the additionally booted SE was shut down.
- Home rows and bucket rows use the same card-surface modifier. Home carousel cards, Home rows and bucket rows use the shared Font Awesome location-dot glyph; bucket detail metadata uses the same Font Awesome symbol.
- `git diff --check`: passed.

Provisional design score: 9/10. Complete a real-device VoiceOver flow and Accessibility Inspector audit before calling the accessibility review complete. No physical-device or assistive-technology certification is implied by these simulator checks.
