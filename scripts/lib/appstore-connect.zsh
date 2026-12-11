# Shared by scripts/release-store.sh (sourced, not run): where the App Store
# Connect API key lives in 1Password, how a store build gets it, and what a
# good one looks like.
#
# The key signs in to App Store Connect for xcodebuild: it lets Xcode manage
# the App Store profiles and signing (-allowProvisioningUpdates), and upload
# with --upload. It's a team key with the Admin role, which Xcode needs to
# make profiles and use cloud-managed distribution certificates. Its private
# half (the .p8 file) is written only to a private temporary folder for the
# run, readable only by you, and deleted when the script ends. Nothing here
# ever prints the key, its key ID or its issuer ID: only whether they're
# there and what's wrong with them.

# 1Password: VELA_OP_ACCOUNT, VELA_ASC_VAULT and VELA_ASC_ITEM override the
# defaults (Doug's Mac is signed in to more than one account), and the
# VELA_ASC_*_FIELD variables the item's field labels.
typeset -g asc_op_account="${VELA_OP_ACCOUNT:-my.1password.com}"
typeset -g asc_vault="${VELA_ASC_VAULT:-Personal}"
typeset -g asc_item="${VELA_ASC_ITEM:-App Store Connect API - Vela Release}"
# The API Credential item's "key id" and "issuer id" fields, and the .p8
# file attached to it (AuthKey_<key id>.p8, as App Store Connect names the
# download). VELA_ASC_KEY_FILE names the attachment when the item has more
# than one .p8; by default it's the only one.
typeset -g asc_key_id_field="${VELA_ASC_KEY_ID_FIELD:-key id}"
typeset -g asc_issuer_id_field="${VELA_ASC_ISSUER_ID_FIELD:-issuer id}"
typeset -g asc_key_file="${VELA_ASC_KEY_FILE:-}"

# asc_where: the item, for messages.
asc_where() {
  print -r -- "\"$asc_item\" in the $asc_vault vault of $asc_op_account"
}

# asc_read_field <label>: prints a field of the item, with no newline (to
# $(…), please).
asc_read_field() {
  op --account "$asc_op_account" read --no-newline "op://$asc_vault/$asc_item/$1"
}

