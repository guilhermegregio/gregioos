# Hyprland e niri lado a lado, em teste. O Hyprland abre no login automático;
# GNOME e niri ficam na tela de login.
# As configs moram no dotfiles (hypr, niri, waybar, fuzzel, mako), via stow.
# No fim do teste um dos dois blocos sai (plano asus-hyprland, T06).
{ pkgs, ... }: {
  # Explícito porque o módulo do niri se elege padrão quando ninguém define.
  services.displayManager.defaultSession = "hyprland-uwsm";

  # --- Hyprland
  programs.hyprland = {
    enable = true;
    withUWSM = true;
  };

  # --- niri
  programs.niri.enable = true;

  # --- comum às duas
  # Nomes estáveis: cardN troca entre boots, e os caminhos by-path têm `:`,
  # que é o separador do AQ_DRM_DEVICES.
  services.udev.extraRules = ''
    SUBSYSTEM=="drm", KERNEL=="card[0-9]", KERNELS=="0000:00:02.0", SYMLINK+="dri/intel"
    SUBSYSTEM=="drm", KERNEL=="card[0-9]", KERNELS=="0000:01:00.0", SYMLINK+="dri/nvidia"
    SUBSYSTEM=="drm", KERNEL=="renderD*", KERNELS=="0000:00:02.0", SYMLINK+="dri/intel-render"
  '';

  # Mostra as teclas na tela (Super+P). Precisa ler /dev/input, daí o módulo,
  # que cria o wrapper setuid.
  programs.wshowkeys.enable = true;

  # `programs.hyprlock` ligaria o hypridle junto; aqui não há bloqueio por
  # inatividade, só ao suspender (swayidle, iniciado pela sessão).
  security.pam.services.hyprlock = { };

  environment.systemPackages = with pkgs; [
    hyprlock
    swayidle
    swaybg
    waybar
    fuzzel
    mako
    libnotify
    bluetui # parear aparelhos Bluetooth (menu da barra)
    cliphist # histórico da área de transferência (Super+V)
    grim
    slurp
    wl-screenrec # grava a tela pela GPU (Super+Shift+5)
    xdg-user-dirs
    wayfreeze # congela a tela para capturar menus
    brightnessctl
    playerctl
    polkit_gnome
    xwayland-satellite # apps X11 no niri
  ];
  environment.pathsToLink = [ "/libexec" ]; # agente do polkit_gnome
}
