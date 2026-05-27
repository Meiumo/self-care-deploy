#!/usr/bin/env bash
set -euo pipefail

# ─── Цвета и стили ────────────────────────────────────────────────────────────

RESET='\033[0m'
BOLD='\033[1m'
DIM='\033[2m'

WHITE='\033[97m'
CYAN='\033[96m'
GREEN='\033[92m'
YELLOW='\033[93m'
MAGENTA='\033[95m'
RED='\033[91m'
GRAY='\033[90m'

# ─── Helpers ──────────────────────────────────────────────────────────────────

header() {
    echo ""
    echo -e "  ${BOLD}${CYAN}$1${RESET}"
    echo -e "  ${GRAY}$(printf '─%.0s' {1..46})${RESET}"
}

label() {
    echo -e "  ${DIM}${GRAY}$1${RESET}"
}

success() {
    echo -e "  ${GREEN}✓${RESET}  $1"
}

info() {
    echo -e "  ${GRAY}ℹ${RESET}  ${DIM}$1${RESET}"
}

warn() {
    echo -e "  ${YELLOW}!${RESET}  $1"
}

ask() {
    local prompt="$1" varname="$2" default="${3:-}"
    local value
    if [[ -n "$default" ]]; then
        printf "  ${CYAN}›${RESET} ${WHITE}%s${RESET} ${GRAY}[%s]${RESET}: " "$prompt" "$default"
        read -r value
        value="${value:-$default}"
    else
        printf "  ${CYAN}›${RESET} ${WHITE}%s${RESET}: " "$prompt"
        read -r value
        while [[ -z "$value" ]]; do
            printf "  ${RED}✗${RESET} ${DIM}Поле обязательно.${RESET}\n"
            printf "  ${CYAN}›${RESET} ${WHITE}%s${RESET}: " "$prompt"
            read -r value
        done
    fi
    printf -v "$varname" '%s' "$value"
}

ask_secret() {
    local prompt="$1" varname="$2" autogen="${3:-false}"
    local value
    if [[ "$autogen" == true ]]; then
        local generated
        generated=$(openssl rand -base64 32 | tr -dc 'A-Za-z0-9' | head -c 40)
        printf "  ${CYAN}›${RESET} ${WHITE}%s${RESET} ${GRAY}[Enter = сгенерировать]${RESET}: " "$prompt"
        read -rs value
        echo
        value="${value:-$generated}"
        if [[ "$value" == "$generated" ]]; then
            info "сгенерировано автоматически"
        fi
    else
        printf "  ${CYAN}›${RESET} ${WHITE}%s${RESET}: " "$prompt"
        read -rs value
        echo
        while [[ -z "$value" ]]; do
            printf "  ${RED}✗${RESET} ${DIM}Поле обязательно.${RESET}\n"
            printf "  ${CYAN}›${RESET} ${WHITE}%s${RESET}: " "$prompt"
            read -rs value
            echo
        done
    fi
    printf -v "$varname" '%s' "$value"
}

step() {
    echo ""
    echo -e "  ${BOLD}${MAGENTA}$1${RESET}"
}

sed_inplace() {
    if sed --version 2>/dev/null | grep -q GNU; then
        sed -i "$@"
    else
        sed -i '' "$@"
    fi
}

# ─── Баннер ───────────────────────────────────────────────────────────────────

clear
echo ""
echo -e "  ${BOLD}${WHITE}┌─────────────────────────────────────────────┐${RESET}"
echo -e "  ${BOLD}${WHITE}│${RESET}                                             ${BOLD}${WHITE}│${RESET}"
echo -e "  ${BOLD}${WHITE}│${RESET}   ${BOLD}${CYAN}✦  self-care  —  deploy setup${RESET}             ${BOLD}${WHITE}│${RESET}"
echo -e "  ${BOLD}${WHITE}│${RESET}                                             ${BOLD}${WHITE}│${RESET}"
echo -e "  ${BOLD}${WHITE}└─────────────────────────────────────────────┘${RESET}"
echo ""
echo -e "  ${DIM}Заполнит конфиги, зашифрует секреты и подготовит"
echo -e "  сервер к деплою. Руками ничего редактировать не нужно.${RESET}"
echo ""

# ─── Сервер ───────────────────────────────────────────────────────────────────

header "Сервер"
echo ""

ask "IP адрес VPS" VPS_HOST

echo ""
info "Домен можно пропустить — API будет доступен по IP без SSL"
printf "  ${CYAN}›${RESET} ${WHITE}Домен API${RESET} ${GRAY}[Enter = пропустить]${RESET}: "
read -r DOMAIN
DOMAIN="${DOMAIN:-$VPS_HOST}"

if [[ "$DOMAIN" == "$VPS_HOST" ]]; then
    warn "SSL не будет настроен — certbot отключён"
