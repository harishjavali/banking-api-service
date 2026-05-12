# RSpec Testing Rules

- **Framework:** Use RSpec and FactoryBot.
- **Coverage:** Every API endpoint needs a "Request Spec."
- **Scenarios:** - Test "Happy Path" (it works).
  - Test "Sad Path" (invalid PIN, negative deposit, user not found).
- **Style:** Use descriptive test names like `it "returns 401 for wrong PIN"`.