"""Downloads the CC0 textures and models of groups 1 to 4 in docs/asset_files.csv (310 MB) from Poly Haven and ambientCG.

    python tools/fetch_assets.py <empty folder outside the project>

Only needed to build assets/textures or assets/models again. Afterwards, with <godot> the console program:

    python tools/build_photos.py <folder> <godot>
    python tools/build_models.py <folder> <godot>
    <godot> --headless --path . --import
    <godot> --headless --path . -s tools/build_models.gd -- <folder>
"""
import concurrent.futures as cf, csv, os, sys, urllib.request, zipfile
from urllib.parse import urlparse

LIST = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "docs", "asset_files.csv")


def get(root, row):
    """Fetches one file unless it is there already. Returns a complaint or None."""
    if urlparse(row["address"]).hostname not in ("dl.polyhaven.org", "ambientcg.com"): return "unexpected address " + row["address"]
    path = os.path.normpath(os.path.join(root, row["asset"], row["file"]))
    if not path.startswith(root + os.sep): return "unexpected path " + path
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if not (os.path.exists(path) and os.path.getsize(path) == int(row["bytes"])):
        request = urllib.request.Request(row["address"], headers={"User-Agent": "asset-catalogue-reader/1.0"})
        for attempt in range(3):
            try:
                with urllib.request.urlopen(request, timeout=60) as answer: data = answer.read()
                break
            except OSError as error:
                if attempt == 2: return "%s: %s" % (row["file"], error)
        open(path, "wb").write(data)
    if os.path.getsize(path) != int(row["bytes"]): return row["file"] + ": wrong size"
    if path.endswith(".zip"):
        with zipfile.ZipFile(path) as archive:  # only the pictures
            archive.extractall(os.path.join(root, row["asset"], "unzipped"), [n for n in archive.namelist() if n.endswith(".jpg")])


if __name__ == "__main__":
    folder = os.path.normpath(os.path.abspath(sys.argv[1]))
    rows = [r for r in csv.DictReader(open(LIST, encoding="utf-8")) if r["group"][0] in "1234"]
    with cf.ThreadPoolExecutor(6) as pool: bad = [x for x in pool.map(lambda r: get(folder, r), rows) if x]
    print(len(rows), "files,", len(bad), "problems"); print("\n".join(bad))
