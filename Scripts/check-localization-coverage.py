#!/usr/bin/env python3

import argparse
import json
import re
import subprocess
import tempfile
from pathlib import Path


SUPPORTED_LANGUAGES = ("pt-BR", "es", "fr", "de", "it", "ja", "zh-Hans")
EXTRACTED_STRING_PATTERN = re.compile(
    r'(?:String\s*\(\s*localized\s*:|LocalizedStringKey\s*\(|LocalizedStringResource\s*=)\s*"((?:\\.|[^"\\])*)"'
)
LOCALIZED_CALL_PATTERN = re.compile(
    r'\b(?:Button|Label|Toggle|Picker|Section|TextField|SecureField|Link|Menu|'
    r'confirmationDialog|alert|navigationTitle|accessibilityLabel|accessibilityHint|'
    r'accessibilityValue|help)\s*\(\s*"((?:\\.|[^"\\])*)"'
)
LOCALIZED_PARAMETER_PATTERN = re.compile(
    r'\b(?:title|label|summary|entryPrompt)\s*:\s*"((?:\\.|[^"\\])*)"'
)
SWIFT_LITERAL_PATTERN = re.compile(r'"((?:\\.|[^"\\])*)"')
ENTRY_PROMPT_BLOCK_PATTERN = re.compile(
    r"\bentryPrompt\s*:\s*(.*?)(?=,\s*(?:canDecrease|canIncrease|onMinus|onPlus|onValueSubmit)\s*:)",
    re.DOTALL,
)
PLACEHOLDER_PATTERN = re.compile(r"%(?:\d+\$)?(?:@|d|ld|lld|u|f)|\{([A-Za-z][A-Za-z0-9_]*)\}")


def swift_string_contents(source: str, pattern: re.Pattern[str]) -> set[str]:
    return {match.group(1) for match in pattern.finditer(source)}


def extract_swiftui_keys(sources: list[Path], output_directory: Path) -> set[str]:
    output_directory.mkdir(parents=True, exist_ok=True)
    command = [
        "xcrun",
        "extractLocStrings",
        "-SwiftUI",
        "-u",
        "-q",
        "-o",
        str(output_directory),
        *(str(source) for source in sources),
    ]
    result = subprocess.run(command, capture_output=True, text=True, check=False)
    unexpected_errors = [
        line
        for line in result.stderr.splitlines()
        if "Argument is not a literal string." not in line
    ]
    if result.returncode != 0 or unexpected_errors:
        details = "\n".join(unexpected_errors or result.stderr.splitlines())
        raise RuntimeError(f"String extraction failed:\n{details}")

    strings_file = output_directory / "Localizable.strings"
    converted = subprocess.run(
        ["plutil", "-convert", "json", "-o", "-", str(strings_file)],
        capture_output=True,
        text=True,
        check=True,
    )
    return set(json.loads(converted.stdout))


def source_keys(sources: list[Path], output_directory: Path) -> set[str]:
    keys = extract_swiftui_keys(sources, output_directory)
    for source in sources:
        contents = source.read_text(encoding="utf-8")
        keys.update(swift_string_contents(contents, EXTRACTED_STRING_PATTERN))
        keys.update(swift_string_contents(contents, LOCALIZED_CALL_PATTERN))
        keys.update(swift_string_contents(contents, LOCALIZED_PARAMETER_PATTERN))
        for entry_prompt in ENTRY_PROMPT_BLOCK_PATTERN.finditer(contents):
            keys.update(swift_string_contents(entry_prompt.group(1), SWIFT_LITERAL_PATTERN))
    return keys


def placeholder_signature(value: str) -> tuple[str, ...]:
    placeholders: list[str] = []
    for match in PLACEHOLDER_PATTERN.finditer(value):
        token = match.group(0)
        placeholders.append(match.group(1) if token.startswith("{") else token.split("$")[-1])
    return tuple(sorted(placeholders))


def catalog_keys(catalog_path: Path) -> dict:
    return json.loads(catalog_path.read_text(encoding="utf-8"))["strings"]


def validate_catalog(name: str, used_keys: set[str], strings: dict) -> None:
    missing_keys = sorted(used_keys - strings.keys())
    if missing_keys:
        raise RuntimeError(f"{name} has on-screen keys with no catalog entry: {missing_keys}")

    errors = []
    for key in sorted(used_keys):
        entry = strings[key]
        key_placeholders = placeholder_signature(key)
        localizations = entry.get("localizations", {})
        for language in SUPPORTED_LANGUAGES:
            localization = localizations.get(language)
            if localization is None:
                errors.append(f"{key!r} has no {language} translation")
                continue
            units = localization.get("variations", {}).get("plural", {})
            if units:
                values = [unit.get("stringUnit", {}).get("value", "") for unit in units.values()]
            else:
                values = [localization.get("stringUnit", {}).get("value", "")]
            for value in values:
                if not value.strip():
                    errors.append(f"{key!r} has an empty {language} translation")
                if placeholder_signature(value) != key_placeholders:
                    errors.append(f"{key!r} has mismatched placeholders in {language}: {value!r}")
    if errors:
        raise RuntimeError(f"{name} catalog validation failed:\n" + "\n".join(errors))


def swift_files(directory: Path) -> list[Path]:
    return sorted(directory.rglob("*.swift"))


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--project-root", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    arguments = parser.parse_args()

    root = arguments.project_root.resolve()
    app_sources = swift_files(root / "Passata")
    widget_sources = swift_files(root / "PassataWidgetExtension") + [root / "Passata/Timer/Phase.swift"]

    with tempfile.TemporaryDirectory(prefix="passata-localization-scan-") as temporary_directory:
        temporary_root = Path(temporary_directory)
        app_keys = source_keys(app_sources, temporary_root / "app")
        widget_keys = source_keys(widget_sources, temporary_root / "widget")

    app_catalog = catalog_keys(root / "Passata/Localizable.xcstrings")
    widget_catalog = catalog_keys(root / "PassataWidgetExtension/Localizable.xcstrings")
    validate_catalog("App", app_keys, app_catalog)
    validate_catalog("Widget", widget_keys, widget_catalog)

    manifest = {"appKeys": sorted(app_keys), "widgetKeys": sorted(widget_keys)}
    arguments.output.parent.mkdir(parents=True, exist_ok=True)
    arguments.output.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Verified {len(app_keys)} app and {len(widget_keys)} widget source strings in all supported languages.")


if __name__ == "__main__":
    try:
        main()
    except (OSError, RuntimeError, subprocess.CalledProcessError, json.JSONDecodeError) as error:
        raise SystemExit(str(error))
