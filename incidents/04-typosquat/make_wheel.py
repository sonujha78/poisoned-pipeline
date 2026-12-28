"""DRILL ONLY: builds a harmless local package that just writes a marker file."""
import sys
import zipfile

out, body = sys.argv[1], sys.argv[2]
info = "psycopq-1.0.0.dist-info"
files = {
    "psycopq/__init__.py": body,
    f"{info}/METADATA": "Metadata-Version: 2.1\nName: psycopq\nVersion: 1.0.0\n",
    f"{info}/WHEEL": "Wheel-Version: 1.0\nGenerator: drill\nRoot-Is-Purelib: true\nTag: py3-none-any\n",
}
files[f"{info}/RECORD"] = "".join(f"{name},,\n" for name in [*files, f"{info}/RECORD"])
with zipfile.ZipFile(out, "w") as wheel:
    for name, content in files.items():
        wheel.writestr(name, content)
