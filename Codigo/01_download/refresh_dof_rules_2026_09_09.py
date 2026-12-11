"""Download official annual FORTASEG rules without altering older raw files.

Only official URLs already documented in SESNSP transparency responses or in
the repository's eligibility reconstruction are queried. Failed/challenge
responses are preserved and explicitly classified, never accepted as rules.
"""

from concurrent.futures import ThreadPoolExecutor
import csv
from datetime import datetime, timezone
import hashlib
from html import unescape
from html.parser import HTMLParser
import json
from pathlib import Path
import re
import unicodedata
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen


ROOT = Path(__file__).resolve().parents[2]
CAPTURE_ROOT = ROOT / "Datos/raw/fortaseg/rd_research_2026_09_09/dof_rules"
stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
capture_dir = CAPTURE_ROOT / stamp
capture_dir.mkdir(parents=True, exist_ok=False)

RULES = [
    (2016, "5423083", "20/01/2016"),
    (2017, "5469803", "25/01/2017"),
    (2018, "5511476", "25/01/2018"),
    (2019, "5550497", "15/02/2019"),
    (2020, "5584605", "23/01/2020"),
]


class TextExtractor(HTMLParser):
    def __init__(self):
        super().__init__()
        self.skip_depth = 0
        self.text = []
        self.links = []

    def handle_starttag(self, tag, attrs):
        if tag in ("script", "style"):
            self.skip_depth += 1
        values = dict(attrs)
        if tag in ("a", "iframe", "img"):
            target = values.get("href") or values.get("src")
            if target:
                self.links.append({"tag": tag, "target": target})

    def handle_endtag(self, tag):
        if tag in ("script", "style") and self.skip_depth:
            self.skip_depth -= 1
        if tag in ("div", "p", "tr", "br", "h1", "h2", "h3", "li"):
            self.text.append("\n")

    def handle_data(self, data):
        if not self.skip_depth:
            self.text.append(data)


def fold(value):
    return "".join(
        c for c in unicodedata.normalize("NFD", value.casefold())
        if unicodedata.category(c) != "Mn"
    )


def fetch(target):
    year, code, kind, url = target
    started = datetime.now(timezone.utc).isoformat()
    status = None
    final_url = url
    mime = ""
    error = ""
    content = b""
    headers = {}
    try:
        request = Request(url, headers={"User-Agent": "Mozilla/5.0 (FORTASEG academic reproducibility audit)"})
        with urlopen(request, timeout=20) as response:
            status = response.status
            final_url = response.url
            headers = dict(response.headers.items())
            mime = response.headers.get("Content-Type", "")
            content = response.read()
    except HTTPError as exc:
        status = exc.code
        final_url = exc.url
        headers = dict(exc.headers.items())
        mime = exc.headers.get("Content-Type", "")
        content = exc.read()
        error = str(exc)
    except (URLError, TimeoutError, OSError) as exc:
        error = f"{type(exc).__name__}: {exc}"

    stem = f"{year}_{code}_{kind}"
    response_path = capture_dir / f"{stem}.html"
    if content:
        response_path.write_bytes(content)
    meta = {
        "requested_url": url, "final_url": final_url, "request_utc": started,
        "http_status": status, "response_headers": headers, "error": error,
    }
    (capture_dir / f"{stem}.http.json").write_text(json.dumps(meta, indent=2), encoding="utf-8")

    encoding = "utf-8"
    match = re.search(r"charset=([^;\s]+)", mime, flags=re.I)
    if match:
        encoding = match.group(1).strip('"\'')
    try:
        decoded = content.decode(encoding)
    except (UnicodeDecodeError, LookupError):
        decoded = content.decode("cp1252", errors="replace")
    parser = TextExtractor()
    parser.feed(decoded)
    text = unescape("".join(parser.text))
    text = "\n".join(re.sub(r"\s+", " ", line).strip() for line in text.splitlines())
    normalized = fold(text)
    document_evidence = (
        "fortaseg" in normalized and
        "formula de elegibilidad" in normalized and
        len(text) > 20000
    )
    outcome = "official_rule_content" if status == 200 and document_evidence else (
        "response_without_verified_rule_content" if content else "download_error"
    )
    if content:
        (capture_dir / f"{stem}.extracted.txt").write_text(text, encoding="utf-8")
        (capture_dir / f"{stem}.links.json").write_text(
            json.dumps(parser.links, ensure_ascii=False, indent=2), encoding="utf-8"
        )
    sha = hashlib.sha256(content).hexdigest() if content else ""
    previous = ROOT / f"Datos/raw/fortaseg/dof_fortaseg_{year}_lineamientos_print.html"
    previous_sha = hashlib.sha256(previous.read_bytes()).hexdigest() if previous.exists() else ""
    return {
        "year": year, "note_code": code, "endpoint": kind,
        "requested_url": url, "final_url": final_url, "request_utc": started,
        "http_status": status, "content_type": mime, "bytes": len(content),
        "sha256": sha, "status": outcome,
        "local_path": str(response_path.relative_to(ROOT)) if content else "",
        "previous_local_copy": str(previous.relative_to(ROOT)) if previous.exists() else "",
        "previous_copy_sha256": previous_sha,
        "identical_bytes_to_previous_copy": bool(content) and sha == previous_sha,
        "assignment_structure": "top_300_composite_index" if year <= 2018 else "union_of_eligibility_sets",
        "contribution": "Annual legal formula, eligible roster and assigned amounts; no new full-universe workbook established.",
        "error": error,
    }


targets = []
for year, code, date in RULES:
    targets.extend([
        (year, code, "sidof_docFuente", f"https://sidof.segob.gob.mx/notas/docFuente/{code}"),
        (year, code, "dof_popup", f"https://www.dof.gob.mx/nota_detalle_popup.php?codigo={code}"),
    ])
with ThreadPoolExecutor(max_workers=5) as pool:
    rows = list(pool.map(fetch, targets))

manifest = capture_dir / "dof_rule_download_inventory.csv"
with manifest.open("w", encoding="utf-8-sig", newline="") as stream:
    writer = csv.DictWriter(stream, fieldnames=list(rows[0]))
    writer.writeheader()
    writer.writerows(rows)

print(str(manifest.relative_to(ROOT)))
for row in rows:
    print(row["year"], row["endpoint"], row["http_status"], row["status"], row["bytes"])