fi

# ─── GitHub ───────────────────────────────────────────────────────────────────

header "GitHub"
echo ""

ask "Username" GITHUB_USER
ask "Namespace (org или username)" GITHUB_NS "$GITHUB_USER"

# ─── Секреты ──────────────────────────────────────────────────────────────────

header "Секреты приложения"
echo ""

ask_secret "Пароль PostgreSQL"  PG_PASSWORD  true
echo ""
ask_secret "JWT Secret"         JWT_SECRET   true

# ─── GitHub PAT ───────────────────────────────────────────────────────────────

header "GitHub PAT"
echo ""
info "Нужен с правами packages:read"
info "github.com → Settings → Developer settings → Personal access tokens"
echo ""
ask_secret "Personal Access Token" GITHUB_PAT

# ─── GitHub Runner ────────────────────────────────────────────────────────────

header "GitHub Actions Runner"
echo ""
info "Репо self-care-backend → Settings → Actions → Runners → New self-hosted runner"
warn "Токен живёт 1 час — запусти ansible сразу после этого скрипта"
echo ""
ask_secret "Runner token" RUNNER_TOKEN

# ─── OpenRouter ───────────────────────────────────────────────────────────────

header "OpenRouter"
echo ""
info "openrouter.ai → Keys"
echo ""
ask_secret "API key" OPENROUTER_API_KEY

# ─── Vault ────────────────────────────────────────────────────────────────────

header "Ansible Vault"
echo ""
info "Этим паролем зашифрованы все секреты в репозитории — запомни его"
echo ""
ask_secret "Vault password" VAULT_PASS

# ─── Среда ────────────────────────────────────────────────────────────────────

header "Среда приложения"
echo ""
echo -e "  ${GRAY}1)${RESET} ${WHITE}production${RESET}  ${DIM}— ошибки скрыты, только generic 500${RESET}"
echo -e "  ${GRAY}2)${RESET} ${WHITE}preview${RESET}     ${DIM}— полный текст ошибок в ответе API${RESET}"
echo ""
printf "  ${CYAN}›${RESET} ${WHITE}Выбор${RESET} ${GRAY}[1]${RESET}: "
read -r ENV_CHOICE
ENV_CHOICE="${ENV_CHOICE:-1}"
case "$ENV_CHOICE" in
    2) APP_ENV="preview"    ;;
    *) APP_ENV="production" ;;
esac
echo ""
success "APP_ENV=${APP_ENV}"

# ─── Применяем ────────────────────────────────────────────────────────────────

step "Применяю настройки..."
echo ""

sed_inplace \
    -e "s|api.YOUR_DOMAIN.ru|$DOMAIN|g" \
    -e "s|YOUR_GITHUB_USERNAME|$GITHUB_USER|g" \
    -e "s|YOUR_NAMESPACE|$GITHUB_NS|g" \
    -e "s|YOUR_RUNNER_REPO|$GITHUB_NS/self-care-backend|g" \
    -e "s|^app_env:.*|app_env: $APP_ENV|" \
    group_vars/all/vars.yml
success "group_vars/all/vars.yml"

if [[ "$DOMAIN" == "$VPS_HOST" ]]; then
    sed_inplace 's/    - certbot/    # - certbot  # включить когда появится домен/' playbooks/setup.yml
    success "certbot отключён в playbooks/setup.yml"
fi

cat > group_vars/all/vault.yml <<EOF
vault_postgres_password: $PG_PASSWORD
vault_jwt_secret: $JWT_SECRET
vault_github_pat: $GITHUB_PAT
vault_github_runner_token: $RUNNER_TOKEN
vault_openrouter_api_key: $OPENROUTER_API_KEY
EOF
success "group_vars/all/vault.yml"

echo "$VAULT_PASS" > .vault_pass
chmod 600 .vault_pass
success ".vault_pass (600)"

ansible-vault encrypt group_vars/all/vault.yml
success "vault.yml зашифрован (AES256)"

ansible-galaxy collection install -r requirements.yml --quiet
success "Ansible-коллекции установлены"

export VPS_HOST="$VPS_HOST"

# ─── Готово ───────────────────────────────────────────────────────────────────

echo ""
echo -e "  ${GRAY}$(printf '─%.0s' {1..46})${RESET}"
echo ""
echo -e "  ${BOLD}${GREEN}✓  Готово!${RESET}"
echo ""
echo -e "  Запусти:"
echo ""
echo -e "  ${CYAN}export VPS_HOST=${VPS_HOST}${RESET}"
echo -e "  ${CYAN}ansible-playbook playbooks/setup.yml${RESET}"
echo ""
info ".vault_pass сохранён локально — не коммить его"
echo ""
