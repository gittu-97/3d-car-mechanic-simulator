"""Downloads the people and motions listed in docs/people_files.csv (948 MB, MIT licence) from Microsoft's Rocketbox library.

    python tools/fetch_people.py <empty folder outside the project> [list]

With docs/work_motion_files.csv as the list it fetches the recordings for tools/build_work_motions.gd instead (9 MB).
Only needed to build assets/characters again; see tools/build_people.py. Every file is checked against its Git checksum.
"""
import concurrent.futures as cf, csv, hashlib, os, sys, urllib.request

LIST = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "docs", "people_files.csv")
SOURCES = ("https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/master/", "https://raw.githubusercontent.com/una-dinosauria/cmu-mocap/master/")


def good(path, row):
    if not os.path.exists(path) or os.path.getsize(path) != int(row["bytes"]): return False
    data = open(path, "rb").read()
    return hashlib.sha1(b"blob %d\0" % len(data) + data).hexdigest() == row["git_sha1"]


def get(root, row):
    """Fetches one file unless it is there already. Returns a complaint or None."""
    if not row["address"].startswith(SOURCES): return "unexpected address " + row["address"]
    path = os.path.normpath(os.path.join(root, row["asset"], row["file"]))
    if not path.startswith(root + os.sep): return "unexpected path " + path
    os.makedirs(os.path.dirname(path), exist_ok=True)
    problem = "wrong content"
    for attempt in range(3):
        if good(path, row): return None
        try:
            request = urllib.request.Request(row["address"], headers={"User-Agent": "asset-catalogue-reader/1.0"})
            with urllib.request.urlopen(request, timeout=60) as answer, open(path, "wb") as file: file.write(answer.read())
        except OSError as error: problem = str(error)
    return None if good(path, row) else "%s: %s" % (row["file"], problem)


if __name__ == "__main__":
    folder = os.path.normpath(os.path.abspath(sys.argv[1]))
    rows = list(csv.DictReader(open(sys.argv[2] if len(sys.argv) > 2 else LIST, encoding="utf-8")))
    with cf.ThreadPoolExecutor(6) as pool: bad = [x for x in pool.map(lambda r: get(folder, r), rows) if x]
    print(len(rows), "files,", len(bad), "problems"); print("\n".join(bad))
