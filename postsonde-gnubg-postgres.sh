#!/usr/bin/env bash
# ==============================================================================
# RAW INTERFACE // postsonde
# Project:  GNU Backgammon PostgreSQL Auto-Setup (Debian / MX Linux / Ubuntu)
# Author:   postsonde.github.io
# License:  GNU GPLv3
# ==============================================================================
set -euo pipefail

# Dracula Palette (24-bit TrueColor)
PURPLE='\033[38;2;189;147;249m'
PINK='\033[38;2;255;121;198m'
CYAN='\033[38;2;139;233;253m'
GREEN='\033[38;2;80;250;123m'
YELLOW='\033[38;2;241;250;140m'
RED='\033[38;2;255;85;85m'
COMMENT='\033[38;2;98;114;164m'
BOLD='\033[1m'
NC='\033[0m'

info()  { echo -e "${CYAN}[>]${NC} $1"; }
ok()    { echo -e "${GREEN}[✓]${NC} $1"; }
warn()  { echo -e "${YELLOW}[!]${NC} $1"; }
error() { echo -e "${RED}[✗]${NC} $1" >&2; }

GNUBG_DIR="$HOME/.gnubg"
CONFIG_FILE="$GNUBG_DIR/gnubgautorc"

show_banner() {
    local MODE="${1:-SETUP}"
    local TITLE="GNU BACKGAMMON  ::  POSTGRESQL DB :: ${MODE}"
    echo -e "${PURPLE}${BOLD}"
    printf "  ⚡ RAW INTERFACE // postsonde\n"
    printf "  ╭──────────────────────────────────────────────────────╮\n"
    printf "  │  %-52s│\n" "$TITLE"
    printf "  ╰──────────────────────────────────────────────────────╯\n"
    echo -e "${NC}"
}

show_help() {
    show_banner "HELP"
    echo -e "${BOLD}USAGE:${NC} ./postsonde-gnubg-postgres.sh ${CYAN}[OPTION]${NC}"
    echo
    echo -e "${BOLD}OPTIONS:${NC}"
    echo -e "  ${GREEN}${BOLD}(no option)${NC}       ${GREEN}Interactive setup: deps, PostgreSQL role & gnubgautorc.${NC}"
    echo -e "  ${CYAN}${BOLD}-s, --status${NC}      ${CYAN}Check packages, PostgreSQL daemon, DB & config.${NC}"
    echo -e "  ${CYAN}${BOLD}-b, --backup${NC}      ${CYAN}Export 'gnubg' PostgreSQL database to an .sql dump.${NC}"
    echo -e "  ${YELLOW}${BOLD}-u, --uninstall${NC}   ${YELLOW}Remove DB, role, config & DB pkgs (keeps gnubg & .sgf).${NC}"
    echo -e "  ${PURPLE}${BOLD}-h, --help${NC}        ${PURPLE}Show this help message and exit.${NC}"
    echo
    echo -e "${BOLD}EXAMPLES:${NC}"
    echo -e "  ${GREEN}./postsonde-gnubg-postgres.sh${NC}  ${COMMENT}# Interactive install set your username & pw${NC}"
    echo -e "  ${CYAN}./postsonde-gnubg-postgres.sh --backup${NC} && ${YELLOW}./postsonde-gnubg-postgres.sh --uninstall${NC}"
    echo
}

check_not_root_and_closed() {
    if [[ "$EUID" -eq 0 ]]; then
        error "Do not run this script with sudo."
        error "Run it as your normal user; sudo will be requested when needed."
        exit 1
    fi

    if pgrep -x "gnubg" >/dev/null 2>&1; then
        error "GNU Backgammon is currently running."
        error "Close it first so it doesn't overwrite ~/.gnubg/gnubgautorc."
        exit 1
    fi
}

pkg_installed() {
    dpkg-query -W -f='${Status}' "$1" 2>/dev/null | grep -q "install ok installed"
}

