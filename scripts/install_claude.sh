#!/bin/bash

set -e

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m' # No Color

# Directorio del repo de dotfiles (relativo al script)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOTFILES_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
CLAUDE_DIR="$DOTFILES_DIR/claude"

CLAUDE_HOME="$HOME/.claude"

# Marcas del bloque que este script gestiona dentro de ~/.claude/CLAUDE.md.
# El fichero es compartido con otros instaladores (ai-team usa
# "<!-- ai-team:orchestrator -->"), así que se delimita lo propio.
BLOCK_START="<!-- dotfiles:import -->"
BLOCK_END="<!-- /dotfiles:import -->"

echo -e "${GREEN}🔧 Instalando configuración de Claude Code...${NC}"

# ============================================
# Funciones auxiliares
# ============================================

# Ruta de backup con marca de tiempo; si ya existe una (dos backups del mismo
# fichero en el mismo segundo) añade un contador para no pisar la anterior.
unique_backup_path() {
    local base="${1}.bak.$(date +%Y%m%d%H%M%S)"
    local candidate="$base"
    local n=1
    while [[ -e "$candidate" ]] || [[ -L "$candidate" ]]; do
        candidate="${base}.${n}"
        n=$((n + 1))
    done
    echo "$candidate"
}

# Merge JSON con jq: repo manda en las claves que define, el local
# conserva las que el repo no toca. Útil para settings.json:
# permissions/statusLine vienen del repo (fuente de
# verdad); claves runtime que apps escriben en local (enabledPlugins,
# effortLevel, advisorModel...) se preservan intactas por exclusión.
merge_json_repo_wins() {
    local source="$1"
    local target="$2"
    local name="$3"

    if ! command -v jq >/dev/null 2>&1; then
        echo -e "${RED}❌ jq no instalado — no se puede mergear $name${NC}"
        return 1
    fi

    # Si no existe local, copia simple
    if [[ ! -f "$target" ]] && [[ ! -L "$target" ]]; then
        cp "$source" "$target"
        echo -e "${GREEN}✅ $name copiado desde repo (no existía local)${NC}"
        return 0
    fi

    # Si es symlink, romper antes (un symlink no es un local "real")
    if [[ -L "$target" ]]; then
        local backup="${target}.bak.$(date +%Y%m%d%H%M%S)"
        echo -e "${YELLOW}📦 Backup de symlink $name → $backup${NC}"
        mv "$target" "$backup"
        cp "$source" "$target"
        echo -e "${GREEN}✅ $name copiado desde repo (era symlink)${NC}"
        return 0
    fi

    # Merge: local + repo, repo gana en conflictos (el segundo argumento
    # de `*` sobrescribe). Claves que solo están en el local (hooks,
    # enabledPlugins, etc.) se preservan por exclusión. Arrays se
    # reemplazan, no se concatenan: el repo es la fuente de verdad
    # para permissions/statusLine.
    local tmp
    tmp="$(mktemp "${target}.XXXXXX")"
    if jq -s '.[1] * .[0]' "$source" "$target" > "$tmp"; then
        # Ya está como debe (mismo JSON, orden de claves aparte): ni backup
        # ni escritura, para que reinstalar no apile backups idénticos
        if [[ "$(jq -S . "$tmp")" == "$(jq -S . "$target")" ]]; then
            rm -f "$tmp"
            echo -e "${YELLOW}↔  $name ya está al día — skip${NC}"
            return 0
        fi
        local backup
        backup="$(unique_backup_path "$target")"
        cp "$target" "$backup"
        chmod --reference="$target" "$tmp"
        mv "$tmp" "$target"
        echo -e "${GREEN}✅ $name merged — repo manda, claves locales únicas se preservan${NC}"
        echo -e "${YELLOW}   Backup: $backup${NC}"
    else
        rm -f "$tmp"
        echo -e "${RED}❌ Error en merge JSON de $name — conservado original${NC}"
        return 1
    fi
}

# Copiar directorio del repo a ~/.claude (no symlink).
# Útil para output-styles/: aplicaciones (Claude Code, etc) pueden
# escribir en ~/.claude/output-styles/ y con symlink ensuciarían el
# repo. Con copia, los cambios externos quedan en local. Re-ejecutar
# el install actualiza desde el repo (sobrescribe con backup).
copy_directory() {
    local source="$1"
    local target="$2"
    local name="$3"

    # Si ya existe (symlink, dir o fichero), backup
    if [[ -e "$target" ]] || [[ -L "$target" ]]; then
        local backup="${target}.bak.$(date +%Y%m%d%H%M%S)"
        echo -e "${YELLOW}📦 Backup de $name existente → $backup${NC}"
        mv "$target" "$backup"
    fi

    # Copiar recursivamente
    cp -r "$source" "$target"
    echo -e "${GREEN}✅ $name copiado desde repo${NC}"
}

