"""Validate every content pack shipped under assets/content.

The rules mirror the Flutter models (BookManifest, Chapter, vocabulary
usage, audio timings) so a pack that passes here loads in the app. Run:

    .venv-server/Scripts/python tools/content/validate_packs.py

The command prints one line per valid pack and exits non-zero, listing
every problem, when a pack is invalid.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_CONTENT_DIR = ROOT / "assets" / "content"
LEVELS = ("a1", "a2", "b1", "b2", "c1", "c2")
GENRES = frozenset(
    {"mystery", "adventure", "gothic", "fantasy", "satire", "history"}
)
SEMVER_RE = re.compile(r"^\d+\.\d+\.\d+$")
TOKEN_RE = re.compile(r"[A-Za-z0-9]+(?:[’'][A-Za-z0-9]+)*[’']?")


class ValidationError(Exception):
    """A pack violates the content schema shared with the Flutter models."""


def require(condition: bool, message: str) -> None:
    if not condition:
        raise ValidationError(message)


def require_object(value: object, path: str) -> dict:
    require(isinstance(value, dict), f"{path}: expected a JSON object.")
    return value  # type: ignore[return-value]


def require_array(value: object, path: str) -> list:
    require(isinstance(value, list), f"{path}: expected a JSON array.")
    return value  # type: ignore[return-value]


def require_string(obj: dict, key: str, path: str) -> str:
    value = obj.get(key)
    require(
        isinstance(value, str) and value.strip() != "",
        f"{path}.{key}: expected a non-empty string.",
    )
    return value


def optional_string(obj: dict, key: str, path: str) -> str | None:
    value = obj.get(key)
    if value is None:
        return None
    require(
        isinstance(value, str) and value.strip() != "",
        f"{path}.{key}: expected a non-empty string.",
    )
    return value


def require_int(
    obj: dict, key: str, path: str, minimum: int | None = None
) -> int:
    value = obj.get(key)
    require(
        isinstance(value, int) and not isinstance(value, bool),
        f"{path}.{key}: expected an integer.",
    )
    require(
        minimum is None or value >= minimum,
        f"{path}.{key}: expected a value of at least {minimum}, got {value}.",
    )
    return value


def require_int_in_range(
    obj: dict, key: str, path: str, minimum: int, maximum: int
) -> int:
    value = require_int(obj, key, path)
    require(
        minimum <= value <= maximum,
        f"{path}.{key}: expected a value between {minimum} and {maximum}, "
        f"got {value}.",
    )
    return value


def require_level(value: object, path: str) -> str:
    require(value in LEVELS, f"{path}: unknown CEFR level {value!r}.")
    return value  # type: ignore[return-value]


def read_json(path: Path) -> object:
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError:
        raise ValidationError(f"{path}: file not found.") from None
    except json.JSONDecodeError as error:
        raise ValidationError(f"{path}: invalid JSON ({error}).") from None


def normalize(word: str) -> str:
    word = word.replace("’", "'").lower()
    word = "".join(char for char in word if char.isalnum() or char == "'")
    return word.rstrip("'")


def read_manifest(path: Path) -> dict:
    manifest = require_object(read_json(path), "manifest")
    require(
        require_int(manifest, "schemaVersion", "manifest") == 1,
        "manifest.schemaVersion: unsupported version.",
    )
    pack_version = require_string(manifest, "packVersion", "manifest")
    require(
        bool(SEMVER_RE.fullmatch(pack_version)),
        f'manifest.packVersion: "{pack_version}" is not a semver version.',
    )
    for key in ("id", "title", "titleFr", "author", "descriptionFr"):
        require_string(manifest, key, "manifest")
    require_level(manifest.get("level"), "manifest.level")
    require(
        manifest.get("isFree") is None or isinstance(manifest["isFree"], bool),
        "manifest.isFree: expected a boolean.",
    )

    genres = manifest.get("genres")
    if genres is not None:
        require(
            isinstance(genres, list) and genres,
            "manifest.genres: expected a non-empty JSON array.",
        )
        for index, genre in enumerate(genres):
            require(
                isinstance(genre, str) and genre.strip() != "",
                f"manifest.genres[{index}]: expected a non-empty string.",
            )
            require(
                genre in GENRES,
                f"manifest.genres[{index}]: unknown genre {genre!r}.",
            )

    raw_chapters = require_array(manifest.get("chapters"), "manifest.chapters")
    require(raw_chapters, "manifest.chapters: at least one chapter is required.")
    chapters: list[dict] = []
    ids: set[str] = set()
    numbers: set[int] = set()
    for index, raw in enumerate(raw_chapters):
        path = f"manifest.chapters[{index}]"
        chapter = require_object(raw, path)
        asset = optional_string(chapter, "asset", path)
        url = optional_string(chapter, "url", path)
        require(
            (asset is None) != (url is None),
            f'{path}: exactly one of "asset" or "url" is required.',
        )
        chapter_id = require_string(chapter, "id", path)
        number = require_int(chapter, "number", path, minimum=1)
        require_string(chapter, "title", path)
        require_int_in_range(chapter, "estimatedMinutes", path, 1, 30)
        require_int(chapter, "newWordCount", path, minimum=0)
        require(
            chapter_id not in ids,
            f'manifest.chapters: duplicate chapter id "{chapter_id}".',
        )
        require(
            number not in numbers,
            f"manifest.chapters: duplicate chapter number {number}.",
        )
        ids.add(chapter_id)
        numbers.add(number)
        chapters.append(chapter)

    expected = set(range(1, len(chapters) + 1))
    require(
        numbers == expected,
        "manifest.chapters: chapter numbers must run from 1 to "
        f"{len(chapters)} without gaps.",
    )
    manifest["chapters"] = chapters
    return manifest


def read_paragraphs(chapter: dict) -> list[str]:
    """Validates the paragraphs and returns the chapter tokens in order."""
    raw_paragraphs = require_array(
        chapter.get("paragraphs"), "chapter.paragraphs"
    )
    require(
        raw_paragraphs,
        "chapter.paragraphs: at least one paragraph is required.",
    )
    tokens: list[str] = []
    for index, raw in enumerate(raw_paragraphs):
        path = f"chapter.paragraphs[{index}]"
        paragraph = require_object(raw, path)
        require_string(paragraph, "id", path)
        raw_segments = require_array(paragraph.get("segments"), f"{path}.segments")
        require(
            raw_segments,
            f"{path}.segments: at least one segment is required.",
        )
        ranges: list[tuple[int, int]] = []
        parts: list[str] = []
        offset = 0
        for segment_index, raw_segment in enumerate(raw_segments):
            segment_path = f"{path}.segments[{segment_index}]"
            segment = require_object(raw_segment, segment_path)
            text = require_string(segment, "text", segment_path)
            optional_string(segment, "vocabId", segment_path)
            ranges.append((offset, offset + len(text)))
            parts.append(text)
            offset += len(text)
        text = "".join(parts)
        for match in TOKEN_RE.finditer(text):
            require(
                any(
                    start <= match.start() and match.end() <= end
                    for start, end in ranges
                ),
                f'{path}: the token "{match.group(0)}" crosses a segment '
                "boundary.",
            )
            tokens.append(match.group(0))
    return tokens


def read_vocabulary(chapter: dict) -> None:
    raw_vocabulary = require_array(chapter.get("vocabulary"), "chapter.vocabulary")
    known: set[str] = set()
    for index, raw in enumerate(raw_vocabulary):
        path = f"chapter.vocabulary[{index}]"
        entry = require_object(raw, path)
        entry_id = require_string(entry, "id", path)
        for key in (
            "word",
            "partOfSpeech",
            "phonetic",
            "definitionEn",
            "translationFr",
            "example",
        ):
            require_string(entry, key, path)
        if entry.get("cefr") is not None:
            require_level(entry["cefr"], f"{path}.cefr")
        require(
            entry_id not in known,
            f'chapter.vocabulary: duplicate vocabulary id "{entry_id}".',
        )
        known.add(entry_id)

    referenced: set[str] = set()
    for index, raw in enumerate(require_array(chapter["paragraphs"], "chapter.paragraphs")):
        paragraph = require_object(raw, f"chapter.paragraphs[{index}]")
        paragraph_id = require_string(paragraph, "id", f"chapter.paragraphs[{index}]")
        for segment_index, raw_segment in enumerate(
            require_array(paragraph["segments"], f"chapter.paragraphs[{index}].segments")
        ):
            segment = require_object(
                raw_segment,
                f"chapter.paragraphs[{index}].segments[{segment_index}]",
            )
            vocab_id = segment.get("vocabId")
            if vocab_id is None:
                continue
            require(
                vocab_id in known,
                f"chapter.paragraphs.{paragraph_id}: unknown vocabId "
                f'"{vocab_id}".',
            )
            referenced.add(vocab_id)

    for entry_id in known:
        require(
            entry_id in referenced,
            f'chapter.vocabulary: "{entry_id}" is never used in the text.',
        )


def read_audio(
    chapter: dict, tokens: list[str], root: Path
) -> None:
    audio = require_object(chapter.get("audio"), "chapter.audio")
    asset = optional_string(audio, "asset", "chapter.audio")
    url = optional_string(audio, "url", "chapter.audio")
    require(
        (asset is None) != (url is None),
        'chapter.audio: exactly one of "asset" or "url" is required.',
    )
    if asset is not None:
        require(
            (root / asset).is_file(),
            f'chapter.audio.asset: file not found for "{asset}".',
        )
    require_string(audio, "voice", "chapter.audio")

    raw_words = require_array(audio.get("words"), "chapter.audio.words")
    require(raw_words, "chapter.audio.words: at least one timing is required.")
    previous_start = -1
    previous_end = -1
    timings: list[str] = []
    for index, raw in enumerate(raw_words):
        path = f"chapter.audio.words[{index}]"
        timing = require_object(raw, path)
        text = require_string(timing, "text", path)
        start_ms = require_int(timing, "startMs", path, minimum=0)
        end_ms = require_int(timing, "endMs", path)
        require(
            start_ms > previous_start,
            f"{path}.startMs: expected a strictly increasing value, got "
            f"{start_ms} after {previous_start}.",
        )
        require(
            start_ms >= previous_end,
            f"{path}.startMs: overlaps the previous timing.",
        )
        require(
            end_ms > start_ms,
            f"{path}.endMs: expected a value greater than startMs "
            f"({start_ms}), got {end_ms}.",
        )
        previous_start = start_ms
        previous_end = end_ms
        timings.append(text)

    duration_ms = require_int(audio, "durationMs", "chapter.audio", minimum=1)
    require(
        duration_ms >= previous_end,
        f"chapter.audio.durationMs ({duration_ms}) is before the last word "
        f"end ({previous_end}).",
    )
    require(
        len(timings) == len(tokens),
        "chapter.audio.words: expected "
        f"{len(tokens)} timings for the chapter tokens, got {len(timings)}.",
    )
    for index, (token, timing) in enumerate(zip(tokens, timings)):
        require(
            normalize(token) == normalize(timing),
            f'chapter.audio.words[{index}]: "{timing}" does not match '
            f'chapter token "{token}".',
        )


def validate_chapter(manifest: dict, summary: dict, root: Path) -> None:
    chapter_path = root / summary["asset"]
    require(chapter_path.is_file(), f"{summary['asset']}: file not found.")
    chapter = require_object(read_json(chapter_path), "chapter")
    schema_version = require_int(chapter, "schemaVersion", "chapter")
    require(
        schema_version in (1, 2),
        f"chapter.schemaVersion: unsupported version {schema_version}.",
    )
    chapter_id = require_string(chapter, "id", "chapter")
    book_id = require_string(chapter, "bookId", "chapter")
    number = require_int(chapter, "number", "chapter", minimum=1)
    require_string(chapter, "title", "chapter")
    require_level(chapter.get("level"), "chapter.level")
    require(
        book_id == manifest["id"],
        f'chapter.bookId: "{book_id}" is not "{manifest["id"]}".',
    )
    require(
        chapter_id == summary["id"] and number == summary["number"],
        f'chapter: "{chapter_id}" does not match manifest entry '
        f'"{summary["id"]}" (number {summary["number"]}).',
    )

    tokens = read_paragraphs(chapter)
    read_vocabulary(chapter)
    if schema_version == 2:
        require(chapter.get("audio") is not None, "chapter.audio: required.")
        read_audio(chapter, tokens, root)
    else:
        require(
            chapter.get("audio") is None,
            "chapter.audio: only schemaVersion 2 chapters carry audio.",
        )


def validate_pack(pack_dir: Path, root: Path = ROOT) -> list[str]:
    """Returns the problems found in the pack; an empty list means valid."""
    try:
        manifest = read_manifest(pack_dir / "manifest.json")
    except ValidationError as error:
        return [f"{pack_dir.name}: {error}"]

    errors: list[str] = []
    for summary in manifest["chapters"]:
        asset = summary.get("asset")
        if asset is None:
            errors.append(
                f'{pack_dir.name}/{summary["id"]}: remote chapters cannot be '
                "validated offline."
            )
            continue
        try:
            validate_chapter(manifest, summary, root)
        except ValidationError as error:
            errors.append(f"{pack_dir.name}/{summary['id']}: {error}")
    return errors


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "content_dir",
        nargs="?",
        type=Path,
        default=DEFAULT_CONTENT_DIR,
        help=f"Pack root (default: {DEFAULT_CONTENT_DIR})",
    )
    args = parser.parse_args(argv)
    root = args.content_dir.resolve().parents[1]

    pack_dirs = sorted(
        path
        for path in args.content_dir.iterdir()
        if (path / "manifest.json").is_file()
    )
    if not pack_dirs:
        print(f"No content pack found under {args.content_dir}.", file=sys.stderr)
        return 1

    errors: list[str] = []
    for pack_dir in pack_dirs:
        pack_errors = validate_pack(pack_dir, root=root)
        errors.extend(pack_errors)
        if not pack_errors:
            print(f"OK {pack_dir.name}")

    if errors:
        print(f"{len(errors)} problem(s) found:", file=sys.stderr)
        for error in errors:
            print(f"  - {error}", file=sys.stderr)
        return 1
    print(f"{len(pack_dirs)} pack(s) valid.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())