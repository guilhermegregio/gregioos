{ lib, host, ... }:
{
  imports = [
    ../../hosts/${host}/hardware.nix
    ../../modules/drivers
    ../../modules/core
  ]
  # O que é só daquela máquina. Opcional: nem todo host tem o arquivo.
  ++ lib.optional (builtins.pathExists ../../hosts/${host}/default.nix) ../../hosts/${host};
  # Enable GPU Drivers
  drivers.amdgpu.enable = false;
  drivers.nvidia.enable = false;
  drivers.nvidia-prime = {
    enable = false;
    intelBusID = "";
    nvidiaBusID = "";
  };
  drivers.intel.enable = false;
  vm.guest-services.enable = false;
}
