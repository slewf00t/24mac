# Prints the engine fingerprint of a 24mac kit folder: the same value as Updates.engineID() in 24mac.app.
# sha256 over "relpath sha256\n" lines, sorted by path, for every regular file under engine/ and every
# regular file directly in source/ except *.txt; hidden files and folders (.DS_Store) are skipped. Usage: python3 -I engine-id.py <kit folder>
import hashlib, os, stat, sys
kit = sys.argv[1]
files = []
for root, dirs, names in os.walk(os.path.join(kit, "engine")):
    dirs[:] = [d for d in dirs if not d.startswith(".")]
    for n in names + dirs:
        if n.startswith("."):
            continue
        p = os.path.join(root, n)
        if stat.S_ISREG(os.lstat(p).st_mode):
            files.append(os.path.relpath(p, kit))
for n in os.listdir(os.path.join(kit, "source")):
    p = os.path.join(kit, "source", n)
    if not n.endswith(".txt") and not n.startswith(".") and stat.S_ISREG(os.lstat(p).st_mode):
        files.append("source/" + n)
files.sort(key=lambda f: f.encode())
lines = ""
for f in files:
    h = hashlib.sha256()
    with open(os.path.join(kit, f), "rb") as fh:
        for b in iter(lambda: fh.read(1 << 20), b""):
            h.update(b)
    lines += f"{f} {h.hexdigest()}\n"
print(hashlib.sha256(lines.encode()).hexdigest())
