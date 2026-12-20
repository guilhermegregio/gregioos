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

  # Super+P liga o leitor de teclas. O pacote traz uma regra que deixa qualquer
  # programa do grupo wheel ler o teclado inteiro sem senha; esta vem antes e
  # exige a senha. Mostrar e esconder o quadrinho (Super+Shift+P) não pede.
  security.polkit.extraConfig = ''
    polkit.addRule(function (action) {
      if (action.id === "one.alynx.showmethekey.cli") return polkit.Result.AUTH_ADMIN_KEEP;
    });
  '';

  # `programs.hyprlock` ligaria o hypridle junto; aqui não há bloqueio por
  # inatividade, só ao suspender (swayidle, iniciado pela sessão).
  security.pam.services.hyprlock = { };

  environment.systemPackages = with pkgs; [
    hyprlock
    swayidle
    swaybg
    quickshell # a ilha (dotfiles/ilha); waybar, mako e fuzzel são a reserva
    adwaita-fonts # fonte da ilha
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
    showmethekey # leitor usado pelo mostra-teclas; traz a ação do polkit
    (import ../../modules/scripts/mostra-teclas.nix { inherit pkgs; })
    wayfreeze # congela a tela para capturar menus
    brightnessctl
    playerctl
    polkit_gnome
    xwayland-satellite # apps X11 no niri
  ];
  environment.pathsToLink = [ "/libexec" ]; # agente do polkit_gnome
}
