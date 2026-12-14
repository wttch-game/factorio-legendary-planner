"""Build the Factorio archive locally with no external dependencies."""
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
import json, re

root = Path(__file__).resolve().parent
source = root / "legendary-rates"
meta = json.loads((source / "info.json").read_text(encoding="utf-8-sig"))
assert meta["name"] == source.name
assert re.fullmatch(r"\d+\.\d+\.\d+", meta["version"])
prefix = source.name + "_" + meta["version"]
target = root / (prefix + ".zip")
files = ["info.json", "control.lua", "data.lua", "README.md",
         "scripts/gui.lua", "scripts/model.lua", "scripts/routes.lua", "scripts/solver.lua"]
with ZipFile(target, "w", compression=ZIP_DEFLATED) as z:
    for filename in files:
        body = (source / filename).read_text(encoding="utf-8-sig")
        assert body and "\x00" not in body
        z.writestr(prefix + "/" + filename, body.encode("utf-8"))
with ZipFile(target) as z:
    assert z.testzip() is None and len(z.namelist()) == len(files)
    assert json.loads(z.read(prefix + "/info.json")) == meta
    print(target, target.stat().st_size, z.namelist())
