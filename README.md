# Laravel COBOL

Laravel, ported to COBOL (GnuCOBOL 3.2).

It has routing, middleware, controllers, Blade templates, sessions, CSRF
protection, forms with validation and old input, authentication with Argon2id
password hashing, JSON APIs with Sanctum's API tokens, rate limiting, an HTTP
client for calling other APIs, logging, running other programs, queued jobs
with workers, models stored in indexed files, an `artisan` command line and
Pest-style tests. The home page is Laravel 13's welcome page,
rendered by COBOL.

## Quick start

```sh
brew install gnucobol libsodium   # Ubuntu 26.04, Debian 13: apt install gnucobol3 libsodium-dev
cp .env.example .env              # optional: every setting has a default
make                              # builds public/index.cgi, ./artisan, build/run-tests
./artisan migrate                 # creates the tables in storage/database
./artisan serve                   # http://127.0.0.1:8000 (needs python3); register at /register
./artisan test                    # 256 feature tests
sh tests/http.sh                  # 11 more, over real HTTP (needs curl and python3)
```

It needs GnuCOBOL 3.2 built with indexed-file support (Homebrew's and Debian's
are) and libsodium, which hashes passwords. Ubuntu 24.04 only packages GnuCOBOL
3.1.2. CI runs the tests on Linux.

If you built an earlier version, run `./artisan migrate` to add the newest
table, `personal_access_tokens`. A users table from before it had a `password`
column needs `./artisan migrate:fresh`; an old file is refused with a message
saying so.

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
  maintenance flag, the log): keep it on a volume. A bind-mounted directory must be writable by `www-data`
  (uid 33).
- **Settings** come from `docker run -e`: `APP_NAME`, `SESSION_LIFETIME`, and
  any other `APP_*`, `AUTH_*`, `DB_*`, `SESSION_*`, `ARGON_*`, `CACHE_*`,
  `SANCTUM_*`, `LOG_*` or `QUEUE_*` variable reaches the app.
  `LOG_CHANNEL=stderr` sends the log to `docker logs`.