# asc_find_key_attachment: sets asc_attachment to the name of the item's
# .p8 attachment (VELA_ASC_KEY_FILE, or the only one). Fails when the item
# can't be read, or has none or more than one; asc_attachment_problem then
# says which (to follow "The item …"). Call it directly, not in $(…), so
# both are set.
typeset -g asc_attachment=""
typeset -g asc_attachment_problem=""
asc_find_key_attachment() {
  local json
  local -a names
  asc_attachment=""
  asc_attachment_problem=""
  if ! json=$(op --account "$asc_op_account" item get "$asc_item" --vault "$asc_vault" --format json 2>/dev/null); then
    asc_attachment_problem="can't be read: check its title and vault (VELA_ASC_ITEM, VELA_ASC_VAULT), and that 1Password is unlocked"
    return 1
  fi
  names=("${(@f)$(print -r -- "$json" | jq -r '.files[]?.name' 2>/dev/null)}")
  names=("${(@)names:#}")
  unset json
  if [[ -n "$asc_key_file" ]]; then
    if (( ${names[(Ie)$asc_key_file]} )); then
      asc_attachment=$asc_key_file
      return 0
    fi
    asc_attachment_problem="has no attachment named $asc_key_file (VELA_ASC_KEY_FILE)"
    return 1
  fi
  names=("${(@M)names:#*.p8}")
  if (( ${#names} == 1 )); then
    asc_attachment=${names[1]}
    return 0
  elif (( ${#names} == 0 )); then
    asc_attachment_problem="has no .p8 file attached"
  else
    asc_attachment_problem="has ${#names} .p8 files attached: name the one to use with VELA_ASC_KEY_FILE"
  fi
  return 1
}

# asc_write_key <attachment> <file>: writes the private key to <file>,
# readable only by you (mode 600). <file> must be in a folder of its own
# from mktemp -d, which the caller deletes when it's done.
asc_write_key() {
  local attachment=$1 file=$2
  ( umask 077
    op --account "$asc_op_account" read --force --file-mode 0600 --out-file "$file" \
      "op://$asc_vault/$asc_item/$attachment" >/dev/null 2>&1 ) || return 1
  chmod 600 "$file"
}

# asc_key_id_problem <key id>, asc_issuer_problem <issuer id>,
# asc_private_key_problem <file>: what's wrong (to follow "The key ID",
# "The issuer ID", "The private key"), never the value. Print nothing for a
# good one.
asc_key_id_problem() {
  local LC_ALL=C
  if [[ "$1" =~ '^[A-Z0-9]{10}$' ]]; then
    return 0
  elif [[ -z "$1" ]]; then
    print -r -- "is empty"
  else
    print -r -- "isn't 10 capital letters and digits"
  fi
}
asc_issuer_problem() {
  local LC_ALL=C
  if [[ "${1:l}" =~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' ]]; then
    return 0
  elif [[ -z "$1" ]]; then
    print -r -- "is empty"
  else
    print -r -- "isn't a UUID"
  fi
}
asc_private_key_problem() {
  local file=$1
  if [[ ! -s "$file" ]]; then
    print -r -- "is empty or missing"
  elif [[ "$(head -n 1 "$file")" != "-----BEGIN PRIVATE KEY-----" ]]; then
    print -r -- "isn't a .p8 file (it should start with -----BEGIN PRIVATE KEY-----)"
  elif ! openssl pkey -in "$file" -noout >/dev/null 2>&1; then
    print -r -- "can't be read as a private key"
  elif [[ "$(stat -f %Lp "$file")" != 600 ]]; then
    print -r -- "isn't readable only by you"
  fi
}

# asc_prepare_key <dir>: reads the key ID, the issuer ID and the .p8 from
# 1Password and checks them, and writes the .p8 to <dir>/AuthKey.p8, mode
# 600 (<dir> comes from mktemp -d; the caller deletes it). Sets
# asc_key_file, asc_key_id and asc_issuer_id; or, when something's wrong,
# asc_key_problem (a whole message, never a value) and fails.
typeset -g asc_key_file="" asc_key_id="" asc_issuer_id="" asc_key_problem=""
asc_prepare_key() {
  local dir=$1 attachment problem
  asc_key_file="" asc_key_id="" asc_issuer_id="" asc_key_problem=""
  if ! asc_find_key_attachment; then
    asc_key_problem="The App Store Connect API key's item, $(asc_where), $asc_attachment_problem (docs/RELEASING.md, \"Store Releases\")."
    return 1
  fi
  attachment=$asc_attachment
  if ! asc_key_id=$(asc_read_field "$asc_key_id_field" 2>/dev/null); then
    asc_key_problem="Couldn't read the \"$asc_key_id_field\" field of $(asc_where). Check the label (VELA_ASC_KEY_ID_FIELD), and that 1Password is unlocked."
    return 1
  fi
  problem=$(asc_key_id_problem "$asc_key_id")
  if [[ -n "$problem" ]]; then
    asc_key_problem="The key ID in the \"$asc_key_id_field\" field of $(asc_where) $problem."
    return 1
  fi
  if [[ "$attachment" == AuthKey_*.p8 && "$attachment" != "AuthKey_$asc_key_id.p8" ]]; then
    asc_key_problem="The key ID in the \"$asc_key_id_field\" field of $(asc_where) isn't the one in the name of its .p8 file (AuthKey_<key id>.p8). Copy it from App Store Connect → Users and Access → Integrations."
    return 1
  fi
  if ! asc_issuer_id=$(asc_read_field "$asc_issuer_id_field" 2>/dev/null); then
    asc_key_problem="Couldn't read the \"$asc_issuer_id_field\" field of $(asc_where). Check the label (VELA_ASC_ISSUER_ID_FIELD), and that 1Password is unlocked."
    return 1
  fi
  problem=$(asc_issuer_problem "$asc_issuer_id")
  if [[ -n "$problem" ]]; then
    asc_key_problem="The issuer ID in the \"$asc_issuer_id_field\" field of $(asc_where) $problem."
    return 1
  fi
  if ! asc_write_key "$attachment" "$dir/AuthKey.p8"; then
    asc_key_problem="Couldn't read the .p8 file attached to $(asc_where). Is 1Password unlocked?"
    return 1
  fi
  problem=$(asc_private_key_problem "$dir/AuthKey.p8")
  if [[ -n "$problem" ]]; then
    asc_key_problem="The private key attached to $(asc_where) $problem."
    return 1
  fi
  asc_key_file="$dir/AuthKey.p8"
}
