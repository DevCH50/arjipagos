#!/bin/bash
# ============================================================================
# Silencia los avisos de compilación de cuatro plugins de terceros en Xcode
# ============================================================================
# Uso: ./scripts/silenciar_avisos_plugins.sh
#
# Lo ejecutan solos el `post_install` del Podfile y `build_ios.sh`. A mano solo
# hace falta si los avisos vuelven, y con Xcode CERRADO.
#
# Por qué existe: estos plugins van por Swift Package Manager, y ahí no llegan
# los ajustes GCC_WARN_INHIBIT_ALL_WARNINGS del Podfile, que solo valen para pods.
#
# Qué hace: copia cada plugin a ios/Flutter/ephemeral/ (ignorado por git), añade
# a su Package.swift las opciones que apagan los avisos y apunta ahí el enlace
# que creó Flutter. El código del plugin NO cambia y ~/.pub-cache NO se toca.
#
# `flutter pub get`, `flutter build ios` y también `flutter test` sin `--no-pub`
# devuelven los enlaces a ~/.pub-cache: hay que volver a aplicarlo después. Si algo falla, el enlace
# original se queda como estaba: vuelven los avisos, pero el build funciona.
# ============================================================================

set -euo pipefail

# Al actualizar uno de estos plugins, probar a quitarlo de la lista: puede que
# su autor ya haya corregido los avisos.
PLUGINS=(firebase_messaging flutter_local_notifications in_app_review open_filex)

RAIZ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENLACES="$RAIZ/ios/Flutter/ephemeral/Packages/.packages"
COPIAS="$RAIZ/ios/Flutter/ephemeral/PluginsSilenciados"

if [ ! -d "$ENLACES" ]; then
  echo "• Sin paquetes Swift generados todavía: nada que silenciar"
  exit 0
fi

for plugin in "${PLUGINS[@]}"; do
  for enlace in "$ENLACES/$plugin"-[0-9]*; do
    [ -L "$enlace" ] || continue
    origen="$(readlink "$enlace")"
    # Ya apunta a la copia silenciada.
    case "$origen" in "$COPIAS"/*) continue ;; esac

    copia="$COPIAS/$(basename "$enlace")"
    mkdir -p "$copia"
    rsync -a --delete "$origen/" "$copia/"
    # El manifiesto es Swift: basta con ampliar los ajustes de cada target al final.
    cat >> "$copia/Package.swift" <<'SWIFT'

// Añadido por scripts/silenciar_avisos_plugins.sh
for target in package.targets {
  target.cSettings = (target.cSettings ?? []) + [.unsafeFlags(["-w"])]
  target.swiftSettings = (target.swiftSettings ?? []) + [.unsafeFlags(["-suppress-warnings"])]
}
SWIFT
    ln -sfn "$copia" "$enlace"
    echo "✔ Avisos silenciados: $(basename "$enlace")"
  done
done
