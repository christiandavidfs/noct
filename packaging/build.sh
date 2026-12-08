#!/usr/bin/env bash
# Construye los paquetes de Rakia y el repositorio pacman local.
#
# Uso:
#   ./packaging/build.sh
#   RAKIA_GPG_KEY=... ./packaging/build.sh   # firma (opcional, ver nota)
#
# Los paquetes quedan en packaging/repo/x86_64 y el repo en rakia.db.tar.gz.
# No se suben a ninguna parte: eso lo decide publish/gh-pages.
set -euo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="$REPO_DIR/packaging/repo/x86_64"
PACKAGES=(rakia-tools rakia-branding rakia-config noct-bin rakia-desktop)

if ((EUID == 0)); then
  printf 'Ejecuta build.sh como usuario normal, no con sudo: makepkg no corre como root.\n' >&2
  exit 1
fi

for command in makepkg repo-add cargo; do
  command -v "$command" >/dev/null 2>&1 || {
    printf 'Falta %s. Instala base-devel y rust.\n' "$command" >&2
    exit 1
  }
done

if [[ ! -x "$REPO_DIR/target/release/noct" ]]; then
  printf 'Compilando noct...\n'
  cargo build --release --manifest-path "$REPO_DIR/Cargo.toml" --bin noct
fi

mkdir -p "$OUT"
export RAKIA_SRC="$REPO_DIR"

# Una compilación local puede dejar paquetes de versiones anteriores en los
# directorios de makepkg y en el repo. La ISO instala con `pacman -U` todos los
# *.pkg.tar.zst del repo, así que hay que dejar únicamente la versión actual.
rm -f -- "$OUT"/*.pkg.tar.zst "$OUT"/*.pkg.tar.zst.sig

makepkg_args=(-f --nocheck --nodeps --noconfirm)
repo_add_args=()
if [[ -n "${RAKIA_GPG_KEY:-}" ]]; then
  export GNUPGHOME="${RAKIA_GNUPGHOME:-$HOME/.gnupg-noga-repo}"
  export GPGKEY="$RAKIA_GPG_KEY"
  makepkg_args+=(--sign)
  repo_add_args+=(--sign --key "$RAKIA_GPG_KEY")
fi

for package in "${PACKAGES[@]}"; do
  printf '\n==> %s\n' "$package"
  (
    cd "$REPO_DIR/packaging/$package"
    rm -rf -- pkg src
    rm -f -- ./*.pkg.tar.zst ./*.pkg.tar.zst.sig
    makepkg "${makepkg_args[@]}"
    cp -f -- ./*.pkg.tar.zst "$OUT/"
    if compgen -G './*.pkg.tar.zst.sig' >/dev/null; then
      cp -f -- ./*.pkg.tar.zst.sig "$OUT/"
    fi
  )
done

rm -f -- "$OUT"/rakia.db* "$OUT"/rakia.files*
repo-add "${repo_add_args[@]}" "$OUT/rakia.db.tar.gz" "$OUT"/*.pkg.tar.zst
rm -f -- "$OUT"/*.old

if [[ -f "$REPO_DIR/packaging/keys/rakia-repo.asc" ]]; then
  install -m644 "$REPO_DIR/packaging/keys/rakia-repo.asc" "$OUT/rakia-repo.asc"
fi

printf '\nRepositorio listo: %s\n' "$OUT"
printf 'Paquetes:\n'
printf '  %s\n' "$OUT"/*.pkg.tar.zst
printf '\nPara firmar: exporta GPGKEY o usa makepkg --sign y repo-add --sign.\n'
