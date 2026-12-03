# Laravel COBOL

Laravel, ported to COBOL (GnuCOBOL 3.2).

It has routing, middleware, controllers, Blade templates, sessions, CSRF
protection, forms with validation and old input, authentication with Argon2id
password hashing, rate limiting, an HTTP client for calling other APIs, a model
stored in an indexed file, an `artisan` command line and Pest-style tests. The home page is Laravel 13's welcome page, rendered by
COBOL.

## Quick start

```sh
brew install gnucobol libsodium   # Ubuntu 26.04, Debian 13: apt install gnucobol3 libsodium-dev
cp .env.example .env              # optional: every setting has a default
make                              # builds public/index.cgi, ./artisan, build/run-tests
./artisan migrate                 # creates storage/database/users.dat
./artisan serve                   # http://127.0.0.1:8000 (needs python3); register at /register
./artisan test                    # 99 feature tests
sh tests/http.sh                  # 11 more, over real HTTP (needs curl and python3)
```

It needs GnuCOBOL 3.2 built with indexed-file support (Homebrew's and Debian's
are) and libsodium, which hashes passwords. Ubuntu 24.04 only packages GnuCOBOL
3.1.2. CI runs the tests on Linux.

If you built an earlier version, run `./artisan migrate:fresh` once: the users
table has gained columns (most recently `password`), and an old file is refused
with a message saying so.

## Docker

```sh
docker build -t laravel-cobol .
docker run -p 8080:8080 -v laravel-cobol-storage:/app/storage laravel-cobol
```

The image is Debian 13 with GnuCOBOL's runtime, libsodium, lighttpd
([`docker/lighttpd.conf`](docker/lighttpd.conf)) and curl, for the HTTP client. lighttpd serves the files in
`public/` and hands every other URL to `public/index.cgi`. The build runs the
tests, so a failing test stops it. The container runs as `www-data` and creates
any missing table when it starts.

- **Data** lives in `/app/storage` (tables, sessions, rate limits, the
  maintenance flag): keep it on a volume. A bind-mounted directory must be writable by `www-data`
  (uid 33).
- **Settings** come from `docker run -e`: `APP_NAME`, `SESSION_LIFETIME`, and
  any other `APP_*`, `DB_*`, `SESSION_*`, `ARGON_*` or `CACHE_*` variable
  reaches the app.
- **Artisan** works inside the container: `docker exec <container> ./artisan down`.

`sh tests/docker.sh` builds the image, starts a container and checks it over
HTTP: pages, CSS, registering, logging in and out, a form and its CSRF token,
rate limits, maintenance mode, and a login and data that survive a restart. CI runs it on
every push.

## How a request flows

```
web server ──CGI──▶ public/index.cgi              (FrontController)
                      CaptureRequest              env vars + stdin → HTTP-REQUEST,
                                                  _method=PUT on a POST → PUT
                      Kernel
                        global middleware         bootstrap/middleware.txt, outermost first
                        Router                    routes/web.txt → "UserController@update"
                        [web] middleware          StartSession, VerifyCsrfToken
                        route middleware          auth, guest, throttle:6,1: the route's own
                        CALL "UserController"     the name is data, resolved at run time
                        middleware "after"        innermost first; the session is saved
                      SendResponse                HTTP-RESPONSE → stdout
```

As in Laravel, routing comes before the `web` group: an unknown URL is a 404
even without a CSRF token, and a 404 or 405 doesn't start a session.

The app speaks CGI, the way PHP itself started out. `./artisan serve` runs a small
Python bridge (`bootstrap/serve.py`) for local use. In production, put
`public/index.cgi` behind Apache, lighttpd, or nginx with fcgiwrap, as the
Docker image does with lighttpd. Web servers start a CGI program in its own
directory, so the front controller moves up to the app's root first, the way
Laravel's `public/index.php` finds the app in `__DIR__.'/../'`.

## Where things live

