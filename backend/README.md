# AITU Booking Auth API

FastAPI-сервис авторизации для PostgreSQL. Реализованы `POST /auth/register`, `POST /auth/verify-email`, `POST /auth/resend-code`, `POST /auth/login`, `GET /auth/me`, `POST /auth/logout` и `GET /health`. OpenAPI доступен на `/docs`.

## Локальный запуск

Из корня репозитория запустите PostgreSQL из `compose.yaml`:

```sh
docker compose up -d db
```

Задайте `POSTGRES_PASSWORD` для Compose и тот же пароль в `DATABASE_URL`. Затем из папки `backend`:

```sh
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
export DATABASE_URL='postgresql+psycopg://aitu:YOUR_PASSWORD@localhost:5433/aitu_booking'
export SMTP_HOST='smtp.example.com'
export SMTP_PORT=465
export SMTP_FROM='booking@example.com'
export SMTP_USER='booking@example.com'
export SMTP_PASSWORD='YOUR_SMTP_PASSWORD'
uvicorn app.main:app --reload
```

Для локальной разработки без SMTP вместо переменных SMTP можно включить `ENVIRONMENT=development` и `AUTH_DEV_CODE=1`. Тогда код подтверждения `123456` принимается только в этом режиме. Не включайте его на публичном сервере.

Почта нормализуется: пробелы по краям удаляются, регистр приводится к нижнему. Разрешён только точный домен `@astanait.edu.kz`. Пароль не меняется, в базе хранится хеш scrypt. Код действует 10 минут, повторная отправка доступна через 30 секунд, после пяти неверных попыток нужен новый код. Сессия действует семь дней; выход отзывает её токен. Токены и коды в базе хранятся в виде SHA-256. Ответы авторизации содержат `name`, `email`, `group`, `student_id`; новые пользователи получают `null` для группы и ID.

Сервис пока не подключён к Flutter-клиенту. Реальный SMTP нужен для подтверждения вне локального режима. Таблицы создаются при старте сервиса; для дальнейшего развития схемы понадобятся миграции.

Тесты из корня репозитория:

```sh
PYTHONPATH=backend python3 -m unittest discover -s backend/tests -v
```
