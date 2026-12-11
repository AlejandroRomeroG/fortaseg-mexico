"""Restaura los archivos de investigación distribuidos en la versión de replicación de FORTASEG."""

import argparse
import csv
import hashlib
import os
import re
import stat
import subprocess
import sys
import tempfile
import zipfile
from contextlib import contextmanager
from dataclasses import dataclass, field
from pathlib import Path, PureWindowsPath


RAIZ = Path(__file__).resolve().parents[2]
REPOSITORIO = "AlejandroRomeroG/fortaseg-mexico"
ETIQUETA = "archivo-2026-12-10"
BLOQUE = 1024 * 1024


@dataclass(frozen=True)
class Huella:
    bytes: int
    sha256: str


@dataclass
class Paquete:
    nombre: str
    grupo: str
    huella: Huella
    archivos: dict = field(default_factory=dict)


def ruta_relativa(nombre):
    partes = nombre.split("/")
    if (not nombre or "\\" in nombre or "\x00" in nombre or PureWindowsPath(nombre).drive
            or any(p in {"", ".", ".."} or p.lower() == ".git" for p in partes)):
        raise ValueError(f"Ruta no admitida en el archivo: {nombre!r}")
    return nombre


def filas(nombre, columnas):
    ruta = RAIZ / "docs" / "archivo" / nombre
    with ruta.open(encoding="utf-8-sig", newline="") as origen:
        lector = csv.DictReader(origen, strict=True)
        if not lector.fieldnames or not columnas.issubset(lector.fieldnames):
            raise ValueError(f"Columnas incompletas en {ruta.name}")
        for fila in lector:
            if None in fila or any(not fila[c] for c in columnas):
                raise ValueError(f"Fila incompleta en {ruta.name}, línea {lector.line_num}")
            yield fila


def leer_huella(fila):
    if not re.fullmatch(r"[0-9]+", fila["bytes"]) or not re.fullmatch(
        r"[a-fA-F0-9]{64}", fila["sha256"]
    ):
        raise ValueError(f"Tamaño o SHA-256 inválido en {fila['paquete']}")
    return Huella(int(fila["bytes"]), fila["sha256"].lower())


def cargar_manifiestos():
    paquetes = {}
    columnas = {"grupo", "paquete", "bytes", "sha256"}
    for fila in filas("paquetes.csv", columnas):
        nombre = ruta_relativa(fila["paquete"])
        if "/" in nombre or not nombre.lower().endswith(".zip") or any(c in nombre for c in "*?[]{}"):
            raise ValueError(f"Nombre de paquete inválido: {nombre!r}")
        if nombre in paquetes:
            raise ValueError(f"Paquete duplicado: {nombre}")
        paquetes[nombre] = Paquete(nombre, fila["grupo"], leer_huella(fila))
    rutas = set()
    for fila in filas("archivos.csv", columnas | {"ruta"}):
        paquete = paquetes.get(fila["paquete"])
        if paquete is None or paquete.grupo != fila["grupo"]:
            raise ValueError(f"Grupo o paquete incoherente para {fila['ruta']}")
        ruta = ruta_relativa(fila["ruta"])
        if ruta in rutas:
            raise ValueError(f"Ruta duplicada: {ruta}")
        rutas.add(ruta)
        paquete.archivos[ruta] = leer_huella(fila)
    if not paquetes or any(not p.archivos for p in paquetes.values()):
        raise ValueError("Los manifiestos contienen un archivo o paquete vacío")
    return paquetes


def ruta_destino(base, nombre):
    ruta = base / nombre
    padre = ruta.parent
    while padre != base:
        if padre.is_symlink() or (padre.exists() and not padre.is_dir()):
            raise ValueError(f"Directorio de destino incompatible: {padre}")
        padre = padre.parent
    if ruta.is_symlink() or (ruta.exists() and not ruta.is_file()):
        raise ValueError(f"El destino debe ser un archivo regular: {ruta}")
    return ruta


def comprobar(ruta, huella):
    if ruta.stat().st_size != huella.bytes:
        raise ValueError(f"Tamaño distinto del manifiesto: {ruta}")
    sha = hashlib.sha256()
    with ruta.open("rb") as origen:
        for bloque in iter(lambda: origen.read(BLOQUE), b""):
            sha.update(bloque)
    if sha.hexdigest() != huella.sha256:
        raise ValueError(f"SHA-256 distinto del manifiesto: {ruta}")


@contextmanager
def abrir_paquete(paquete, local):
    if local is not None:
        yield local / paquete.nombre
        return
    with tempfile.TemporaryDirectory(prefix="fortaseg-descarga-") as carpeta:
        ruta = Path(carpeta) / paquete.nombre
        print(f"Descargando {paquete.nombre}", flush=True)
        subprocess.run(
            ["gh", "release", "download", ETIQUETA, "--repo", REPOSITORIO,
             "--pattern", paquete.nombre, "--output", str(ruta)],
            check=True,
        )
        yield ruta


