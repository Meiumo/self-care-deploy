# self-care-deploy

Ansible для первичной настройки сервера и деплоя backend.

## Структура

```
├── inventory/hosts.yml          — IP сервера
├── group_vars/all/vars.yml      — открытые переменные
├── group_vars/all/vault.yml     — секреты (зашифровано ansible-vault)
├── roles/
│   ├── common/                  — ufw, fail2ban, app user
│   ├── docker/                  — Docker CE + login в registry
│   ├── nginx/                   — nginx + reverse proxy
│   └── certbot/                 — SSL сертификат
├── playbooks/
│   ├── setup.yml                — первичная настройка (запускать 1 раз)
│   └── deploy.yml               — деплой новой версии
├── templates/env.j2             — шаблон .env файла
└── docker-compose.prod.yml      — compose для продакшена
```

## Первый запуск

1. Заполни `inventory/hosts.yml` — укажи IP сервера
2. Заполни `group_vars/all/vars.yml` — домен и путь к registry
3. Заполни секреты и зашифруй vault:
   ```
   nano group_vars/all/vault.yml
   ansible-vault encrypt group_vars/all/vault.yml
   ```
4. Запусти setup:
   ```
   ansible-playbook playbooks/setup.yml --ask-vault-pass
   ```

## Деплой

```
ansible-playbook playbooks/deploy.yml --ask-vault-pass -e "image_tag=<git-sha>"
```

В CI это делается автоматически из `self-care-backend`.
