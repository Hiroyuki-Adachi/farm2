source 'https://rubygems.org'

# Bundle edge Rails instead: gem 'rails', github: 'rails/rails'
gem 'rails', '~> 8.1.0'
# ActiveSupport 8.1 passes JSON.parse options as a positional hash.
gem 'json'
# Use postgresql as the database for Active Record
gem 'pg'
# delayed_job (or DJ) encapsulates the common pattern of asynchronously executing longer tasks in the background.
gem 'delayed_job_active_record'
# Use Active Storage variants
gem 'benchmark'
# The CSV library provides a complete interface to CSV files and data. 
gem 'csv'

# importmap-rails provides a way to bundle JavaScript files in Rails applications.
gem 'importmap-rails'
# propshaft provides a way to bundle JavaScript files in Rails applications.
gem 'propshaft'
# Use stimulus for JavaScript
gem 'stimulus-rails'
gem "dartsass-rails", "~> 0.5.1"
gem "bootstrap", "~> 5.3"
gem "autoprefixer-rails", "~> 10.4"

# daemons provides an easy way to wrap existing ruby scripts (for example a self-written server) to be run as a daemon and to be controlled by simple start/stop/restart commands.
gem 'daemons'

# Japanese Holiday
gem 'holiday_jp'

# In the Loofah gem for Ruby through v2.3.0 unsanitized JavaScript may occur in sanitized output when a crafted SVG element is republished.
gem "loofah", ">= 2.3.1"

# Japanese Era
gem 'wareki'

# Nokogiri is an HTML, XML, SAX, and Reader parser.
gem 'nokogiri'
# mechanize is a ruby library that makes automated web interaction easy.
gem 'mechanize'
# dotenv is a Ruby gem to load environment variables from .env into ENV in development.
gem 'dotenv-rails'

# turbo-rails is a set of tools for building modern web applications with Turbo.
gem 'turbo-rails'
# Build JSON APIs with ease. Read more: https://github.com/rails/jbuilder
gem 'jbuilder'
# This gem provides XML serialization for your Active Model objects and Active Record models.
gem 'activemodel-serializers-xml'
# ActiveHash is a simple base class that allows you to use a ruby hash as a readonly datasource for an ActiveRecord-like model.
gem 'active_hash'
# TZInfo::Data is the public domain IANA Time Zone Database packaged as a set of Ruby modules for use with TZInfo.
gem 'tzinfo-data', platforms: [:windows]
# Logical deletion for ActiveRecord. Documentation: https://github.com/jhawthorn/discard
gem 'discard'
# A paginator for modern web app frameworks and ORMs
gem 'kaminari'
# Draper adds an object-oriented layer of presentation logic to your Rails application.
gem 'draper'
# A simple and efficient way to handle file uploads in your Rails application.
gem 'lograge'

# Encoding QR Codes in Ruby.
gem 'rqrcode'
# Read and write PNG files.
gem 'chunky_png'

# Use ActiveModel has_secure_password
gem 'bcrypt', '~> 3.1.7'

# This gem supports operating on xlsx files (Open XML format).
gem 'rubyXL'

# ImageProcessing is a Ruby gem for processing images.
gem "image_processing", "~> 1.2"

# Ruby library for dealing with iCalendar files
gem 'icalendar'

# Use Puma as the app server
gem 'puma'
# Webpush is a Ruby gem for sending web push notifications.
gem 'webpush'

# Rubyzip is a ruby library for reading and writing zip files.
gem 'rubyzip'

# Clean ruby syntax for writing and deploying cron jobs.
gem 'whenever', require: false

# Reduces the size of your HTML output by removing unnecessary whitespace and comments.
gem "commonmarker"
# Rouge is a pure-ruby syntax highlighter.
gem "rouge"

# ROTP is a Ruby implementation of one-time password algorithms (HOTP and TOTP).
gem "rotp"

# ViewComponent is a framework for building reusable, testable & encapsulated view components in Rails.
gem "view_component"

group :development, :test do
  gem 'ruby-lsp'
  # Debugging tool
  gem 'debug'

  # Bullet is a Ruby gem to help you kill N+1 queries and unused eager loading.
  gem 'bullet'
end

group :development do
  # listen to file modifications
  gem 'listen'
  # Access an IRB console on exception pages or by using <%= console %> in views
  gem 'web-console', '~> 4.0'
  # Add a comment summarizing the current schema to the top or bottom of each informations.
  gem 'annotaterb'
  # RuboCop is a Ruby static code analyzer.
  gem 'rubocop', require: false
  gem 'rubocop-performance', require: false
  gem 'rubocop-rails', require: false
  # Spring speeds up development by keeping your application running in the background. Read more: https://github.com/rails/spring
  gem 'spring'
  # Lookbook is a tool for developing and documenting ViewComponents in Rails applications.
  gem 'lookbook'
end

group :test do
  # Build test data explicitly alongside existing fixtures.
  gem 'factory_bot', '~> 6.6', require: false
  # capybara helps you test web applications by simulating how a real user would interact with your app.
  gem 'capybara'
  # cuprite is a Capybara driver for headless Chrome/Chromium
  # 1.0 は system test のセッションリセット後に KeyError が発生するため固定 (#1416)
  gem 'cuprite', '0.21'
  # minitest
  gem 'minitest'
  # minitest is a complete suite of testing facilities supporting TDD, BDD, mocking, and benchmarking.
  gem 'mocha'
  # minitest-mock provides backward compatibility for the extracted Minitest::Mock (minitest 6+); mocha is used for general mocking.
  gem 'minitest-mock'
  # minitest-rails provides a set of Rails generators for Minitest.
  gem 'webmock'
end

gem "solid_cable", "~> 3.0"