| Laravel                              | Here                                                   |
|--------------------------------------|--------------------------------------------------------|
| `routes/web.php`, `routes/auth.php`  | `routes/web.txt`                                       |
| `app/Http/Controllers/*.php`         | `app/Http/Controllers/*.cbl`, one program per controller |
| Breeze's `app/Http/Controllers/Auth` | `app/Http/Controllers/Auth/*.cbl`                      |
| `app/Http/Middleware`, `bootstrap/app.php` | `app/Http/Middleware/*.cbl`, `bootstrap/middleware.txt` (`[web]` starts the web group, `[aliases]` names route middleware) |
| `config/hashing.php`                 | `ARGON_MEMORY`, `ARGON_TIME` in `.env`                 |
| `app/Models/User.php` + migration    | `app/Models/User.cbl` + `user.cpy` (the record layout is the schema) |
| `database/migrations/*.php`          | `database/migrations.txt`, one line per table, in order |
| `resources/views/*.blade.php`        | `resources/views/*.blade.html`                         |
| `storage/framework/sessions`         | `storage/framework/sessions` (the file driver)         |
| `config/cache.php`, `storage/framework/cache` | `CACHE_STORE`, `CACHE_PATH` in `.env`; `storage/framework/cache` (the file store) |
| `Http::` (the HTTP client)           | `framework/HttpClient.cbl`, `framework/copybooks/httpclient.cpy` |
| `vendor/laravel/framework`           | `framework/`                                           |
| `.env`, `env()`                      | `.env`, `CALL "Env"`                                   |
| `php artisan`                        | `./artisan`                                            |
| `tests/Feature`, Pest                | `tests/Feature/**/*Test.cbl`, `tests/TestCase.cbl`     |

## Adding a page

```sh
./artisan make:controller HelloController
echo "GET     /hello          HelloController@index" >> routes/web.txt
make
```

A controller is a COBOL program that receives the request and the response and
branches on the action:

```cobol
PROCEDURE DIVISION USING HTTP-REQUEST HTTP-RESPONSE.
    EVALUATE REQ-ACTION
        WHEN "show"
            CALL "RouteParam" USING HTTP-REQUEST "id" WS-ID
            ...
            CALL "ViewSet" USING VIEW-DATA "user.name" USER-NAME
            CALL "View" USING "users.show" VIEW-DATA HTTP-RESPONSE
    END-EVALUATE
```

## Adding a model

```sh
./artisan make:model Post --migration
```

That writes the model program `app/Models/Post.cbl`, its schema
`app/Models/post.cpy`, and a line in `database/migrations.txt`, the list of
tables `./artisan migrate` creates. The schema is the table. Add columns between
the id and the timestamps:

```cobol
01 POST-RECORD.
    05 POST-ID                  PIC 9(9).
    05 POST-TITLE               PIC X(120).
    05 POST-CREATED-AT          PIC X(19).
    05 POST-UPDATED-AT          PIC X(19).
```

Then `make` and `./artisan migrate` create `storage/database/posts.dat`. A
controller talks to the model through a `MODEL-CALL`:

```cobol
COPY "model.cpy".
COPY "post.cpy".
...
    MOVE "Hello, COBOL" TO POST-TITLE
    INITIALIZE MODEL-CALL
    MOVE "create" TO MC-OP                *> Post::create([...])
    MOVE POST-RECORD TO MC-RECORD
    CALL "Post" USING MODEL-CALL
    MOVE MC-RECORD TO POST-RECORD         *> with its new id and timestamps
```

`./artisan make:migration create_posts_table` adds just the migration, and
writes the schema too if there is no Post model yet. Names follow Laravel's
conventions: `BlogPost` gets the table `blog_posts`, the copybook
`blog_post.cpy` and columns named `BLOG-POST-...`.

An indexed file's layout is fixed when it's compiled, so there are no
`add_title_to_posts_table` migrations. To change a table, edit its schema and run
`./artisan migrate:fresh`, which empties every table. COBOL programs also share
one namespace, so the generators refuse names the framework already uses
(`View`, `Kernel`) and names that would spell a COBOL keyword (a `File` model
would need a `FILE-ID` column).

## Forms

`UserController` is a full `Route::resource`: index, create, store, show, edit,
update and destroy. A store or update follows Laravel's post/redirect/get pattern:

```cobol
STORE-ACTION.
    CALL "Rule" USING VALIDATION "name" "required|string|max:40"
    CALL "Rule" USING VALIDATION "role" "required|in:member,editor,admin"
    ...
    CALL "ValidateRequest" USING HTTP-REQUEST VALIDATION
    IF VAL-ERROR-COUNT > 0
        *> the errors and old input are flashed to the session
        CALL "RedirectBack" USING HTTP-RESPONSE
        EXIT PARAGRAPH
    END-IF
    ...create the user...
    CALL "SessionFlash" USING "status" "User created."
    CALL "Redirect" USING HTTP-RESPONSE WS-URL.
```

