# Error Handling Rules

- **Format:** All errors must return JSON: `{ "error": "Description" }`[cite: 27].
- **Status Codes:**
  - `401 Unauthorized` for bad email/PIN.
  - `422 Unprocessable Entity` for bad deposit amounts.
  -`500 Internal Server Error` for database failures[cite: 30].
- **Global Catch:** Handle common errors (like RecordNotFound) in `ApplicationController`.