- **Artisan** works inside the container: `docker exec <container> ./artisan down`.
- **Queue workers** are more containers of the same image, on the same volume:
  `docker run -v laravel-cobol-storage:/app/storage laravel-cobol ./artisan queue:work`
  (see [Queues](#queues)).
- **The scheduler** is one more:
  `docker run -v laravel-cobol-storage:/app/storage laravel-cobol ./artisan schedule:work`
  (see [Scheduling and commands](#scheduling-and-commands)).

`sh tests/docker.sh` builds the image, starts a container and checks it over
HTTP: pages, CSS, registering, logging in and out, a form and its CSRF token,
rate limits, an API token and requests that carry it, maintenance mode, a
queue worker, the scheduler and an app command, and a login, a token and data
that survive a restart. CI runs it on every push.

## How a request flows

```
web server ──CGI──▶ public/index.cgi              (FrontController)
                      CaptureRequest              env vars + stdin → HTTP-REQUEST,
                                                  _method=PUT on a POST → PUT
                      Kernel
                        global middleware         bootstrap/middleware.txt, outermost first
                        Router                    routes/web.txt, routes/api.txt → "UserController@update"
                        [web] or [api] middleware StartSession, VerifyCsrfToken; for /api, none
                        route middleware          auth, auth:sanctum, guest, throttle:6,1
                        CALL "UserController"     the name is data, resolved at run time
                        JsonFinish                a JSON body must be whole, or it is a 500
                        middleware "after"        innermost first; the session is saved
                      SendResponse                HTTP-RESPONSE → stdout
```

As in Laravel, routing comes before the `web` group: an unknown URL is a 404
even without a CSRF token, and a 404 or 405 doesn't start a session. Errors are
pages for a browser and JSON for an API client (see [JSON APIs](#json-apis)).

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
| `routes/api.php`                     | `routes/api.txt` (every URI under `/api`)              |
| `app/Http/Controllers/*.php`         | `app/Http/Controllers/*.cbl`, one program per controller |
| Breeze's `app/Http/Controllers/Auth` | `app/Http/Controllers/Auth/*.cbl`                      |
| `app/Http/Middleware`, `bootstrap/app.php` | `app/Http/Middleware/*.cbl`, `bootstrap/middleware.txt` (`[web]` and `[api]` start the groups, `[aliases]` names route middleware) |
| `config/hashing.php`                 | `ARGON_MEMORY`, `ARGON_TIME` in `.env`                 |
| `config/auth.php`'s provider model   | `AUTH_MODEL` in `.env` (default `User`)                |
| `app/Models/User.php` + migration    | `app/Models/User.cbl` + `user.cpy` (the record layout is the schema) |
| `database/migrations/*.php`          | `database/migrations.txt`, one line per table, in order |
| `resources/views/*.blade.php`        | `resources/views/*.blade.html`                         |
| `storage/framework/sessions`         | `storage/framework/sessions` (the file driver)         |
| `config/cache.php`, `storage/framework/cache` | `CACHE_STORE`, `CACHE_PATH` in `.env`; `storage/framework/cache` (the file store) |
| `response()->json()`, `$request->json()` | `framework/JsonResponse.cbl`, `framework/Json.cbl`  |
| Laravel Sanctum, `config/sanctum.php` | `framework/Sanctum.cbl`, `framework/PersonalAccessToken.cbl`; `SANCTUM_EXPIRATION` in `.env` |
| `Http::` (the HTTP client)           | `framework/HttpClient.cbl`, `framework/copybooks/httpclient.cpy` |
| `Process::`                          | `framework/Process.cbl`, `framework/copybooks/process.cpy` |
| `app/Jobs/*.php`                     | `app/Jobs/*.cbl`, one program per job                  |
| `dispatch()`, `Queue::`              | `framework/Queue.cbl`, `framework/copybooks/queue.cpy`, `jobcontext.cpy` |
| `config/queue.php`, the `jobs` and `failed_jobs` tables | `QUEUE_CONNECTION`, `QUEUE_RETRY_AFTER` in `.env`; `framework/QueueStore.cbl` (`jobs.dat`, `failed_jobs.dat`) |
| `queue:work` and the other `queue:` commands | `framework/QueueWorker.cbl`                    |
| `routes/console.php`                 | `routes/console.txt`: the app's commands and the schedule |
| `app/Console/Commands/*.php`         | `app/Console/Commands/*.cbl`, one program per command  |
| `schedule:run`, `schedule:work`, `schedule:list` | `framework/Schedule.cbl`                   |
| `vendor/laravel/framework`           | `framework/`                                           |
| `.env`, `env()`                      | `.env`, `CALL "Env"`                                   |
| `Log::`, `config/logging.php`        | `framework/Log.cbl`; `LOG_CHANNEL`, `LOG_PATH`, `LOG_LEVEL` in `.env` |
| `storage/logs/laravel.log`           | `storage/logs/laravel.log`                             |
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
        *> back to the form, the errors and old input flashed to the session
        CALL "FailedValidation" USING HTTP-REQUEST VALIDATION HTTP-RESPONSE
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
    ELSE                                            *> throw ValidationException::withMessages
        CALL "ValidationException" USING HTTP-REQUEST HTTP-RESPONSE
            "email" "These credentials do not match our records."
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

### The users' model

Users are rows of the `User` model unless `AUTH_MODEL` in `.env` names another,
as `config/auth.php`'s provider does. The guards ask that model only for what
the features in use need:

| Feature                                   | The model must answer                         |
|-------------------------------------------|-----------------------------------------------|
| the session guard, `auth:sanctum`         | `find`, by id                                 |
| `AuthUser`, `auth()->user()->name`        | `get`, a column of the row in `MC-RECORD`     |
| `AuthValidate`, `AuthAttempt`, `/login`   | `where` on `email`, then `get` of `password`  |

So a model whose rows only log in with API tokens, a device or another service
say, needs nothing a generated model doesn't already have:

```sh
./artisan make:model Device --migration
echo "AUTH_MODEL=Device" >> .env
```

```cobol
    CALL "CreateToken" USING WS-DEVICE-ID "ci" WS-TOKEN   *> $device->createToken('ci')
```

and requests with that token through `auth:sanctum` are that device's, for
`AuthId`. If no program has the name, `auth:sanctum` answers 500 and says so,
and the session guard sees only guests and logs why.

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

## JSON APIs

`routes/api.txt` is `routes/api.php`. Its URIs are under `/api`, and its routes
get the `api` middleware group instead of `web`: no session, no cookies and so
no CSRF token. Clients log in with an API token instead:

```
POST    /tokens             ApiTokenController@store                throttle:6,1
GET     /user               ApiUserController@me                    auth:sanctum
GET     /users              ApiUserController@index                 auth:sanctum
PATCH   /users/{id}         ApiUserController@update                auth:sanctum
```

The example app has a token endpoint and the users as a JSON resource
(`Route::apiResource`), next to the users pages:

```sh
$ curl -X POST localhost:8000/api/tokens -H 'Content-Type: application/json' \
    -d '{"email":"ada@example.com","password":"correct horse","device_name":"cli"}'
{"token":"1|d82c954e2aa4ca5d5b14ff657f36947ce0ad0253"}

$ curl localhost:8000/api/users/2 -H 'Authorization: Bearer 1|d82c954e2a...'
{"data":{"id":2,"name":"Grace Hopper","email":"grace@example.com","role":"admin",
"newsletter":true,"bio":null,"created_at":"2026-12-03 20:56:48","updated_at":...}}
```

### Requests

A body sent as `application/json` (or any `+json` type) is the request's input,
as a form's fields are: `RequestInput` reads a member, `RequestHas` asks
whether it was sent at all, and validation checks it. `true` and `false` arrive
as a checkbox's `"1"` and `"0"`, `null` as an empty value that is still there,
and a nested array or object as its JSON text, for `JsonGet` and `JsonCount`.
A body that isn't a JSON object gives no input, as `json_decode()` gives
Laravel nothing.

The rules know the JSON types: `string` refuses `36`, `boolean` takes `true`,
`false`, `0` and `1`, and `array` wants an array or an object. `min` and `max`
count an array's items, or compare the number itself under `integer` or
`numeric`, and `sometimes` skips a field that wasn't sent, which is what a
PATCH needs:

```cobol
    CALL "Rule" USING VALIDATION "name" "sometimes|required|string|max:40"
    CALL "Rule" USING VALIDATION "age" "sometimes|integer|min:0|max:150"
    CALL "Rule" USING VALIDATION "tags" "array|max:5"
```

### Responses

COBOL has no arrays to hand over whole, so a response is written a value at a
time. Commas and escaping take care of themselves:

```cobol
    CALL "JsonResponse" USING HTTP-RESPONSE "201"       *> response()->json([...], 201)
    CALL "JsonObject" USING HTTP-RESPONSE " "
    CALL "JsonObject" USING HTTP-RESPONSE "data"
    CALL "JsonNumber" USING HTTP-RESPONSE "id" USER-ID  *> 000000007 is 7
    CALL "JsonString" USING HTTP-RESPONSE "name" USER-NAME
    CALL "JsonBoolean" USING HTTP-RESPONSE "newsletter" USER-NEWSLETTER
    CALL "JsonNull" USING HTTP-RESPONSE "bio"
    CALL "JsonEnd" USING HTTP-RESPONSE
    CALL "JsonEnd" USING HTTP-RESPONSE
```

gives `{"data":{"id":7,"name":"Ada","newsletter":true,"bio":null}}`. Strings
come out as PHP's `json_encode()` writes them, `\/` and `\u00e9` included, so
the bytes match what Laravel would send. `JsonArray` opens a list, and
`NoContent` answers 204. A body left half-written (an object never closed, a
value without a key, `"12abc"` as a number) is never sent: the request answers
500 saying what went wrong.

### Errors

A request to `/api/...`, or one that asks for JSON (`Accept: application/json`,
or `X-Requested-With: XMLHttpRequest` from a script that takes anything back),
gets its errors as JSON, with Laravel's messages:
`{"message":"Unauthenticated."}` (401), `"The route api/nope could not be
found."` (404), `"The POST method is not supported for route api/user.
Supported methods: GET, HEAD."` (405, with an `Allow` header), `"CSRF token
mismatch."` (419), `"Too Many Attempts."` (429).

`FailedValidation` is what Laravel does with a `ValidationException`. A form
goes back to the page with its errors flashed; an API client gets a 422:

```json
{"message":"The name field must be a string. (and 2 more errors)",
 "errors":{"name":["The name field must be a string."],
           "email":["The email has already been taken."],
           "role":["The selected role is invalid."]}}
```

So one controller serves both, and the login form answers a script with JSON.
`ValidationException` reports a single error the controller found itself, like
a wrong password.

### API tokens

Sanctum's personal access tokens. `CreateToken` makes one for a user and gives
back `"<id>|<secret>"`, which the client sees once and then sends as
`Authorization: Bearer ...`. Only the secret's SHA-256 is stored, in the
`personal_access_tokens` table, so a copy of the database holds no working
tokens. The `auth:sanctum` middleware finds the token by its id and compares
the hashes in constant time (libsodium's `crypto_hash_sha256` and
`sodium_memcmp`, called from COBOL as the password hashing is). The request is
then logged in as the token's user for `AuthId` and `AuthUser`, and the token's
`last_used_at` is updated.

```cobol
    CALL "AuthValidate" USING WS-EMAIL WS-PASSWORD WS-ID   *> Auth::validate(): logs nobody in
    CALL "CreateToken" USING WS-ID WS-DEVICE-NAME WS-TOKEN  *> $user->createToken($name)
    ...
    CALL "AuthCurrentToken" USING WS-TOKEN-ID               *> $request->user()->currentAccessToken()
```

`SANCTUM_EXPIRATION` makes tokens stop working that many minutes after they
were made; unset, they last until deleted. `DELETE /api/tokens/current` deletes
the token it came with. Deleting a user deletes their tokens: ids are reused
here, and a token left behind could log in as the next user given that id. The
token endpoint shares the login page's limit of five tries a minute per email
and address. A token doesn't open the web pages and a session cookie doesn't
open the API.

Tests send JSON the way Laravel's do:

```cobol
    CALL "SanctumActingAs" USING WS-ID           *> Sanctum::actingAs($user)
    CALL "PostJson" USING HTTP-RESPONSE "/api/users"
        '{"name":"Grace Hopper","email":"grace@example.com","role":"admin"}'
    CALL "AssertStatus" USING HTTP-RESPONSE "201"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "data.name" "Grace Hopper"
    CALL "AssertJsonType" USING HTTP-RESPONSE "data.bio" "null"
    CALL "AssertJsonMissingPath" USING HTTP-RESPONSE "data.password"
```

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

## Logging

The `Log` facade, with Laravel's `single` channel:

```cobol
    CALL "LogError" USING "Payment failed for order 42."   *> Log::error(...)
    CALL "LogInfo" USING WS-MESSAGE                         *> Log::info($message)
    CALL "Log" USING "critical" WS-MESSAGE                  *> Log::critical(...)
```

`LogWarning` and `LogDebug` are there too, and `Log` takes any of the eight
levels: emergency, alert, critical, error, warning, notice, info, debug. A
line is what Laravel writes to `storage/logs/laravel.log`:

```
[2026-12-03 20:56:48] production.ERROR: Payment failed for order 42.
```

The time is UTC and the environment is `APP_ENV`. A message keeps its line
breaks. `LOG_LEVEL` leaves out the levels below it, `LOG_PATH` moves the file,
and `LOG_CHANNEL` picks `single` (the default), `stderr` (for a container's
logs) or `null`. Lines are appended, so requests and commands logging at once
don't overwrite each other.

As in Laravel, a server error is reported: every 500 an app answers, with
`Abort` or because something failed (a missing table, a half-written JSON
body), puts its message in the log. A 404 or a 403 doesn't.

Tests get a log of their own in `storage/testing`, emptied before every test,
and can check it:

```cobol
    CALL "AssertLogged" USING "error" "Payment failed"   *> Log::shouldHaveReceived('error')
    CALL "AssertNotLogged" USING "error" "Payment failed"
    CALL "AssertNothingLogged"
```

## Processes

The `Process` facade, for running other programs. A process is built up like
an HTTP request, and then run:

```cobol
COPY "process.cpy".
...
    INITIALIZE PENDING-PROCESS
    CALL "ProcessArg" USING PENDING-PROCESS "git"            *> Process::path($repository)
    CALL "ProcessArg" USING PENDING-PROCESS "rev-parse"      *>   ->run(['git', 'rev-parse', 'HEAD'])
    CALL "ProcessArg" USING PENDING-PROCESS "HEAD"
    CALL "ProcessPath" USING PENDING-PROCESS WS-REPOSITORY
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    IF RETURN-CODE NOT = 0
        *> It didn't run: 'The provided cwd "..." does not exist.'
        DISPLAY FUNCTION TRIM(PROC-EXCEPTION) UPON SYSERR
    ELSE
        IF PROC-SUCCESSFUL                                   *> $result->successful()
            CALL "ProcessOutputLine" USING PROCESS-RESULT "1" WS-COMMIT
        END-IF
    END-IF
```

It behaves as Laravel's does:

- Each `ProcessArg` is one argument, passed on exactly as it is. No shell reads
  it, so a value from a request can't run anything. `ProcessCommand` gives
  `/bin/sh` a command line instead (`Process::run('ls -la | wc -l')`); don't
  build one from input.
- `ProcessEnv` sets an environment variable for the process, `ProcessPath` its
  working directory and `ProcessInput` its stdin, which is otherwise empty.
- A process gets 60 seconds, unless `ProcessTimeout` gives it more or less or
  `ProcessForever` takes the limit away. Then it gets SIGTERM, and SIGKILL five
  seconds later, and so does anything it started.
- A non-zero exit code is a result, not an error. `PROC-EXIT-CODE` holds it,
  with `PROC-SUCCESSFUL` and `PROC-FAILED` as conditions on it, and
  `PROC-OUTPUT` and `PROC-ERROR-OUTPUT` hold what the process wrote, line breaks
  included (`PROC-OUTPUT-LEN` and `PROC-ERROR-OUTPUT-LEN` long).
  `ProcessOutputLine` gives one line of the output. `RETURN-CODE` is 1 only
  where Laravel throws: when the process couldn't run, ran past its timeout
  (`PROC-TIMED-OUT`), or failed after `ProcessThrow`. `PROC-EXCEPTION` then
  holds the exception's message.

Each process is a small shell script, written to `TMPDIR` (default `/tmp`) with
every argument in single quotes, which `/bin/sh` runs. Its stdin, stdout and
stderr are files next to the script. All of them are readable only by the app's
user, and deleted afterwards. The variables from `ProcessEnv` are set only for
the run, so a secret in one never shows on a command line. The timeout is kept
by `perl`, which macOS, Debian and the Docker image come with; `ProcessForever`
runs without it.

Tests fake processes, as with `Process::fake()`:

```cobol
    CALL "ProcessFake" USING "git *" "0" "4f2a9c1"   *> Process::fake(['git *' => Process::result('4f2a9c1')])
    CALL "ProcessPreventStrayProcesses"               *> anything else fails instead of running
    ...                                               *> the code under test
    CALL "ProcessAssertRan" USING "git rev-parse HEAD"
    CALL "ProcessAssertRanWithEnv" USING "GIT_DIR" "/srv/app/.git"
    CALL "ProcessAssertRanTimes" USING "git *" "1"
```

A pattern is matched against the arguments joined by spaces, or the command
line. `ProcessFakeSequence` lines up several results for one pattern, and
`ProcessFakeErrorOutput` gives the last fake an error output.
`ProcessAssertRanInPath` and `ProcessAssertRanWithInput` look closer at the
process `ProcessAssertRan` found, and `ProcessAssertNotRan` and
`ProcessAssertNothingRan` check the opposite. As in Laravel, a process that no
fake matches runs for real unless stray processes are prevented.

## Queues

Jobs, put on a queue and run later by a worker, with Laravel's database
driver. A job is a program in `app/Jobs`, made with
`./artisan make:job ProcessPodcast`:

```cobol
PROCEDURE DIVISION USING JOB-CONTEXT.
    MOVE 3 TO JC-TRIES                     *> public $tries = 3;
    MOVE 10 TO JC-BACKOFF                  *> public $backoff = 10;
    MOVE JC-DATA TO PODCAST-RECORD
    EVALUATE JC-OP
        WHEN "handle"                      *> handle()
            PERFORM PROCESS-PODCAST
        WHEN "failed"                      *> failed($e): JC-EXCEPTION says why
            PERFORM REPORT-FAILURE
    END-EVALUATE
    GOBACK.

PROCESS-PODCAST.
    ...
    IF WS-UPLOAD-FAILED
        CALL "JobThrow" USING JOB-CONTEXT "The upload failed."   *> throw new Exception(...)
    END-IF.
```

It is dispatched with a record of up to 512 bytes, in any layout, which the
job gets back in `JC-DATA`, the way a model's row travels in `MC-RECORD`:

```cobol
COPY "queue.cpy".
...
    INITIALIZE PENDING-JOB
    CALL "JobOnQueue" USING PENDING-JOB "podcasts"   *> ProcessPodcast::dispatch($podcast)
    CALL "JobDelay" USING PENDING-JOB "60"           *>   ->onQueue('podcasts')->delay(60)
    CALL "Dispatch" USING PENDING-JOB "ProcessPodcast" PODCAST-RECORD
    IF RETURN-CODE NOT = 0
        *> It was not queued, and PJ-ERROR says why: no such program,
        *> data that doesn't fit, a bad queue name
    END-IF
```

A worker runs the jobs, in its own process:

```sh
./artisan queue:work                                    # until it is stopped
./artisan queue:work --queue=podcasts,default --tries=3 --backoff=10
./artisan queue:work --stop-when-empty                  # or --once, --max-jobs=100, --max-time=3600
```

It behaves as Laravel's does:

- A job that throws (`JobThrow`) is released and tried again after its
  backoff, until it has used its tries: the worker's `--tries` (1 by default),
  or the job's own `JC-TRIES`. Then it goes to `failed_jobs` and its `failed`
  runs. Each exception is reported to the log, with the job's name and uuid.
- `JobRelease USING JOB-CONTEXT "30"` puts the job back for 30 seconds
  (`$this->release(30)`), and the attempt counts. `JobFail` (`$this->fail()`)
  fails it at once, however many tries it has left.
- `--queue=podcasts,default` empties `podcasts` before it takes from `default`.
  Within a queue, the oldest job goes first, once its delay is over.
- A worker that dies in the middle of a job leaves it reserved. After
  `QUEUE_RETRY_AFTER` seconds (90) another worker takes it again, and a job
  taken more times than it may be tried fails with "ProcessPodcast has been
  attempted too many times."
- `./artisan queue:restart` stops every worker once its current job is done,
  so whatever supervises it starts it again on the new build. In maintenance
  mode workers rest, unless they were started with `--force`.
- The output is Laravel's:
  `2026-12-03 20:56:48 ProcessPodcast ........................ 12.34ms DONE`

`queue:failed` lists the failed jobs, `queue:retry <uuid>` (or `all`, or
`--queue=podcasts`) puts them back on their queues, and `queue:forget <uuid>`
and `queue:flush` delete them. `queue:clear --queue=podcasts` deletes every job
on a queue. The programs behind them can be called too: `QueueRetry`,
`QueueForget`, `QueueFlush`, `QueueClear`, `QueueSize` and `QueueRestart`.

A job can dispatch jobs of its own, as Laravel's often do: on a worker they
are queued like any other, and on `sync` they run there and then, before the
`Dispatch` that sent them returns.

`QUEUE_CONNECTION` says where `Dispatch` sends a job: `database` (the default),
`sync`, which runs it at once, as `DispatchSync` always does, or `null`, which
drops it. A `sync` job that throws runs its `failed`, and `Dispatch` gives
`RETURN-CODE` 1 with the message in `PJ-ERROR`, as Laravel rethrows it.

The `jobs` and `failed_jobs` tables are indexed files, shared by the workers,
web requests and commands. An indexed file isn't safe to change from two
processes at once, so every read and change takes an exclusive `flock()` on
`queue.lock`, next to the tables. Taking a job happens under it in one step, so
two workers never take the same job. The kernel lets the lock go when a
process ends, however it ends.

Run workers under something that restarts them, as Laravel suggests
Supervisor: systemd, or in Docker another container of the image with
`--restart unless-stopped`, on the same storage.

Tests run with `QUEUE_CONNECTION=sync`, as `phpunit.xml` sets it, and can fake
the queue:

```cobol
    CALL "QueueFake"                                         *> Queue::fake()
    ...                                                      *> the code under test
    CALL "QueueAssertPushed" USING "ProcessPodcast"
    CALL "QueueAssertPushedOn" USING "podcasts" "ProcessPodcast"
    CALL "QueueAssertPushedWith" USING "ProcessPodcast" PODCAST-RECORD
    CALL "QueueAssertPushedTimes" USING "ProcessPodcast" "1"
    CALL "QueueAssertNotPushed" USING "AnotherJob"
```

`QueueAssertNothingPushed` checks that nothing was. A job's `handle` can run
on its own, as with `withFakeQueueInteractions()`, and the test then checks
how it ended:

```cobol
    CALL "RunJob" USING "ProcessPodcast" PODCAST-RECORD "1"   *> its first attempt
    CALL "JobAssertReleased" USING "30"                       *> $job->assertReleased(delay: 30)
```

`JobAssertNotReleased`, `JobAssertFailed`, `JobAssertNotFailed` and
`JobAssertThrew` check the rest. `QueueWork` runs the real worker inside the
test, on the test database: `CALL "QueueWork" USING "--stop-when-empty"`.

## Scheduling and commands

`routes/console.txt` is `routes/console.php`: the app's own artisan commands,
and the tasks the scheduler runs.

```text
command   inspire        InspireCommand   Display an inspiring quote
command   mail:digest    SendDigest       Send the daily digest

schedule  hourly         job      PruneStaleUploads
schedule  daily          command  mail:digest --queue=mail
```

A command is a program in `app/Console/Commands`, made with
`./artisan make:command SendDigest --command=mail:digest`, which also adds its
line (without `--command`, it is `app:send-digest`, as in Laravel). It gets the
command line, and its `RETURN-CODE` is the exit code:

```cobol
PROCEDURE DIVISION USING CONSOLE-INPUT.
    *> ./artisan mail:digest weekly --queue=mail
    *> CI-ARGUMENT(1) is "weekly"                     $this->argument('period')
    CALL "ConsoleOption" USING CONSOLE-INPUT "queue" WS-QUEUE   *> $this->option('queue')
    ...
    MOVE 0 TO RETURN-CODE                             *> return Command::SUCCESS;
    GOBACK.
```

`./artisan list` lists the app's commands with the framework's, and the
description is the rest of the line. The example app has Laravel's `inspire`.

A `schedule` line is `Schedule::job(new PruneStaleUploads)->hourly()` or
`Schedule::command('mail:digest --queue=mail')->daily()`. When a task is due,
the scheduler dispatches the job (with no data) for a worker to run, or runs
`./artisan` with the command line, in a process of its own, as Laravel does.
The frequencies are `everyMinute`, `everyTwoMinutes`, `everyFiveMinutes`,
`everyTenMinutes`, `everyFifteenMinutes`, `everyThirtyMinutes`, `hourly`,
`daily` (at midnight) and `weekly` (Sunday at midnight), in UTC.

Run the scheduler the way Laravel's documentation says, from cron:

```sh
* * * * * cd /path/to/app && ./artisan schedule:run >> /dev/null 2>&1
```

or keep `./artisan schedule:work` running, which runs `schedule:run` at the
start of every minute. Its output is Laravel's:

```text
   INFO  Running scheduled tasks.

  2026-12-03 21:00:00 Running [PruneStaleUploads] ............... 3.12ms DONE
  2026-12-03 21:00:00 Running ['artisan' mail:digest --queue=mail] .. 41.07ms DONE
```

A task that can't be dispatched, a command that exits with an error, and a
line the scheduler can't read are logged, and `schedule:run` exits with 1; the
other tasks still run. `./artisan schedule:list` shows each task's cron
expression and when it is next due.

Tests can run a command, or the scheduler, at a moment of their choosing:

```cobol
    CALL "UseConsoleRoutes" USING "tests/Fixtures/console.txt"   *> another schedule, for this test
    CALL "QueueFake"
    CALL "TravelTo" USING "2026-12-06 00:00:00"                 *> $this->travelTo(...)
    CALL "RunArtisan" USING "schedule:run"                       *> $this->artisan('schedule:run')
    CALL "AssertExitCode" USING "0"                              *>     ->assertExitCode(0)
    CALL "QueueAssertPushed" USING "PruneStaleUploads"
    CALL "RunArtisan" USING "mail:digest weekly"
```

## What was ported

- **Routing**: `{id}` parameters, first match wins, 404, and 405 (with an
  `Allow` header) when the path exists for another method. `routes/api.txt`
  under `/api`. `route:list` prints the table the way Laravel does, and
  `route:list -v` adds each route's group and middleware.
- **Middleware**: global middleware runs in onion order, then the `web` or `api`
  group for matched routes, then the route's own middleware, by alias, with
  parameters after a colon (`throttle:6,1`, `auth:sanctum`). Each middleware is
  called twice, once per phase, instead of receiving a `$next` closure. A
  "before" phase can answer early, and the middleware outside it still runs on
  the way out.
- **Authentication**: registration, login and logout as in Breeze, the `auth`
  and `guest` middleware, `Auth::attempt`, `Auth::validate`, `Auth::login`,
  `Auth::logout`, `auth()->check()`, `auth()->id()`, `auth()->user()`, and
  `redirect()->intended()`, and Breeze's login throttling. Passwords are hashed
  with Argon2id (libsodium), in PHP's format. The provider's model is
  `AUTH_MODEL`.
- **JSON APIs**: `routes/api.php` and the `api` group; JSON request bodies as
  input; `response()->json()`, `response()->noContent()`; JSON errors when
  `$request->expectsJson()` or the URL is under `/api`, with Laravel's
  messages; `wantsJson`, `expectsJson`, `bearerToken`; Sanctum's
  `createToken`, the `auth:sanctum` guard, `currentAccessToken()`,
  `last_used_at` and token expiration.
- **Rate limiting**: the `throttle` middleware (`max,minutes,prefix` and
  `guests|users`), its headers and 429 response, and the `RateLimiter` facade:
  `hit`, `tooManyAttempts`, `attempts`, `remaining`, `availableIn`, `clear`.
  The cache has a file store and an array store.
- **Logging**: `Log::emergency` to `Log::debug`, the `single`, `stderr` and
  `null` channels, `LOG_LEVEL`, Monolog's line format, and 500s reported to the
  log.
- **Processes**: `Process::run` with an array of arguments or a command line;
  `env`, `path`, `input`, `timeout`, `forever` and `throw`; the result's
  `command`, `exitCode`, `successful`, `failed`, `output` and `errorOutput`;
  Laravel's exception messages; `Process::fake` with command patterns and
  sequences, `preventStrayProcesses`, `assertRan`, `assertNotRan`,
  `assertRanTimes` and `assertNothingRan`.
- **Queues**: the `database`, `sync` and `null` connections; `dispatch`,
  `dispatchSync`, `onQueue`, `onConnection`, `delay`; `$tries`, `$backoff`,
  `attempts()`, `release()`, `fail()` and `failed()`; `queue:work` with
  `--queue`, `--once`, `--stop-when-empty`, `--sleep`, `--tries`, `--backoff`,
  `--max-jobs`, `--max-time` and `--force`, `retry_after`, `queue:restart`;
  `queue:failed`, `queue:retry`, `queue:forget`, `queue:flush` and
  `queue:clear`; Laravel's output and messages; `Queue::fake` with
  `assertPushed`, `assertPushedOn`, `assertNotPushed` and
  `assertNothingPushed`.
- **Scheduling and commands**: `routes/console.php` as `routes/console.txt`;
  `Artisan::command` with `purpose`, `argument()` and `option()`;
  `Schedule::job` and `Schedule::command` with `everyMinute` up to `weekly`;
  `schedule:run`, `schedule:work` and `schedule:list`, with Laravel's output;
  `make:command` with `--command`; the `inspire` command.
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
  A failed validation flashes the errors and old input; `RedirectBack` uses the
  last page visited (`_previous.url`), and only ever a local path.
- **CSRF**: `VerifyCsrfToken` checks every request but GET, HEAD and OPTIONS
  against the session's token, from the `_token` field or an `X-CSRF-TOKEN`
  header, comparing in constant time. A missing or wrong token gets 419 Page
  Expired (or, in JSON, "CSRF token mismatch.").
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
- **Validation**: `required`, `sometimes`, `nullable`, `string`, `integer`,
  `numeric`, `boolean`, `array`, `email`, `min`, `max`, `in:a,b,c`,
  `unique:table,column[,ignore_id]`, `confirmed`, `lowercase`, aware of JSON
  types. Laravel's messages. A failed validation redirects back or answers 422,
  and `ValidationException::withMessages` is `ValidationException`. Old input
  never includes `_token`, `_method` or password fields.
- **Models**: `find`, `where`, `exists`, `create`, `update`, `delete`, cursors.
  Email is a unique alternate key of the indexed file, so the file itself refuses
  duplicates, on create and on update.
- **Artisan**: `route:list`, `make:controller`, `make:model` (with
  `--migration`), `make:migration`, `make:job`, `make:command`, `migrate`,
  `migrate:fresh`, `queue:work`, `queue:failed`, `queue:retry`, `queue:forget`,
  `queue:flush`, `queue:clear`, `queue:restart`, `schedule:run`,
  `schedule:work`, `schedule:list`, `down`, `up`, `serve`, `test`, and the
  app's own commands.
- **Testing**: in-process `Get`/`PostForm` calls through the Kernel with a cookie
  jar, the CSRF token added to form posts automatically, `FollowRedirect`,
  `AssertRedirect`, `AssertSessionHasErrors`, `AssertSessionMissing`, header
  assertions, `GetJson`, `PostJson`, `PutJson`, `PatchJson`, `DeleteJson`,
  `WithToken`, `WithHeader`, `SanctumActingAs`, `AssertJsonPath`,
  `AssertJsonType`, `AssertJsonCount`, `AssertJsonMissingPath`,
  `AssertJsonValidationErrors`, `AssertExactJson`, `AssertNoContent`,
  `AssertEquals`, `AssertStringContains`, `CreateUser`, `ActingAs`,
  `AssertAuthenticated`, `AssertGuest`, `FromIp`, `FreezeTime`, `Travel`,
  `TravelTo`, `TravelBack`, `HttpAssertSent` (with `HttpAssertSentHeader` and
  `HttpAssertSentBody`), `HttpAssertNotSent`, `HttpAssertSentCount`,
  `HttpAssertNothingSent`, `ProcessAssertRan` (with `ProcessAssertRanWithEnv`,
  `ProcessAssertRanInPath` and `ProcessAssertRanWithInput`),
  `ProcessAssertNotRan`, `ProcessAssertRanTimes`, `ProcessAssertNothingRan`,
  `QueueAssertPushed` (and `On`, `With`, `Times`), `QueueAssertNotPushed`,
  `QueueAssertNothingPushed`, `RunJob` with `JobAssertReleased`,
  `JobAssertNotReleased`, `JobAssertFailed`, `JobAssertNotFailed` and
  `JobAssertThrew`, `QueueWork`, `RunArtisan` with `AssertExitCode`,
  `UseConsoleRoutes`, `AssertLogged`, `AssertNotLogged`,
  `AssertNothingLogged`, `Skip`, a separate test database and session
  directory, and `RefreshDatabase`. Every test starts with an empty rate
  limiter, the real clock, no HTTP, process or queue fakes, an empty log and
  `routes/console.txt`, as a fresh Laravel app would.
  `sh tests/generators.sh` checks that generated models, jobs and commands
  build and work, in a scratch copy of the app, that two workers sharing a
  queue run each job exactly once, and that the scheduler runs the generated
  job and command; `sh tests/docker.sh` checks the Docker image.

## COBOL-specific safeguards

COBOL truncates silently: moving 300 characters into a 256-character field just
drops the rest. The framework guards against that wherever user input arrives:

- Form values that overflow their buffer are flagged, and validation rejects them.
  They are never accepted in truncated form.
- A request body or query string larger than its buffer, or with more than 32
  fields (or JSON members), gets a 413 response. A cookie header that is too
  long gets a 431, and so does an `Authorization` header over 512 characters.
- `max:120` compares `1e400` or a 40-digit number as the huge number it is,
  not as whatever fits in a COBOL field.
- `/users/1000000001` returns 404 rather than being cut to 9 digits and loading
  user 1.
- A session that would outgrow its table, or a value too long to store, gives a
  500 error instead of losing data.
- Templates that outgrow the response buffer give a 500 error instead of half a
  page, and so does a JSON response, or one left unfinished.
- A model whose row would not fit in the 1 KB model buffer reports an error
  instead of cutting the end off every row.
- Line breaks are stripped from header values, so a header can't forge more headers.
  The HTTP client refuses them outright in the headers it sends, as Guzzle does.
- The HTTP client refuses a header, data value, URL or body that doesn't fit,
  and an API response larger than 64 KB, rather than send or read part of it.
- A process argument, environment variable or input that doesn't fit is
  refused rather than cut, and so is one with a NUL byte, which would end it
  early.
- A job whose data is over 512 bytes, or whose queue name is too long, is
  refused at `Dispatch` rather than queued without its end.
- `-debug` builds stop with an error on an out-of-range subscript instead of
  corrupting memory.

## Limits

Fixed limits to be aware of: 32 form fields, 256 characters per field, 96
session values of up to 256 characters, 1 KB table rows, 64 KB responses, 4 KB
of cookies, templates up to 128 KB, 4,096 lines and 8,192 characters per line,
and a 31-character limit on program names (which is why the maintenance
middleware uses Laravel's older name, `CheckForMaintenanceMode`). The user list
shows about 70 rows; past that it stops at a whole row and says it is
incomplete. `GET /api/users` stops the same way when its response is nearly
64 KB, a few hundred users, and says so with `"meta":{"truncated":true}`.

A JSON request body holds up to 32 members of up to 256 characters each, a
nested array or object counting as its JSON text. A JSON response nests up to
32 levels.

The HTTP client sends up to 16 headers and 32 data values of up to 1 KB each,
in a URL of up to 2 KB or a body of up to 64 KB. It reads up to 48 response
headers and a 64 KB body. Each request starts a curl process.

A log message is cut at 8,000 characters, and the line says `[truncated]`.

A process takes 32 arguments of up to 1 KB each, or a command line of up to
4 KB, plus 16 environment variables and 64 KB of input. It keeps the first
64 KB of the output and of the error output, and `PROC-OUTPUT-CUT` and
`PROC-ERROR-OUTPUT-CUT` say when there was more. Each process starts a shell,
and perl when it has a timeout.

A job's data is up to 512 bytes, its queue's name up to 32 characters, and its
exception message is kept to 320. A worker runs one job at a time, in its own
process, and a job has no timeout of its own: one that hangs holds its worker
until the worker is stopped. A job that runs longer than `QUEUE_RETRY_AFTER`
is taken by a second worker while the first still has it, so keep it well
above the longest job, as in Laravel. Every reserve reads the jobs table from
the start, so workers slow down when many thousands of jobs are waiting.
`Dispatch` calls a job's program for its properties, and `sync` runs it, so a
job that dispatches its own kind, or on `sync` sets off a chain that comes
back to it, has to be `PROGRAM-ID. ProcessPodcast IS RECURSIVE.` with what it
works on in `LOCAL-STORAGE`, as a COBOL program called while it runs must be.

The scheduler knows the frequencies above, in UTC: no cron expressions,
`timezone()`, `between()` or `when()`. Nothing stops a task from overlapping
itself (`withoutOverlapping()`) or running on two servers (`onOneServer()`):
run one scheduler. Tasks run one after another, so a `schedule:run` that takes
longer than a minute makes `schedule:work` miss the minutes it ran through
(cron would start them alongside). A scheduled command's output is thrown away, and a command's arguments are words split on spaces, without
quoting. A command's signature isn't parsed, so the program checks its own
arguments.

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