and the form is ordinary Blade:

```blade
<form method="POST" action="/users/{{ $user->id }}">
    @csrf
    @method('PUT')
    @include('users._form')
</form>
```

```blade
<input name="email" value="{{ old('email', $user->email) }}">
@error('email') <p class="error">{{ $message }}</p> @enderror

<option value="admin" @selected(old('role', $user->role) == 'admin')>Admin</option>

<input type="hidden" name="newsletter" value="0">
<input type="checkbox" name="newsletter" value="1"
       @checked(old('newsletter', $user->newsletter) == '1')>
```

## Authentication

Laravel Breeze's routes, ported: `/register`, `/login`, `POST /logout` and
`/dashboard`, with the users pages behind `auth`:

```
GET     /dashboard          DashboardController                     auth
GET     /login              AuthenticatedSessionController@create   guest
```

Words after the action are the route's middleware, like `->middleware('auth')`.
`bootstrap/middleware.txt` maps them to programs: `auth` sends a guest to
`/login` and remembers the page they wanted, and `guest` sends a logged-in user
to `/dashboard`. `./artisan route:list -v` shows each route's middleware.

In a controller:

```cobol
    CALL "AuthAttempt" USING WS-EMAIL WS-PASSWORD   *> Auth::attempt([...])
    IF RETURN-CODE = 0
        CALL "RedirectIntended" USING HTTP-RESPONSE "/dashboard"
    ...
    CALL "AuthId" USING WS-ID                       *> auth()->id()
    CALL "AuthUser" USING "name" WS-NAME            *> auth()->user()->name
```

and in Blade:

```blade
@auth
    <span>{{ auth()->user()->name }}</span>
@else
    <a href="/login">Log in</a>
@endauth
```

COBOL calls libsodium's Argon2id directly to hash passwords:

```cobol
SPECIAL-NAMES.
    CALL-CONVENTION 8 IS STATIC-LINK.          *> link the C function in
...
    CALL STATIC-LINK "crypto_pwhash_str_alg" USING
        BY REFERENCE WS-OUT BY REFERENCE L-PASSWORD
        BY VALUE WS-PASSWORD-LEN WS-OPSLIMIT WS-MEMLIMIT WS-ALGORITHM
        RETURNING WS-RESULT
```

The result is the same kind of string PHP's `password_hash($password,
PASSWORD_ARGON2ID)` makes, `$argon2id$v=19$m=65536,t=4,p=1$...`, at Laravel's
default cost. PHP's `password_verify()` accepts these hashes, and `HashCheck`
accepts PHP's. `ARGON_MEMORY` and `ARGON_TIME` set the cost; the tests turn it
down, as Laravel's `phpunit.xml` does for bcrypt.

As in Laravel, logging in gives the session a new id, and logging out empties
the session and replaces its CSRF token. A failed login says "These credentials
do not match our records." whether the email or the password was wrong, and
takes about as long either way. Five failures for one email from one address
lock it for a minute (see [Rate limiting](#rate-limiting)). Users made on the
users page have no password, so they can't log in.

Tests can skip the login form:

```cobol
    CALL "CreateUser" USING "Taylor Otwell" "taylor@example.com" "password" WS-ID
    CALL "ActingAs" USING WS-ID
    ...
    CALL "AssertAuthenticated"
```

## Rate limiting

The `throttle` middleware takes Laravel's parameters after a colon:

```
POST    /register           RegisteredUserController@store          guest throttle:6,1
```

That's six sign-ups a minute per address, or per user for a logged-in route.
The seventh request gets 429 Too Many Requests with `Retry-After` and
`X-RateLimit-Reset`, and every response says where it stands with
`X-RateLimit-Limit` and `X-RateLimit-Remaining`. `throttle:10|60,1` gives guests
10 and users 60, and a third parameter is a key prefix for a separate count.

Under it is the `RateLimiter` facade, for limits a controller keeps itself. The
login form uses it the way Breeze's `LoginRequest` does, keyed on the email and
the address:

```cobol
    CALL "RateLimiterTooManyAttempts" USING WS-KEY "5" WS-TOO-MANY
    IF WS-TOO-MANY = "Y"
        CALL "RateLimiterAvailableIn" USING WS-KEY WS-SECONDS
        ...                                         *> "Please try again in 60 seconds."
    CALL "RateLimiterHit" USING WS-KEY "60"         *> RateLimiter::hit($key, 60)
    CALL "RateLimiterClear" USING WS-KEY            *> after a successful login
