{ pkgs ? import <nixpkgs> {} }:

pkgs.writeShellApplication {
  name = "wtree";

  runtimeInputs = with pkgs; [
    bash
    git
    fd
    ripgrep
    coreutils
    jq
  ];

  text = ''
    COMMAND="create"
    BRANCH=""
    BASE="main"
    USE_EXISTING=false
    FORCE=false
    FOCUS=true
    FORK_MODE=""        # "" | env | from
    FORK_FROM=""
    PROMPT_TEXT=""
    PROMPT_SET=false
    PROMPT_FILE=""

    print_usage() {
      cat <<'HELP'
    uso: wtree <branch> [opcoes]            # cria worktree + workspace no herdr com o Claude
         wtree --rm <branch> [-f]           # remove worktree, branch e workspace

    Cria um git worktree em ~/code/worktrees/<repo>-<branch> (<repo> e sempre o
    repo principal, mesmo rodando de dentro de outra worktree), copia os .env*,
    inicializa submodules, roda direnv allow + pnpm install e abre no herdr um
    workspace "<repo>-<branch>" com uma aba e um unico pane rodando o Claude na
    pasta da worktree. A sessao do Claude se chama "<repo>-<branch>".

    Modo create (default):
      --base <branch>        Branch base ao criar nova (default: main)
      --existing             Usar branch ja existente em vez de criar
      --fork                 Abre o Claude com o historico da conversa atual
                             (usa $CLAUDE_CODE_SESSION_ID; so funciona de dentro do Claude)
      --fork-from <id|nome>  Abre o Claude com o historico daquela sessao. O nome
                             e procurado so nas sessoes deste repo e das worktrees dele
      --prompt <texto>       Tarefa enviada ao Claude novo assim que ele abre
      --prompt-file <arq>    Igual, lendo a tarefa de um arquivo
      --no-focus             Nao muda o foco do herdr para o workspace novo

    No fork, a primeira mensagem diz a pasta e a branch novas, que so ali se edita
    e que o trabalho anterior segue na sessao original; sem tarefa, pede para
    aguardar instrucoes. Mudancas sem commit da origem nao vao junto (ha aviso).

    Ao terminar imprime pane=, workspace= e dir= para quem chamou acompanhar.

    Modo remove:
      --rm                   Ativa modo de remocao (pode rodar de qualquer worktree
                             do repo, menos a que vai ser removida)
      -f, --force            Forca git worktree remove -f e git branch -D

    Outros:
      --herdr                Aceito por compatibilidade; o herdr e o unico multiplexer
      -h, --help             Mostra este help
    HELP
    }

    die() {
      echo "wtree: $*" >&2
      exit 2
    }

    while [[ $# -gt 0 ]]; do
      case "$1" in
        --rm)
          COMMAND="remove"
          shift
          ;;
        --base)
          BASE="''${2:-}"
          [[ -n "$BASE" ]] || die "--base requer valor"
          shift 2
          ;;
        --existing)
          USE_EXISTING=true
          shift
          ;;
        -f|--force)
          FORCE=true
          shift
          ;;
        --fork)
          [[ "$FORK_MODE" != "from" ]] || die "--fork e --fork-from sao exclusivos"
          FORK_MODE="env"
          shift
          ;;
        --fork-from)
          [[ "$FORK_MODE" != "env" ]] || die "--fork e --fork-from sao exclusivos"
          FORK_FROM="''${2:-}"
          [[ -n "$FORK_FROM" ]] || die "--fork-from requer o id ou o nome da sessao"
          FORK_MODE="from"
          shift 2
          ;;
        --prompt)
          [[ -z "$PROMPT_FILE" ]] || die "--prompt e --prompt-file sao exclusivos"
          [[ $# -ge 2 ]] || die "--prompt requer o texto da tarefa"
          PROMPT_TEXT="$2"
          PROMPT_SET=true
          shift 2
          ;;
        --prompt-file)
          ! $PROMPT_SET || die "--prompt e --prompt-file sao exclusivos"
          PROMPT_FILE="''${2:-}"
          [[ -n "$PROMPT_FILE" ]] || die "--prompt-file requer um arquivo"
          shift 2
          ;;
        --no-focus)
          FOCUS=false
          shift
          ;;
        --herdr)
          shift
          ;;
        -h|--help)
          print_usage
          exit 0
          ;;
        -*)
          die "flag desconhecida: $1"
          ;;
        *)
          [[ -z "$BRANCH" ]] || die "argumento extra: $1"
          BRANCH="$1"
          shift
          ;;
      esac
    done

    if [[ -z "$BRANCH" ]]; then
      print_usage >&2
      exit 2
    fi

    if ! ORIGIN_ROOT=$(git rev-parse --show-toplevel 2>/dev/null); then
      die "nao esta em um git repo"
    fi
    # repo principal, mesmo quando chamado de dentro de outra worktree
    COMMON_DIR=$(git rev-parse --path-format=absolute --git-common-dir)
    MAIN_ROOT=$(dirname "$COMMON_DIR")
    if [[ "$(basename "$COMMON_DIR")" != ".git" || ! -d "$MAIN_ROOT" ]]; then
      MAIN_ROOT="$ORIGIN_ROOT"
    fi

    REPO_NAME=$(basename "$MAIN_ROOT")
    SAFE_BRANCH="''${BRANCH//\//-}"
    WORKTREE_BASE="$HOME/code/worktrees"
    WORKTREE_DIR="$WORKTREE_BASE/''${REPO_NAME}-''${SAFE_BRANCH}"
    SESSION_NAME="''${REPO_NAME}-''${SAFE_BRANCH}"

    if [[ "$COMMAND" == "remove" ]]; then
      if [[ "$ORIGIN_ROOT" == "$WORKTREE_DIR" ]]; then
        echo "wtree: nao da pra remover de dentro do proprio worktree" >&2
        echo "    cd para outro worktree (ex: o repo principal) e tente de novo" >&2
        exit 2
      fi

      # herdr: fecha so o estado do workspace (nunca mexe no git)
      ws_id=$(herdr workspace list 2>/dev/null \
        | jq -r --arg l "$SESSION_NAME" \
            '.result.workspaces[] | select(.label == $l) | .workspace_id' 2>/dev/null \
        | head -n1) || true
      if [[ -n "''${ws_id:-}" ]]; then
        echo "==> fechando workspace herdr '$SESSION_NAME'"
        herdr workspace close "$ws_id" >/dev/null 2>&1 || true
      fi

      if [[ -d "$WORKTREE_DIR" ]]; then
        echo "==> git worktree remove $WORKTREE_DIR"
        if $FORCE; then
          git -C "$MAIN_ROOT" worktree remove -f "$WORKTREE_DIR"
        else
          if ! err=$(git -C "$MAIN_ROOT" worktree remove "$WORKTREE_DIR" 2>&1); then
            echo "wtree: falha ao remover worktree:" >&2
            echo "    $err" >&2
            echo "    use -f para forcar" >&2
            exit 1
          fi
        fi
      else
        echo "==> worktree nao existe em $WORKTREE_DIR (skip)"
      fi

      echo "==> git branch -d $BRANCH"
      if $FORCE; then
        if ! err=$(git -C "$MAIN_ROOT" branch -D "$BRANCH" 2>&1); then
          echo "    (branch nao existia: $err)"
        fi
      else
        if ! err=$(git -C "$MAIN_ROOT" branch -d "$BRANCH" 2>&1); then
          echo "wtree: branch nao removida:" >&2
          echo "    $err" >&2
          echo "    use -f para forcar (git branch -D)" >&2
          exit 1
        fi
      fi

      echo "==> pronto. worktree, branch e workspace removidos"
      exit 0
    fi

    # ---------------------------------------------------------------------------
    # validacao: tudo antes do git worktree add, para que um erro nao crie nada
    # ---------------------------------------------------------------------------

    $FORCE && die "-f/--force so vale com --rm"

    command -v herdr >/dev/null 2>&1 || die "herdr nao encontrado no PATH"

    if [[ -n "$PROMPT_FILE" ]]; then
      [[ -f "$PROMPT_FILE" && -r "$PROMPT_FILE" ]] || die "arquivo de tarefa nao existe ou nao e legivel: $PROMPT_FILE"
      PROMPT_TEXT=$(cat "$PROMPT_FILE")
      PROMPT_SET=true
    fi
    if $PROMPT_SET && [[ -z "''${PROMPT_TEXT//[[:space:]]/}" ]]; then
      die "a tarefa esta vazia"
    fi

    # Resolve "nome" de sessao como o claude --resume: so sessoes deste repo
    # (repo principal + worktrees dele). O nome e o ultimo custom-title do transcript.
    resolve_session_name() {
      local name="$1" dirs=() wt enc best="" best_mtime=0 f last mt
      while IFS= read -r wt; do
        enc=$(printf '%s' "$wt" | sed 's/[^a-zA-Z0-9]/-/g')
        [[ -d "$HOME/.claude/projects/$enc" ]] && dirs+=("$HOME/.claude/projects/$enc")
      done < <(git -C "$MAIN_ROOT" worktree list --porcelain | sed -n 's/^worktree //p')
      [[ ''${#dirs[@]} -gt 0 ]] || return 1
      while IFS= read -r f; do
        last=$(jq -r 'select(.type == "custom-title") | .customTitle' "$f" 2>/dev/null | tail -n1)
        [[ "$last" == "$name" ]] || continue
        mt=$(stat -c %Y "$f")
        if (( mt > best_mtime )); then
          best_mtime=$mt
          best=$(basename "$f" .jsonl)
        fi
      done < <(rg -l -F --glob '*.jsonl' --max-depth 1 "\"customTitle\":$(jq -Rn --arg n "$name" '$n')" "''${dirs[@]}" 2>/dev/null || true)
      [[ -n "$best" ]] || return 1
      printf '%s\n' "$best"
    }

    UUID_RE='^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
    FORK_ID=""
    case "$FORK_MODE" in
      env)
        FORK_ID="''${CLAUDE_CODE_SESSION_ID:-}"
        if [[ -z "$FORK_ID" ]]; then
          echo "wtree: --fork precisa rodar de dentro do Claude (CLAUDE_CODE_SESSION_ID vazio)" >&2
          echo "    fora do Claude, use --fork-from <id ou nome da sessao>" >&2
          exit 2
        fi
        ;;
      from)
        if [[ "$FORK_FROM" =~ $UUID_RE ]]; then
          FORK_ID="$FORK_FROM"
        elif ! FORK_ID=$(resolve_session_name "$FORK_FROM"); then
          die "sessao '$FORK_FROM' nao encontrada neste repo (o nome so e achado nas sessoes do repo e das worktrees dele; use o id)"
        fi
        ;;
    esac

    # nome do agente no herdr: [a-z][a-z0-9_-]{0,31}, derivado da branch
    AGENT_NAME=$(printf '%s' "$SAFE_BRANCH" | tr '[:upper:]' '[:lower:]' | sed 's/[^a-z0-9_-]/-/g')
    [[ "$AGENT_NAME" =~ ^[a-z] ]] || AGENT_NAME="w-$AGENT_NAME"
    AGENT_NAME="''${AGENT_NAME:0:32}"
    if herdr agent get "$AGENT_NAME" >/dev/null 2>&1; then
      base_name="''${AGENT_NAME:0:29}"
      for i in $(seq 2 99); do
        if ! herdr agent get "$base_name-$i" >/dev/null 2>&1; then
          AGENT_NAME="$base_name-$i"
          break
        fi
      done
    fi
    [[ "$AGENT_NAME" =~ ^[a-z][a-z0-9_-]{0,31}$ ]] || die "nao consegui derivar um nome de agente valido de '$BRANCH'"

    [[ ! -e "$WORKTREE_DIR" ]] || { echo "wtree: $WORKTREE_DIR ja existe" >&2; exit 1; }
    if $USE_EXISTING; then
      git -C "$MAIN_ROOT" rev-parse --verify --quiet "refs/heads/$BRANCH" >/dev/null \
        || die "branch '$BRANCH' nao existe (sem --existing ela e criada)"
    else
      ! git -C "$MAIN_ROOT" rev-parse --verify --quiet "refs/heads/$BRANCH" >/dev/null \
        || die "branch '$BRANCH' ja existe (use --existing)"
      git -C "$MAIN_ROOT" rev-parse --verify --quiet "$BASE^{commit}" >/dev/null \
        || die "base '$BASE' nao existe"
    fi

    # avisos: o que nao vai junto para a worktree nova
    if [[ -n "$(git -C "$ORIGIN_ROOT" status --porcelain 2>/dev/null)" ]]; then
      echo "wtree: aviso: $ORIGIN_ROOT tem mudancas sem commit; elas NAO vao para a worktree nova" >&2
    fi
    ORIGIN_BRANCH=$(git -C "$ORIGIN_ROOT" symbolic-ref --quiet --short HEAD 2>/dev/null || echo "HEAD destacado")
    EXPECTED_BRANCH="$BASE"
    $USE_EXISTING && EXPECTED_BRANCH="$BRANCH"
    if [[ "$ORIGIN_BRANCH" != "$EXPECTED_BRANCH" ]]; then
      echo "wtree: aviso: a origem esta em '$ORIGIN_BRANCH', mas a worktree nova parte de '$EXPECTED_BRANCH'; commits de '$ORIGIN_BRANCH' fora de '$EXPECTED_BRANCH' NAO vao junto" >&2
    fi

    # ---------------------------------------------------------------------------
    # criacao
    # ---------------------------------------------------------------------------

    mkdir -p "$WORKTREE_BASE"

    echo "==> git worktree add $WORKTREE_DIR"
    if $USE_EXISTING; then
      git -C "$MAIN_ROOT" worktree add "$WORKTREE_DIR" "$BRANCH"
    else
      git -C "$MAIN_ROOT" worktree add -b "$BRANCH" "$WORKTREE_DIR" "$BASE"
    fi

    # Submodules ANTES de copiar .env: a copia faz mkdir -p do diretorio de destino,
    # e um .env dentro de submodule (ex.: vendor/<sub>/.env.example) criaria a pasta
    # do submodule ja populada — ai o init recusa com "destination path already
    # exists and is not an empty directory". Inicializando primeiro, a pasta ja esta
    # no commit certo e a copia so sobrescreve o arquivo dele, o que e inofensivo.
    if [[ -f "$WORKTREE_DIR/.gitmodules" ]]; then
      echo "==> git submodule update --init --recursive"
      git -C "$WORKTREE_DIR" submodule update --init --recursive
    fi

    echo "==> copiando .env*"
    copied=0
    while IFS= read -r -d "" envfile; do
      rel="''${envfile#"$ORIGIN_ROOT"/}"
      dest="$WORKTREE_DIR/$rel"
      mkdir -p "$(dirname "$dest")"
      cp "$envfile" "$dest"
      echo "    $rel"
      copied=$((copied + 1))
    done < <(fd -H -I -t f \
      -E node_modules -E .git -E .next -E .direnv -E .nx -E .turbo -E .cache -E dist -E build \
      '^\.env' "$ORIGIN_ROOT" --print0)
    if [[ $copied -eq 0 ]]; then
      echo "    (nenhum arquivo encontrado)"
    fi

    if command -v direnv >/dev/null 2>&1 && [[ -f "$WORKTREE_DIR/.envrc" ]]; then
      echo "==> direnv allow"
      (cd "$WORKTREE_DIR" && direnv allow)
    fi

    if command -v pnpm >/dev/null 2>&1 && [[ -f "$WORKTREE_DIR/package.json" ]]; then
      echo "==> pnpm install"
      (cd "$WORKTREE_DIR" && pnpm install)
    fi

    cd "$WORKTREE_DIR"

    echo "==> abrindo herdr workspace $SESSION_NAME"

    # worktree open e idempotente: abre o checkout existente como workspace
    # agrupado ao repo pai, ou retorna o workspace ja aberto
    RESP=$(herdr worktree open --cwd "$MAIN_ROOT" --path "$WORKTREE_DIR" \
      --label "$SESSION_NAME" --no-focus --json)
    WS_ID=$(jq -r '.result.workspace.workspace_id // empty' <<<"$RESP")
    PANE=$(jq -r '.result.root_pane.pane_id // empty' <<<"$RESP")

    if [[ -z "$WS_ID" || -z "$PANE" ]]; then
      echo "wtree: resposta inesperada do herdr worktree open:" >&2
      echo "    $RESP" >&2
      exit 1
    fi

    print_location() {
      echo "pane=$PANE"
      echo "workspace=$WS_ID"
      echo "dir=$WORKTREE_DIR"
    }

    not_sent() {
      echo "wtree: $1" >&2
      [[ -n "''${2:-}" ]] && echo "    $2" >&2
      if $PROMPT_SET || [[ -n "$FORK_ID" ]]; then
        echo "    a tarefa NAO foi enviada; a worktree continua em $WORKTREE_DIR" >&2
      else
        echo "    a worktree continua em $WORKTREE_DIR" >&2
      fi
      echo "    confira o pane $PANE (herdr agent read $PANE)" >&2
      print_location
      exit 1
    }

    CLAUDE_ARGS=(--prompt-suggestions false -n "$SESSION_NAME")
    if [[ -n "$FORK_ID" ]]; then
      CLAUDE_ARGS+=(--resume "$FORK_ID" --fork-session)
    fi

    echo "==> iniciando Claude ($AGENT_NAME) no pane $PANE"
    # o shell do pane novo pode levar um instante para ficar pronto
    start_err=""
    for _ in $(seq 1 20); do
      if start_err=$(herdr agent start "$AGENT_NAME" --kind claude --pane "$PANE" \
          --timeout 60000 -- "''${CLAUDE_ARGS[@]}" 2>&1 >/dev/null); then
        start_err=""
        break
      fi
      # agente ja apareceu (ex.: parado numa pergunta): nao adianta repetir
      if herdr agent get "$PANE" >/dev/null 2>&1; then
        break
      fi
      sleep 0.5
    done
    if [[ -n "$start_err" ]]; then
      not_sent "o Claude da worktree nao ficou pronto" "$start_err"
    fi

    MESSAGE=""
    if [[ -n "$FORK_ID" ]]; then
      MESSAGE="Esta sessao e um fork aberto pelo wtree. A partir de agora voce esta na worktree $WORKTREE_DIR, na branch $BRANCH. Edite arquivos somente dentro dessa pasta. Nao continue o trabalho anterior desta conversa: ele segue na sessao original."
      if $PROMPT_SET; then
        MESSAGE+=$'\n\nSua tarefa:\n\n'"$PROMPT_TEXT"
      else
        MESSAGE+=" Nao ha tarefa ainda: aguarde instrucoes."
      fi
    elif $PROMPT_SET; then
      MESSAGE="$PROMPT_TEXT"
    fi

    if [[ -n "$MESSAGE" ]]; then
      echo "==> enviando tarefa ao Claude"
      if ! send_err=$(herdr agent prompt "$PANE" "$MESSAGE" --wait \
          --until working --until blocked --timeout 30000 2>&1 >/dev/null); then
        not_sent "nao consegui entregar a tarefa ao Claude da worktree" "$send_err"
      fi
    fi

    if $FOCUS; then
      herdr workspace focus "$WS_ID" >/dev/null 2>&1 || true
      herdr agent focus "$PANE" >/dev/null 2>&1 || true
    fi

    echo "==> pronto"
    print_location
  '';
}
