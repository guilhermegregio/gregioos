# GregioOS

[![Demonstração do ambiente no NixOS com Hyprland](https://raw.githubusercontent.com/guilhermegregio/dotfiles/main/docs/showcase.webp)](https://github.com/guilhermegregio/dotfiles/blob/main/docs/showcase.mp4)

▶ [Ver o vídeo completo (3 min)](https://github.com/guilhermegregio/dotfiles/blob/main/docs/showcase.mp4) — o ASUS TUF F15 com
NixOS e Hyprland. A barra e as configs moram no
[dotfiles](https://github.com/guilhermegregio/dotfiles).

Configuração de três máquinas num flake só: dois MacBooks e um notebook Linux.
**NixOS** e **nix-darwin**, com **home-manager** compartilhado entre os dois
mundos — o ambiente de terminal é o mesmo em qualquer uma delas.

| host (attr do flake) | máquina | sistema |
| --- | --- | --- |
| `gregio-asus-tuf-f15` | ASUS TUF F15 | NixOS · x86_64 |
| `gregio-note` | notebook secundário | NixOS · x86_64 |
| `CV9NF4V0H6` | MacBook de trabalho | macOS · aarch64 |
| `nxt-os-01` | MacBook pessoal | macOS · aarch64 |

O attr **é o hostname real** da máquina. No macOS isso faz `darwin-rebuild
--flake .` resolver o host sozinho, sem `#nome`.

## Este repo é uma parte do setup

| | |
| --- | --- |
| **gregioos** (aqui) | sistema, pacotes e o que depende de host ou plataforma |
| **[dotfiles](https://github.com/guilhermegregio/dotfiles)** | os arquivos de `~/.config` que se editam |
| **`kb scaffold`** | o workspace (`~/code`, `worktrees`, `.scratchpad`) e o `~/.claude/CLAUDE.md` |

A razão da divisão é prática: config gerada pelo nix vira symlink read-only no
store, e mudar uma linha exigiria `fr`. No dotfiles, gerenciado com
[GNU stow](https://www.gnu.org/software/stow/), editar é editar — o efeito é
imediato e o `git diff` mostra o que mudou.

O critério de qual vai onde: **depende de host, plataforma ou nix store → fica
aqui; config pura que se itera → vai para o dotfiles.** Cada arquivo tem um
dono só; os dois nunca gerenciam o mesmo.

O terceiro pedaço é o que o **agente** precisa para trabalhar aqui: os
diretórios de trabalho e as regras do ecossistema no `~/.claude/CLAUDE.md`.
Isso é do `kb scaffold` (engine `kb`, instalado por este repo), e o `kb doctor`
é o checklist que diz o que ainda falta numa estação — cada `✗` já vem com o
comando de correção. Ver os guias de
[NixOS](./docs/nova-maquina-nixos.md) e [macOS](./docs/nova-maquina-macos.md).

## Um comando só, nas três

```bash
fr    # rebuild
fu    # rebuild + atualiza os inputs do flake
```

Por baixo muda o backend — `nh os switch` no Linux, `nh darwin switch` no
macOS — mas o que se digita é sempre o mesmo. Era um requisito de projeto, não
um detalhe.

```bash
nix flake check --all-systems   # valida os quatro hosts
ncg                             # garbage collect + reboot (só NixOS)
```

---

## O que roda

### Nas três máquinas

Tudo abaixo vem de `modules/home/common` e é idêntico em Linux e macOS.

- **Shell** — zsh com [prezto](https://github.com/sorin-ionescu/prezto),
  [starship](https://starship.rs), fzf-tab, zoxide, direnv, carapace
- **[herdr](https://herdr.dev)** — o multiplexer, usado em todas as máquinas:
  workspaces, panes e agentes de IA
- **Terminal** — [ghostty](https://ghostty.org)
- **Editor** — Neovim (LazyVim; a config vive no repo dotfiles)
- **Git** — git com [delta](https://github.com/dandavison/delta), lazygit, tig,
  `gh` e `gh-dash`
- **CLI** — eza, fd, ripgrep, bat, jq, yq, httpie, yazi, btop, fastfetch
- **Segredos** — sops + ssh-to-age (ver [docs/segredos-sops.md](docs/segredos-sops.md))

### Só no Linux

`modules/home/linux` e `modules/core`:

- **GNOME** com [Stylix](https://github.com/danth/stylix) (catppuccin-mocha),
  tema aplicado a GTK, Qt, terminais e editores de uma vez
- **Teclado** `us` variante `intl` com CapsLock como AltGr (`lv3:caps_switch`)
- zed, OBS Studio com plugins
- zen-browser, brave, chromium, obsidian, VS Code
- docker; drivers NVIDIA em `modules/drivers`

### Só no macOS

`modules/darwin` e `modules/home/darwin`:

- **[AeroSpace](https://github.com/nikitabobko/AeroSpace)** como window manager
  em tiling, com [JankyBorders](https://github.com/FelixKratz/JankyBorders)
  marcando a janela ativa
- **[Raycast](https://raycast.com)** como launcher
- **Touch ID no `sudo`**, inclusive dentro do multiplexer — o
  `pam_reattach` é o que faz funcionar no multiplexer
- Defaults do sistema declarados: dock, finder, NSGlobalDomain, repeat rate
- Apps via Homebrew cask: arc, zen, chrome, zed, dbeaver, obs, sf-symbols
- **Containers**: Docker Desktop no trabalho, [colima](https://github.com/abiosoft/colima)
  no pessoal — ver [a nota sobre o cliente `docker`](docs/nova-maquina-macos.md#containers)

---

## Estrutura

```
flake.nix                 # mkNixos e mkDarwin; um attr por host
hosts/<host>/             # o que é só daquela máquina
modules/
  core/                   # sistema NixOS
  drivers/                # GPU: nvidia, amdgpu, intel
  darwin/                 # sistema macOS: defaults, homebrew, touchid
  home/
    common/               # home-manager das TRÊS máquinas
    linux/                # dconf, stylix, zed, obs
    darwin/               # nh e CLIs do mac
  scripts/                # derivations de scripts próprios
profiles/nvidia-laptop/   # hardware + drivers + core (NixOS)
secrets/                  # cifrado com sops; seguro no repo
dev/                      # ferramentas de manutenção do próprio repo
docs/                     # guias
```

### A regra: comum por padrão, específico por exceção

`modules/home/common` vale para as três máquinas. Uma coisa só sai de lá quando
**não pode** ficar:

| motivo | exemplo | onde vai |
| --- | --- | --- |
| a opção não existe na outra plataforma | `stylix.*` no macOS | `home/linux/stylix.nix` |
| o pacote não builda lá | ghostty em darwin | `package = null` no próprio módulo comum |
| o binário tem outro nome | `zeditor` no Linux, `zed` no cask | `optionalAttrs` dentro do módulo |
| é de uma máquina só | CA corporativa, tokens | `hosts/<host>/default.nix` |

`hosts/<host>/` **só acrescenta**. Se você copiar um módulo comum para dentro de
um host, o desenho saiu do lugar.

O dispatch de plataforma usa `hostPlatform`, vindo de `specialArgs` —
**nunca** `pkgs.stdenv` dentro de `imports`, que dá recursão infinita.

---

## Guias

- [Nova máquina macOS](docs/nova-maquina-macos.md) — do zero ao `fr`
- [Nova máquina NixOS](docs/nova-maquina-nixos.md)
- [Segredos com sops](docs/segredos-sops.md) — como editar e autorizar máquinas

## Se você quiser usar isto

O repo é público e pode ser clonado à vontade, mas ele descreve *estas*
máquinas. Para adaptar:

1. Troque os hosts em `flake.nix` pelos seus — o attr tem de ser o hostname real
2. Refaça `hosts/<host>/variables.nix` (nome, e-mail, terminal, browser)
3. No NixOS, gere o seu `hardware.nix` com `nixos-generate-config`
4. Apague `secrets/` e `.sops.yaml` — são cifrados para chaves que você não tem
5. Reveja `modules/darwin/homebrew.nix`, que é gosto pessoal

O que provavelmente vale a pena copiar independente do resto: o helper
`mkDarwin`/`mkNixos` do `flake.nix`, a separação `common/linux/darwin`, e o
`dev/hm-snapshot.sh` para validar refatorações.
