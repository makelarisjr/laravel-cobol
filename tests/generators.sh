#!/bin/sh
# ===============================================================
# tests/generators.sh: do make:model and make:migration generate
# code that builds and works?
#
#   sh tests/generators.sh
#
# Runs in a scratch copy of the app, so this checkout is not touched:
# generates models and migrations, checks that bad names are refused,
# adds a column, builds, migrates, and runs a feature test that
# drives a generated model.
# ===============================================================
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT INT TERM

cd "$ROOT"
cp -R Makefile artisan.cbl app bootstrap database framework public \
      resources routes storage stubs tests "$WORK"/
cd "$WORK"
rm -rf build artisan public/index.cgi
find storage -type f ! -name .gitkeep -exec rm -f {} +

failures=0
pass() { printf '  \342\234\223 %s\n' "$1"; }
fail() {
    printf '  \342\250\257 %s\n' "$1"
    failures=$((failures + 1))
}
show() { printf '%s\n' "$1" | sed 's/^/      /'; }

# expect_ok DESCRIPTION COMMAND...: the command succeeds
expect_ok() {
    desc=$1; shift
    if out=$("$@" 2>&1); then pass "$desc"; else fail "$desc"; show "$out"; fi
}

# expect_error DESCRIPTION TEXT COMMAND...: it fails, saying TEXT
expect_error() {
    desc=$1; text=$2; shift 2
    if out=$("$@" 2>&1); then
        fail "$desc (it succeeded)"; show "$out"
    elif printf '%s' "$out" | grep -q -- "$text"; then
        pass "$desc"
    else
        fail "$desc"; show "$out"
    fi
}

