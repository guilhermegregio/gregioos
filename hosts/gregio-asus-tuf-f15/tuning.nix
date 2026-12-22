# Memória, boot e energia do ASUS.
{ lib, pkgs, ... }: {
  # Swap comprimido em RAM. Sem swap nenhum, o kernel já matou processo por
  # falta de memória. swappiness alta é o certo aqui: zram é bem mais rápido
  # que reler página do disco.
  zramSwap = {
    enable = true;
    algorithm = "zstd";
    memoryPercent = 50;
  };
  boot.kernel.sysctl = {
    "vm.swappiness" = 150;
    "vm.page-cluster" = 0;
  };

  # 1 s, não 0: o menu é o caminho de volta para uma geração anterior.
  boot.loader.timeout = 1;
  boot.loader.systemd-boot.configurationLimit = 8;
  systemd.services.NetworkManager-wait-online.enable = false;
  # Sem a animação: ela e o login automático do Hyprland esperavam um pelo outro
  # e somavam uns 5 s ao boot.
  boot.plymouth.enable = lib.mkForce false;

  # Limpeza diária em segundo plano, com 3 dias em vez dos 10 padrão. Não usar
  # `cleanOnBoot`: com o /tmp cheio, a remoção segurou o boot por 53 s.
  systemd.tmpfiles.rules = [ "q /tmp 1777 root root 3d" ];
  services.journald.settings.Journal.SystemMaxUse = "500M";

  # Perfil `performance` na tomada, `balanced` na bateria, e carga até 80%.
  systemd.services.asus-energia = {
    description = "Perfil de energia e limite de carga do ASUS";
    # graphical, não multi-user: o power-profiles-daemon sobe depois do
    # multi-user.target e a dependência viraria um ciclo.
    wantedBy = [ "graphical.target" ];
    wants = [ "power-profiles-daemon.service" ];
    after = [ "power-profiles-daemon.service" ];
    path = [ pkgs.power-profiles-daemon ];
    serviceConfig.Type = "oneshot";
    script = ''
      limite=/sys/class/power_supply/BAT0/charge_control_end_threshold
      if [ -w "$limite" ]; then echo 80 > "$limite"; fi

      perfil=balanced
      for fonte in /sys/class/power_supply/*; do
        case "$(cat "$fonte/type")" in
          Mains | USB)
            if [ "$(cat "$fonte/online" 2>/dev/null)" = 1 ]; then perfil=performance; fi
            ;;
        esac
      done
      powerprofilesctl set "$perfil"
    '';
  };
  services.udev.extraRules = ''
    SUBSYSTEM=="power_supply", KERNEL=="ADP0", ACTION=="change", RUN+="${pkgs.systemd}/bin/systemctl --no-block start asus-energia.service"
  '';

  # Keychron K2: o kernel o trata como teclado Apple genérico e deixa F1-F12 na
  # frente. Com 1, a fileira de cima volta a ser volume, brilho e mídia.
  boot.extraModprobeConfig = "options hid_apple fnmode=1";

  # O K2 usa Bluetooth clássico: ao acordar ou voltar de outro aparelho, é ele que
  # chama, e o notebook só escutava a cada ~1,3 s. Com isto, a cada ~0,16 s; a
  # reconexão ficou bem mais rápida (testado em 22/12/2026). O mouse (LE) não precisa.
  hardware.bluetooth.settings.General.FastConnectable = true;
}
