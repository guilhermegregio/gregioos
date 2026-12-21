# Supabase CLI fixado na 2.122.1 (última v2), binário oficial do release.
#
# Por que fixar: na v3, `supabase db push` sem parâmetro mira o banco LOCAL e um `fu`
# traria isso sem aviso (NixOS/nixpkgs#586419 pula da 2.111.0 direto para a v3). O guia
# oficial manda passar pela v2 mais nova antes:
# https://supabase.com/docs/guides/local-development/cli/migrating-to-v3
#
# Por que não compilar do fonte como o nixpkgs: ele builda só `apps/cli-go`, que da 2.116.0
# em diante perdeu `migration`, `start`, `login`... O CLI completo é o `supabase` (Bun,
# arquivo único) + `supabase-go`, que ele procura AO LADO de si — os dois ficam juntos em
# $out/libexec/supabase e $out/bin só tem symlink.
#
# Guia: vault-pessoal/10-projects/gregioos/guides/supabase-cli-nixos.md
{
  lib,
  stdenvNoCC,
  fetchurl,
  patchelf,
  glibc,
  installShellFiles,
}:
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "supabase-cli";
  version = "2.122.1";

  src = fetchurl {
    url = "https://github.com/supabase/cli/releases/download/v${finalAttrs.version}/supabase_${finalAttrs.version}_linux_amd64.tar.gz";
    sha256 = "3e54b98e5ead7be0a3b0753526833d4cc9a55304e4d57da0d72f1efc342738ea";
  };

  sourceRoot = ".";

  nativeBuildInputs = [
    patchelf
    installShellFiles
  ];

  # O executável do Bun carrega o programa anexado ao próprio arquivo: strip o estraga.
  dontStrip = true;
  dontPatchELF = true;
  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall

    install -Dm755 supabase    $out/libexec/supabase/supabase
    # Estático: não precisa de patch.
    install -Dm755 supabase-go $out/libexec/supabase/supabase-go

    # Só glibc; troca o loader /lib64 (inexistente no NixOS) pelo da glibc do nixpkgs.
    patchelf \
      --set-interpreter ${glibc}/lib/ld-linux-x86-64.so.2 \
      --set-rpath ${lib.makeLibraryPath [ glibc ]} \
      $out/libexec/supabase/supabase

    mkdir -p $out/bin
    ln -s $out/libexec/supabase/supabase $out/bin/supabase

    runHook postInstall
  '';

  # Autocomplete gerado pelo próprio binário (sem rede no sandbox: o aviso de versão nova
  # vai pro stderr e não suja o script).
  postInstall = ''
    export HOME=$TMPDIR
    installShellCompletion --cmd supabase \
      --bash <($out/bin/supabase completion bash 2>/dev/null) \
      --zsh  <($out/bin/supabase completion zsh  2>/dev/null) \
      --fish <($out/bin/supabase completion fish 2>/dev/null)
  '';

  meta = {
    description = "Supabase CLI (binário oficial, fixado na última v2)";
    homepage = "https://github.com/supabase/cli";
    license = lib.licenses.mit;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "supabase";
  };
})
