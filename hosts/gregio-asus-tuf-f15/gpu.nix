# GPU híbrida: a Intel desenha a sessão e decodifica vídeo; a RTX 4050 fica
# suspensa até alguém pedir (`nvidia-offload <app>`) ou até ligar a HDMI, que
# nesta máquina sai fisicamente da NVIDIA.
{ pkgs, lib, ... }: {
  services.xserver.videoDrivers = lib.mkForce [ "modesetting" "nvidia" ];

  hardware.graphics = {
    enable = true;
    extraPackages = with pkgs; [
      intel-media-driver # VA-API (driver iHD)
      vpl-gpu-rt # QuickSync
    ];
  };
  environment.sessionVariables.LIBVA_DRIVER_NAME = "iHD";

  hardware.nvidia = {
    open = true;
    modesetting.enable = true;
    nvidiaSettings = false;
    powerManagement.enable = true; # preserva a VRAM ao suspender
    powerManagement.finegrained = true; # desliga a placa quando ociosa
    prime = {
      offload.enable = true;
      offload.enableOffloadCmd = true;
      intelBusId = "PCI:0@0:2:0";
      nvidiaBusId = "PCI:1@0:0:0";
    };
  };

  environment.systemPackages = [ pkgs.libva-utils ]; # vainfo
}
