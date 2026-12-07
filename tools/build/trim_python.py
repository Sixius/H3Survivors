"""Writes a smaller copy of Python's embeddable package for the beta build:
without the parts the art importer never uses (encryption, databases, the web,
e-mail, XML, async, tests and docs), about half the download.
    python tools/build/trim_python.py <python-embed.zip> <out.zip>
Check a change here with a whole import run by the trimmed Python, unzipped:
    <folder>/python.exe tools/importer/import_assets.py import --out <empty folder>
"""
import io
import sys
import zipfile

# Files of the package itself.
DROP_FILES = {
    "libcrypto-3.dll", "libssl-3.dll", "_ssl.pyd", "_hashlib.pyd",  # hashlib keeps its built-in sha1
    "sqlite3.dll", "_sqlite3.pyd", "python.cat",
    "_asyncio.pyd", "_overlapped.pyd", "_decimal.pyd", "_elementtree.pyd", "pyexpat.pyd",
    "_msi.pyd", "_wmi.pyd", "winsound.pyd", "_uuid.pyd", "_zoneinfo.pyd",
}
# Top-level names in its standard library (python312.zip): packages and modules.
DROP_LIBRARY = {
    "asyncio", "lib2to3", "pydoc_data", "email", "xml", "xmlrpc", "unittest", "http",
    "html", "msilib", "sqlite3", "wsgiref", "ensurepip", "venv", "idlelib", "tkinter",
    "turtledemo", "dbm", "curses",
    "pydoc.pyc", "_pydecimal.pyc", "decimal.pyc", "mailbox.pyc", "doctest.pyc",
    "smtplib.pyc", "imaplib.pyc", "poplib.pyc", "nntplib.pyc", "ftplib.pyc",
    "telnetlib.pyc", "turtle.pyc", "ssl.pyc",
}


def _top(name):
    return name.split("/", 1)[0]


def trim_library(data):
    """The standard library zip without DROP_LIBRARY."""
    out = io.BytesIO()
    with zipfile.ZipFile(io.BytesIO(data)) as src, zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as dst:
        for info in src.infolist():
            if _top(info.filename) not in DROP_LIBRARY:
                dst.writestr(info, src.read(info), compress_type=zipfile.ZIP_DEFLATED, compresslevel=9)
    return out.getvalue()


def main(source, target):
    with zipfile.ZipFile(source) as src, zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as dst:
        for info in src.infolist():
            if info.filename in DROP_FILES:
                continue
            data = src.read(info)
            if info.filename.lower().startswith("python") and info.filename.lower().endswith(".zip"):
                data = trim_library(data)
            dst.writestr(info, data, compress_type=zipfile.ZIP_DEFLATED, compresslevel=9)


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2])
