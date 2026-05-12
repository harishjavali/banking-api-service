source "https://rubygems.org"

# Bundle edge Rails instead: gem "rails", github: "rails/rails", branch: "main"
gem "rails", "~> 8.1.3"
# Use postgresql as the database for Active Record
gem "pg", "~> 1.1"
# Use the Puma web server [https://github.com/puma/puma]
gem "puma", ">= 5.0"

# Secure PIN hashing via has_secure_password.
gem "bcrypt", "~> 3.1.7"

# Stateless authentication tokens (HS256 with secret from Rails credentials).
gem "jwt", "~> 2.8"

# Currency handling using minor-unit integers (cents); ISO 4217 aware so
# zero-decimal currencies like JPY work without special-casing.
gem "money-rails", "~> 1.15"

# Windows lacks zoneinfo files; ship tzinfo-data there and on JRuby.
# NB: avoid Bundler 2.6's :windows shorthand so this Gemfile parses on older
# Bundler (e.g. the one bundled with macOS system Ruby 2.6).
gem "tzinfo-data", platforms: %i[ mingw mswin x64_mingw jruby ]

# Reduces boot times through caching; required in config/boot.rb
gem "bootsnap", require: false

group :development, :test do
  # See https://guides.rubyonrails.org/debugging_rails_applications.html#debugging-with-the-debug-gem
  gem "debug", platforms: %i[ mri mingw mswin x64_mingw ], require: "debug/prelude"

  # Audits gems for known security defects (use config/bundler-audit.yml to ignore issues)
  gem "bundler-audit", require: false

  # Static analysis for security vulnerabilities [https://brakemanscanner.org/]
  gem "brakeman", require: false

  # Omakase Ruby styling [https://github.com/rails/rubocop-rails-omakase/]
  gem "rubocop-rails-omakase", require: false

  # RSpec for Rails request/model/service specs.
  gem "rspec-rails", "~> 7.0"

  # Test data factories.
  gem "factory_bot_rails"

  # Realistic fake data for factories.
  gem "faker"

  # Common RSpec matchers for Rails models (validations, associations).
  gem "shoulda-matchers", "~> 7.0"
end
