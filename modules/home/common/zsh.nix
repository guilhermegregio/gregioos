{ pkgs, lib, host, config, ... }:
let
  # O comando por baixo muda de plataforma, o alias não: `fr` e `fu` são os
  # mesmos nas três máquinas. O `--hostname` casa com o attr em
  # nixosConfigurations/darwinConfigurations, que é o hostname real.
  nh = if pkgs.stdenv.hostPlatform.isDarwin then "nh darwin" else "nh os";
in {
  programs.zsh = {
    enable = true;
    autosuggestion.enable = true;
    enableCompletion = true;
    # O cache só é revalidado uma vez por dia: com `-C` o compinit pula a
    # checagem de cada arquivo do fpath, que é o grosso do custo.
    completionInit = ''
      autoload -Uz compinit
      () {
        setopt local_options extended_glob
        local dump="''${XDG_CACHE_HOME:-$HOME/.cache}/zsh/zcompdump"
        if [[ -n $dump(#qN.mh-20) ]]; then
          compinit -C -d "$dump"
        else
          mkdir -p "''${dump:h}"
          compinit -i -d "$dump"
          touch "$dump"
        fi
      }
    '';

    autocd = true;
    defaultKeymap = "viins";
    setOptions = [
      "AUTO_PUSHD"
      "PUSHD_IGNORE_DUPS"
      "PUSHD_SILENT"
      "PUSHD_TO_HOME"
      "EXTENDED_GLOB"
      "COMPLETE_IN_WORD"
      "ALWAYS_TO_END"
      "NO_CASE_GLOB"
      "NO_CLOBBER" # `>` não sobrescreve arquivo; use `>!`
      "NO_FLOW_CONTROL"
    ];
    dotDir = "${config.xdg.configHome}/zsh";

    profileExtra = "";

    initContent = ''
      export PNPM_HOME=~/.pnpm
      export PATH=$PATH:$PNPM_HOME
      export PATH="$HOME/.local/bin:$PATH"
      export CLAUDE_CODE_NO_FLICKER=1

      # Completion: ignora maiúsculas, agrupa por tipo e tolera um erro.
      zstyle ':completion:*' matcher-list 'm:{[:lower:]}={[:upper:]}' 'm:{[:upper:]}={[:lower:]}' 'r:|[._-]=* r:|=*' 'l:|=* r:|=*'
      zstyle ':completion:*' completer _complete _match _approximate
      zstyle ':completion:*' group-name ""
      zstyle ':completion:*' squeeze-slashes true
      zstyle ':completion:*:descriptions' format '[%d]'
      zstyle ':completion:*:default' list-colors ''${(s.:.)LS_COLORS}

      # `...` vira `../..` enquanto se digita.
      expand-dots() {
        if [[ $LBUFFER == (|*[[:space:]/]).. ]]; then LBUFFER+='/..'; else LBUFFER+='.'; fi
      }
      zle -N expand-dots
      bindkey -M viins . expand-dots
      bindkey -M isearch . self-insert 2>/dev/null

      # O modo vi puro do zsh não apaga antes do ponto de inserção nem trata
      # Home/End/Delete.
      bindkey -M viins '^?' backward-delete-char '^H' backward-delete-char
      bindkey -M viins '^A' beginning-of-line '^E' end-of-line
      for mapa in viins vicmd; do
        bindkey -M $mapa '^[[H' beginning-of-line '^[[F' end-of-line
        bindkey -M $mapa '^[[3~' delete-char
        bindkey -M $mapa '^[[1;5D' vi-backward-word '^[[1;5C' vi-forward-word
      done
      unset mapa
      bindkey -M viins '^[[Z' reverse-menu-complete
      autoload -Uz edit-command-line
      zle -N edit-command-line
      bindkey -M vicmd '^X^E' edit-command-line

      # Título da janela: diretório parado, comando rodando.
      autoload -Uz add-zsh-hook
      titulo-dir() { print -Pn '\e]2;%~\a'; }
      titulo-cmd() { print -n '\e]2;'; print -rn -- "''${1%% *}"; print -n '\a'; }
      if [[ $TERM != (dumb|linux) ]]; then
        add-zsh-hook precmd titulo-dir
        add-zsh-hook preexec titulo-cmd
      fi
    '';

    history = {
      expireDuplicatesFirst = true;
      ignoreDups = true;
      ignoreSpace = true;
      save = 20000;
      size = 20000;
      share = true;
    };

    shellAliases = {
      g = "git";
      sv = "sudo nvim";
      fr = "${nh} switch --hostname ${host}";
      fu = "${nh} switch --hostname ${host} --update";

      v = "nvim";
      #cat = "bat";
      ls = "eza --icons=auto";
      ll = "eza -lh --icons=auto --grid --group-directories-first";
      la = "eza -lah --icons=auto --grid --group-directories-first";

      top = "btop";
      htop = "btop";

      ls-env = "fd -H -I -t f -E node_modules -E .git -E .next -E .direnv -E .nx -E .turbo -E .cache -E dist -E build '^\\.env'";
    } // lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
      # `switch-to-configuration` é do NixOS; e o binário do zed-editor no nixpkgs chama-se `zeditor` (no
      # macOS o cask já instala como `zed`).
      ncg =
        "nix-collect-garbage --delete-old && sudo nix-collect-garbage -d && sudo /run/current-system/bin/switch-to-configuration boot";
      zed = "zeditor";
    };

    plugins = [
      {
        name = "zsh-nix-shell";
        file = "nix-shell.plugin.zsh";
        src = pkgs.fetchFromGitHub {
          owner = "chisui";
          repo = "zsh-nix-shell";
          rev = "v0.8.0";
          sha256 = "1lzrn0n4fxfcgg65v0qhnj7wnybybqzs4adz7xsrkgmcsr0ii8b7";
        };
      }
      {
        name = "fast-syntax-highlighting";
        src = "${pkgs.zsh-fast-syntax-highlighting}/share/zsh/plugins/fast-syntax-highlighting";
      }
      {
        name = "forgit";
        src = "${pkgs.zsh-forgit}/share/zsh/zsh-forgit";
      }
      # {
      #   name = "fzf-tab";
      #   src = "${pkgs.zsh-fzf-tab}/share/fzf-tab";
      # }
      {
        name = "fzf-tab";
        src = pkgs.fetchFromGitHub {
          owner = "Aloxaf";
          repo = "fzf-tab";
          rev = "c2b4aa5ad2532cca91f23908ac7f00efb7ff09c9";
          sha256 = "1b4pksrc573aklk71dn2zikiymsvq19bgvamrdffpf7azpq6kxl2";
        };
      }
    ];
  };
}