# expect_file DESCRIPTION FILE [TEXT]: FILE exists (and has TEXT)
expect_file() {
    if [ ! -f "$2" ]; then
        fail "$1"; show "$2 is missing"
    elif [ $# -ge 3 ] && ! grep -q -- "$3" "$2"; then
        fail "$1"; show "$2 does not contain: $3"
    else
        pass "$1"
    fi
}

printf '\n   Generators\n'
make >/dev/null 2>&1

expect_ok "makes a model with its migration" \
    ./artisan make:model Post --migration
expect_file "writes the model program" app/Models/Post.cbl "PROGRAM-ID. Post."
expect_file "writes its schema copybook" app/Models/post.cpy "05 POST-ID"
expect_file "registers its migration" database/migrations.txt "^Post$"

expect_ok "makes a migration before its model" \
    ./artisan make:migration create_categories_table
expect_file "names the model from the table (categories -> Category)" \
    database/migrations.txt "^Category$"
expect_ok "makes that model later, keeping the schema" \
    ./artisan make:model Category
expect_file "...whose table is categories" \
    app/Models/Category.cbl "/categories.dat"

expect_ok "takes -m before the name" ./artisan make:model -m BlogPost
expect_file "spells BlogPost as blog_post.cpy and BLOG-POST-" \
    app/Models/blog_post.cpy "05 BLOG-POST-ID"
expect_file "...and its table as blog_posts" \
    app/Models/BlogPost.cbl "/blog_posts.dat"

expect_error "refuses a model that exists" "already exists" \
    ./artisan make:model Post
expect_error "refuses a migration that exists" "already exists" \
    ./artisan make:migration create_posts_table
expect_error "refuses the name of a framework program" "already the name" \
    ./artisan make:model View
expect_error "refuses the name of a test helper" "already the name" \
    ./artisan make:model PostForm
expect_error "refuses it for controllers too" "already the name" \
    ./artisan make:controller View
expect_error "refuses a name that makes a reserved word (FILE-ID)" \
    "reserved word" ./artisan make:model File
expect_error "refuses the name of a framework copybook" "has that name" \
    ./artisan make:model Request
expect_error "refuses a lowercase name" "capital letter" \
    ./artisan make:model post
expect_error "refuses an unknown option" "option does not exist" \
    ./artisan make:model Tag --force
expect_error "refuses migrations that change a table" "Only create_" \
    ./artisan make:migration add_title_to_posts_table
expect_error "refuses a table no model maps back to" "would be" \
    ./artisan make:migration create_data_table
expect_error "refuses a bad table name" "is not a table name" \
    ./artisan make:migration create_Posts_table

# Add a column the way you would: between the id and the timestamps
awk '{ print } /^ *05 POST-ID / { print "    05 POST-TITLE                PIC X(120)." }' \
    app/Models/post.cpy > post.cpy.new
mv post.cpy.new app/Models/post.cpy

cat > tests/Feature/PostModelTest.cbl <<'EOF'
*> The model make:model generated, used the way a controller would
IDENTIFICATION DIVISION.
PROGRAM-ID. PostModelTest.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "model.cpy".
COPY "post.cpy".
01 WS-COUNT                     PIC 9(4).
PROCEDURE DIVISION.
    CALL "RefreshDatabase"

    CALL "It" USING "creates a row with an id and timestamps"
    INITIALIZE POST-RECORD
    MOVE "Hello, COBOL" TO POST-TITLE
    PERFORM CREATE-POST
    IF MC-ID NOT = "1" OR POST-ID NOT = 1
        CALL "RecordFailure" USING "The first row should get id 1."
    END-IF
    IF POST-CREATED-AT = SPACES OR POST-UPDATED-AT NOT = POST-CREATED-AT
        CALL "RecordFailure" USING "created_at and updated_at not set."
    END-IF

    CALL "It" USING "finds it by id"
    INITIALIZE MODEL-CALL
    MOVE "find" TO MC-OP
    MOVE "1" TO MC-VALUE
    CALL "Post" USING MODEL-CALL
    MOVE MC-RECORD TO POST-RECORD
    IF NOT MC-WAS-FOUND OR POST-TITLE NOT = "Hello, COBOL"
        CALL "RecordFailure" USING "Post 1 was not found as created."
    END-IF

    CALL "It" USING "updates it, keeping its id and created_at"
    MOVE "Edited" TO POST-TITLE
    MOVE 99 TO POST-ID
    MOVE "forged" TO POST-CREATED-AT
    INITIALIZE MODEL-CALL
    MOVE "update" TO MC-OP
    MOVE "1" TO MC-VALUE
    MOVE POST-RECORD TO MC-RECORD
    CALL "Post" USING MODEL-CALL
    MOVE MC-RECORD TO POST-RECORD
    IF NOT MC-WAS-FOUND OR MC-ERROR NOT = SPACES
       OR POST-TITLE NOT = "Edited" OR POST-ID NOT = 1
       OR POST-CREATED-AT = "forged"
        CALL "RecordFailure" USING "The update did not keep the id and created_at."
    END-IF

    CALL "It" USING "lists rows in id order with a cursor"
    INITIALIZE POST-RECORD
    MOVE "Second" TO POST-TITLE
    PERFORM CREATE-POST
    MOVE 0 TO WS-COUNT
    INITIALIZE MODEL-CALL
    MOVE "first" TO MC-OP
    CALL "Post" USING MODEL-CALL
    PERFORM UNTIL NOT MC-WAS-FOUND
        ADD 1 TO WS-COUNT
        MOVE MC-RECORD TO POST-RECORD
        IF POST-ID NOT = WS-COUNT
            CALL "RecordFailure" USING "The cursor is out of order."
        END-IF
        MOVE "next" TO MC-OP
        CALL "Post" USING MODEL-CALL
    END-PERFORM
    IF WS-COUNT NOT = 2
        CALL "RecordFailure" USING "The cursor should see 2 rows."
    END-IF

    CALL "It" USING "deletes it"
    INITIALIZE MODEL-CALL
    MOVE "delete" TO MC-OP
    MOVE "1" TO MC-VALUE
    CALL "Post" USING MODEL-CALL
    IF NOT MC-WAS-FOUND
        CALL "RecordFailure" USING "Post 1 was not deleted."
    END-IF
    INITIALIZE MODEL-CALL
    MOVE "find" TO MC-OP
    MOVE "1" TO MC-VALUE
    CALL "Post" USING MODEL-CALL
    IF MC-WAS-FOUND
        CALL "RecordFailure" USING "Post 1 is still there."
    END-IF

    CALL "It" USING "refuses to look up a column that is not a key"
    INITIALIZE MODEL-CALL
    MOVE "where" TO MC-OP
    MOVE "title" TO MC-FIELD
    MOVE "Second" TO MC-VALUE
    CALL "Post" USING MODEL-CALL
    IF MC-ERROR NOT = "Column [title] is not a key of the posts table."
        CALL "RecordFailure" USING MC-ERROR
    END-IF
    GOBACK.

CREATE-POST.
    INITIALIZE MODEL-CALL
    MOVE "create" TO MC-OP
    MOVE POST-RECORD TO MC-RECORD
    CALL "Post" USING MODEL-CALL
    IF MC-ERROR NOT = SPACES
        CALL "RecordFailure" USING MC-ERROR
    END-IF
    MOVE MC-RECORD TO POST-RECORD.
END PROGRAM PostModelTest.
EOF

# Only GnuCOBOL's own warnings count: they name a .cbl or .cpy line.
# (Ubuntu's package adds C compiler noise about _FORTIFY_SOURCE.)
if out=$(make 2>&1); then
    if printf '%s' "$out" | grep -qE '\.(cbl|cpy):[0-9]+: warning'; then
        fail "builds the generated code without warnings"
        show "$(printf '%s' "$out" | grep -E -A2 '\.(cbl|cpy):[0-9]+: warning')"
    else
        pass "builds the generated code without warnings"
    fi
else
    fail "builds the generated code"; show "$out"
fi

if out=$(./artisan migrate 2>&1) \
    && printf '%s' "$out" | grep -q "posts.dat .* DONE" \
    && printf '%s' "$out" | grep -q "categories.dat .* DONE" \
    && printf '%s' "$out" | grep -q "blog_posts.dat .* DONE"; then
    pass "migrates the new tables"
else
    fail "migrates the new tables"; show "$out"
fi

if out=$(./artisan test 2>&1) && printf '%s' "$out" | grep -q "PostModelTest"; then
    pass "the generated model passes its feature test"
else
    fail "the generated model passes its feature test"; show "$out"
fi

# build/programs.txt must forget a program whose file is gone
rm app/Models/Category.cbl
make >/dev/null 2>&1
expect_ok "lets the name of a deleted model be used again" \
    ./artisan make:model Category

printf '\n'
if [ "$failures" -gt 0 ]; then
    printf '  Generators:    %d failed\n\n' "$failures"
    exit 1
fi
printf '  Generators:    all passed\n\n'
