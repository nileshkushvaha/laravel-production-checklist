# Laravel production checklist

Checks to run before a Laravel app goes live, and again when you take over an existing one. Written for a Linux server you manage yourself.

![Laravel 13](https://img.shields.io/badge/Laravel-13-1c1917) ![PHP 8.3 or newer](https://img.shields.io/badge/PHP-8.3%2B-1c1917) [![Script test](https://img.shields.io/github/actions/workflow/status/nileshkushvaha/laravel-production-checklist/tests.yml?branch=main&label=script%20test)](https://github.com/nileshkushvaha/laravel-production-checklist/actions/workflows/tests.yml) [![MIT licence](https://img.shields.io/badge/licence-MIT-b42318)](LICENSE)

## Start with the quick check

[`check.sh`](check.sh) looks at a live site from the outside, the way a stranger would. It only reads pages and changes nothing. Use it on sites you are responsible for.

```bash
git clone https://github.com/nileshkushvaha/laravel-production-checklist.git
cd laravel-production-checklist
./check.sh https://example.com
```

This is the result for a site with three mistakes:

```text
ok    HTTP redirects to HTTPS
ok    The certificate is valid for 14 more days
FAIL  .env is open to everyone: https://example.com/.env
ok    The git folder is not public
ok    The log file is not public
ok    Telescope is not public
ok    Horizon is not public
FAIL  APP_DEBUG is on
FAIL  The session cookie is not marked Secure (SESSION_SECURE_COOKIE)
ok    The health route /up answers
```

It needs only `bash`, `curl` and `openssl`. It ends with an error code when something fails, so you can also run it after a deploy. Most of the list below cannot be seen from outside, so a clean result is a start and not the end.

## The checklist

**Contents:** [Security](#security) · [Queues and scheduler](#queues-and-scheduler) · [Database](#database) · [Backups](#backups) · [Deployment](#deployment) · [Monitoring](#monitoring) · [Upgrade from Laravel 12 to 13](#upgrade-from-laravel-12-to-13)

**Short on time?** Check these five first:

1. `APP_DEBUG` is `false`.
2. `.env` cannot be opened in a browser.
3. You have restored a backup, not only made one.
4. Queue workers restart after every deploy.
5. Someone gets an alert when the site is down.

## Security

- [ ] `APP_ENV=production` and `APP_DEBUG=false`. Debug pages can show secrets to visitors.
- [ ] The web root is `public/`, not the project folder. This must **not** show your settings:

  ```bash
  curl -i https://example.com/.env
  ```

- [ ] `.env` is not in git, and never was. If it was, change every secret in it.
- [ ] `APP_KEY` is set, is different for each environment, and has a safe copy. Without it, encrypted data cannot be read.
- [ ] Known vulnerabilities are checked on every build:

  ```bash
  composer audit
  npm audit
  ```

- [ ] The whole site uses HTTPS, HTTP redirects to it, and `SESSION_SECURE_COOKIE=true`.
- [ ] Behind a load balancer or Cloudflare, trusted proxies are configured. Otherwise Laravel sees the wrong visitor IP.
- [ ] Login, password reset and other public forms have rate limits.
- [ ] Every action on a record checks that this user may do it (policies or gates), not only that they are logged in.
- [ ] Models do not accept `$request->all()`. Use validated data.
- [ ] Raw SQL uses bindings. Look at each result of:

  ```bash
  grep -rnE 'DB::raw|whereRaw|selectRaw|orderByRaw' app
  ```

- [ ] `{!! !!}` in Blade is used only for HTML you trust or have cleaned.
- [ ] Uploads are checked for type and size, and private files are not in `storage/app/public`.
- [ ] Webhooks check the sender's signature. [Working example with Razorpay](https://github.com/nileshkushvaha/laravel-razorpay-demo).
- [ ] Telescope, Horizon and Pulse dashboards are closed to the public.
- [ ] The database and Redis do not accept connections from the internet.

## Queues and scheduler

- [ ] `QUEUE_CONNECTION` is not `sync`, so slow work does not block visitors.
- [ ] Supervisor or systemd keeps `queue:work` running and starts it after a reboot.
- [ ] The worker `--timeout` is several seconds shorter than `retry_after`. If not, one job can run twice.
- [ ] Supervisor's `stopwaitsecs` is longer than your longest job.
- [ ] Jobs are safe to run twice. A retry must not charge a card or send an email again.
- [ ] Jobs sent inside a database transaction use `afterCommit()`, or they may run before the data is saved.
- [ ] Someone looks at failed jobs:

  ```bash
  php artisan queue:failed
  ```

- [ ] The scheduler runs every minute from cron:

  ```cron
  * * * * * cd /path/to/app && php artisan schedule:run >> /dev/null 2>&1
  ```

- [ ] `php artisan schedule:list` shows the tasks and times you expect.
- [ ] With more than one server, scheduled tasks use `onOneServer()`.

## Database

- [ ] Columns used in `WHERE`, `JOIN` and `ORDER BY` on large tables have indexes.
- [ ] N+1 queries are blocked outside production with `Model::preventLazyLoading(! app()->isProduction())`.
- [ ] Lists are paginated. No page loads a whole table.
- [ ] The slow query log is on.
- [ ] Migrations on large tables were timed on a copy of the real data.
- [ ] The app's database user has only the rights it needs.

## Backups

- [ ] The database is backed up every day, automatically.
- [ ] Uploaded files are backed up too, not only the database.
- [ ] A copy is kept away from the server, in another account or provider.
- [ ] Backups are encrypted, and the key is not stored only on the same server.
- [ ] You get an alert when a backup **fails or does not run**.
- [ ] You have restored a backup to a test server in the last three months, and you know how long it took.

## Deployment

- [ ] The release is built from `composer.lock`:

  ```bash
  composer install --no-dev --optimize-autoloader
  npm ci && npm run build
  ```

- [ ] Tests pass before a deploy starts.
- [ ] Migrations run with `php artisan migrate --force`. Old code still works while they run: add a column first, remove the old one in a later release.
- [ ] Config, routes, views and events are cached:

  ```bash
  php artisan optimize
  ```

- [ ] `env()` is called only in `config/` files. After `config:cache` it does not read `.env` anywhere else.
- [ ] Long-running processes load the new code:

  ```bash
  php artisan queue:restart
  ```

- [ ] OPcache is on, and PHP-FPM is reloaded after a deploy.
- [ ] `storage/` and `bootstrap/cache/` can be written by the web server user, without `777`.
- [ ] You can go back to the previous release in minutes, and you have tried it.

## Monitoring

- [ ] An outside service checks the site and Laravel's health route (`/up`) and alerts a person.
- [ ] Errors go to a tracker, not only to a log file nobody reads.
- [ ] Logs rotate (`LOG_STACK=daily`) and contain no passwords, tokens or card data.
- [ ] Disk space, memory and CPU have alerts. A full disk is a common reason for a site to stop.
- [ ] Queue length has an alert (`php artisan queue:monitor`).
- [ ] Certificate and domain renewal dates have alerts.
- [ ] A test email from production arrives, and not in spam (SPF, DKIM and DMARC are set).

## Upgrade from Laravel 12 to 13

Laravel 13 needs **PHP 8.3 or newer**. Laravel 12 gets security fixes until 24 February 2027 ([support policy](https://laravel.com/docs/13.x/releases#support-policy)).

This is a summary of the steps that most often matter. Read the [official upgrade guide](https://laravel.com/docs/13.x/upgrade) as well.

**Prepare**

- [ ] Work on a branch, with a fresh backup and passing tests.
- [ ] Move the server, CI and local machines to PHP 8.3 or newer while still on Laravel 12.
- [ ] Find packages that block the upgrade:

  ```bash
  composer why-not laravel/framework 13.0
  ```

**Update**

- [ ] Change `composer.json`, then run `composer update`:

  | Package | Version |
  | --- | --- |
  | `laravel/framework` | `^13.0` |
  | `laravel/tinker` | `^3.0` |
  | `phpunit/phpunit` | `^12.0` |
  | `pestphp/pest` | `^4.0` |

**Check your code**

- [ ] **CSRF:** replace `VerifyCsrfToken` and `ValidateCsrfToken` with `PreventRequestForgery`. It now also checks the request's origin, so test your forms and webhooks.
- [ ] **Cache:** the new `serializable_classes` option is `false` in the default config. If you copy that config and you cache PHP objects, list their classes or store arrays instead.
- [ ] **Upsert:** `upsert()` with an empty `uniqueBy` now throws an exception, on MySQL and MariaDB too.
- [ ] **Sessions:** changing session `serialization` from `php` to `json` logs every user out. Choose when to do it.
- [ ] **Default names:** if your config does not set the cache prefix, Redis prefix or session cookie, the defaults have changed. Set `CACHE_PREFIX`, `REDIS_PREFIX` and `SESSION_COOKIE` to keep the old ones.
- [ ] **Joined deletes:** `DELETE` with `JOIN`, `ORDER BY` and `LIMIT` now sends all of it to MySQL, which may reject the query.
- [ ] **Global scopes:** removing a scope inside a nested `where` now removes it from the whole query. Check that no hidden records appear.
- [ ] **Queue events:** `JobAttempted` uses `$exception`, and `QueueBusy` uses `$connectionName`.

**Release**

- [ ] Test login, payments, email, queues and scheduled tasks on staging.
- [ ] Deploy at a quiet time, restart the workers, and watch the error tracker for a day.

## Corrections

`./test.sh` runs the script against a careless site and a careful one. It needs PHP.

Found a mistake or a missing check? Please open an issue.

---

Made by [Nilesh Kushvaha](https://nileshkushvaha.com), founder of [Cloudsoft Zone](https://www.cloudsoftzone.com).

**Need help with your Laravel app?** [Get a free health check](https://nileshkushvaha.com/#health-check).
