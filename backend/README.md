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

## Аудитории и доступность (AIT-25)

Все запросы с заголовком `Authorization: Bearer <access_token>`.

| Запрос | Что возвращает |
|---|---|
| `GET /buildings` | корпуса и этажи: сколько аудиторий и сколько из них можно бронировать |
| `GET /buildings/C1/floors/2/rooms` | аудитории этажа, `?section=C1.2` только одна секция |
| `GET /buildings/C1/floors/2/rooms?start=2027-01-05T14:00:00%2B05:00` | то же плюс `availability` каждой аудитории на этот слот |
| `GET /rooms/availability?start=...&room=C1.2.233L&room=C1.2.237L` | статусы нужных аудиторий на слот, как `availability()` в мобильном приложении |
| `GET /rooms/C1.2.233L` | одна аудитория |
| `WS /ws/buildings/C1/floors/2?token=<access_token>` | живые события этажа |

Слот длится 1 час и начинается ровно в начале часа. `start` указывается с часовым поясом; в URL `+` пишется как `%2B`, можно указать и `Z`. Статус совпадает с `RoomAvailability` мобильного приложения:

- `occupied`: аудиторию забронировали (`mine: true`, если это твоя бронь) или в ней занятие (`reason: "Занятие"`);
- `unavailable`: аудиторию нельзя бронировать студентам, или слот вне окна 1-72 часа (причина в `reason`);
- `free`: можно бронировать.

WebSocket после подключения присылает `{"type": "subscribed", ...}` и отвечает `pong` на `ping`. Без токена соединение закрывается с кодом 4401, для несуществующего этажа с кодом 4404. Когда бронь создана или отменена (AIT-26), приходит `{"type": "room.updated", "room": "C1.2.233L", "start": ..., "end": ..., "status": ...}`, и клиент заново запрашивает слот через REST. Событие отправляется только после коммита транзакции.

Замер на ноутбуке (Docker, localhost): `GET` этажа 2 со статусами 115 аудиторий, 100 запросов: медиана 8.8 мс, p95 10.0 мс.

## Бронирование (AIT-26)

| Запрос | Ответ |
|---|---|
| `POST /reservations` `{"room": "C1.2.233L", "start": "2027-01-05T14:00:00+05:00"}` | `201` `{"id", "room", "start", "end", "status"}` |
| `GET /reservations/me` | мои предстоящие брони; `?scope=all` вместе с прошедшими и отменёнными |
| `DELETE /reservations/{id}` | `204`; повторная отмена тоже `204` |

Ошибки приходят как `{"detail": {"code": "...", "message": "..."}}`. `message` можно показывать пользователю, по `code` приложение выбирает реакцию:

| HTTP | code | Когда |
|---|---|---|
| 409 | `slot_taken` | слот уже заняли (в том числе когда два запроса пришли одновременно) |
| 409 | `class_in_room` | в это время в аудитории занятие |
| 409 | `limit_reached` | у студента уже 2 активные брони (FR-11) |
| 409 | `already_started` | отменить можно только бронь, которая ещё не началась |
| 422 | `not_bookable` | аудитория не для студентов |
| 422 | `outside_window` | слот раньше чем через 1 час или позже чем через 72 часа |
| 422 | `bad_slot` | время не ровно в начале часа или без часового пояса |
| 404 | `room_not_found`, `reservation_not_found` | нет такой аудитории; нет такой брони, или она чужая |

Администратор (`role = admin`) может отменить любую бронь (FR-20). После успешной брони или отмены все, кто подписан на этаж по WebSocket, получают `room.updated`. Отклонённая бронь событий не отправляет.

От двойной брони защищает ограничение в базе. Проверка перед вставкой нужна только для понятного ответа: если два запроса проходят её одновременно, PostgreSQL отклоняет второй (`23P01`, иногда `40P01`), и API отвечает `409 slot_taken`. Лимит из двух броней защищён блокировкой строки пользователя (`SELECT ... FOR UPDATE`).

Проверка гонки на запущенном API:

```sh
python backend/scripts/race_check.py --students 50
```

На ноутбуке (Docker, localhost): 50 одновременных броней одного слота дали `{201: 1, 409: 49}` за 0.43 с, в базе 1 запись, ошибок 500 в логах нет. Одиночный `POST /reservations`, 30 запросов: медиана 13.5 мс, p95 21.2 мс.

## Консультации (AIT-30, AIT-31)

Формат совпадает с моделями мобильного приложения (`mobile-app/lib/campus/repositories.dart`): `Teacher(id, name, department, mine)`, `Slot(id, teacher, start, minutes, occupied)`.

| Кто | Запрос | Что делает |
|---|---|---|
| все | `GET /teachers` | преподаватели; `?mine=true` только «мои» |
| все | `GET /teachers/{id}/slots` | будущие слоты преподавателя с флагом `occupied` |
| преподаватель | `POST /consultations/slots` `{"start", "minutes": 20, "repeat": 3, "location": "C1.3.345"}` | создаёт слоты подряд: 3 по 20 минут |
| преподаватель | `GET /consultations/slots/mine` | свои слоты и кто записался (`student`) |
| преподаватель | `DELETE /consultations/slots/{id}` | убрать слот, запись студента в нём тоже отменяется |
| студент | `POST /consultations/bookings` `{"slot": id}` | записаться, `201` |
| студент | `GET /consultations/bookings/me` | все мои записи (предстоящие, прошедшие, отменённые) |
| студент | `DELETE /consultations/bookings/{id}` | отменить до начала, `204` |

Ошибки в том же формате `{"detail": {"code", "message"}}`: `slot_taken`, `slot_overlap`, `already_started` (409), `outside_window`, `slot_started`, `bad_time` (422), `students_only` (403), `slot_not_found`, `teacher_not_found`, `booking_not_found` (404).

Правила: слот длится от 5 до 120 минут, создаётся на срок до 30 дней вперёд, слоты одного преподавателя не пересекаются (ограничение `no_overlapping_consultation_slots` в базе), на один слот записывается один студент (частичный уникальный индекс `uq_consultation_bookings_one_per_slot`). Записываться могут только студенты.

«Мой преподаватель» (`mine: true`): администратор связал студента с преподавателем, или студент уже записывался к нему. Позже связь можно брать из расписания.

Пока нет админ-панели, роли задаются командой (пользователь сначала регистрируется в приложении):

```sh
docker compose exec api python -m app.manage role someone@astanait.edu.kz teacher --department "Software Engineering" --office C1.3.345
docker compose exec api python -m app.manage link 240078@astanait.edu.kz someone@astanait.edu.kz
docker compose exec api python -m app.manage users
```

На ноутбуке (Docker): 30 студентов одновременно записываются на один слот, результат `{201: 1, 409: 29}`, ошибок 500 нет.
