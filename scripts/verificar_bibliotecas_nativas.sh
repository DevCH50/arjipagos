#!/bin/bash
# ============================================================================
# Verifica que las bibliotecas nativas (.so) del release estén ENTERAS.
# ============================================================================
# Uso: ./scripts/verificar_bibliotecas_nativas.sh [ruta.apk | ruta.aab]
#      (sin argumento revisa el APK de release y, si existe, el AAB)
#
# Por qué existe: el 2026-12-23, al compilar el APK y el AAB de la 1.0.38+48 a la
# vez, los dos Gradle se pisaron y `armeabi-v7a/libapp.so` quedó cortada a la
# mitad. Los dos builds terminaron con «Built» y código 0, y ni los tests ni la
# verificación de edge-to-edge lo vieron. En un teléfono de 32 bits la app no
# habría abierto. Solo lo delató que el APK pesaba 1.6 MB menos.
#
# Falla si a una biblioteca le faltan bytes, o si alguna arquitectura no lleva
# las mismas bibliotecas que las demás.
# ============================================================================

set -e

cd "$(dirname "${BASH_SOURCE[0]}")/.."

# Binarios a revisar
if [ -n "$1" ]; then
    BINARIOS=("$1")
else
    BINARIOS=("build/app/outputs/flutter-apk/app-release.apk")
    AAB="build/app/outputs/bundle/release/app-release.aab"
    [ -f "$AAB" ] && BINARIOS+=("$AAB")
fi

python3 -I - "${BINARIOS[@]}" <<'PY'
import re
import struct
import sys
import zipfile

ARQUITECTURAS = {'armeabi-v7a', 'arm64-v8a', 'x86_64'}
IMPRESCINDIBLES = {'libapp.so', 'libflutter.so'}


def defecto_elf(datos):
    """Devuelve qué le pasa a la biblioteca, o None si está entera."""
    if len(datos) < 64 or datos[:4] != b'\x7fELF':
        return 'no es una biblioteca ELF'
    es64 = datos[4] == 2
    # Dónde están la tabla de segmentos y la de secciones, y cuánto miden.
    if es64:
        phoff, shoff = struct.unpack_from('<QQ', datos, 32)
        phent, phnum, shent, shnum = struct.unpack_from('<4H', datos, 54)
    else:
        phoff, shoff = struct.unpack_from('<II', datos, 28)
        phent, phnum, shent, shnum = struct.unpack_from('<4H', datos, 42)

    fin = max(phoff + phent * phnum, shoff + shent * shnum)
    if phoff + phent * phnum <= len(datos):
        for i in range(phnum):
            base = phoff + i * phent
            if es64:
                inicio, tam = (struct.unpack_from('<Q', datos, base + d)[0] for d in (8, 32))
            else:
                inicio, tam = (struct.unpack_from('<I', datos, base + d)[0] for d in (4, 16))
            fin = max(fin, inicio + tam)
    if fin > len(datos):
        return f'cortada: mide {len(datos)} bytes y debería llegar al menos a {fin}'
    return None


fallo = False
for ruta in sys.argv[1:]:
    problemas = []
    por_arquitectura = {}
    try:
        with zipfile.ZipFile(ruta) as z:
            for nombre in z.namelist():
                m = re.fullmatch(r'(?:base/)?lib/([^/]+)/([^/]+\.so)', nombre)
                if not m:
                    continue
                por_arquitectura.setdefault(m[1], set()).add(m[2])
                defecto = defecto_elf(z.read(nombre))
                if defecto:
                    problemas.append(f'{nombre}: {defecto}')
    except (OSError, zipfile.BadZipFile) as e:
        problemas.append(f'no se puede leer: {e}')
    else:
        todas = set().union(IMPRESCINDIBLES, *por_arquitectura.values())
        for arq in sorted(ARQUITECTURAS | set(por_arquitectura)):
            faltan = todas - por_arquitectura.get(arq, set())
            if faltan:
                problemas.append(f'{arq}: faltan {", ".join(sorted(faltan))}')

    if problemas:
        fallo = True
        print(f'\033[0;31m  ✗ {ruta}\033[0m')
        for p in problemas:
            print(f'      {p}')
    else:
        print(f'\033[0;32m  ✓ {ruta}: bibliotecas nativas enteras en '
              f'{len(por_arquitectura)} arquitecturas\033[0m')

if fallo:
    print('\033[1;33m  NO subir este binario. Hacer `flutter clean` y compilar el AAB y el APK\n'
          '  de uno en uno, nunca a la vez.\033[0m')
    sys.exit(1)
PY