run_status() {
    show_banner
    echo -e "${PINK}${BOLD}  ╭─ SYSTEM & DATABASE STATUS ───────────────────────────╮${NC}"

    for pkg in gnubg postgresql python3-pygresql; do
        if pkg_installed "$pkg"; then
            echo -e "  ${PINK}│${NC} Package ${BOLD}${pkg}${NC}: ${GREEN}installed${NC}"
        else
            echo -e "  ${PINK}│${NC} Package ${BOLD}${pkg}${NC}: ${RED}missing${NC}"
        fi
    done

    CFG_USER=""
    CFG_PASS=""
    if [[ -f "$CONFIG_FILE" ]] && grep -q "dbtype=PythonPostgre" "$CONFIG_FILE"; then
        CFG_USER=$(grep "^relational setup PythonPostgre-username=" "$CONFIG_FILE" | cut -d= -f2 || true)
        CFG_PASS=$(grep "^relational setup PythonPostgre-password=" "$CONFIG_FILE" | cut -d= -f2 || true)
    fi

    if pg_isready -q 2>/dev/null; then
        echo -e "  ${PINK}│${NC} PostgreSQL Daemon: ${GREEN}online (localhost:5432)${NC}"
        if [[ -n "$CFG_USER" && -n "$CFG_PASS" ]]; then
            if PGPASSWORD="$CFG_PASS" psql -h localhost -U "$CFG_USER" -d postgres -lqt 2>/dev/null | cut -d \| -f 1 | grep -qw "gnubg"; then
                echo -e "  ${PINK}│${NC} Database 'gnubg':  ${GREEN}exists & reachable${NC}"
            else
                echo -e "  ${PINK}│${NC} Database 'gnubg':  ${YELLOW}not created yet (auto-created on first login)${NC}"
            fi
        else
            echo -e "  ${PINK}│${NC} Database 'gnubg':  ${COMMENT}unknown (configure credentials first)${NC}"
        fi
    else
        echo -e "  ${PINK}│${NC} PostgreSQL Daemon: ${RED}offline${NC}"
    fi

    if [[ -n "$CFG_USER" ]]; then
        echo -e "  ${PINK}│${NC} gnubgautorc:       ${GREEN}configured${NC} (user: ${BOLD}${CFG_USER}${NC})"
    else
        echo -e "  ${PINK}│${NC} gnubgautorc:       ${YELLOW}not configured for PostgreSQL${NC}"
    fi

    echo -e "${PINK}${BOLD}  ╰──────────────────────────────────────────────────────╯${NC}"
    echo
}

run_backup() {
    show_banner
    if ! pg_isready -q 2>/dev/null; then
        error "PostgreSQL daemon is offline. Cannot create backup."
        exit 1
    fi

    if ! sudo -u postgres psql -lqt | cut -d \| -f 1 | grep -qw "gnubg"; then
        warn "Database 'gnubg' does not exist yet. Nothing to back up."
        exit 0
    fi

    BACKUP_SQL="$HOME/gnubg_stats_backup_$(date +%Y%m%d_%H%M%S).sql"
    info "Exporting PostgreSQL database 'gnubg'..."
    sudo -u postgres pg_dump gnubg > "$BACKUP_SQL"
    ok "Backup saved to: ${BOLD}${BACKUP_SQL}${NC}"
    echo
}