# Copiar fichero individual del repo a destino, con backup si existe.
# Útil para statusline-command.sh: el script vive en el repo pero se
# copia (no symlink) para que apps externas puedan modificarlo en local
# sin ensuciar el repo. Re-ejecutar el install sobrescribe con backup.
copy_file() {
    local source="$1"
    local target="$2"
    local name="$3"

    # Si ya existe (symlink, fichero), backup
    if [[ -e "$target" ]] || [[ -L "$target" ]]; then
        local backup="${target}.bak.$(date +%Y%m%d%H%M%S)"
        echo -e "${YELLOW}📦 Backup de $name existente → $backup${NC}"
        mv "$target" "$backup"
    fi

    cp "$source" "$target"
    echo -e "${GREEN}✅ $name copiado desde repo${NC}"
}

# Instalar el @import al CLAUDE.md del repo como BLOQUE DELIMITADO dentro
# de ~/.claude/CLAUDE.md, no como fichero completo.
#
# El fichero destino es compartido: otros instaladores escriben sus propios
# bloques ahí (ai-team inyecta "<!-- ai-team:orchestrator -->"), y las apps
# que escriben en ~/.claude/CLAUDE.md ensuciarían el repo si fuera symlink.
# Reescribirlo entero en cada reinstall se llevaría por delante todo eso, así
# que aquí solo se toca lo que hay entre las marcas de dotfiles.
install_import_block() {
    local source="$1"
    local target="$2"
    local name="$3"
    local import_line="@$source"

    local block
    block="$(printf '%s\n%s\n%s' "$BLOCK_START" "$import_line" "$BLOCK_END")"

    # Un symlink no es un fichero local "real": se respalda y se rompe el
    # enlace antes de escribir, para no modificar el repo a través de él
    if [[ -L "$target" ]]; then
        local link_backup="${target}.bak.$(date +%Y%m%d%H%M%S)"
        echo -e "${YELLOW}📦 Backup de symlink $name → $link_backup${NC}"
        mv "$target" "$link_backup"
    fi

    if [[ ! -f "$target" ]]; then
        printf '%s\n' "$block" > "$target"
        echo -e "${GREEN}✅ $name creado con el bloque de import${NC}"
        return 0
    fi

    # Marcas descuadradas (bloque abierto sin cerrar) = no se puede recortar
    # sin arriesgarse a borrar todo lo que venga detrás. Se aborta sin tocar
    # el fichero en vez de adivinar dónde acaba el bloque.
    local n_start n_end
    n_start=$(grep -c -F -x "$BLOCK_START" "$target" || true)
    n_end=$(grep -c -F -x "$BLOCK_END" "$target" || true)
    if [[ "$n_start" != "$n_end" ]]; then
        echo -e "${RED}❌ $name tiene las marcas de dotfiles descuadradas ($n_start de apertura, $n_end de cierre)${NC}"
        echo -e "${RED}   Arréglalo a mano antes de reinstalar — no se ha tocado el fichero${NC}"
        return 1
    fi

    # Resto del fichero = todo menos el bloque de dotfiles y menos la línea
    # de import suelta que instalaban las versiones anteriores de este script
    # (sin quitarla quedaría debajo del bloque nuevo y el CLAUDE.md del repo
    # se cargaría dos veces). Lo demás se conserva intacto, bloque de ai-team
    # incluido.
    #
    # Dos ajustes de espaciado para que reinstalar no engorde el fichero: se
    # descarta la línea en blanco que seguía a lo recortado (era su separador,
    # ya no separa nada) y las líneas en blanco iniciales que quedan al
    # quitar algo que estaba arriba del todo.
    local rest
    rest="$(awk -v s="$BLOCK_START" -v e="$BLOCK_END" -v imp="$import_line" '
        $0 == s   { skip = 1; next }
        $0 == e   { skip = 0; drop_blank = 1; next }
        skip      { next }
        $0 == imp { drop_blank = 1; next }
        drop_blank && $0 ~ /^[[:space:]]*$/ { drop_blank = 0; next }
        { drop_blank = 0 }
        !started && $0 ~ /^[[:space:]]*$/ { next }
        { started = 1; print }
    ' "$target")"

    local desired
    if [[ -n "$rest" ]]; then
        desired="$(printf '%s\n\n%s' "$block" "$rest")"
    else
        desired="$block"
    fi

    # Ya está como debe: ni backup ni escritura (mismo patrón que los
    # targets de symlink del Makefile)
    if [[ "$desired" == "$(cat "$target")" ]]; then
        echo -e "${YELLOW}↔  $name ya tiene el bloque de import — skip${NC}"
        return 0
    fi

    local backup="${target}.bak.$(date +%Y%m%d%H%M%S)"
    cp "$target" "$backup"
    printf '%s\n' "$desired" > "$target"
    echo -e "${GREEN}✅ $name actualizado — bloque de dotfiles reescrito, el resto intacto${NC}"
    echo -e "${YELLOW}   Backup: $backup${NC}"
}

