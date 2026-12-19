# O build cache chegou a 132 GB por falta de limite.
{ ... }: {
  virtualisation.docker.daemon.settings.builder.gc = {
    enabled = true;
    defaultKeepStorage = "20GB";
  };
}
