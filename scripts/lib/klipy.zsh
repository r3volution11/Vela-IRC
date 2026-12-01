# Shared by scripts/klipy-key.sh, scripts/release.sh,
# scripts/release-preflight.sh and scripts/verify-release.sh (sourced, not
# run): where the GIF picker's KLIPY API key lives in 1Password, what a good
# one looks like, and how a build gets it.
#
# The key ends up in every copy of Vela (KLIPY requires calls from the app
# itself, so anyone with the app can read it); it's only kept out of the
# repository. Release builds get it straight from 1Password; local builds
# from the git-ignored Config/Secrets.xcconfig. None of these scripts ever
# prints it: they say only whether it's there and what's wrong with it.

# 1Password: VELA_OP_ACCOUNT, VELA_KLIPY_VAULT and VELA_KLIPY_ITEM override
# the defaults. Doug's Mac is signed in to more than one account.
typeset -g klipy_op_account="${VELA_OP_ACCOUNT:-my.1password.com}"
typeset -g klipy_vault="${VELA_KLIPY_VAULT:-Personal}"
typeset -g klipy_item="${VELA_KLIPY_ITEM:-Vela - KLIPY - Mac API Credentials}"
# The key is the API Credential item's "credential" field.
typeset -g klipy_key_field=credential

# Where local builds read it (Config/Vela.xcconfig includes it).
typeset -g klipy_secrets_xcconfig=Config/Secrets.xcconfig

# klipy_read_key: prints the key, with no newline (to a pipe or $(…), please).
klipy_read_key() {
  op --account "$klipy_op_account" read --no-newline "op://$klipy_vault/$klipy_item/$klipy_key_field"
}

# klipy_key_is_valid <key>: a KLIPY app key, 64 letters and digits (so not
# empty, and not a build setting left unexpanded, $(VELA_KLIPY_API_KEY)).
klipy_key_is_valid() {
  local LC_ALL=C
  [[ "$1" =~ '^[A-Za-z0-9]{64}$' ]]
}

# klipy_key_problem <key>: what's wrong with <key>, to follow "The key"
# ("is empty", "has 12 characters, not 64", …), never the key itself.
# Prints nothing for a good key.
klipy_key_problem() {
  local key="$1"
  if klipy_key_is_valid "$key"; then
    return 0
  elif [[ -z "$key" ]]; then
    print -r -- "is empty"
  elif [[ "$key" == '$('* ]]; then
    print -r -- "is a build setting that was never filled in (VELA_KLIPY_API_KEY)"
  elif (( ${#key} != 64 )); then
    print -r -- "has ${#key} characters, not 64"
  else
    print -r -- "has characters other than letters and digits"
  fi
}

# klipy_write_xcconfig <file>: writes VELA_KLIPY_API_KEY = <key> to <file>,
# readable only by you. Fails without writing if the key can't be read.
klipy_write_xcconfig() {
  local file="$1" key
  key=$(klipy_read_key) || return 1
  klipy_key_is_valid "$key" || return 1
  ( umask 077; print -r -- "VELA_KLIPY_API_KEY = $key" > "$file" )
}
