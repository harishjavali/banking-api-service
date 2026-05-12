# Banking Logic Requirements

- **Pre-Seed Data:**
  - [cite_start]Alice: email `alice@example.com`, PIN `1234`, Balance `1000`[cite: 19, 20, 21].
  - [cite_start]Bob: email `bob@example.com`, PIN `5678`, Balance `500`[cite: 22, 23, 24].
- [cite_start]**Auth:** Users must authenticate using Email and PIN[cite: 13].
- **Integrity:** Use database transactions and `lock!` during deposits to prevent balance errors.
- [cite_start]**Constraint:** Deposits must be a positive amount[cite: 29].