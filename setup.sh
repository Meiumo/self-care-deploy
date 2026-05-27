#!/usr/bin/env bash
set -euo pipefail

# ─── TTY + цвета ──────────────────────────────────────────────────────────────

if [ -t 1 ]; then
    BOLD="$(printf '\033[1m')"
    DIM="$(printf '\033[2m')"
    RESET="$(printf '\033[0m')"
    RED="$(printf '\033[31m')"
    GREEN="$(printf '\033[32m')"
    YELLOW="$(printf '\033[33m')"
    BLUE="$(printf '\033[34m')"
    CYAN="$(printf '\033[36m')"
    WHITE="$(printf '\033[97m')"
    GRAY="$(printf '\033[90m')"
else
    BOLD="" DIM="" RESET="" RED="" GREEN="" YELLOW=""
    BLUE="" CYAN="" WHITE="" GRAY=""
fi

# ─── Вывод ────────────────────────────────────────────────────────────────────

section() { printf "\n${BOLD}${BLUE}==>  %s${RESET}\n" "$1"; }
ok()      { printf "  ${GREEN}✔${RESET}  %s\n" "$1"; }
info()    { printf "  ${GRAY}·${RESET}  ${DIM}%s${RESET}\n" "$1"; }
warn()    { printf "  ${YELLOW}!${RESET}  %s\n" "$1"; }
die()     { printf "\n  ${RED}✖  %s${RESET}\n\n" "$1" >&2; exit 1; }
divider() { printf "${GRAY}%s${RESET}\n" "    ────────────────────────────────────────"; }

ask() {
    local prompt="$1" varname="$2" default="${3:-}" value
    if [[ -n "$default" ]]; then
        printf "  ${CYAN}?${RESET}  ${WHITE}%s${RESET} ${GRAY}(%s)${RESET}: " "$prompt" "$default"
        read -r value
        value="${value:-$default}"
    else
        printf "  ${CYAN}?${RESET}  ${WHITE}%s${RESET}: " "$prompt"
        read -r value
        while [[ -z "$value" ]]; do
            printf "  ${RED}✖${RESET}  ${DIM}Обязательное поле.${RESET}\n"
            printf "  ${CYAN}?${RESET}  ${WHITE}%s${RESET}: " "$prompt"
            read -r value
        done
    fi
    printf -v "$varname" '%s' "$value"
}

ask_secret() {
    local prompt="$1" varname="$2" autogen="${3:-false}" value
    if [[ "$autogen" == true ]]; then
        local generated
        generated=$(openssl rand -base64 32 | tr -dc 'A-Za-z0-9' | head -c 40)
        printf "  ${CYAN}?${RESET}  ${WHITE}%s${RESET} ${GRAY}(Enter = авто)${RESET}: " "$prompt"
        read -rs value; echo
        value="${value:-$generated}"
        [[ "$value" == "$generated" ]] && info "сгенерировано автоматически"
    else
        printf "  ${CYAN}?${RESET}  ${WHITE}%s${RESET}: " "$prompt"
        read -rs value; echo
        while [[ -z "$value" ]]; do
            printf "  ${RED}✖${RESET}  ${DIM}Обязательное поле.${RESET}\n"
            printf "  ${CYAN}?${RESET}  ${WHITE}%s${RESET}: " "$prompt"
            read -rs value; echo
        done
    fi
    printf -v "$varname" '%s' "$value"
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
printf "\n"
printf "  ${BOLD}${WHITE}self-care${RESET} ${GRAY}·${RESET} deploy setup\n"
printf "\n"
divider
printf "\n"
printf "  Заполнит конфиги и зашифрует секреты.\n"
printf "  ${DIM}Руками ничего редактировать не нужно.${RESET}\n"
printf "\n"

# ─── Сервер ───────────────────────────────────────────────────────────────────

section "Сервер"
printf "\n"

ask "IP адрес VPS" VPS_HOST

printf "\n"
info "Домен можно пропустить — API будет работать по IP без SSL"
printf "  ${CYAN}?${RESET}  ${WHITE}Домен API${RESET} ${GRAY}(Enter = пропустить)${RESET}: "
read -r DOMAIN
DOMAIN="${DOMAIN:-$VPS_HOST}"

[[ "$DOMAIN" == "$VPS_HOST" ]] && warn "SSL не будет настроен — certbot отключён"

# ─── GitHub ───────────────────────────────────────────────────────────────────

section "GitHub"
printf "\n"

ask "Username"                       GITHUB_USER
ask "Namespace (org или username)"   GITHUB_NS "$GITHUB_USER"

# ─── Секреты приложения ───────────────────────────────────────────────────────

section "Секреты приложения"
printf "\n"

ask_secret "Пароль PostgreSQL"   PG_PASSWORD  true
printf "\n"
ask_secret "JWT Secret"          JWT_SECRET   true

# ─── GitHub PAT ───────────────────────────────────────────────────────────────

section "GitHub PAT"
printf "\n"
info "Нужен с правами packages:read"
info "github.com → Settings → Developer settings → Personal access tokens"
printf "\n"

ask_secret "Personal Access Token" GITHUB_PAT

# ─── GitHub Runner ────────────────────────────────────────────────────────────

section "GitHub Actions Runner"
printf "\n"
info "self-care-backend → Settings → Actions → Runners → New self-hosted runner"
warn "Токен живёт 1 час — запускай ansible сразу после этого скрипта"
printf "\n"

ask_secret "Runner token" RUNNER_TOKEN

# ─── OpenRouter ───────────────────────────────────────────────────────────────

section "OpenRouter"
printf "\n"
info "openrouter.ai → Keys"
printf "\n"

ask_secret "API key" OPENROUTER_API_KEY

# ─── Vault ────────────────────────────────────────────────────────────────────

section "Ansible Vault"
printf "\n"
info "Этим паролем зашифрованы все секреты в репо — запомни его"
printf "\n"

ask_secret "Vault password" VAULT_PASS

# ─── Среда ────────────────────────────────────────────────────────────────────

section "Среда приложения"
printf "\n"
printf "  ${GRAY}1)${RESET}  production  ${DIM}— ошибки скрыты, только generic 500${RESET}\n"
printf "  ${GRAY}2)${RESET}  preview     ${DIM}— полный текст ошибок в ответе API${RESET}\n"
printf "\n"

printf "  ${CYAN}?${RESET}  ${WHITE}Выбор${RESET} ${GRAY}(1)${RESET}: "
read -r ENV_CHOICE
ENV_CHOICE="${ENV_CHOICE:-1}"
case "$ENV_CHOICE" in
    2) APP_ENV="preview"    ;;
    *) APP_ENV="production" ;;
