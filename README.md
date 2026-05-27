# Self-Care — Деплой

Ansible-инфраструктура для первичной настройки VPS и деплоя бэкенда Self-Care.

Деплой запускается автоматически из репозитория `self-care-backend` через GitHub Actions при пуше в `main`.

## Технологический стек

- **Ansible** — провижининг и деплой
- **Docker Compose** — оркестрация контейнеров на VPS
- **nginx** — reverse proxy
- **Certbot** — автоматические SSL-сертификаты Let's Encrypt
- **UFW + fail2ban** — базовая защита сервера
- **ansible-vault** — шифрование секретов в репозитории
- **Prometheus + Grafana** — мониторинг (опционально)

## Структура проекта

```
inventory/
  hosts.yml                 — адрес сервера (через переменную окружения VPS_HOST)
group_vars/all/
  vars.yml                  — публичные переменные (домен, пути, версии)
  vault.yml                 — секреты, зашифрованные ansible-vault
roles/
  common/                   — UFW, fail2ban, unattended-upgrades, app-пользователь
  docker/                   — Docker CE, авторизация в ghcr.io
  nginx/                    — nginx + reverse proxy конфиг
  certbot/                  — SSL-сертификат Let's Encrypt
  runner/                   — GitHub Actions self-hosted runner
  monitoring/               — Prometheus + Grafana (заглушка)
playbooks/
  setup.yml                 — первичная настройка сервера (запускается один раз)
  deploy.yml                — деплой новой версии образа
templates/
  env.j2                    — шаблон .env файла для бэкенда
docker-compose.prod.yml     — production compose (API + PostgreSQL)
docker-compose.monitoring.yml — мониторинг (Prometheus, Grafana, node-exporter)
prometheus.yml              — конфигурация Prometheus
```

## Первый запуск (провижининг сервера)

### Требования

- Ansible 2.14+
- Python 3.10+
- SSH-доступ к серверу с правами sudo

### 1. Установи зависимости Ansible

```bash
ansible-galaxy install -r requirements.yml
```

### 2. Укажи адрес сервера

```bash
export VPS_HOST=<IP-адрес сервера>
```

### 3. Создай файл с секретами и зашифруй его

```bash
# Создай vault.yml с секретами (см. структуру ниже)
nano group_vars/all/vault.yml

# Зашифруй ansible-vault
ansible-vault encrypt group_vars/all/vault.yml
```

Структура `vault.yml` (до шифрования):

```yaml
vault_db_password: <пароль PostgreSQL>
vault_jwt_secret: <JWT-секрет, минимум 32 символа>
vault_openrouter_api_key: <API-ключ OpenRouter>
vault_github_pat: <GitHub Personal Access Token для ghcr.io>
vault_github_runner_token: <токен регистрации GitHub Actions runner>
vault_grafana_password: <пароль Grafana admin>
```

### 4. Запусти провижининг

```bash
ansible-playbook playbooks/setup.yml --ask-vault-pass
```

Playbook настроит: UFW, fail2ban, Docker, nginx, SSL-сертификат, GitHub Actions runner.

## Деплой новой версии

```bash
ansible-playbook playbooks/deploy.yml --ask-vault-pass -e "image_tag=<git-sha>"
```

В CI это выполняется автоматически из репозитория `self-care-backend` при пуше в `main`.

## Мониторинг (опционально)

```bash
# Запустить Prometheus + Grafana на сервере
docker compose -f docker-compose.monitoring.yml up -d
```

Grafana доступна на порту `3000`. Обязательно установи пароль администратора через переменную `GRAFANA_PASSWORD` — никогда не оставляй дефолтный `admin`.

## Безопасность

- Все секреты хранятся в `group_vars/all/vault.yml`, зашифрованном ansible-vault (AES256)
- IP сервера задаётся через переменную окружения `VPS_HOST`, не хардкодится в репозитории
- API бэкенда слушает только на `127.0.0.1:8080`, наружу доступен только через nginx
- UFW: разрешены только порты 22, 80, 443
- `.vault_pass` добавлен в `.gitignore` — **никогда не коммить этот файл**

## Лицензия

MIT
