#!/usr/bin/env python3
"""Builds the Laurier cover set from Laurier's photo albums.

Usage: scripts/build-laurier-covers.py <album dir>...
Each directory name becomes an album; file names are Flickr exports (`<title-slug>_<photo id>_o.jpg`).
Writes resized, metadata-free JPEGs to public/covers/laurier and the catalog to src/laurier-covers.json.
"""
import json
import pathlib
import re
import sys

from PIL import Image, ImageOps

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "public" / "covers" / "laurier"
CATALOG = ROOT / "src" / "laurier-covers.json"
ALBUMS = {
    "waterloo campus": ("waterloo", "Waterloo"),
    "brantford campus": ("brantford", "Brantford"),
    "milton campus": ("milton", "Milton"),
    "student life": ("student-life", "Student Life"),
    "experiential learning": ("learning", "Learning"),
}
NAME = re.compile(r"^(?P<slug>.+?)_(?P<id>\d{8,})(?:_o)?\.jpe?g$", re.IGNORECASE)


PROPER = {"laurier": "Laurier", "waterloo": "Waterloo", "brantford": "Brantford", "milton": "Milton", "ymca": "YMCA",
          "savvas": "Savvas", "chamberlain": "Chamberlain", "lazaridis": "Lazaridis", "ansley": "Ansley", "alumni": "Alumni",
          "hawks": "Hawks", "nest": "Nest", "carnegie": "Carnegie", "wilfrid": "Wilfrid", "golden": "Golden"}


def title(slug: str) -> str:
    words = [PROPER.get(w, w) for w in slug.replace("-", " ").split()]
    text = re.sub(r"\b3 d\b", "3D", " ".join(words))
    return text[:1].upper() + text[1:]


def save(image: Image.Image, path: pathlib.Path, edge: int, quality: int) -> None:
    copy = image.copy()
    copy.thumbnail((edge, edge), Image.LANCZOS)
    copy.save(path, "JPEG", quality=quality, optimize=True, progressive=True)


def main(directories: list[str]) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    items, seen = [], set()
    for directory in directories:
        folder = pathlib.Path(directory)
        album = ALBUMS.get(folder.name.strip().lower())
        if not album:
            sys.exit(f"Unknown album folder: {folder.name}")
        for file in sorted(folder.iterdir()):
            match = NAME.match(file.name)
            if not match or match["id"] in seen:
                continue
            seen.add(match["id"])
            with Image.open(file) as raw:
                image = ImageOps.exif_transpose(raw).convert("RGB")
                save(image, OUT / f"{match['id']}.jpg", 1600, 82)
                save(image, OUT / f"{match['id']}_t.jpg", 600, 78)
            items.append({"id": int(match["id"]), "album": album[0], "title": title(match["slug"])})
            print(f"{album[1]}: {items[-1]['title']}")
    CATALOG.write_text(json.dumps({"albums": [{"id": a, "title": t} for a, t in ALBUMS.values()], "photos": items}, indent=1) + "\n")
    print(f"{len(items)} photos")


if __name__ == "__main__":
    main(sys.argv[1:])
