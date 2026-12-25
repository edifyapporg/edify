Edify
================

Edify is a tool for leaders in the Church of Jesus Christ of Latter-day Saints. It keeps track of speakers at Sacrament 
meetings and makes it easier to determine which members may be appropriate to invite to speak.

Ruby on Rails
-------------

This application requires:

- Ruby 4.0
- Rails 8.1

Learn more about [Installing Rails](https://gorails.com/setup/osx/10.12-sierra).

Getting Started
---------------
### Setup Local Environment

Instructions follow for setting up a local development environment in MacOS.

1. Clone the repository to your local machine by [forking the repo](https://help.github.com/articles/fork-a-repo/)

2. Install [Homebrew](http://brew.sh/).

**Ruby**

Ruby is installed by default on all MacOS systems, but it lives in the root directory and probably won't be the correct
version to run Edify. Nearly all Ruby developers use a Ruby environment manager like asdf, rbenv, or rvm. Instructions
for installing asdf follow, but feel free to use one of the other tools if you wish.

#### Install [asdf](https://asdf-vm.com/)

1. `$ brew update`
2. `$ brew install asdf`
3. Add the asdf shims directory to your path by adding this line to your shell config (`~/.zshrc` or `~/.bashrc`), then
restart your terminal:

> `export PATH="${ASDF_DATA_DIR:-$HOME/.asdf}/shims:$PATH"`

4. `$ cd` into your local `edify` directory
5. `$ asdf plugin add ruby`
6. `$ asdf install ruby` This installs the Ruby version specified in the project's `.tool-versions` file

For any questions around setting up asdf see the [asdf getting started guide](https://asdf-vm.com/guide/getting-started.html).

**Postgres**

Edify uses Postgres, so you'll need to install it if you haven't already.

1. `$ brew install postgres`
2. `$ brew services start postgres`

**VIPS**

Edify defaults to the Rails 7 standard of using `vips` for image processing. If you want to be able to test image 
uploads locally, you will need to install it.

> `$ brew install vips`

**Javascript Runtime + Yarn**

1. Install Node.js. We recommend using asdf, which reads the version from the project's `.tool-versions` file:
   - `$ asdf plugin add nodejs`
   - `$ asdf install nodejs` (run from your local `edify` directory)

   Otherwise, you can download the package installer from nodejs.org.
2. Install Yarn with homebrew

> `$ brew install yarn`

**Rails and Gems**

Setup the app by running the setup script:

1. `$ ./bin/setup`
2. `$ ./bin/dev` to start the servers in your dev environment
3. Type `localhost:3000` in a browser

**Staying Up to Date**

After pulling the latest master, run the update script to bring your development environment current:

```bash
$ ./bin/update
```

This installs any new Ruby and JavaScript dependencies, rebuilds assets, runs pending migrations, clears old logs and tempfiles, and restarts the application server.

Optionally, you can also refresh your development database so it reflects any fixture changes that came in with the pull:

```bash
$ bundle exec rails db:from_fixtures
```

Note that this replaces existing data in your development database, so skip it if you have local data you want to keep.

**Running the Tests**

```bash
$ bin/rspec
```

Each git worktree has a test database of its own, so specs can run in several worktrees at once. Create it once in each new worktree:

```bash
$ RAILS_ENV=test bin/rails db:prepare
```

To run the whole suite faster, split it across several processes. Each process needs a database of its own, so create them first, and again whenever the schema changes:

```bash
$ bin/rails "parallel:setup[4]"
$ bundle exec parallel_rspec -n 4
```

Each run records how long every spec file took, in `tmp/parallel_runtime_rspec.log`, and the next run uses that to give each process an equal share.

After removing a worktree, drop its databases with `dropdb`. The first is named `edify_test_` and then the worktree's folder. Those for parallel runs have the same name with a number at the end, from 2 up.

**Loading Test Fixtures**

To populate your development database with test data from fixtures (users, units, meetings, etc.):

```bash
$ bundle exec rails db:from_fixtures
```

This command loads all fixture data from `spec/fixtures/` into your development database, creating test users, units, and associated records.

*Test Users*

After you setup/seed your database, you should have several test users:
```
| Role      | Email                  | Password | Unit            |
| -----     | ---------------------- | -------- | --------------- |
| admin     | admin@example.com      | password | [none]          |
| bishopric | bishopric@example.com  | password | Sunny Hills     |
| clerk     | clerk@example.com      | password | Sunny Hills     |
| music     | music@example.com      | password | Sunny Hills     |
| program   | program@example.com    | password | Sunny Hills     |
| user      | pleasant1@example.com  | password | Pleasant Forest |
| user      | pleasant2@example.com  | password | Pleasant Forest |
| [none]    | unassigned@example.com | password | [none]          |
| [none]    | newunit@example.com    | password | [none]          |
```

You will also have at least two test units (wards). Most test users belongs to a test unit, but some are as yet 
unassigned.

**Credentials**

Edify uses the [Rails Credentials](https://guides.rubyonrails.org/security.html#custom-credentials) feature for storing 
credentials. Credentials are stored in the `config/credentials.yml.enc` file, which can be decrypted using a master key
stored in the `config/master.key` file on your local machine. The `config/master.key` file is not checked into the
repository. Contact a member of the development team if you need access to the Rails master key.

Contact Mark Oveson or Evan Child for further information.

Infrastructure
--------------

Edify runs on **Digital Ocean** via [Hatchbox](https://www.hatchbox.io/):

- **Web + Worker**: DO droplets managed by Hatchbox
- **Database**: DO Managed Postgres
- **Background Jobs**: Solid Queue in a dedicated worker process
- **Email Delivery**: [Mailgun](https://www.mailgun.com/) API (via `mailgun-ruby` gem)
- **Email Event Tracking**: Mailgun webhooks at `POST /webhooks/mailgun_events`, stored as `Analytics::MailgunEvent` records
- **DNS/CDN**: Cloudflare
- **Monitoring**: Scout APM
- **File Storage**: Amazon S3 (via Active Storage)
- **Real-time**: Solid Cable (Action Cable adapter)

Operational procedures — the Hatchbox web-process setup (web role + localhost bind), diagnosing a full
outage, and the shared-droplet caution — are documented in [OPERATIONS.md](OPERATIONS.md).

**Continuous Integration**

Edify uses Github Actions for CI/CD. When you push a branch, pipeline will run and should pass before merging to master.

Pipeline consists of:
- Specs
- Rubocop (linter)
- Brakeman (security checks)
- Bundle Audit (dependency vulnerability checker)

Support
-------------------------

Still having issues setting up your local environment?
Create an [issue](https://github.com/moveson/edify/issues/new) and we will try to help!

Contributing
-------------

We love Issues but we love Pull Requests more! If you want to change something or add something feel free to do so. If 
you don't have enough time or skills start an issue. Below are some loose guidelines for contributing.

### Pull Requests

Writing code for something is the fastest way to get feedback. It doesn't matter if the code is a work in progress or 
just a spike of an idea we'd love to see it. Testing is critical to our long-term success, so code submissions must 
include tests covering all critical logic. :heart:

Work-in-progress and spike PRs are welcome as drafts. A PR that is ready for review should follow the
[pull request rules in CLAUDE.md](CLAUDE.md#pull-request-discipline): small and focused, linked to an issue, and with
database changes in their own PR. Those rules apply to everyone, not just AI assistants.

### Issues

Be detailed. They only person who knows the bug you are experiencing or feature that you want is you! So please be as 
detailed as possible. Include labels like `bug` or `enhancement` and you know the saying a picture is worth a thousand 
words. So if you can grab a screenshot or gif of the behavior even better!


Credits
-------

Edify got a boost from [Jumpstart](https://github.com/excid3/jumpstart), an open-source project that provides
authentication, notifications, and administrator tools out of the box for new Rails apps.

License
-------

[The MIT License](https://github.com/moveson/edify/blob/master/LICENSE.md)

Copyright
---------

Copyright (c) 2022-2026 by Mark Oveson. See license for details.
