# Platform Engine

## Installation

Add the following lines to the specified files:

```ruby
# Gemfile
gem 'platform', :git => 'https://github.com/geni/platform.git', :branch => 'rails-8.0.x'

# config/routes.rb
Rails.application.routes.draw do
  # Mount at /platform: the gem's views and javascript link to /platform/... directly.
  mount Platform::Engine => '/platform'

  # The gem's pages link to tr8n at /tr8n.
  mount Tr8n::Engine => '/tr8n'
  ...
end

# app/views/layouts/application.html.erb
...
<%= platform_scripts_tag %>
...
```

The host application also routes the API (`/api/...`); the gem doesn't.

The gem links to some of the host's own pages. Set them in the host's
`config/platform/config.yml`, under `site_info`:

```yaml
login_url:    "/login"
logout_url:   "/logout"
# the host's own admin pages, listed above Platform and Tr8n in the admin menu
admin_links:
  - {label: "Users",  url: "/admin/users"}
  - {label: "Admins", url: "/admin/admins"}
```

### Sprockets changes

If you're using the sprockets asset pipeline add the following line to app/assets/config/manifest.js.

```javascript
//= link platform
```

## Development

### Requirements

* Ruby 3.4.1 (see `.ruby-version`)
* PostgreSQL, reachable on `localhost` as the `postgres` user without a password. Set `DB_HOST`
  to use another host. The databases are `platform_development` and `platform_test`.

### Setting up

Run everything from the gem's root directory, not `test/dummy`: `bin/rails` there boots the
dummy app.

```sh
# install gems into vendor/bundle
bundle config --local path vendor/bundle
bundle config --local without vscode
bundle install

# create the dummy app's databases, load the schema, and seed them
bin/rails app:db:prepare
```

`app:db:prepare` does the same as `bin/rails db:create db:migrate db:seed` on a new database.
The seeds create five users (Guest, Admin, User, Developer and Translator) and two languages
(English and Pig Latin).

The dummy app's tr8n and will_filter tables come from the tr8n gem's own migrations, so they
stay in step with tr8n. If tr8n adds a migration, run `bin/rails db:migrate`.

`test_my_app.sh` does a clean install and runs the tests in one go. It deletes `Gemfile.lock`
and `vendor/bundle` first, because the bundler version can change between branches.

### Running the dummy app

```sh
bin/rails server -b 0.0.0.0 -p 8080 -P test/dummy/tmp/pids/server.pid
```

Then open http://localhost:8080/.

The `-P` is needed because Rails writes its pid file to `tmp/pids/` under the directory you start
it from, and the gem's root has no `tmp/`. Without it the server stops with
`No such file or directory @ rb_sysopen - .../tmp/pids/server.pid`.

### Using the dummy app

The dummy app has no login. Its home page links to each seeded user; click one to switch to it.
You start as a guest, and most Platform pages turn guests away with "You must be a registered
user in order to access this section of the site."

* **Admin** can use the admin pages at `/platform/admin`.
* **Any signed-in user** can become a developer. The first visit to Developer Tools shows the
  developer agreement; click Agree. The seeds don't create developer accounts, so on a new
  database this applies to "Developer" too.

Some things only work fully inside a host application like geni:

* **The API Explorer** can only call `/api/apps`, the one API endpoint the gem has. Enter `apps`
  as the path.
* **The branding guidelines and API terms of use** are placeholders. The host supplies
  `app/views/company/_branding.html.erb` and `_api_terms_of_use.html.erb`.
* **User names** aren't links. The gem links them with the user method named in
  `config/platform/config.yml` (`user_info.methods.link`), and the dummy app's `User` has none.

### Changing javascript and stylesheets

The gem's javascript and stylesheets are in `app/assets/javascripts/platform` and
`app/assets/stylesheets/platform`, served by Sprockets. There's no build step: the dummy app picks
up changes when you reload the page.

* Link any new file the views include in `app/assets/config/platform.js`. `link_directory` there
  doesn't reach into the `platform/` subdirectories.
* Refer to images with `image_tag`, `image_path` or `asset_path` and a `platform/images/...` path,
  never a hard-coded `/platform/images/...` URL. A file that needs an image path is `.erb`
  (`platform.css.erb`, `ftiens4.js.erb`), so the path is fingerprinted.

## Annotating models

```sh
bundle exec annotaterb models -p before
```

## Testing

### Running Automated Tests

```sh
# run all tests and generate a coverage report in the coverage subdir
bin/rails app:db:prepare
bin/rails test
```

The tests run with tr8n disabled and CSRF protection off. Tests that need either turn it on
themselves (see `test/integration/developer_info_test.rb`).

### Manual Integration Testing

Set up and run the dummy app as described under [Development](#development).

## Upgrading

```sh
git checkout -b rails-x.y.z
gem install rails-x.y.z

# generate new engine subdir.
rails plugin new platform --rc=.railsrc

# copy files over and test.
```

This will create a new engine in the platform subdirectory.
You should copy the files over, then make sure the tests pass.

## References

[Rails Engines](https://guides.rubyonrails.org/engines.html)

## License
The gem is available as open source under the terms of the [MIT License](https://opensource.org/licenses/MIT).
