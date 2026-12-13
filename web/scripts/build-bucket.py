#!/usr/bin/env python3
"""Copies the app's bucket list (Hawkstop/Data/BucketListCatalog.swift) into web/src/data/bucket.json for the web app.

Run from anywhere after editing the catalog: python3 web/scripts/build-bucket.py
"""
import json
import pathlib
import re
import subprocess

ROOT = pathlib.Path(__file__).resolve().parents[2]
SOURCE = ROOT / "Hawkstop/Data/BucketListCatalog.swift"
OUTPUT = ROOT / "web/src/data/bucket.json"
PHOTOS = ROOT / "Hawkstop/Data/BucketPhotography.swift"
ASSETS = ROOT / "Hawkstop/Assets.xcassets/BucketList"
PHOTO_OUT = ROOT / "web/public/bucket"
# Brantford stand-ins the app swaps in for an all-campus item (BucketItem.photo(for:)).
BRANTFORD = {"campus": "brantford_campus", "friends": "brantford_friends", "orientation": "orientation_volunteers",
             "study": "rac_study", "intramural_soccer": "ymca_gym"}

CAMPUS = {"all": "All", "waterloo": "Waterloo", "brantford": "Brantford"}
CATEGORY = {"athletics": "Athletics", "social": "Social & Fun", "academics": "Academics", "food": "Food & Drink", "milestone": "Milestone"}
STRING = r'"((?:[^"\\]|\\.)*)"'


def field(block: str, name: str, pattern: str):
    match = re.search(rf"\b{name}:\s*{pattern}", block)
    return match.group(1) if match else None


def unescape(text):
    return None if text is None else text.replace('\\"', '"').replace("\\\\", "\\")


def photos():
    """photoKey -> (asset name, credit), from BucketPhotography.photos."""
    found = {}
    for key, asset, credit in re.findall(r'"(\w+)": BucketPhoto\(assetName: "(\w+)", caption: "(?:[^"\\]|\\.)*", credit: "((?:[^"\\]|\\.)*)"', PHOTOS.read_text()):
        found[key] = (asset, unescape(credit))
    return found


def export(asset: str) -> None:
    """A 900px JPEG of the app's photo, so the web page doesn't load the full-size originals."""
    out = PHOTO_OUT / f"{asset}.jpg"
    if out.exists():
        return
    folder = ASSETS / f"{asset}.imageset"
    source = next((f for f in folder.iterdir() if f.suffix.lower() in {".jpg", ".jpeg", ".png", ".heic", ".webp"}), None)
    if source:
        PHOTO_OUT.mkdir(parents=True, exist_ok=True)
        subprocess.run(["sips", "-s", "format", "jpeg", "-s", "formatOptions", "72", "-Z", "900", str(source), "--out", str(out)],
                       check=True, capture_output=True)


def main() -> None:
    library = photos()
    swift = SOURCE.read_text()
    items = []
    for block in re.split(r"(?=BucketItem\(id:)", swift)[1:]:
        block = block.split("BucketItem(id:", 2)[0] if block.count("BucketItem(id:") > 1 else block
        item_id = int(re.match(r"BucketItem\(id:\s*(\d+)", block).group(1))
        items.append({
            "id": item_id,
            "title": unescape(field(block, "title", STRING)),
            "description": unescape(field(block, "description", STRING)),
            "year": int(field(block, "year", r"\.year(\d)") or 1),
            "campus": CAMPUS.get(field(block, "campus", r"\.(\w+)") or "all", "All"),
            "category": CATEGORY.get(field(block, "category", r"\.(\w+)") or "social", "Social & Fun"),
            "points": int(field(block, "points", r"(\d+)") or 10),
            "tips": unescape(field(block, "tips", STRING)),
            "url": field(block, "sourceURL", r'URL\(string:\s*"([^"]+)"\)'),
        })
        key = field(block, "photoKey", STRING) or "campus"
        campus = items[-1]["campus"]
        fallback = "brantford_campus" if campus == "Brantford" else "campus"
        main_key = key if key in library else fallback
        alt_key = BRANTFORD.get(key, key) if campus == "All" else main_key
        alt_key = alt_key if alt_key in library else "brantford_campus"
        items[-1]["photo"] = library[main_key][0]
        items[-1]["credit"] = library[main_key][1]
        items[-1]["photoBrantford"] = library[alt_key][0]
        export(library[main_key][0])
        export(library[alt_key][0])
    items = [item for item in items if item["title"]]
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT.write_text(json.dumps(items, ensure_ascii=False, separators=(",", ":")))
    print(f"wrote {len(items)} items to {OUTPUT.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
