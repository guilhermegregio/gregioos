# Cliente de API (estilo Postman) no terminal. Config via dotfiles, se houver.
{ pkgs, ... }: {
  home.packages = [ pkgs.atac ];
}