```

The counts live in `storage/framework/cache`, one small file per key. The file
is named by a BLAKE2b hash of the key (libsodium again), so no email address
ends up in a file name. `CACHE_STORE=array` keeps them in memory instead, for
the life of the process, which is what the tests use. Tests move the clock with
`FreezeTime` and `Travel`, like `$this->travel(61)->seconds()`.

## HTTP client

The `Http` facade, for calling other services' APIs over http and https. A
request is built up with `Http...` calls and then sent:

```cobol
COPY "httpclient.cpy".
...
    INITIALIZE PENDING-REQUEST
    CALL "HttpWithToken" USING PENDING-REQUEST WS-TOKEN     *> Http::withToken($token)
    CALL "HttpData" USING PENDING-REQUEST "name" "Ada"       *>   ->post($url, ['name' => 'Ada',
    CALL "HttpDataJson" USING PENDING-REQUEST "age" "36"     *>                 'age' => 36])
    CALL "HttpPost" USING PENDING-REQUEST
        "https://api.example.com/users" CLIENT-RESPONSE
    IF RETURN-CODE NOT = 0
        *> No response: "cURL error 6: Could not resolve host: api.example.com"
        DISPLAY FUNCTION TRIM(CLIENT-EXCEPTION) UPON SYSERR
    ELSE
        IF CLIENT-SUCCESSFUL                                 *> $response->successful()
            CALL "HttpJson" USING CLIENT-RESPONSE "data.id" WS-ID   *> $response->json('data.id')
        END-IF
    END-IF
```

It behaves as Laravel's does:

- Data goes as JSON in a POST, PUT, PATCH or DELETE, as a form after
  `HttpAsForm`, and in the query string of a GET.
- Redirects are followed, up to five. A request times out after 30 seconds, or
  10 to connect (`HttpTimeout`, `HttpConnectTimeout`, `HttpWithoutRedirecting`).
- A 4xx or 5xx is a response, not an error. `CLIENT-STATUS` holds the status,
  with `CLIENT-OK`, `CLIENT-SUCCESSFUL`, `CLIENT-REDIRECT`, `CLIENT-FAILED`,
  `CLIENT-CLIENT-ERROR` and `CLIENT-SERVER-ERROR` as conditions on it.
  `RETURN-CODE` is 1 only where Laravel throws: when no response came, or when a
  response failed after `HttpThrow`, or after `HttpRetry` used up its tries.
  `CLIENT-EXCEPTION` then holds the exception's message.

The other builders are `HttpBaseUrl`, `HttpWithHeader`, `HttpWithBasicAuth`,
`HttpAccept`, `HttpAcceptJson`, `HttpWithUserAgent`, `HttpAsJson`,
`HttpWithBody` and `HttpWithoutVerifying`. `HttpResponseHeader` reads a
response header. `HttpJson` and `HttpJsonCount` read the body by dot path, and
`JsonGet` and `JsonCount` do the same for any JSON text.

Requests go out through the `curl` command, which comes with macOS (on Debian
or Ubuntu, `apt install curl`). The obvious route, calling libcurl from COBOL,
doesn't work everywhere: libcurl takes every option through
`curl_easy_setopt()`, a C function with variable arguments, and COBOL can't
pass those on Apple's arm64. Instead, each request is written as a curl config
file (`curl --config`), URL and headers included, so nothing from a request
passes through a shell. The files go in `TMPDIR` (default `/tmp`), readable
only by the app's user, and are deleted afterwards. curl is held to http and
https, redirects included, and to TLS 1.2 or later.

Tests fake the other end, as with `Http::fake()`:

```cobol
    CALL "HttpFake" USING "api.example.com/*" "201" '{"data": {"id": 7}}'
    CALL "HttpPreventStrayRequests"        *> anything else fails instead of going out
    ...                                    *> the code under test
    CALL "HttpAssertSent" USING "POST" "https://api.example.com/users"
    CALL "HttpAssertSentHeader" USING "Authorization" "Bearer secret"
    CALL "HttpAssertSentBody" USING '{"name":"Ada","age":36}'