esac
printf "\n"
ok "APP_ENV=${BOLD}${APP_ENV}${RESET}"

# ─── Применяем ────────────────────────────────────────────────────────────────

section "Применяю настройки"
printf "\n"

sed_inplace \
    -e "s|api.YOUR_DOMAIN.ru|$DOMAIN|g" \
    -e "s|YOUR_GITHUB_USERNAME|$GITHUB_USER|g" \
    -e "s|YOUR_NAMESPACE|$GITHUB_NS|g" \
    -e "s|YOUR_RUNNER_REPO|$GITHUB_NS/self-care-backend|g" \
    -e "s|^app_env:.*|app_env: $APP_ENV|" \
    group_vars/all/vars.yml
ok "group_vars/all/vars.yml"

if [[ "$DOMAIN" == "$VPS_HOST" ]]; then
    sed_inplace \
        's/    - certbot/    # - certbot  # включить когда появится домен/' \
        playbooks/setup.yml
    ok "certbot отключён в playbooks/setup.yml"
fi

cat > group_vars/all/vault.yml <<EOF
vault_postgres_password: $PG_PASSWORD
vault_jwt_secret: $JWT_SECRET
vault_github_pat: $GITHUB_PAT
vault_github_runner_token: $RUNNER_TOKEN
vault_openrouter_api_key: $OPENROUTER_API_KEY
EOF
ok "group_vars/all/vault.yml"

echo "$VAULT_PASS" > .vault_pass
chmod 600 .vault_pass
ok ".vault_pass  ${DIM}(chmod 600)${RESET}"

ansible-vault encrypt group_vars/all/vault.yml
ok "vault.yml зашифрован  ${DIM}(AES256)${RESET}"

ansible-galaxy collection install -r requirements.yml --quiet
ok "Ansible-коллекции установлены"

export VPS_HOST="$VPS_HOST"

# ─── Готово ───────────────────────────────────────────────────────────────────

printf "\n"
divider
printf "\n"
printf "  ${BOLD}${GREEN}✔  Готово!${RESET}  Запусти:\n"
printf "\n"
printf "  ${CYAN}export VPS_HOST=%s${RESET}\n" "$VPS_HOST"
printf "  ${CYAN}ansible-playbook playbooks/setup.yml${RESET}\n"
printf "\n"
info ".vault_pass сохранён локально — не коммить его"
printf "\n"
