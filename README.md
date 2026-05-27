# self-care-deploy

Ansible-инфраструктура для деплоя [Self-Care Backend](https://github.com/Meiumo/self-care-backend) на VPS.

---

## Что внутри

| Файл / папка | Назначение |
|---|---|
| `setup.sh` | Интерактивный скрипт первичной настройки — собирает все данные, шифрует секреты, готовит конфиги |
| `playbooks/setup.yml` | Провижининг сервера: Docker, nginx, SSL, UFW, fail2ban, GitHub Actions runner |
| `playbooks/deploy.yml` | Деплой новой версии образа |
| `group_vars/all/vars.yml` | Публичные переменные (домен, версии, пути) |
| `group_vars/all/vault.yml` | Секреты, зашифрованные ansible-vault |
| `templates/env.j2` | Шаблон `.env` файла для бэкенда |
| `docker-compose.prod.yml` | Production: API + PostgreSQL |
| `docker-compose.monitoring.yml` | Мониторинг: Prometheus + Grafana + node-exporter |
| `roles/` | common, docker, nginx, certbot, runner, monitoring |

---

## Требования

**Локально:**
- Ansible 2.14+
- Python 3.10+

**Сервер:**
- Ubuntu 22.04+
- SSH-доступ по ключу

Всё остальное (Docker, nginx, certbot, fail2ban и т.д.) устанавливает `setup.yml`.

---

## Первый запуск

### 1. Клонируй репо и перейди в него

```bash
git clone https://github.com/Meiumo/self-care-deploy.git
cd self-care-deploy
```

### 2. Запусти setup.sh

```bash
bash setup.sh
```

Скрипт в интерактивном режиме спросит:

- IP адрес VPS
- Домен API (можно пропустить — тогда API работает по IP без SSL)
- GitHub username и namespace
- Пароль PostgreSQL (можно сгенерировать автоматически)
- JWT Secret (можно сгенерировать автоматически)
- GitHub PAT с правами `packages:read`
- GitHub Actions Runner token (живёт 1 час — запускай ansible сразу после)
- OpenRouter API key
- Пароль ansible-vault

После этого скрипт:
- заполнит `group_vars/all/vars.yml`
- создаст и зашифрует `group_vars/all/vault.yml`
- сохранит vault-пароль в `.vault_pass` (в `.gitignore`)
- установит Ansible-коллекции

### 3. Запусти провижининг

```bash
export VPS_HOST=<IP сервера>
ansible-playbook playbooks/setup.yml
```

Playbook настроит сервер полностью: Docker, nginx, SSL (если указан домен), UFW, fail2ban, unattended-upgrades, GitHub Actions self-hosted runner.

---

## Деплой новой версии

Деплой запускается автоматически из репозитория `self-care-backend` через GitHub Actions при каждом пуше в `main`.

Вручную:

```bash
export VPS_HOST=<IP сервера>
ansible-playbook playbooks/deploy.yml -e "image_tag=<git-sha>"
```

---

## Мониторинг (опционально)

На сервере:

```bash
docker compose -f docker-compose.prod.yml -f docker-compose.monitoring.yml up -d
```

Поднимает Prometheus, Grafana и node-exporter поверх основного стека. Grafana доступна на порту `3000`.

---

## Секреты

Все секреты хранятся в `group_vars/all/vault.yml`, зашифрованном ansible-vault (AES256). Файл безопасно коммитится в репо.

Файл `.vault_pass` с паролем от vault — в `.gitignore`, никогда не коммитить.

---

## Лицензия

MIT
