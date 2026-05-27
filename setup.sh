#!/usr/bin/env bash
set -euo pipefail

# ─── Helpers ──────────────────────────────────────────────────────────────────

BOLD='\033[1m'
GREEN='\033[0;32m'
CYAN='\033[0;36m'
NC='\033[0m'

ask() {
    local prompt="$1" varname="$2" default="${3:-}"
    local value
    if [[ -n "$default" ]]; then
        read -rp "$(echo -e "${CYAN}?${NC} $prompt [$default]: ")" value
        value="${value:-$default}"
    else
        read -rp "$(echo -e "${CYAN}?${NC} $prompt: ")" value
        while [[ -z "$value" ]]; do
            echo "  Значение не может быть пустым."
            read -rp "$(echo -e "${CYAN}?${NC} $prompt: ")" value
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
        read -rsp "$(echo -e "${CYAN}?${NC} $prompt [Enter = сгенерировать]: ")" value
        echo
        value="${value:-$generated}"
        [[ "$value" == "$generated" ]] && echo "  → сгенерировано автоматически"
    else
        read -rsp "$(echo -e "${CYAN}?${NC} $prompt: ")" value
        echo
        while [[ -z "$value" ]]; do
            echo "  Значение не может быть пустым."
            read -rsp "$(echo -e "${CYAN}?${NC} $prompt: ")" value
            echo
        done
    fi
    printf -v "$varname" '%s' "$value"
}

sed_inplace() {
    # Совместимо с macOS и Linux
    if sed --version 2>/dev/null | grep -q GNU; then
        sed -i "$@"
    else
        sed -i '' "$@"
    fi
}

# ─── Intro ────────────────────────────────────────────────────────────────────

echo ""
echo -e "${BOLD}=== self-care deploy setup ===${NC}"
echo ""
echo "Скрипт заполнит все конфиги и зашифрует секреты."
echo "Ничего не нужно редактировать руками."
echo ""

# ─── Сбор данных ──────────────────────────────────────────────────────────────

ask     "IP адрес VPS"                                  VPS_HOST
echo "  Домен можно оставить пустым — тогда API будет доступен по IP (только HTTP)"
read -rp "$(echo -e "${CYAN}?${NC} Домен API (Enter = пропустить): ")" DOMAIN
DOMAIN="${DOMAIN:-$VPS_HOST}"
ask     "GitHub username"                               GITHUB_USER
ask     "GitHub namespace (org или username)"           GITHUB_NS "$GITHUB_USER"

echo ""
ask_secret "Пароль PostgreSQL"                          PG_PASSWORD    true
ask_secret "JWT Secret"                                 JWT_SECRET     true
echo ""
echo "  GitHub PAT нужен с правами packages:read"
echo "  Создать: github.com → Settings → Developer settings → Personal access tokens"
ask_secret "GitHub PAT"                                 GITHUB_PAT
echo ""
echo "  Runner token: репо self-care-backend → Settings → Actions → Runners → New self-hosted runner"
echo "  Живёт 1 час — запусти ansible сразу после этого скрипта"
ask_secret "GitHub Runner token"                        RUNNER_TOKEN
echo ""
echo "  OpenRouter API key: openrouter.ai → Keys"
ask_secret "OpenRouter API key"                         OPENROUTER_API_KEY
echo ""
ask_secret "Пароль для ansible-vault (запомни его)"     VAULT_PASS

# ─── Среда приложения ─────────────────────────────────────────────────────────

echo ""
echo "Выбери среду приложения:"
echo "  1) production  — ошибки скрыты, только generic 500 (для реальных пользователей)"
echo "  2) preview     — полный текст ошибок в ответе API (для разработки и тестирования)"
echo ""
read -rp "$(echo -e "${CYAN}?${NC} Среда [1]: ")" ENV_CHOICE
ENV_CHOICE="${ENV_CHOICE:-1}"
case "$ENV_CHOICE" in
    2) APP_ENV="preview"    ;;
    *) APP_ENV="production" ;;
esac
echo "  → APP_ENV=$APP_ENV"

# ─── Применяем ────────────────────────────────────────────────────────────────

echo ""
echo "Применяю настройки..."

# vars.yml
sed_inplace \
    -e "s|api.YOUR_DOMAIN.ru|$DOMAIN|g" \
    -e "s|YOUR_GITHUB_USERNAME|$GITHUB_USER|g" \
    -e "s|YOUR_NAMESPACE|$GITHUB_NS|g" \
    -e "s|YOUR_RUNNER_REPO|$GITHUB_NS/self-care-backend|g" \
    -e "s|^app_env:.*|app_env: $APP_ENV|" \
    group_vars/all/vars.yml

# Если домен не задан (используется IP) — отключаем certbot
if [[ "$DOMAIN" == "$VPS_HOST" ]]; then
    sed_inplace 's/    - certbot/    # - certbot  # включить когда появится домен/' playbooks/setup.yml
fi

# vault.yml (перезаписываем плейсхолдеры)
cat > group_vars/all/vault.yml <<EOF
vault_postgres_password: $PG_PASSWORD
vault_jwt_secret: $JWT_SECRET
vault_github_pat: $GITHUB_PAT
vault_github_runner_token: $RUNNER_TOKEN
vault_openrouter_api_key: $OPENROUTER_API_KEY
EOF

# Сохраняем vault-пароль локально (в .gitignore) — до шифрования
echo "$VAULT_PASS" > .vault_pass
chmod 600 .vault_pass

# Шифруем vault через файл с паролем
ansible-vault encrypt group_vars/all/vault.yml

# Устанавливаем Ansible коллекции
ansible-galaxy collection install -r requirements.yml

# VPS_HOST для текущей сессии
export VPS_HOST="$VPS_HOST"

# ─── Готово ───────────────────────────────────────────────────────────────────

echo ""
echo -e "${GREEN}✓ Готово!${NC}"
echo ""
echo "Теперь запусти:"
echo ""
echo -e "  ${BOLD}export VPS_HOST=$VPS_HOST${NC}"
echo -e "  ${BOLD}ansible-playbook playbooks/setup.yml${NC}"
echo ""
echo "  (vault-пароль сохранён в .vault_pass — не коммить его)"
echo ""
echo "  Когда понадобится мониторинг, на сервере:"
echo "  docker compose -f docker-compose.yml -f docker-compose.monitoring.yml up -d"
