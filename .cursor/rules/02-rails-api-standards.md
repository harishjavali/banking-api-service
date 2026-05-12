# Rails API Standards

- **Controller:** Keep them "skinny." Only handle params and status codes.
- **Logic:** Move business logic (like updating balances) to `app/services/`.
- **Database:** Use PostgreSQL. 
- **Security:** Use `has_secure_password` for PINs. Never store PINs in plain text.