```

`HttpFakeSequence` lines up several responses for one pattern, and
`HttpFakeHeader` adds a header to the last fake. As in Laravel, a request that
no fake matches is sent for real unless stray requests are prevented.
`sh tests/http.sh` starts a small echo server (`tests/http-echo-server.py`)
and runs the tests against it, so `HttpClientCurlTest` sends real requests
through curl; under a plain `./artisan test` that suite is skipped.

## What was ported

- **Routing**: `{id}` parameters, first match wins, 404, and 405 when the path exists
  for another method. `route:list` prints the table the way Laravel does, and
  `route:list -v` adds each route's middleware.
- **Middleware**: global middleware runs in onion order, then the `web` group for
  matched routes, then the route's own middleware, by alias, with parameters
  after a colon (`throttle:6,1`). Each middleware is
  called twice, once per phase, instead of receiving a `$next` closure. A
  "before" phase can answer early, and the middleware outside it still runs on
  the way out.
- **Authentication**: registration, login and logout as in Breeze, the `auth`
  and `guest` middleware, `Auth::attempt`, `Auth::login`, `Auth::logout`,
  `auth()->check()`, `auth()->id()`, `auth()->user()`, and
  `redirect()->intended()`, and Breeze's login throttling. Passwords are hashed
  with Argon2id (libsodium), in PHP's format.
- **Rate limiting**: the `throttle` middleware (`max,minutes,prefix` and
  `guests|users`), its headers and 429 response, and the `RateLimiter` facade:
  `hit`, `tooManyAttempts`, `attempts`, `remaining`, `availableIn`, `clear`.
  The cache has a file store and an array store.
- **HTTP client**: `Http::get`, `head`, `post`, `put`, `patch`, `delete` and
  `send`; `baseUrl`, `withHeaders`, `withToken`, `withBasicAuth`, `accept`,
  `acceptJson`, `withUserAgent`, `asJson`, `asForm`, `withBody`, `timeout`,
  `connectTimeout`, `retry`, `withoutRedirecting`, `withoutVerifying` and
  `throw`; the response's `status`, `ok`, `successful`, `redirect`, `failed`,
  `clientError`, `serverError`, `header` and `json('dot.path')`; Laravel's
  exception messages; `Http::fake` with URL patterns and sequences, and
  `preventStrayRequests`.
- **Sessions**: the file driver, a 40-character random id from `/dev/urandom` in
  an `HttpOnly`, `SameSite=Lax` cookie, `SESSION_LIFETIME` (minutes idle),
  `SESSION_COOKIE` and `SESSION_PATH` settings. An unknown or expired id is
  replaced, never adopted. `session('key')` in templates, `SessionGet`,
  `SessionPut`, `SessionForget`, `SessionRegenerate`, `SessionInvalidate` and
  `SessionRegenerateToken` in controllers.
- **Flash data**: `SessionFlash` values survive exactly one more request.
  Validation flashes the errors and old input; `RedirectBack` uses the last
  page visited (`_previous.url`), and only ever a local path.
- **CSRF**: `VerifyCsrfToken` checks every request but GET, HEAD and OPTIONS
  against the session's token, from the `_token` field or an `X-CSRF-TOKEN`
  header, comparing in constant time. A missing or wrong token gets 419 Page
  Expired.
- **Method spoofing**: `_method=PUT`, `PATCH` or `DELETE` on a POST.
- **Templates**: `{{ }}` (HTML-escaped), `{!! !!}`, `{{-- comments --}}`, `@@`,
  `@extends`, `@section`, `@yield`, `@include`, `@if/@else/@endif`,
  `@auth`, `@guest`, `@error`, `@csrf`, `@method`, `@checked`, `@selected`,
  `@disabled`; `old()` with a default, `session()`, `csrf_token()`, `auth()`,
  `$errors->any()`,
  `$errors->first('field')`, `$errors->has('field')`, `$user->name`, and
  comparisons with `==`, `!=`, `===`, `!==` and `!`. An `@` inside an email
  address is left alone. Each row of a list is rendered from a partial, since
  there are no closures for `@foreach`.
- **Validation**: `required`, `nullable`, `string`, `email`, `min`, `max`,
  `numeric`, `boolean`, `in:a,b,c`, `unique:table,column[,ignore_id]`,
  `confirmed`, `lowercase`. Laravel's messages. Old input never includes
  `_token`, `_method` or password fields. `WithErrors` flashes an error the
  controller found itself, such as a wrong password.
- **Models**: `find`, `where`, `exists`, `create`, `update`, `delete`, cursors.
  Email is a unique alternate key of the indexed file, so the file itself refuses
  duplicates, on create and on update.
- **Artisan**: `route:list`, `make:controller`, `make:model` (with
  `--migration`), `make:migration`, `migrate`, `migrate:fresh`, `down`, `up`,
  `serve`, `test`.
- **Testing**: in-process `Get`/`PostForm` calls through the Kernel with a cookie
  jar, the CSRF token added to form posts automatically, `FollowRedirect`,
  `AssertRedirect`, `AssertSessionHasErrors`, `AssertSessionMissing`, header
  assertions, `AssertEquals`, `AssertStringContains`, `CreateUser`, `ActingAs`,
  `AssertAuthenticated`, `AssertGuest`, `FromIp`, `FreezeTime`, `Travel`,
  `TravelBack`, `HttpAssertSent` (with `HttpAssertSentHeader` and
  `HttpAssertSentBody`), `HttpAssertNotSent`, `HttpAssertSentCount`,
  `HttpAssertNothingSent`, `Skip`, a separate test database and session
  directory, and `RefreshDatabase`. Every test starts with an empty rate
  limiter, the real clock and no HTTP fakes, as a fresh Laravel app would.
  `sh tests/generators.sh` checks that generated models build and work, in a
  scratch copy of the app, and `sh tests/docker.sh` checks the Docker image.

## COBOL-specific safeguards

COBOL truncates silently: moving 300 characters into a 256-character field just
drops the rest. The framework guards against that wherever user input arrives:

- Form values that overflow their buffer are flagged, and validation rejects them.
  They are never accepted in truncated form.
- A request body or query string larger than its buffer, or with more than 32
  fields, gets a 413 response. A cookie header that is too long gets a 431.
- `/users/1000000001` returns 404 rather than being cut to 9 digits and loading
  user 1.
- A session that would outgrow its table, or a value too long to store, gives a
  500 error instead of losing data.
- Templates that outgrow the response buffer give a 500 error instead of half a page.
- A model whose row would not fit in the 1 KB model buffer reports an error
  instead of cutting the end off every row.
- Line breaks are stripped from header values, so a header can't forge more headers.
  The HTTP client refuses them outright in the headers it sends, as Guzzle does.
- The HTTP client refuses a header, data value, URL or body that doesn't fit,
  and an API response larger than 64 KB, rather than send or read part of it.
- `-debug` builds stop with an error on an out-of-range subscript instead of
  corrupting memory.

## Limits

Fixed limits to be aware of: 32 form fields, 256 characters per field, 96
session values of up to 256 characters, 1 KB table rows, 64 KB responses, 4 KB
of cookies, templates up to 128 KB, 4,096 lines and 8,192 characters per line,
and a 31-character limit on program names (which is why the maintenance
middleware uses Laravel's older name, `CheckForMaintenanceMode`). The user list
shows about 70 rows; past that it stops at a whole row and says it is
incomplete.

The HTTP client sends up to 16 headers and 32 data values of up to 1 KB each,
in a URL of up to 2 KB or a body of up to 64 KB. It reads up to 48 response
headers and a 64 KB body. Each request starts a curl process.

Rate limits count the address the connection comes from (`REMOTE_ADDR`). Behind
a reverse proxy, or anything else that forwards connections, every guest has the
same address and shares one limit. Two requests at the same moment can read the
same count, so a burst may get a request or two past a limit.

## License

MIT, see [LICENSE](LICENSE). The welcome page and its stylesheet are adapted
from Laravel and Tailwind CSS, both MIT; see
[THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).

Laravel and the Laravel logo are trademarks of Laravel Holdings Inc. This is an
independent project, not affiliated with or endorsed by Laravel.