def validar_zip(z, paquete):
    vistos = set()
    for entrada in z.infolist():
        nombre = ruta_relativa(entrada.orig_filename)
        tipo = stat.S_IFMT(entrada.external_attr >> 16)
        if nombre in vistos or nombre not in paquete.archivos:
            raise ValueError(f"Entrada duplicada o ajena al manifiesto: {nombre}")
        if tipo not in (0, stat.S_IFREG) or entrada.is_dir() or entrada.flag_bits & 1:
            raise ValueError(f"Entrada ZIP no admitida: {nombre}")
        if entrada.file_size != paquete.archivos[nombre].bytes:
            raise ValueError(f"Tamaño incorrecto dentro del ZIP: {nombre}")
        vistos.add(nombre)
    if vistos != paquete.archivos.keys():
        raise ValueError(f"Faltan archivos en el paquete {paquete.nombre}")


def extraer(z, nombre, destino, huella):
    ruta = ruta_destino(destino, nombre)
    ruta.parent.mkdir(parents=True, exist_ok=True)
    sha = hashlib.sha256()
    fd, temporal = tempfile.mkstemp(dir=ruta.parent, prefix=".fortaseg-")
    try:
        with os.fdopen(fd, "wb") as salida, z.open(nombre) as origen:
            for bloque in iter(lambda: origen.read(BLOQUE), b""):
                salida.write(bloque)
                sha.update(bloque)
        if os.path.getsize(temporal) != huella.bytes or sha.hexdigest() != huella.sha256:
            raise ValueError(f"Contenido distinto del manifiesto dentro del paquete: {nombre}")
        # Un enlace duro publica el archivo completo y falla si otro proceso llegó primero.
        try:
            os.link(temporal, ruta)
        except FileExistsError:
            comprobar(ruta_destino(destino, nombre), huella)
    finally:
        os.unlink(temporal)


def restaurar(paquetes, destino, local):
    pendientes = {}
    existentes = 0
    for p in paquetes:
        pendientes[p.nombre] = []
        for nombre, huella in p.archivos.items():
            ruta = ruta_destino(destino, nombre)
            if ruta.exists():
                comprobar(ruta, huella)
                existentes += 1
            else:
                pendientes[p.nombre].append(nombre)
    restaurados = 0
    for p in paquetes:
        faltantes = pendientes[p.nombre]
        if not faltantes:
            continue
        with abrir_paquete(p, local) as ruta:
            comprobar(ruta, p.huella)
            with zipfile.ZipFile(ruta) as z:
                validar_zip(z, p)
                for nombre in faltantes:
                    extraer(z, nombre, destino, p.archivos[nombre])
                    restaurados += 1
        print(f"{p.nombre}: {len(faltantes)} archivos restaurados", flush=True)
    print(f"Restaurados: {restaurados}. Ya presentes con SHA-256 correcto: {existentes}.")


def principal():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--listar", action="store_true", help="mostrar grupos, archivos y tamaños")
    cli.add_argument("--grupo", action="append", nargs="+", metavar="GRUPO",
                     help="un grupo, varios separados por espacios o todos; se puede repetir")
    cli.add_argument("--destino", type=Path, default=RAIZ, help="raíz que recibirá los archivos")
    cli.add_argument("--local", type=Path, help="directorio con los ZIP en lugar de GitHub Releases")
    args = cli.parse_args()
    if not (args.listar or args.grupo):
        cli.print_help()
        return
    paquetes = list(cargar_manifiestos().values())
    grupos = {p.grupo for p in paquetes}
    solicitados = {g for bloque in args.grupo or [] for g in bloque}
    desconocidos = solicitados - grupos - {"todos"}
    if desconocidos:
        cli.error(f"grupo desconocido: {', '.join(sorted(desconocidos))}. Consulta --listar")
    if solicitados and "todos" not in solicitados:
        paquetes = [p for p in paquetes if p.grupo in solicitados]
    if args.listar:
        print("grupo\tpaquetes\tarchivos\tbytes ZIP\tbytes restaurados")
        for grupo in sorted({p.grupo for p in paquetes}):
            ps = [p for p in paquetes if p.grupo == grupo]
            print(grupo, len(ps), sum(len(p.archivos) for p in ps),
                  sum(p.huella.bytes for p in ps),
                  sum(h.bytes for p in ps for h in p.archivos.values()), sep="\t")
        return
    destino = args.destino.expanduser().resolve()
    if destino.exists() and not destino.is_dir():
        raise ValueError(f"El destino debe ser un directorio: {destino}")
    restaurar(paquetes, destino, args.local)


if __name__ == "__main__":
    try:
        principal()
    except (OSError, ValueError, csv.Error, zipfile.BadZipFile, subprocess.CalledProcessError) as error:
        sys.exit(f"No se completó la restauración: {error}")
    except KeyboardInterrupt:
        sys.exit("Restauración interrumpida. Repite el comando para continuar.")
