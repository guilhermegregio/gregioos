# Cliente HTTP/REST no terminal. Config via dotfiles, se houver.
{ pkgs, ... }: {
  home.packages = [ pkgs.slumber ];
}
