# Rails API & PostgreSQL Skill

## Technical Standards
- **API-Only:** Use `ActionController::API`. No sessions, no cookies.
- **Data Integrity:** Use PostgreSQL transactions for all financial operations. Use `lock!` (pessimistic locking) on the User model during deposits to prevent race conditions.
- **Service Objects:** Business logic (like `PerformDeposit`) must live in `app/services/`, not in the Model or Controller.
- **Money Handling:** Never use floats for currency. Use `Integer` (cents) or the `money-rails` gem.
- **Security:** Use `has_secure_password` for PINs. Use JWT for stateless authentication.

## Error Handling Pattern
- All controllers should use a standardized error response format.
- Catch `ActiveRecord::RecordNotFound` and `ActiveModel::ValidationError` globally in `ApplicationController`.