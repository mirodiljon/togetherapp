# Together — AI Agent Development Rules

## Project Architecture
- Frontend: Flutter / Dart.
- Backend: Supabase.
- Database: PostgreSQL.
- Authentication: Supabase Auth.
- Realtime: Supabase Realtime.
- File storage: Supabase Storage.
- Security: Row Level Security (RLS).

## Mandatory Development Rules

Every feature must be implemented as a complete frontend + backend feature.

Before modifying anything:
1. Inspect the existing Flutter implementation.
2. Inspect the existing Supabase database schema.
3. Read existing migrations and RLS policies.
4. Identify dependencies and existing integrations.
5. Prepare an implementation plan.

For every new feature, verify:

### Frontend
- UI and navigation
- Loading, error and empty states
- State management
- Supabase integration
- Input validation

### Backend
- Required database tables and columns
- SQL migration files
- Foreign keys and indexes
- RLS policies
- Realtime configuration when needed
- Storage policies when needed
- Authentication and authorization

### Testing
- Test successful operations.
- Test unauthorized access.
- Test both connected users.
- Test offline and reconnect scenarios.
- Run Flutter analyze and relevant tests.

## Critical Security Rules
- Never disable RLS to make a feature work.
- Never expose Supabase service_role keys in Flutter.
- Never allow one paired user to access another pair's data.
- Location sharing must require explicit consent.
- Never implement hidden location tracking.
- Do not overwrite or delete existing data without approval.

## Completion Requirements

A feature is NOT complete until:
- Frontend is implemented.
- Backend is implemented.
- Database migrations are created.
- RLS policies are verified.
- Integration tests pass.
- Documentation is updated.

At the end of each task, report:
1. Frontend changes.
2. Backend changes.
3. New migrations.
4. Security changes.
5. Tests performed.
6. Remaining issues.

Do not claim completion if any required component is missing.