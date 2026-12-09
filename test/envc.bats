#!/usr/bin/env bats
# shellcheck disable=SC2154

setup() {
  ENVC="${BATS_TEST_DIRNAME}/../bin/envc"
  TEST_DIR="${BATS_TEST_TMPDIR}/envc"
  CLIPBOARD_FILE="$TEST_DIR/clipboard"
  export CLIPBOARD_FILE

  mkdir -p "$TEST_DIR/bin"
  cat >"$TEST_DIR/bin/pbcopy" <<'EOF'
#!/bin/sh
cat >"$CLIPBOARD_FILE"
EOF
  chmod +x "$TEST_DIR/bin/pbcopy"
  PATH="$TEST_DIR/bin:/usr/bin:/bin"
  export PATH
}

@test "copies set variable without adding a trailing newline" {
  run env SAMPLE_TOKEN='secret   value' "$ENVC" SAMPLE_TOKEN

  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ "$(printf '%sx' "$(cat "$CLIPBOARD_FILE")")" = 'secret   valuex' ]
}

@test "preserves leading dashes and intentional trailing newlines" {
  run env DASH_VAR='-n' "$ENVC" DASH_VAR
  [ "$status" -eq 0 ]
  [ "$(cat "$CLIPBOARD_FILE")" = '-n' ]

  NL_VAR=$'line1\nline2\n'
  export NL_VAR
  run "$ENVC" NL_VAR
  [ "$status" -eq 0 ]
  cmp -s "$CLIPBOARD_FILE" <(printf 'line1\nline2\n')
}

@test "fails without clobbering clipboard when variable is unset" {
  printf 'keep-me' >"$CLIPBOARD_FILE"
  unset MISSING_ENV_VAR

  run "$ENVC" MISSING_ENV_VAR

  [ "$status" -eq 1 ]
  [ "$output" = 'envc: MISSING_ENV_VAR: not set' ]
  [ "$(cat "$CLIPBOARD_FILE")" = 'keep-me' ]
}

@test "rejects missing, extra, or flag arguments" {
  run "$ENVC"
  [ "$status" -eq 2 ]
  [ "$output" = 'Usage: envc <NAME>' ]

  run "$ENVC" A B
  [ "$status" -eq 2 ]

  run "$ENVC" --version
  [ "$status" -eq 2 ]
  [ ! -e "$CLIPBOARD_FILE" ]
}
