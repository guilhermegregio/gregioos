# Mostra na tela a última tecla ou atalho apertado, um de cada vez.
{ pkgs }:
pkgs.stdenv.mkDerivation {
  name = "mostra-teclas";
  dontUnpack = true;
  nativeBuildInputs = with pkgs; [ wrapGAppsHook4 gobject-introspection ];
  buildInputs = with pkgs; [ gtk4 (python3.withPackages (p: [ p.pygobject3 ])) ];
  installPhase = ''
    mkdir -p $out/bin
    { echo "#!/usr/bin/env python3"; cat ${./mostra-teclas.py}; } > $out/bin/mostra-teclas
    chmod +x $out/bin/mostra-teclas
  '';
  # O pkexec recusa, sem avisar, um SHELL fora de /etc/shells.
  preFixup = ''
    gappsWrapperArgs+=(
      --set TECLAS_CLI ${pkgs.showmethekey}/bin/showmethekey-cli
      --set SHELL /bin/sh
    )
  '';
}
