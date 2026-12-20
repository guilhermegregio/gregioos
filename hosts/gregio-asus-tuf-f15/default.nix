# Só do ASUS TUF F15 (FX507VU). O perfil `nvidia-laptop` importa este arquivo;
# o que vale também para o gregio-note continua em modules/core.
{ ... }: {
  imports = [
    ./gpu.nix
    ./tuning.nix
    ./docker.nix
    ./tiling.nix
  ];
}
