"""Archive/verify the official municipal audit used for the CNGMD scale check."""
from datetime import datetime, timezone
from hashlib import sha256
import json
from pathlib import Path
import subprocess
from urllib.request import urlopen

ROOT = Path(__file__).resolve().parents[2]
DEST = ROOT / "Datos/raw/fortaseg/new_mechanisms_2026_09_09/escuinapa_crosscheck"
URL = ("https://www.ase-sinaloa.gob.mx/SIPOT/Auditorias/2025/Inf_Individuales/"
       "Informe_Individual_2024_Escuinapa_VP.pdf")


def main():
    DEST.mkdir(parents=True, exist_ok=True)
    pdf = DEST / "ase_escuinapa_2024.pdf"
    metadata = DEST / "source.json"
    if pdf.exists():
        info = json.loads(metadata.read_text())
        body = pdf.read_bytes()
        assert info["url"] == URL
        assert sha256(body).hexdigest() == info["sha256"]
        assert len(body) == info["bytes"]
    else:
        with urlopen(URL, timeout=40) as response:
            body, status = response.read(), response.status
        assert status == 200 and body.startswith(b"%PDF")
        pdf.write_bytes(body)
        metadata.write_text(json.dumps({
            "url": URL, "downloaded_utc": datetime.now(timezone.utc).isoformat(),
            "sha256": sha256(body).hexdigest(), "bytes": len(body),
            "http_status": status,
        }, indent=2))
    extracted = DEST / "ase_escuinapa_2024.txt"
    if not extracted.exists():
        subprocess.run(["pdftotext", "-layout", str(pdf), str(extracted)], check=True)
    print(f"Verified official Escuinapa audit: {len(body)} bytes, {sha256(body).hexdigest()}")


if __name__ == "__main__":
    main()
