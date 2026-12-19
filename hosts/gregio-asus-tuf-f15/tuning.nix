# Memória, boot e energia do ASUS.
{ pkgs, ... }: {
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

  boot.tmp.cleanOnBoot = true;
  services.journald.settings.Journal.SystemMaxUse = "500M";

  # Perfil `performance` na tomada, `balanced` na bateria, e carga até 80%.
  systemd.services.asus-energia = {
    description = "Perfil de energia e limite de carga do ASUS";
    wantedBy = [ "multi-user.target" ];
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
}