run_uninstall() {
    show_banner
    check_not_root_and_closed

    echo -e "${YELLOW}${BOLD}  ╭─ UNINSTALL DATABASE LAYER ───────────────────────────╮${NC}"
    echo -e "${YELLOW}  │${NC} This will remove:"
    echo -e "${YELLOW}  │${NC}   • PostgreSQL database ${BOLD}'gnubg'${NC} & configured DB user"
    echo -e "${YELLOW}  │${NC}   • Database lines in ${BOLD}~/.gnubg/gnubgautorc${NC}"
    echo -e "${YELLOW}  │${NC}   • Optional: ${BOLD}postgresql${NC} & ${BOLD}python3-pygresql${NC} packages"
    echo -e "${YELLOW}  │${NC} ${GREEN}Note: gnubg itself, themes & .sgf files will NOT be touched.${NC}"
    echo -e "${YELLOW}${BOLD}  ╰──────────────────────────────────────────────────────╯${NC}"
    echo

    read -rp "Proceed with database removal? [y/N]: " CONFIRM
    if [[ ! "$CONFIRM" =~ ^[Yy]$ ]]; then
        info "Uninstall aborted."
        exit 0
    fi

    CFG_USER=""
    if [[ -f "$CONFIG_FILE" ]]; then
        CFG_USER=$(grep "^relational setup PythonPostgre-username=" "$CONFIG_FILE" | cut -d= -f2 || true)
    fi

    if pg_isready -q 2>/dev/null; then
        if sudo -u postgres psql -lqt | cut -d \| -f 1 | grep -qw "gnubg"; then
            info "Dropping PostgreSQL database 'gnubg'..."
            sudo -u postgres dropdb gnubg
            ok "Database 'gnubg' dropped."
        fi

        if [[ -n "$CFG_USER" && "$CFG_USER" != "postgres" ]]; then
            info "Dropping PostgreSQL role '${CFG_USER}'..."
            sudo -u postgres psql -c "DROP ROLE IF EXISTS \"${CFG_USER}\";" >/dev/null
            ok "Role '${CFG_USER}' removed."
        fi
    else
        warn "PostgreSQL daemon is offline; skipping SQL drop commands."
    fi

    if [[ -f "$CONFIG_FILE" ]]; then
        info "Cleaning database entries from ${CONFIG_FILE}..."
        sed -i '/^set automatic db /d' "$CONFIG_FILE"
        sed -i '/^relational setup /d' "$CONFIG_FILE"
        ok "Configuration entries removed."
    fi

    if compgen -G "${CONFIG_FILE}.bak.*" > /dev/null; then
        read -rp "Also remove gnubgautorc.bak.* backup files? [y/N]: " RM_BAK
        if [[ "$RM_BAK" =~ ^[Yy]$ ]]; then
            rm -f "${CONFIG_FILE}".bak.*
            ok "Config backup files removed."
        fi
    fi

    echo
    read -rp "Remove 'postgresql' and 'python3-pygresql' packages as well? [y/N]: " RM_PKGS
    if [[ "$RM_PKGS" =~ ^[Yy]$ ]]; then
        PKGS_TO_REMOVE=()
        for pkg in python3-pygresql postgresql postgresql-common; do
            pkg_installed "$pkg" && PKGS_TO_REMOVE+=("$pkg")
        done

        if [[ ${#PKGS_TO_REMOVE[@]} -gt 0 ]]; then
            if command -v nala >/dev/null 2>&1; then
                sudo nala purge -y "${PKGS_TO_REMOVE[@]}"
                sudo nala autoremove -y
            else
                sudo apt purge -y "${PKGS_TO_REMOVE[@]}"
                sudo apt autoremove -y
            fi
            ok "Database packages removed (gnubg kept intact)."
        else
            info "No PostgreSQL packages found to remove."
        fi
    fi

    echo
    ok "Database layer cleanly uninstalled. GNU Backgammon remains ready to play."
    echo
}

run_install() {
    clear
    show_banner
    check_not_root_and_closed

    REQUIRED_PKGS=("gnubg" "postgresql" "python3-pygresql")
    MISSING_PKGS=()

    info "Scanning system dependencies..."
    for pkg in "${REQUIRED_PKGS[@]}"; do
        if ! pkg_installed "$pkg"; then
            MISSING_PKGS+=("$pkg")
        fi
    done

    if [[ ${#MISSING_PKGS[@]} -gt 0 ]]; then
        warn "Missing packages: ${BOLD}${MISSING_PKGS[*]}${NC}"
        if command -v nala >/dev/null 2>&1; then
            info "Installing via nala (sudo required)..."
            sudo nala update
            sudo nala install -y "${MISSING_PKGS[@]}"
        elif command -v apt >/dev/null 2>&1; then
            info "Installing via apt (sudo required)..."
            sudo apt update
            sudo apt install -y "${MISSING_PKGS[@]}"
        else
            error "Neither 'nala' nor 'apt' found. Supported OS: Debian / MX Linux / Ubuntu."
            exit 1
        fi
        ok "Dependencies installed."
    else
        ok "All dependencies already satisfied (gnubg, postgresql, python3-pygresql)."
    fi

    info "Verifying PostgreSQL daemon..."
    if ! pg_isready -q 2>/dev/null; then
        warn "PostgreSQL daemon is offline. Starting service..."
        if command -v systemctl >/dev/null 2>&1 && [[ -d /run/systemd/system ]]; then
            sudo systemctl enable --now postgresql
        else
            sudo service postgresql start
        fi
        sleep 1
    fi

    if pg_isready -q 2>/dev/null; then
        ok "PostgreSQL daemon is online (localhost:5432)."
    else
        error "Failed to start PostgreSQL. Please check 'sudo service postgresql status'."
        exit 1
    fi

    echo
    echo -e "${PINK}${BOLD}  ╭─ DATABASE CREDENTIALS ───────────────────────────────╮${NC}"
    echo -e "${PINK}  │${NC} ${COMMENT}Press Enter to accept default Linux username.${NC}"

    DEFAULT_USER="$USER"
    printf "  ${PINK}│${NC} ${CYAN}Username${NC} [${BOLD}%s${NC}]: " "$DEFAULT_USER"
    read -r DB_USER
    DB_USER="${DB_USER:-$DEFAULT_USER}"

    while true; do
        printf "  ${PINK}│${NC} ${CYAN}Password${NC} (hidden): "
        read -rs DB_PASS
        echo
        if [[ -z "$DB_PASS" ]]; then
            echo -e "  ${PINK}│${NC} ${RED}Password cannot be empty.${NC}"
            continue
        fi
        if [[ "$DB_PASS" == *"'"* || "$DB_PASS" == *'"'* ]]; then
            echo -e "  ${PINK}│${NC} ${RED}Avoid single or double quotes in password.${NC}"
            continue
        fi
        printf "  ${PINK}│${NC} ${CYAN}Confirm ${NC} (hidden): "
        read -rs DB_PASS_CONFIRM
        echo
        if [[ "$DB_PASS" == "$DB_PASS_CONFIRM" ]]; then
            break
        else
            echo -e "  ${PINK}│${NC} ${RED}Passwords do not match. Retry.${NC}"
        fi
    done
    echo -e "${PINK}${BOLD}  ╰──────────────────────────────────────────────────────╯${NC}"
    echo

    info "Provisioning PostgreSQL role '${BOLD}${DB_USER}${NC}'..."
    sudo -u postgres psql -v ON_ERROR_STOP=1 << EOSQL >/dev/null
DO \$\$
BEGIN
   IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = '${DB_USER}') THEN
      EXECUTE format('CREATE USER %I WITH SUPERUSER PASSWORD %L', '${DB_USER}', '${DB_PASS}');
   ELSE
      EXECUTE format('ALTER USER %I WITH SUPERUSER PASSWORD %L', '${DB_USER}', '${DB_PASS}');
   END IF;
END
\$\$;
EOSQL
    ok "Role '${DB_USER}' configured with superuser privileges."

    mkdir -p "$GNUBG_DIR"

    if [[ -f "$CONFIG_FILE" ]]; then
        BACKUP_FILE="${CONFIG_FILE}.bak.$(date +%Y%m%d%H%M%S)"
        cp "$CONFIG_FILE" "$BACKUP_FILE"
        info "Backup created: ${COMMENT}${BACKUP_FILE}${NC}"
        sed -i '/^set automatic db /d' "$CONFIG_FILE"
        sed -i '/^relational setup /d' "$CONFIG_FILE"
    fi

    cat << EOF >> "$CONFIG_FILE"
set automatic db on
relational setup storegamestats=yes
relational setup dbtype=PythonPostgre
relational setup PythonPostgre-database=gnubg
relational setup PythonPostgre-username=${DB_USER}
relational setup PythonPostgre-password=${DB_PASS}
relational setup PythonPostgre-hostname=localhost:5432
EOF
    ok "Config injected into ${CONFIG_FILE}."

    echo
    echo -e "${GREEN}${BOLD}  ╭─ INITIALIZATION COMPLETE ────────────────────────────╮${NC}"
    echo -e "${GREEN}  │${NC}  1. Launch ${BOLD}gnubg${NC}                                     ${GREEN}│${NC}"
    echo -e "${GREEN}  │${NC}  2. Open: ${CYAN}Settings -> Options -> Database${NC}            ${GREEN}│${NC}"
    echo -e "${GREEN}  │${NC}  3. Click ${BOLD}Login${NC} (auto-creates DB & tables)           ${GREEN}│${NC}"
    echo -e "${GREEN}  │${NC}  4. Click ${BOLD}OK${NC}, then ${CYAN}Settings -> Save settings${NC}         ${GREEN}│${NC}"
    echo -e "${GREEN}${BOLD}  ╰──────────────────────────────────────────────────────╯${NC}"
    echo
}

case "${1:-}" in
    -h|--help)
        show_help
        ;;
    -s|--status)
        run_status
        ;;
    -b|--backup)
        run_backup
        ;;
    -u|--uninstall)
        run_uninstall
        ;;
    "")
        run_install
        ;;
    *)
        error "Unknown option: $1"
        echo "Run './postsonde-gnubg-postgres.sh --help' for usage."
        exit 1
        ;;
esac
