#!/usr/bin/env dotfiles

if _is_macos; then
    _settings_path="$HOME/Library/Application Support/Dia/User Data"
else
    : # TODO add _settings_path when Dia becomes available in other platforms
fi

_nl='
'
_profiles_and_names=""
for _entry in "$_settings_path"/Default "$_settings_path"/Profile*; do
	[ -r "$_entry/Preferences" ] || continue
	_profile_folder="${_entry##*/}"
	_preferences_json="$(cat "$_settings_path/$_profile_folder/Preferences")"
	if ! _profile_name="$(_json_utils read-parsed "$_preferences_json" "profile.name" 2>/dev/null || exit $?)"; then
		_profile_name="$_profile_folder"
	fi
	_profiles_and_names="${_profiles_and_names}${_profiles_and_names:+$_nl}${_profile_folder} | ${_profile_name}"
done

IFS="$_nl" _select "Select the profiles you want to modify preferences for" "$_profiles_and_names" | while IFS= read -r _selected_profile_and_name; do
	[ -n "$_selected_profile_and_name" ] || continue
	_selected_profile_folder="$(printf '%s' "$_selected_profile_and_name" | awk -F' [|] ' '{print $1}')"
	_selected_profile_name="$(printf '%s' "$_selected_profile_and_name" | awk -F' [|] ' '{print $2}')"

	_log echo "==== Selected profile: $_selected_profile_name"

	echo "$_settings_path/$_selected_profile_folder/Preferences"
done
