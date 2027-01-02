# Веб-панель администратора

Ответственный: Айзат Кыдырхан.

Загрузка и проверка расписания из PDF, управление аудиториями и правами, журнал выдачи и возврата ключей, отчёт о невозвращённых ключах.
Инструкция по запуску появится вместе с первым кодом.

## PA2 Authentication Proof of Concept (AIT-36)

### Run locally

Configure VITE_API_URL in .env.local.
The local FastAPI URL is http://127.0.0.1:8000.

Run:
- npm install
- npm run dev
- npm test
- npm run build

### Verification results

- 5 automated unit tests passed.
- Production build completed successfully.
- Frontend integration with local FastAPI verified.
- Access without a confirmed administrator role is denied.

### Current limitations

The backend does not yet provide user roles.
Administrator login is verified with mocked API responses.
Server-side role enforcement requires backend implementation.
