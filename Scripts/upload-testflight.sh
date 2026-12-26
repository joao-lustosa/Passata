#!/bin/bash

set -eo pipefail

script_directory="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repository_root="$(cd "$script_directory/.." && pwd)"
export_options="$script_directory/TestFlightExportOptions.plist"
mode=""
requested_build_number=""
requested_marketing_version=""

usage() {
    cat <<'EOF'
Usage: Scripts/upload-testflight.sh --dry-run [--build-number NUMBER] [--marketing-version VERSION]
       Scripts/upload-testflight.sh --upload [--build-number NUMBER] [--marketing-version VERSION]

--dry-run archives and exports locally without uploading.
--upload exports directly to App Store Connect and requires explicit approval.
EOF
}

while (($#)); do
    case "$1" in
        --dry-run|--upload)
            if [[ -n "$mode" ]]; then
                echo "Choose exactly one of --dry-run or --upload." >&2
                exit 2
            fi
            mode="$1"
            shift
            ;;
        --build-number)
            (($# >= 2)) || { echo "--build-number requires a value." >&2; exit 2; }
            requested_build_number="$2"
            shift 2
            ;;
        --marketing-version)
            (($# >= 2)) || { echo "--marketing-version requires a value." >&2; exit 2; }
            requested_marketing_version="$2"
            shift 2
            ;;
        --help|-h)
            usage
            exit 0
            ;;
        *)
            echo "Unknown argument: $1" >&2
            usage >&2
            exit 2
            ;;
    esac
done

if [[ -z "$mode" ]]; then
    usage >&2
    exit 2
fi

if [[ -z "${ASC_KEY_ID:-}" || -z "${ASC_ISSUER_ID:-}" ]]; then
    echo "Set ASC_KEY_ID and ASC_ISSUER_ID by sourcing ~/.appstoreconnect/passata.env." >&2
    exit 1
fi
api_key_path="$HOME/.appstoreconnect/private_keys/AuthKey_${ASC_KEY_ID}.p8"
if [[ ! -f "$api_key_path" ]]; then
    echo "The App Store Connect API key file is not present at the configured location." >&2
    exit 1
fi
signing_arguments=(
    -allowProvisioningUpdates
    -authenticationKeyPath "$api_key_path"
    -authenticationKeyID "$ASC_KEY_ID"
    -authenticationKeyIssuerID "$ASC_ISSUER_ID"
)

if [[ -n "$requested_build_number" ]]; then
    [[ "$requested_build_number" =~ ^[0-9]+$ ]] || { echo "Build number must be a positive integer." >&2; exit 2; }
    build_number="$requested_build_number"
else
    if ! build_settings="$(xcodebuild -project "$repository_root/Passata.xcodeproj" -scheme Passata -configuration Release -sdk iphoneos -showBuildSettings 2>/dev/null)"; then
        echo "Could not read Xcode build settings to determine CURRENT_PROJECT_VERSION." >&2
        exit 1
    fi
    current_build_number="$(awk -F ' = ' '/^[[:space:]]*CURRENT_PROJECT_VERSION = / { print $2; exit }' <<< "$build_settings")"
    unset build_settings
    [[ "$current_build_number" =~ ^[0-9]+$ ]] || { echo "Could not determine CURRENT_PROJECT_VERSION from Xcode build settings." >&2; exit 1; }
    build_number="$((current_build_number + 1))"
fi

temporary_directory="$(mktemp -d "${TMPDIR:-/tmp}/passata-testflight.XXXXXX")"
archive_path="$temporary_directory/Passata.xcarchive"
export_path="$temporary_directory/export"
mkdir -p "$export_path"

cleanup() {
    rm -rf "$temporary_directory"
}
trap cleanup EXIT

run_xcodebuild() {
    local log_path="$1"
    shift
    if xcodebuild "$@" >"$log_path" 2>&1; then
        sed -e "s/${ASC_KEY_ID}/[REDACTED]/g" -e "s/${ASC_ISSUER_ID}/[REDACTED]/g" "$log_path"
    else
        local result=$?
        sed -e "s/${ASC_KEY_ID}/[REDACTED]/g" -e "s/${ASC_ISSUER_ID}/[REDACTED]/g" "$log_path" >&2
        return "$result"
    fi
}

update_project_build_number() {
    local project_file="$1"
    local uploaded_build_number="$2"
    local configuration_count
    local updated_count
    local file_mode
    local temporary_file

    if [[ ! -f "$project_file" ]]; then
        echo "Project file was not found; could not synchronize CURRENT_PROJECT_VERSION." >&2
        return 1
    fi

    configuration_count="$(grep -cE '^[[:space:]]*CURRENT_PROJECT_VERSION = [0-9]+;' "$project_file" || true)"
    if [[ ! "$configuration_count" =~ ^[1-9][0-9]*$ ]]; then
        echo "Could not find project build-number settings to synchronize." >&2
        return 1
    fi

    if ! file_mode="$(stat -f '%Lp' "$project_file")"; then
        echo "Could not read project file permissions before synchronizing its build number." >&2
        return 1
    fi
    if ! temporary_file="$(mktemp "${project_file}.XXXXXX")"; then
        echo "Could not create a temporary project file to synchronize its build number." >&2
        return 1
    fi
    if ! sed -E "s/(CURRENT_PROJECT_VERSION = )[0-9]+;/\\1${uploaded_build_number};/" "$project_file" > "$temporary_file"; then
        rm -f "$temporary_file"
        echo "Could not update the project build-number settings." >&2
        return 1
    fi

    updated_count="$(grep -cF "CURRENT_PROJECT_VERSION = ${uploaded_build_number};" "$temporary_file" || true)"
    if [[ "$updated_count" != "$configuration_count" ]]; then
        rm -f "$temporary_file"
        echo "The project build-number update did not cover every configuration." >&2
        return 1
    fi
    if ! chmod "$file_mode" "$temporary_file"; then
        rm -f "$temporary_file"
        echo "Could not preserve project file permissions during build-number synchronization." >&2
        return 1
    fi
    if ! mv -f "$temporary_file" "$project_file"; then
        rm -f "$temporary_file"
        echo "Could not replace the project file with its synchronized build number." >&2
        return 1
    fi

    echo "Updated CURRENT_PROJECT_VERSION to $uploaded_build_number in $updated_count project configurations. Commit this change before the next upload."
}

echo "Archiving Passata at build $build_number."
if [[ -n "$requested_marketing_version" ]]; then
    run_xcodebuild "$temporary_directory/archive.log" \
        -project "$repository_root/Passata.xcodeproj" \
        -scheme Passata \
        -configuration Release \
        -destination 'generic/platform=iOS' \
        -archivePath "$archive_path" \
        -derivedDataPath "$temporary_directory/DerivedData" \
        "${signing_arguments[@]}" \
        CURRENT_PROJECT_VERSION="$build_number" \
        MARKETING_VERSION="$requested_marketing_version" \
        archive
else
    run_xcodebuild "$temporary_directory/archive.log" \
        -project "$repository_root/Passata.xcodeproj" \
        -scheme Passata \
        -configuration Release \
        -destination 'generic/platform=iOS' \
        -archivePath "$archive_path" \
        -derivedDataPath "$temporary_directory/DerivedData" \
        "${signing_arguments[@]}" \
        CURRENT_PROJECT_VERSION="$build_number" \
        archive
fi

app_info="$archive_path/Products/Applications/Passata.app/Info.plist"
widget_info="$archive_path/Products/Applications/Passata.app/PlugIns/PassataWidgetExtension.appex/Info.plist"
[[ -f "$app_info" ]] || { echo "Archived app Info.plist was not found." >&2; exit 1; }
[[ -f "$widget_info" ]] || { echo "Archived widget extension Info.plist was not found." >&2; exit 1; }
[[ "$(/usr/libexec/PlistBuddy -c 'Print :ITSAppUsesNonExemptEncryption' "$app_info")" == "false" ]] || {
    echo "Archived app does not declare ITSAppUsesNonExemptEncryption as NO." >&2
    exit 1
}
[[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleDisplayName' "$widget_info")" == "Passata" ]] || {
    echo "Archived widget extension does not declare CFBundleDisplayName as Passata." >&2
    exit 1
}

if [[ "$mode" == "--dry-run" ]]; then
    run_xcodebuild "$temporary_directory/export.log" \
        -exportArchive \
        -archivePath "$archive_path" \
        -exportPath "$export_path" \
        -exportOptionsPlist "$export_options" \
        "${signing_arguments[@]}"
    actual_version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app_info")"
    echo "Dry run succeeded: version ${requested_marketing_version:-$actual_version}, build $build_number. No upload was performed."
else
    upload_options="$temporary_directory/UploadExportOptions.plist"
    cp "$export_options" "$upload_options"
    /usr/libexec/PlistBuddy -c 'Set :destination upload' "$upload_options"
    export_log="$temporary_directory/export-upload.log"
    if run_xcodebuild "$export_log" \
        -exportArchive \
        -archivePath "$archive_path" \
        -exportOptionsPlist "$upload_options" \
        "${signing_arguments[@]}"; then
        actual_version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app_info")"
        echo "Upload submitted: version ${requested_marketing_version:-$actual_version}, build $build_number."
        if ! update_project_build_number "$repository_root/Passata.xcodeproj/project.pbxproj" "$build_number"; then
            echo "The upload succeeded, but the project build number could not be synchronized; update and commit it manually." >&2
            exit 1
        fi
    else
        result=$?
        exit "$result"
    fi
fi
