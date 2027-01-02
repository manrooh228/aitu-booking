# AITU Booking API

FastAPI-сервис для PostgreSQL. Код: `app/main.py` (создание приложения), `app/config.py` (переменные окружения), `app/db.py` (подключение), `app/models.py` (таблицы), `app/auth.py` (вход), `app/seed.py` (начальные данные).

Авторизация: реализованы `POST /auth/register`, `POST /auth/verify-email`, `POST /auth/resend-code`, `POST /auth/login`, `GET /auth/me`, `POST /auth/logout` и `GET /health`. OpenAPI доступен на `/docs`.

## Регистрация на симуляторе

Из корня репозитория:

```sh
cp .env.example .env        # один раз, потом поменяй пароль в .env
docker compose up --build -d
docker compose exec api python -m app.seed
curl http://127.0.0.1:8001/health
```

В Windows PowerShell вместо `cp` используй `Copy-Item .env.example .env`. Файл `.env` в git не попадает. `app.seed` заполняет корпус C1 (EXPO): 3 этажа, 258 аудиторий, из них 118 студенты могут бронировать. Его можно запускать повторно, он обновляет аудитории и ничего не удаляет.

В ответе `/health` должно быть `{"status":"ok"}`. Docker Compose запускает PostgreSQL и FastAPI. По умолчанию API доступен на порту `8001`; его можно изменить переменной `API_PORT`. Для локальной разработки без SMTP API использует код подтверждения `123456`. Этот режим не предназначен для публичного сервера.

Для iOS-симулятора в другом терминале:

```sh
cd mobile-app
flutter pub get
flutter run --dart-define=AUTH_API_URL=http://127.0.0.1:8001/
```

Для Android-эмулятора используй `flutter run --dart-define=AUTH_API_URL=http://10.0.2.2:8001/`. В приложении нажми «Создать аккаунт», введи новое имя, адрес с доменом `@astanait.edu.kz` и пароль длиной от восьми символов. На экране подтверждения введи `123456`. После этого откроется «Вы вошли» и станет доступен профиль. Для повторной проверки нужна другая почта: повторная регистрация существующего адреса вернёт 409.

В локальном режиме база сохраняется в Docker volume `aitu_pgdata`. API-документация: http://127.0.0.1:8001/docs.

Почта нормализуется: пробелы по краям удаляются, регистр приводится к нижнему. Разрешён только точный домен `@astanait.edu.kz`. Пароль не меняется, в базе хранится хеш scrypt. Код действует 10 минут, повторная отправка доступна через 30 секунд, после пяти неверных попыток нужен новый код. Сессия действует семь дней; выход отзывает её токен. Токены и коды в базе хранятся в виде SHA-256. Ответы авторизации содержат `name`, `email`, `group`, `student_id`; новые пользователи получают `null` для группы и ID.

Flutter-клиент подключается к API параметром `AUTH_API_URL`. Реальный SMTP нужен для подтверждения вне локального режима.

Тесты из корня репозитория:

```sh
PYTHONPATH=backend python3 -m unittest discover -s backend/tests -v
```

## Схема базы и миграции (AIT-21)

Схема PostgreSQL описана в `app/models.py` и создаётся миграциями Alembic из `migrations/versions/`. Контейнер `api` при старте выполняет `alembic upgrade head`, потом запускает uvicorn.

| Таблица | Что хранит |
|---|---|
| `auth_users` | пользователи, поле `role`: `student`, `teacher` или `admin` (по умолчанию `student`) |
| `auth_verifications`, `auth_sessions` | коды подтверждения и сессии входа |
| `buildings`, `floors`, `rooms` | кампус. `rooms.code` совпадает с id в мобильном приложении, например `C1.2.233L` |
| `class_sessions` | занятия по расписанию, в это время аудиторию нельзя бронировать |
| `reservations` | брони аудиторий, период `[start_at, end_at)` |

Двойную бронь запрещает сама база: ограничение `no_overlapping_reservations` (`EXCLUDE USING gist`, расширение `btree_gist`) не даст записать две подтверждённые брони одной аудитории с пересекающимся временем, даже если запросы пришли одновременно. Соседние слоты 10:00-11:00 и 11:00-12:00 разрешены, отменённые брони не мешают.

Если локальная база создана старой версией (до миграций), сбрось volume один раз: `docker compose down -v`, затем `docker compose up --build -d`. Данные в нём только тестовые.

Новая миграция после изменения моделей:

```sh
cd backend
DATABASE_URL=postgresql+asyncpg://aitu:PASSWORD@127.0.0.1:5433/aitu_booking alembic revision --autogenerate -m "short description"
```

Тесты схемы идут на настоящем PostgreSQL, потому что ограничение на пересечения есть только в нём. Нужна отдельная пустая база, имя которой заканчивается на `_test`: тест удаляет в ней все таблицы и отказывается работать с другим именем. Без `TEST_DATABASE_URL` эти тесты пропускаются.

```sh
docker compose exec db createdb -U aitu aitu_booking_test
TEST_DATABASE_URL=postgresql+asyncpg://aitu:PASSWORD@127.0.0.1:5433/aitu_booking_test PYTHONPATH=backend python3 -m unittest discover -s backend/tests -v
```

Когда 20 запросов одновременно пытаются занять один слот, проигравшие получают код `23P01` (пересечение), а иногда `40P01` (deadlock: две проверки ждут друг друга, и PostgreSQL отменяет одну). В обоих случаях бронь остаётся одна, API должен отвечать на оба кода 409.

## Список аудиторий

Номера аудиторий берутся из планов этажей мобильного приложения (`mobile-app/lib/booking/*_floor.dart`), чтобы API и приложение называли аудитории одинаково. Правило «можно бронировать» повторяет `booking_policy.dart`. Если планы изменились, пересобери файл и снова запусти seed:

```sh
python backend/scripts/extract_rooms.py
docker compose exec api python -m app.seed
```
