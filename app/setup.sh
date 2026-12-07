#!/usr/bin/env bash
# setup.sh
# ---------------------------------------------------------------------------
# Copia os arquivos de integracao deste repo (app/tmwa/, app/manaverse/) para
# dentro dos clones de TMWA/ e manaverse-mirror/ (na raiz do repo, irmaos de
# app/), e aplica os patches correspondentes.
#
# Pre-requisito: TMWA/ e manaverse-mirror/ ja devem ser clones git validos
# (ver README.md na raiz do repo pros comandos de clone).
#
# Uso (a partir da raiz do repo):
#   bash app/setup.sh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
TMWA_DIR="$REPO_ROOT/TMWA"
MANAVERSE_DIR="$REPO_ROOT/manaverse-mirror"

log() { echo "[setup] $*"; }
err() { echo "[setup] ERRO: $*" >&2; }

# ensure_clone <url> <dir> <nome>
# Clona se a pasta ainda nao for um repo git. A pasta vem do GitHub com um
# .gitkeep, e o git clone recusa pasta nao vazia, por isso o rm.
ensure_clone() {
    local url="$1" dir="$2" name="$3"
    if [ -d "$dir/.git" ]; then
        log "$name ja clonado -- pulando clone."
        return 0
    fi
    rm -f "$dir/.gitkeep"
    rmdir "$dir" 2>/dev/null || true
    log "clonando $name de $url ..."
    if ! git clone "$url" "$dir"; then
        mkdir -p "$dir" && touch "$dir/.gitkeep"
        err "falha ao clonar $name de $url."
        return 1
    fi
    touch "$dir/.gitkeep"
}

check_is_repo() {
    local dir="$1"
    local name="$2"
    if [ ! -d "$dir/.git" ]; then
        err "$name ($dir) nao parece um clone git valido -- rode o clone primeiro (ver README.md)."
        return 1
    fi
}

# ---------------------------------------------------------------------------
# TMWA
# ---------------------------------------------------------------------------
setup_tmwa() {
    log "== TMWA =="
    ensure_clone "https://github.com/themanaworld/tmwa.git" "$TMWA_DIR" "TMWA" || return 1

    mkdir -p "$TMWA_DIR/src/map"
    cp "$SCRIPT_DIR/tmwa/telemetry.hpp" "$SCRIPT_DIR/tmwa/telemetry.cpp" "$TMWA_DIR/src/map/"
    log "telemetry.hpp/.cpp copiados pra TMWA/src/map/"

    if grep -q "telemetry_log_move_cmd" "$TMWA_DIR/src/map/pc.cpp" 2>/dev/null; then
        log "pc.cpp ja parece ter os hooks de telemetria -- pulando git apply (evita erro de patch duplicado)."
    else
        if ! ( cd "$TMWA_DIR" && git apply --check "$SCRIPT_DIR/tmwa/pc.cpp.patch" && git apply "$SCRIPT_DIR/tmwa/pc.cpp.patch" ); then
            err "pc.cpp.patch NAO aplicou (conflito com o TMWA clonado?)."
            return 1
        fi
        log "pc.cpp.patch aplicado."
    fi
}

# ---------------------------------------------------------------------------
# manaverse-mirror
# ---------------------------------------------------------------------------
setup_manaverse() {
    log "== manaverse-mirror =="
    ensure_clone "https://git.themanaworld.org/mana/verse.git" "$MANAVERSE_DIR" "manaverse" || return 1

    # .h/.cpp sempre sobrescritos (fonte da verdade = app/manaverse/)
    mkdir -p "$MANAVERSE_DIR/src/ml"
    cp "$SCRIPT_DIR/manaverse/beingactionpredictor.h" "$SCRIPT_DIR/manaverse/beingactionpredictor.cpp" "$MANAVERSE_DIR/src/ml/"
    log "beingactionpredictor.h/.cpp copiados pra manaverse-mirror/src/ml/"

    # Cada patch tem um marcador proprio -- assim funciona tanto num ManaVerse
    # "limpo" (aplica os 4, em ordem) quanto no seu manaverse-mirror, que ja
    # tem os hooks da v1 commitados (so aplica o que falta).
    apply_if_missing "$MANAVERSE_DIR" "src/being/being.cpp"          "onBeingMove"               "being.cpp.patch"          "hooks de movimento/dano/ataque" || return 1
    apply_if_missing "$MANAVERSE_DIR" "src/Makefile.am"              "ml/beingactionpredictor"   "Makefile.am.patch"        "registro dos arquivos novos" || return 1
    apply_if_missing "$MANAVERSE_DIR" "src/being/being.cpp"          "checkAndConsumeTelegraph"  "being-telegraph.patch"    "telegraph em Being::logic()" || return 1
    apply_if_missing "$MANAVERSE_DIR" "src/progs/manaverse/client.cpp" "BeingActionPredictor"    "client.cpp.patch"         "init() do modelo no boot" || return 1
}

# apply_if_missing <repo> <arquivo-relativo> <marcador> <patch> <descricao>
apply_if_missing() {
    local repo="$1" file="$2" marker="$3" patch="$4" desc="$5"
    if grep -q "$marker" "$repo/$file" 2>/dev/null; then
        log "$desc: ja aplicado em $file -- pulando $patch."
    else
        if ! ( cd "$repo" && git apply --check "$SCRIPT_DIR/manaverse/$patch" && git apply "$SCRIPT_DIR/manaverse/$patch" ); then
            err "$desc: $patch NAO aplicou (conflito com o ManaVerse clonado?)."
            return 1
        fi
        log "$desc: $patch aplicado."
    fi
}

main() {
    local failed=0
    setup_tmwa || failed=1
    setup_manaverse || failed=1

    if [ "$failed" -eq 0 ]; then
        log "Setup concluido. Proximo passo: compilar -- ver app/tmwa/README.md e app/manaverse/FASE8_INTEGRACAO.md."
    else
        err "Setup incompleto -- corrija os erros acima e rode de novo (e seguro rodar mais de uma vez)."
        exit 1
    fi
}

main