# Instalar las skills del repo en ~/.claude/skills/, una a una.
#
# El destino es compartido: ai-team instala ahí las suyas (organic-*, _shared)
# y Claude Code deja las sincronizadas. Por eso no se copia el directorio
# entero como con output-styles/: solo se toca la carpeta de cada skill que
# este repo trae, y las demás ni se miran.
#
# El backup de una skill que cambia NO se deja junto a ella: cualquier carpeta
# con un SKILL.md dentro de ~/.claude/skills/ se carga como skill, así que un
# "brain.bak.<fecha>" ahí aparecería como una segunda skill con el mismo
# nombre. Va a un directorio hermano, fuera del que Claude Code lee.
install_skills() {
    local source_root="$1"
    local target_root="$2"
    local backup_root="$3"

    if [[ ! -d "$source_root" ]]; then
        return 0
    fi

    mkdir -p "$target_root"

    local skill_dir name target backup
    for skill_dir in "$source_root"/*/; do
        # Sin SKILL.md no es una skill (y cubre el glob sin coincidencias,
        # que bash deja como texto literal)
        [[ -f "${skill_dir}SKILL.md" ]] || continue

        skill_dir="${skill_dir%/}"
        name="$(basename "$skill_dir")"
        target="$target_root/$name"

        if [[ -e "$target" ]] || [[ -L "$target" ]]; then
            # Ya está como debe: ni backup ni escritura
            if [[ -d "$target" ]] && [[ ! -L "$target" ]] && diff -rq "$skill_dir" "$target" >/dev/null 2>&1; then
                echo -e "${YELLOW}↔  skill $name ya está al día — skip${NC}"
                continue
            fi
            mkdir -p "$backup_root"
            backup="$(unique_backup_path "$backup_root/$name")"
            mv "$target" "$backup"
            echo -e "${YELLOW}📦 Backup de la skill $name → $backup${NC}"
        fi

        cp -r "$skill_dir" "$target"
        echo -e "${GREEN}✅ skill $name copiada desde repo${NC}"
    done
}

# Limpieza de la instalación antigua del hook de notificaciones: versiones
# anteriores de este script copiaban notify-hook.sh a ~/.claude y declaraban
# los hooks Stop/Notification en settings.json. El repo ya no lo distribuye,
# pero el merge conserva las claves locales únicas, así que sin esta limpieza
# el hook seguiría disparándose en cada máquina ya instalada.
#
# Solo se quitan las entradas de hook cuyo comando menciona notify-hook.sh;
# cualquier otro hook (ai-team...) y cualquier otra clave quedan intactos. Un
# evento que se queda vacío se elimina, y el objeto "hooks" también si queda
# vacío. Sin nada que limpiar no hay backup ni escritura.
remove_legacy_notify_hook() {
    local settings="$1"
    local script="$2"

    if [[ -f "$settings" ]]; then
        if ! command -v jq >/dev/null 2>&1; then
            echo -e "${RED}❌ jq no instalado — no se puede limpiar el hook antiguo de settings.json${NC}"
            return 1
        fi

        local jq_defs='def is_notify: ((.command? // "") | tostring | contains("notify-hook.sh"));
            def group_has_notify: (((.hooks? // []) | type) == "array") and any(.hooks[]?; is_notify);'

        local has_legacy
        if ! has_legacy="$(jq -r "$jq_defs"' [.hooks[]?[]? | group_has_notify] | any' "$settings")"; then
            echo -e "${RED}❌ No se pudo leer settings.json para limpiar el hook antiguo — conservado original${NC}"
            return 1
        fi

        if [[ "$has_legacy" == "true" ]]; then
            local tmp
            tmp="$(mktemp "${settings}.XXXXXX")"
            if ! jq "$jq_defs"'
                (.hooks // {}) as $before
                | if $before == {} then . else
                    .hooks |= with_entries(
                        if any(.value[]?; group_has_notify) then
                            .value |= ([.[] | if group_has_notify then .hooks |= map(select(is_notify | not)) else . end]
                                       | map(select((.hooks? // [1]) != [])))
                            | select(.value | length > 0)
                        else . end)
                    | if .hooks == {} then del(.hooks) else . end
                  end' "$settings" > "$tmp"; then
                rm -f "$tmp"
                echo -e "${RED}❌ Error limpiando el hook antiguo de settings.json — conservado original${NC}"
                return 1
            fi

            local backup
            backup="$(unique_backup_path "$settings")"
            cp "$settings" "$backup"
            chmod --reference="$settings" "$tmp"
            mv "$tmp" "$settings"
            echo -e "${GREEN}✅ settings.json: hooks de notify-hook.sh eliminados — el resto intacto${NC}"
            echo -e "${YELLOW}   Backup: $backup${NC}"
        fi
    fi

    if [[ -e "$script" ]] || [[ -L "$script" ]]; then
        local script_backup
        script_backup="$(unique_backup_path "$script")"
        mv "$script" "$script_backup"
        echo -e "${GREEN}✅ notify-hook.sh antiguo retirado de ~/.claude${NC}"
        echo -e "${YELLOW}   Movido a: $script_backup${NC}"
    fi
}

# ============================================
# Claude Code
# ============================================

echo ""
echo -e "${GREEN}=== Claude Code ===${NC}"

# Crear directorio ~/.claude si no existe
mkdir -p "$CLAUDE_HOME"

# CLAUDE.md: bloque delimitado con un @import al del repo (no symlink) —
# evita que apps que escriben en ~/.claude/CLAUDE.md ensucien el repo, y
# deja intacto lo que otros instaladores hayan puesto en ese fichero
install_import_block "$CLAUDE_DIR/CLAUDE.md" "$CLAUDE_HOME/CLAUDE.md" "CLAUDE.md"

# settings.json: merge con jq (repo manda, claves locales únicas
# se preservan). El repo es fuente de verdad para permissions/
# statusLine; claves runtime que escribe Claude Code en local
# (enabledPlugins, effortLevel, advisorModel...) no las define el
# repo, así que el merge no las toca.
merge_json_repo_wins "$CLAUDE_DIR/settings.json" "$CLAUDE_HOME/settings.json" "settings.json"

# Hook de notificaciones retirado del repo: limpia lo que dejó una instalación
# anterior (entradas en settings.json y el script copiado)
remove_legacy_notify_hook "$CLAUDE_HOME/settings.json" "$CLAUDE_HOME/notify-hook.sh"

# statusline-command.sh: script que pinta la status line de Claude Code.
# Se copia (no symlink) para que apps externas puedan modificarlo en
# local sin ensuciar el repo.
copy_file "$CLAUDE_DIR/statusline-command.sh" "$CLAUDE_HOME/statusline-command.sh" "statusline-command.sh"

# skills/: las del asistente personal (brain...) se copian una a una a
# ~/.claude/skills/, sin tocar las que otros instalan ahí (ai-team, las
# sincronizadas). Las de stack (nestjs, react, symfony...) siguen yendo por
# proyecto con `npx autoskills` — solo se cargan donde aplican.
install_skills "$CLAUDE_DIR/skills" "$CLAUDE_HOME/skills" "$CLAUDE_HOME/skills.bak"

# La skill brain necesita saber dónde está el Brain en ESTA máquina. La ruta
# no se versiona: es una línea fuera de los bloques en ~/.claude/CLAUDE.md,
# que este script nunca escribe. Aquí solo se avisa si falta.
if ! grep -qE '^- Brain: ' "$CLAUDE_HOME/CLAUDE.md" 2>/dev/null; then
    echo -e "${YELLOW}ℹ️  Brain sin configurar en esta máquina — añade a ~/.claude/CLAUDE.md, fuera de los bloques:${NC}"
    echo -e "${YELLOW}     - Brain: /ruta/absoluta/a/tu/Brain${NC}"
fi

# Copiar directorio output-styles/ (no symlink: apps externas pueden
# escribir aquí y ensuciarían el repo)
copy_directory "$CLAUDE_DIR/output-styles" "$CLAUDE_HOME/output-styles" "output-styles/"

echo ""
echo -e "${GREEN}✅ Claude Code configurado${NC}"

# ============================================
# Resumen
# ============================================

echo ""
echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}  Instalación completada${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""
echo -e "  Claude Code:"
echo -e "    ${YELLOW}~/.claude/CLAUDE.md${NC}                → bloque delimitado con @import (el resto del fichero, intacto)"
echo -e "    ${YELLOW}~/.claude/settings.json${NC}            → merge JSON (repo manda, claves locales únicas se preservan)"
echo -e "    ${YELLOW}~/.claude/statusline-command.sh${NC}    → copiado del repo (no symlink)"
echo -e "    ${YELLOW}~/.claude/output-styles/${NC}           → copiado del repo (no symlink)"
echo -e "    ${YELLOW}~/.claude/skills/${NC}                  → las skills del repo, copiadas una a una (las de otros, intactas)"

echo ""
echo -e "${GREEN}🎉 ¡Todo listo!${NC}"
